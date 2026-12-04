//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import struct Foundation.Date
import struct Foundation.TimeInterval
import struct Smithy.Attributes
import struct Smithy.SwiftLogger
import protocol SmithyIdentity.AWSCredentialIdentityResolver

// Refresh timing values for the credentials cache.
private let refreshBackoffFloor: TimeInterval = 60
private let refreshBackoffUpperFloor: TimeInterval = 90
private let refreshBackoffCeiling: TimeInterval = 600
private let nonRecoverableErrTTLMin: TimeInterval = 1
private let nonRecoverableErrTTLMax: TimeInterval = 5
private let mandatoryRefreshWindow: TimeInterval = 60
private let shortLifetimeMax: TimeInterval = 20 * 60
private let mediumLifetimeMax: TimeInterval = 90 * 60
private let shortAdvisoryWindow: TimeInterval = 5 * 60
private let mediumAdvisoryWindow: TimeInterval = 15 * 60
private let longAdvisoryWindow: TimeInterval = 60 * 60

/// CredentialsCache caches the credentials from an SDK credential resolver and refreshes them before they expire.
actor CredentialsCache: AWSCredentialIdentityResolver, IdentityInvalidator {
    /// CacheEntry holds the cached credentials, their advisory window, any refresh backoff, and any cached non-recoverable error.
    struct CacheEntry {
        var credentials: AWSCredentialIdentity?
        var effectiveExpiration: Date?
        var advisoryWindow: TimeInterval = 0
        var nextRefreshAllowedAt: Date?
        var error: (any Error)?
        var errorExpiresAt: Date?

        var mandatoryWindow: TimeInterval { min(mandatoryRefreshWindow, advisoryWindow) }

        func refreshNeeded(_ now: Date) -> Bool {
            guard let effectiveExpiration else { return false }
            return now >= effectiveExpiration.addingTimeInterval(-advisoryWindow)
        }

        func mandatoryRefreshNeeded(_ now: Date) -> Bool {
            guard let effectiveExpiration else { return false }
            return now >= effectiveExpiration.addingTimeInterval(-mandatoryWindow)
        }

        func rateLimited(_ now: Date) -> Bool {
            guard let nextRefreshAllowedAt else { return false }
            return now < nextRefreshAllowedAt
        }

        /// nonRecoverableError returns the cached non-recoverable error, or nil if none is cached or it has expired.
        func nonRecoverableError(_ now: Date) -> (any Error)? {
            guard let error, let errorExpiresAt, now < errorExpiresAt else { return nil }
            return error
        }
    }

    /// RefreshStatus is whether a refresh is in flight, and the task doing it.
    private enum RefreshStatus {
        case idle
        case refreshing(Task<AWSCredentialIdentity, Error>)
    }

    private let underlyingResolver: any AWSCredentialIdentityResolver
    private let now: @Sendable () -> Date
    private let fixedBackoff: TimeInterval?
    private let logger = SwiftLogger(label: "CredentialsCache")
    var entry: CacheEntry?
    private var status: RefreshStatus = .idle
    private var resetCount = 0
    /// invalidatedAccessKeyIDs holds access key IDs a service rejected; a refresh that returns one is a failed refresh. Cleared on a successful refresh.
    private var invalidatedAccessKeyIDs: Set<String> = []

    init(
        source: any AWSCredentialIdentityResolver,
        now: @escaping @Sendable () -> Date = { Date() },
        fixedBackoff: TimeInterval? = nil
    ) {
        self.underlyingResolver = source
        self.now = now
        self.fixedBackoff = fixedBackoff
    }

    func getIdentity(identityProperties: Attributes?) async throws -> AWSCredentialIdentity {
        let now = self.now()
        guard let entry, let credentials = entry.credentials else {
            return try await waitForRetrieve(identityProperties)
        }
        guard entry.refreshNeeded(now) else { return credentials }
        if entry.rateLimited(now) { return credentials }
        if entry.mandatoryRefreshNeeded(now) {
            return try await waitForRetrieve(identityProperties)
        }
        return try await advisoryRefresh(identityProperties)
    }

    /// advisoryRefresh starts a singleRetrieve if none is in flight; callers that find one in flight don't wait and get the cached credentials.
    private func advisoryRefresh(_ properties: Attributes?) async throws -> AWSCredentialIdentity {
        if case .refreshing = status, let credentials = entry?.credentials { return credentials }
        return try await wait(for: joinRefresh(properties))
    }

    /// waitForRetrieve starts a singleRetrieve if none is in flight and waits for it
    private func waitForRetrieve(_ properties: Attributes?) async throws -> AWSCredentialIdentity {
        try await wait(for: joinRefresh(properties))
    }

    /// joinRefresh returns the refresh in flight, or starts one; the task is unstructured so a cancelled caller doesn't cancel it.
    private func joinRefresh(_ properties: Attributes?) -> Task<AWSCredentialIdentity, Error> {
        if case .refreshing(let task) = status { return task }
        let task = Task { try await self.singleRetrieve(properties) }
        status = .refreshing(task)
        return task
    }

    /// wait returns the refresh's result and marks it finished, unless a newer refresh has already replaced it.
    private func wait(for task: Task<AWSCredentialIdentity, Error>) async throws -> AWSCredentialIdentity {
        defer {
            if case .refreshing(let current) = status, current == task { status = .idle }
        }
        return try await task.value
    }

    /// singleRetrieve fetches new credentials and caches them; if that fails it keeps the old ones and backs off, or raises a non-recoverable error right away.
    private func singleRetrieve(_ properties: Attributes?) async throws -> AWSCredentialIdentity {
        let startCount = resetCount
        let now = self.now()
        let currCreds = entry?.credentials

        if let entry, let currCreds, !entry.refreshNeeded(now) { return currCreds }
        if let error = entry?.nonRecoverableError(now) { throw error }
        if let entry, let currCreds, entry.rateLimited(now) { return currCreds }

        var properties = properties ?? Attributes()
        if let currCreds {
            properties.set(key: AWSIdentityPropertyKeys.staleAccessKeyID, value: currCreds.accessKey)
        }

        let credentials: AWSCredentialIdentity
        do {
            credentials = try await underlyingResolver.getIdentity(identityProperties: properties)
        } catch let error as NonRecoverableCredentialError {
            if resetCount == startCount {
                var next = entry ?? CacheEntry()
                next.error = error
                next.errorExpiresAt = self.now().addingTimeInterval(
                    .random(in: nonRecoverableErrTTLMin...nonRecoverableErrTTLMax)
                )
                entry = next
            }
            throw error
        } catch let error as RecoverableWhileCachedValidError {
            guard resetCount == startCount else { throw error }
            // Recoverable while the cached credentials are still valid: keep serving them under a backoff.
            if let entry, entry.credentials != nil,
               entry.effectiveExpiration == nil || entry.effectiveExpiration! > self.now() {
                return try failedRefresh(error)
            }
            // No valid cached credentials left: surface it as a non-recoverable error, cached 1-5s.
            let nonRecoverable = NonRecoverableCredentialError(
                underlying: error.underlying, actionableMessage: error.actionableMessage
            )
            var next = entry ?? CacheEntry()
            next.error = nonRecoverable
            next.errorExpiresAt = self.now().addingTimeInterval(
                .random(in: nonRecoverableErrTTLMin...nonRecoverableErrTTLMax)
            )
            entry = next
            throw nonRecoverable
        } catch {
            guard resetCount == startCount else { throw error }
            return try failedRefresh(error)
        }

        // A reset during the fetch means these credentials are for the old logins, so they aren't cached.
        guard resetCount == startCount else { return credentials }

        // A refresh that returns a rejected access key is a failed refresh, never a success.
        if invalidatedAccessKeyIDs.contains(credentials.accessKey) {
            return try failedRefresh(AWSCredentialIdentityResolverError.failedToResolveAWSCredentials(
                "CredentialsCache: credential source returned the rejected access key."
            ))
        }

        // On a refresh (credentials already cached), a result that is already expired, or that
        // lacks an expiration the cached credentials had, is a failed refresh.
        if let currentCreds = entry?.credentials {
            if let expiration = credentials.expiration, expiration <= self.now() {
                return try failedRefresh(AWSCredentialIdentityResolverError.failedToResolveAWSCredentials(
                    "CredentialsCache: credential source returned credentials that have already expired."
                ))
            }
            if currentCreds.expiration != nil, credentials.expiration == nil {
                return try failedRefresh(AWSCredentialIdentityResolverError.failedToResolveAWSCredentials(
                    "CredentialsCache: credential source returned credentials without an expiration."
                ))
            }
        }

        // Successful refresh: clear any recorded rejections and cache the new credentials.
        invalidatedAccessKeyIDs.removeAll()
        store(credentials)
        return credentials
    }

    /// failedRefresh backs off and returns the cached credentials; with nothing cached it throws the error so the next call tries again right away.
    private func failedRefresh(_ error: any Error) throws -> AWSCredentialIdentity {
        guard let currCreds = entry?.credentials else { throw error }

        // Out-of-scope sources (an external process, or static profile credentials) don't get static
        // stability. Once their cached credentials have expired, a failed refresh is surfaced to the
        // caller rather than serving the expired credentials under a backoff. While still valid they
        // keep being served, like any other source.
        if isOutOfScope(currCreds), let expiration = entry?.effectiveExpiration, expiration <= now() {
            throw error
        }

        // If the cached credentials were themselves rejected, treat them as having no remaining
        // lifetime so the backoff is the 60-90s for expired credentials.
        if invalidatedAccessKeyIDs.contains(currCreds.accessKey) {
            entry?.effectiveExpiration = now()
        }
        let backoff = backoffInterval()
        entry?.nextRefreshAllowedAt = now().addingTimeInterval(backoff)
        logger.info(
            "Credential refresh failed: \(error). The SDK will continue using cached credentials. "
            + "A refresh of these credentials will be attempted again after \(Int(backoff)) seconds."
        )
        return currCreds
    }

    /// isOutOfScope reports whether the credentials came from a source outside this SEP's refresh
    /// lifecycle - an external process (`credential_process`) or static profile credentials -
    /// identified by their credential feature IDs. Such credentials are not given static stability.
    private func isOutOfScope(_ credentials: AWSCredentialIdentity) -> Bool {
        guard let featureIDs = credentials.properties.get(
            key: AWSIdentityPropertyKeys.credentialFeatureIDs
        ) else {
            return false
        }
        return featureIDs.contains(CredentialFeatureID.CREDENTIALS_PROCESS.rawValue)
            || featureIDs.contains(CredentialFeatureID.CREDENTIALS_PROFILE.rawValue)
    }

    /// backoffInterval returns a jittered wait that scales with the cached credentials' remaining lifetime,
    /// per the SEP: uniform(60s, max(90s, min(remaining/2, 600s))).
    private func backoffInterval() -> TimeInterval {
        if let fixedBackoff { return fixedBackoff }
        let remaining = max(entry?.effectiveExpiration?.timeIntervalSince(now()) ?? 0, 0)
        let upper = max(refreshBackoffUpperFloor, min(remaining / 2, refreshBackoffCeiling))
        return TimeInterval.random(in: refreshBackoffFloor...upper)
    }

    /// store caches new credentials with an advisory window picked from their remaining lifetime.
    private func store(_ credentials: AWSCredentialIdentity) {
        let lifetime = credentials.expiration?.timeIntervalSince(now())
        entry = CacheEntry(
            credentials: credentials,
            effectiveExpiration: credentials.expiration,
            advisoryWindow: Self.advisoryWindow(forLifetime: lifetime)
        )
    }

    /// invalidate marks the cached credentials for refresh if they're the ones a service rejected, keeping them and recording the rejected key so a refresh that returns it again is a failed refresh.
    func invalidate(_ identity: AWSCredentialIdentity) async {
        // If a refresh is in flight, record the rejected key without waiting; that refresh checks it
        // and treats a result with this key as a failure. Don't move expiration here.
        if case .refreshing = status {
            invalidatedAccessKeyIDs.insert(identity.accessKey)
            return
        }
        // Otherwise only act if the cache still holds the rejected identity; a concurrent refresh may
        // have already replaced it, making the rejection stale.
        guard entry?.credentials?.accessKey == identity.accessKey else { return }
        invalidatedAccessKeyIDs.insert(identity.accessKey)
        entry?.effectiveExpiration = now()
        // If a long backoff is still running, cut it to the 60-90s for credentials with no lifetime left.
        if let nextRefreshAllowedAt = entry?.nextRefreshAllowedAt,
           nextRefreshAllowedAt.timeIntervalSince(now()) > refreshBackoffUpperFloor {
            entry?.nextRefreshAllowedAt = now().addingTimeInterval(backoffInterval())
        }
    }

    /// reset drops the cached credentials and error, so the next call fetches from the source.
    func reset() {
        resetCount += 1
        entry = nil
        status = .idle
    }

    /// advisoryWindow returns 5, 15, or 60 minutes based on how long the credentials last, or 0 if they  never expire.
    private static func advisoryWindow(forLifetime lifetime: TimeInterval?) -> TimeInterval {
        guard let lifetime else { return 0 }
        if lifetime <= shortLifetimeMax { return shortAdvisoryWindow }
        if lifetime < mediumLifetimeMax { return mediumAdvisoryWindow }
        return longAdvisoryWindow
    }
}
