//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import struct Foundation.Date
import struct Foundation.TimeInterval
import struct Smithy.Attributes
import protocol SmithyIdentity.AWSCredentialIdentityResolver

///  A credential identity resolver that caches the credentials sourced from the provided resolver.
public actor CachedAWSCredentialIdentityResolver: AWSCredentialIdentityResolver, IdentityInvalidator {
    private let underlyingResolver: any AWSCredentialIdentityResolver
    private let refreshTime: TimeInterval
    private var lastFetched: Date?
    private var cachedCredentials: AWSCredentialIdentity?
    private let now: @Sendable () async -> Date
    /// lifecycleCache is set when the source is an SDK resolver the refresh lifecycle covers. It then drives
    /// caching, proactive refresh, backoff, and invalidation - the same behavior as an unwrapped SDK
    /// resolver - and `refreshTime` is unused. For a customer's own resolver it stays nil and the
    /// `refreshTime` caching below applies, exactly as it does today.
    private let lifecycleCache: CredentialsCache?

    /// Credentials resolved through this resolver will be cached within it until their expiration time.
    /// When the cached credentials expire, new credentials will be fetched when next queried.
    ///
    /// - Parameters:
    ///   - source: The source credential identity resolver to get the credentials.
    ///   - refreshTime: The number of seconds that must pass before new credentials will be fetched again.
    public init(
        source: any AWSCredentialIdentityResolver,
        refreshTime: TimeInterval
    ) throws {
        self.init(source: source, refreshTime: refreshTime, now: { Date() })
    }

    /// Creates a resolver that uses the provided closure as its clock.  Intended for testing.
    ///
    /// - Parameters:
    ///   - source: The source credential identity resolver to get the credentials.
    ///   - refreshTime: The number of seconds that must pass before new credentials will be fetched again.
    ///   - now: A closure that returns the current time.
    init(
        source: any AWSCredentialIdentityResolver,
        refreshTime: TimeInterval,
        now: @escaping @Sendable () async -> Date
    ) {
        self.underlyingResolver = source
        self.refreshTime = refreshTime
        self.now = now
        self.lifecycleCache = source is RefreshLifecycleEligible ? CredentialsCache(source: source) : nil
    }

    public func getIdentity(identityProperties: Attributes?) async throws -> AWSCredentialIdentity {
        // An eligible SDK source gets the full refresh lifecycle; refreshTime no longer decides timing.
        if let lifecycleCache {
            return try await lifecycleCache.getIdentity(identityProperties: identityProperties)
        }

        if let cached = cachedCredentials, !(await shouldRefreshCredentials()) {
            return cached
        }

        let creds = try await underlyingResolver.getIdentity(identityProperties: identityProperties)
        lastFetched = await now()
        cachedCredentials = creds
        return creds
    }

    /// invalidate forwards to the lifecycle cache when the source is an eligible SDK resolver; for a
    /// customer's own source there is no lifecycle cache and invalidation is a no-op, as on main.
    func invalidate(_ identity: AWSCredentialIdentity) async {
        await lifecycleCache?.invalidate(identity)
    }

    private func shouldRefreshCredentials() async -> Bool {
        let currentTime = await now()
        // It's safe to force-unwrap because this line is reached only if credentials have been cached at least once before,
        //  and the lastFetched is set to a non-nil Date value.
        let refreshAfter = lastFetched!.addingTimeInterval(refreshTime)
        return currentTime >= refreshAfter
    }
}
