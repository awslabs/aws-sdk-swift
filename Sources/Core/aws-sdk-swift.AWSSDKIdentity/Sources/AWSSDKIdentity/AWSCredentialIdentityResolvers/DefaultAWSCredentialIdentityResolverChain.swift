//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import struct Foundation.Date
import struct Smithy.Attributes
import struct Smithy.SwiftLogger
import protocol SmithyIdentity.AWSCredentialIdentityResolver

// swiftlint:disable type_name
// ^ Required to mute swiftlint warning about type name being too long.

/// A credential identity resolver that uses the default AWS credential identity resolver chain used by most AWS SDKs.
/// This is the default resolver when no credential identity resolver is provided by the user.
///
/// The chain resolves the credential identity in the following order:
/// 1. Environment - static credentials
/// 2. Environment - STS web identity
/// 3. Profile chain
///     i. Static credentials
///     ii. Assume role with source profile
///     iii. Assume role with credential source
///     iv. STS web identity
///     v. SSO
///     vi. External process
/// 4. ECS (IAM roles for tasks)
/// 5. EC2 Instance Metadata (IMDSv2)
///
/// Each source caches independently: environment credentials get plain expiry caching, web identity,
/// ECS and IMDS each get a `CredentialsCache` with the full refresh lifecycle, and the profile
/// resolver caches each of its own sources.
public actor DefaultAWSCredentialIdentityResolverChain: AWSCredentialIdentityResolver, IdentityInvalidator {

    /// sources are the chain's credential sources in resolution order, each already wrapped in the
    /// caching appropriate to it.
    private let sources: [any AWSCredentialIdentityResolver]

    private let logger = SwiftLogger(label: "DefaultAWSCredentialIdentityResolverChain")

    /// Creates a credential identity resolver that uses the default AWS credential identity resolver chain used by most AWS SDKs.
    public init() {
        self.init(now: { Date() })
    }

    /// Creates a resolver that passes the provided clock through to the caches it creates.  Intended for testing.
    init(now: @escaping @Sendable () -> Date) {
        self.sources = [
            // 1. Environment static credentials: out of scope, plain expiry caching.
            PlainExpiryCache(source: ClosureAWSCredentialIdentityResolver { identityProperties in
                try await EnvironmentAWSCredentialIdentityResolver()
                    .getIdentity(identityProperties: identityProperties)
            }, now: now),
            // 2. Environment STS web identity: in scope.
            CredentialsCache(source: ClosureAWSCredentialIdentityResolver { identityProperties in
                try await STSWebIdentityAWSCredentialIdentityResolver(source: .env)
                    .getIdentity(identityProperties: identityProperties)
            }, now: now),
            // 3. Profile chain: caches its own sources.
            ProfileAWSCredentialIdentityResolver(
                profileName: nil,
                configFilePath: nil,
                credentialsFilePath: nil,
                now: now
            ),
            // 4. ECS (IAM roles for tasks): in scope.
            CredentialsCache(source: ClosureAWSCredentialIdentityResolver { identityProperties in
                try await ECSAWSCredentialIdentityResolver()
                    .getIdentity(identityProperties: identityProperties)
            }, now: now),
            // 5. EC2 Instance Metadata (IMDSv2): in scope.
            CredentialsCache(source: ClosureAWSCredentialIdentityResolver { identityProperties in
                try await IMDSAWSCredentialIdentityResolver()
                    .getIdentity(identityProperties: identityProperties)
            }, now: now),
        ]
    }

    public func getIdentity(identityProperties: Attributes?) async throws -> AWSCredentialIdentity {
        // deferredError holds the first non-recoverable or recoverable-while-valid credential error.
        // It is surfaced only if no later source succeeds, so a failed token refresh (e.g. an ended
        // SSO session) reaches its cache and its re-login path while still allowing fallback to
        // later sources such as ECS or IMDS.
        var deferredError: Error?

        for source in sources {
            do {
                return try await source.getIdentity(identityProperties: identityProperties)
            } catch let error as NonRecoverableCredentialError {
                deferredError = deferredError ?? error
                logger.debug("\(error)")
            } catch let error as RecoverableWhileCachedValidError {
                deferredError = deferredError ?? error
                logger.debug("\(error)")
            } catch {
                // Log error & continue to the next source.
                logger.debug(error.localizedDescription)
            }
        }

        if let deferredError { throw deferredError }

        // None of the sources successfully resolved credentials.
        throw AWSCredentialIdentityResolverError.failedToResolveAWSCredentials(
            "DefaultAWSCredentialIdentityResolverChain: "
            + "Failed to resolve credentials."
        )
    }

    func invalidate(_ identity: AWSCredentialIdentity) async {
        for source in sources {
            guard let invalidator = source as? IdentityInvalidator else { continue }
            await invalidator.invalidate(identity)
        }
    }
}

// swiftlint:enable type_name
