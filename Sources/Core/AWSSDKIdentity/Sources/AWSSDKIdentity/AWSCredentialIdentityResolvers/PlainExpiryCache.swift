//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import struct Foundation.Date
import struct Foundation.TimeInterval
import struct Smithy.Attributes
import struct SmithyIdentity.AWSCredentialIdentity
import protocol SmithyIdentity.AWSCredentialIdentityResolver

// The window before expiration at which cached credentials are fetched again.
private let plainExpiryRefreshWindow: TimeInterval = 5 * 60

/// PlainExpiryCache caches credentials from a source that is outside this SEP's refresh lifecycle -
/// static profile credentials, an external process, or environment credentials. It serves the cached
/// credentials until they are within five minutes of expiring, then fetches again, and never refreshes
/// credentials that have no expiration. This is the plain expiry caching the default chain used before
/// the refresh lifecycle was added; out-of-scope sources keep that behavior.
///
/// It deliberately does not conform to `IdentityInvalidator`. Out-of-scope sources keep their
/// pre-SEP behavior and are not invalidated on an authentication failure: this cache has no refresh
/// backoff, so dropping the cached credentials on every rejection would re-read the config file or
/// re-run an external `credential_process` on every request, the flood the SEP's invalidation design
/// avoids by pairing invalidation with the backoff. The invalidation fan-out skips it accordingly.
actor PlainExpiryCache: AWSCredentialIdentityResolver {
    private let underlyingResolver: any AWSCredentialIdentityResolver
    private let now: @Sendable () -> Date
    private var cachedCredentials: AWSCredentialIdentity?

    init(
        source: any AWSCredentialIdentityResolver,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.underlyingResolver = source
        self.now = now
    }

    func getIdentity(identityProperties: Attributes?) async throws -> AWSCredentialIdentity {
        if let cached = cachedCredentials, !shouldRefresh(expiration: cached.expiration) {
            return cached
        }
        let credentials = try await underlyingResolver.getIdentity(identityProperties: identityProperties)
        cachedCredentials = credentials
        return credentials
    }

    private func shouldRefresh(expiration: Date?) -> Bool {
        // No expiration means the credentials don't expire, so there's nothing to refresh.
        guard let expiration else { return false }
        return now() >= expiration.addingTimeInterval(-plainExpiryRefreshWindow)
    }
}
