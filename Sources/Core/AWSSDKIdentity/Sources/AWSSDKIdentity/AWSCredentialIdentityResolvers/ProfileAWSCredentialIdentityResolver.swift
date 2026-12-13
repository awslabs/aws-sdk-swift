//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

@_spi(FileBasedConfig) import AWSSDKCommon
import struct Foundation.Date
import class Foundation.ProcessInfo
import struct Smithy.Attributes
import struct Smithy.SwiftLogger
import protocol SmithyIdentity.AWSCredentialIdentityResolver
import struct SmithyIdentity.StaticAWSCredentialIdentityResolver

/// A credential identity resolver that resolves credentials from a profile in `~/.aws/config` or the shared credentials file `~/.aws/credentials`.
/// The profile name and the  locations of these files are configurable via the initializer and environment variables
///
/// This resolver supports several credentials formats:
/// ### Credentials defined explicitly within the file
/// ```ini
/// [default]
/// aws_access_key_id = my-access-key
/// aws_secret_access_key = my-secret
/// ```
///
/// ### Assumed role credentials loaded from a credential source
/// ```ini
/// [default]
/// role_arn = arn:aws:iam:123456789:role/RoleA
/// credential_source = Environment
/// ```
///
/// ### Assumed role credentials from a source profile
/// ```ini
/// [default]
/// role_arn = arn:aws:iam:123456789:role/RoleA
/// source_profile = base
///
/// [profile base]
/// aws_access_key_id = my-access-key
/// aws_secret_access_key = my-secret
/// ```
///
/// For more complex configurations see [Configuration and credential file settings](https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-files.html)
///
/// A profile can resolve to any of several credential sources (static keys, assume role, web identity,
/// SSO, Login, or an external process), and they don't share one caching policy. Rather than being
/// wrapped in a single cache, this resolver keeps one cache per source, created the first time that
/// source is used: in-scope sources (assume role, web identity, SSO, Login) get a `CredentialsCache`
/// with the full refresh lifecycle, and out-of-scope sources (static keys, a process) get plain
/// expiry caching. This gives a directly configured profile the same per-source caching it gets
/// through the default credential chain. The caches live in an internal reference type held by this
/// struct, so the resolver stays a value type while its caches persist across requests and are shared
/// by copies.
public struct ProfileAWSCredentialIdentityResolver: AWSCredentialIdentityResolver, IdentityInvalidator {
    private let caches: ProfileCredentialCaches

    /// Creates a credential identity resolver that resolves credentials from a profile in `~/.aws/config` or the shared credentials file `~/.aws/credentials`.
    ///
    /// - Parameters:
    ///   - profileName: The profile name to use. If not provided it will be resolved internally via the `AWS_PROFILE` environment variable or defaulted to `default` if not configured.
    ///   - configFilePath: The path to the configuration file to use. If not provided it will be resolved internally via the `AWS_CONFIG_FILE` environment variable or defaulted  to `~/.aws/config` if not configured.
    ///   - credentialsFilePath: The path to the shared credentials file to use. If not provided it will be resolved internally via the `AWS_SHARED_CREDENTIALS_FILE` environment variable or defaulted `~/.aws/credentials` if not configured.
    public init(
        profileName: String? = nil,
        configFilePath: String? = nil,
        credentialsFilePath: String? = nil
    ) {
        self.init(
            profileName: profileName,
            configFilePath: configFilePath,
            credentialsFilePath: credentialsFilePath,
            now: { Date() }
        )
    }

    /// Creates a resolver whose caches use the provided closure as their clock.  Intended for testing.
    init(
        profileName: String?,
        configFilePath: String?,
        credentialsFilePath: String?,
        now: @escaping @Sendable () -> Date
    ) {
        self.caches = ProfileCredentialCaches(
            profileName: profileName,
            configFilePath: configFilePath,
            credentialsFilePath: credentialsFilePath,
            now: now
        )
    }

    public func getIdentity(identityProperties: Attributes?) async throws -> AWSCredentialIdentity {
        try await caches.getIdentity(identityProperties: identityProperties)
    }

    func invalidate(_ identity: AWSCredentialIdentity) async {
        await caches.invalidate(identity)
    }
}

/// ProfileCredentialCaches does the profile resolution and holds one cache per source. It's an internal
/// reference type so the caches persist across requests and the invalidation interceptor can reach
/// them, while the public `ProfileAWSCredentialIdentityResolver` stays a value type.
actor ProfileCredentialCaches {
    private let profileName: String?
    private let configFilePath: String?
    private let credentialsFilePath: String?
    private let now: @Sendable () -> Date
    private let logger = SwiftLogger(label: "ProfileAWSCredentialIdentityResolver")

    /// caches holds one cache per source, keyed by the profile the source belongs to and its kind, so
    /// each source is cached once and reused across requests. The key includes the profile name so
    /// the same kind appearing twice in a `source_profile` chain gets its own cache.
    private var caches: [CacheKey: any AWSCredentialIdentityResolver] = [:]

    /// fileBasedConfig is the parsed config + credentials files, read once on first use and reused, so that
    /// serving cached credentials doesn't re-read the files on every request. Each source still reads its
    /// own current settings when it fetches, so edits to those values are picked up at the next refresh.
    private var fileBasedConfig: CRTFileBasedConfiguration?

    init(
        profileName: String?,
        configFilePath: String?,
        credentialsFilePath: String?,
        now: @escaping @Sendable () -> Date
    ) {
        self.profileName = profileName
        self.configFilePath = configFilePath
        self.credentialsFilePath = credentialsFilePath
        self.now = now
    }

    func getIdentity(identityProperties: Attributes?) async throws -> AWSCredentialIdentity {
        let resolvedProfileName = profileName ?? ProcessInfo.processInfo.environment["AWS_PROFILE"] ?? "default"
        return try await resolve(
            identityProperties: identityProperties,
            currentProfileName: resolvedProfileName,
            credentialFeatureIDs: []
        )
    }

    /// invalidate forwards the rejected identity to every per-source cache that can act on it. Out-of-scope
    /// sources use `PlainExpiryCache`, which isn't an `IdentityInvalidator`, so they're skipped and keep
    /// their pre-SEP behavior; only the `CredentialsCache` sources respond.
    func invalidate(_ identity: AWSCredentialIdentity) async {
        for cache in caches.values {
            guard let invalidator = cache as? IdentityInvalidator else { continue }
            await invalidator.invalidate(identity)
        }
    }

    /// loadConfig parses the config and credentials files once and caches the result, so repeated
    /// resolves (for example in the default chain) don't re-read the files on every request.
    private func loadConfig() throws -> CRTFileBasedConfiguration {
        if let fileBasedConfig { return fileBasedConfig }
        let config = try CRTFileBasedConfiguration(
            configFilePath: configFilePath,
            credentialsFilePath: credentialsFilePath
        )
        fileBasedConfig = config
        return config
    }

    private func resolve(
        identityProperties: Attributes?,
        currentProfileName: String,
        visitedProfiles: Set<String> = [],
        credentialFeatureIDs: [String]
    ) async throws -> AWSCredentialIdentity {
        guard !visitedProfiles.contains(currentProfileName) else {
            throw AWSCredentialIdentityResolverError.failedToResolveAWSCredentials(
                "ProfileAWSCredentialIdentityResolver: "
                + "Circular reference detected in profile chain: "
                + "\(visitedProfiles.joined(separator: "->")) -> \(currentProfileName)"
            )
        }

        let fileBasedConfig = try loadConfig()

        guard let profile = fileBasedConfig.getSection(
            name: currentProfileName,
            sectionType: .profile
        ) else {
            throw AWSCredentialIdentityResolverError.failedToResolveAWSCredentials(
                "ProfileAWSCredentialIdentityResolver: "
                + "Profile with name \(currentProfileName) doesn't exist."
            )
        }

        let newVisited = visitedProfiles.union([currentProfileName])

        // For the current profile section, attempt to resolve credentials in order, each through its
        // own cache.
        for source in sources(
            profile: profile,
            visitedProfiles: newVisited,
            credentialFeatureIDs: credentialFeatureIDs
        ) {
            do {
                return try await cache(for: source, profileName: currentProfileName)
                    .getIdentity(identityProperties: identityProperties)
            } catch let error as NonRecoverableCredentialError {
                throw error
            } catch let error as RecoverableWhileCachedValidError {
                // Let the cache's recoverable-while-valid signal through instead of dropping it, so a
                // failed token refresh (e.g. an ended SSO session) reaches the cache and surfaces the
                // re-login path rather than falling through to the next source.
                throw error
            } catch {
                // Log error message and continue on.
                logger.debug(error.localizedDescription)
            }
        }

        // If credentials couldn't be resolved from current profile section from any
        //  of the sources, throw an error.
        throw AWSCredentialIdentityResolverError.failedToResolveAWSCredentials(
            "ProfileAWSCredentialIdentityResolver: "
            + "Failed to resolve credentials from profile: \(currentProfileName). "
            + "All known resolution methods failed."
        )
    }

    /// cache returns the cache for a source, creating it the first time the source is used. In-scope
    /// sources get a `CredentialsCache`; out-of-scope sources get plain expiry caching.
    func cache(
        for source: Source,
        profileName: String
    ) -> any AWSCredentialIdentityResolver {
        let key = CacheKey(profileName: profileName, kind: source.kind)
        if let existing = caches[key] { return existing }
        let created: any AWSCredentialIdentityResolver = source.isEligible
            ? CredentialsCache(source: source.resolver, now: now)
            : PlainExpiryCache(source: source.resolver, now: now)
        caches[key] = created
        return created
    }
}

extension ProfileCredentialCaches {
    // swiftlint:disable function_body_length
    /// sources returns the credential sources that apply to a profile section, in resolution order.
    /// Each source carries its kind, whether it's in scope for the refresh lifecycle, and a resolver
    /// that produces its credentials. It's `nonisolated` because it reads only immutable configuration
    /// and builds source descriptors without touching the per-source caches.
    nonisolated func sources(
        profile: CRTFileBasedConfigurationSection,
        visitedProfiles: Set<String>,
        credentialFeatureIDs: [String]
    ) -> [Source] {
        var sources: [Source] = []

        // Values are read out of the profile section here, so the resolver closures below capture only
        // Sendable values and this type, never the non-Sendable config section.
        let profileName = profile.name
        let configFilePath = self.configFilePath
        let credentialsFilePath = self.credentialsFilePath
        // source_profile is read here only to detect the self-referencing edge case, which is a kind
        // decision. The assume-role sources read role_arn, role_session_name, source_profile and
        // credential_source fresh when they fetch, so edits to those values are picked up at the next
        // refresh rather than captured once here.
        let sourceProfile = profile.val(for: "source_profile")

        // 0. Handle edge case for self-referencing profile without prior chain.
        if profile.hasStaticCredentials() &&
            profile.hasSourceProfile() &&
            visitedProfiles.count == 1 &&
            sourceProfile == profileName {
            sources.append(Source(kind: .assumeRoleSelfReference, isEligible: true, resolver:
                ClosureAWSCredentialIdentityResolver { identityProperties in
                    let currentProfile = try Self.freshProfile(
                        named: profileName, configFilePath: configFilePath, credentialsFilePath: credentialsFilePath
                    )
                    let sourceCreds = try await SharedConfigStaticAWSCredentialIdentityResolver(
                        profileName: profileName,
                        configFilePath: configFilePath,
                        credentialsFilePath: credentialsFilePath
                    ).getIdentity(identityProperties: identityProperties)
                    let sourceCredsWithUpdatedFeatureIDs = Self.prependFeatureIDs(
                        featureIDsToPrepend: credentialFeatureIDs + [
                            CredentialFeatureID.CREDENTIALS_PROFILE_SOURCE_PROFILE.rawValue
                        ],
                        creds: sourceCreds
                    )
                    return try await STSAssumeRoleAWSCredentialIdentityResolver(
                        awsCredentialIdentityResolver: StaticAWSCredentialIdentityResolver(
                            sourceCredsWithUpdatedFeatureIDs
                        ),
                        roleArn: try Self.requiredValue(currentProfile, "role_arn", profileName: profileName),
                        sessionName: currentProfile.val(for: "role_session_name")
                    ).getIdentity(identityProperties: identityProperties)
                }
            ))
        }

        // 1. Static credentials in profile
        //    Take static credentials only if current profile is the leaf in profile chain.
        //    This means static credentials in a profile gets ignored if it's the first one in a chain;
        //      that's the intended behavior as per SEP.
        if profile.hasStaticCredentials() && (!profile.hasSourceProfile() || visitedProfiles.count > 1) {
            sources.append(Source(kind: .staticCredentials, isEligible: false, resolver:
                ClosureAWSCredentialIdentityResolver { identityProperties in
                    let creds = try await SharedConfigStaticAWSCredentialIdentityResolver(
                        profileName: profileName,
                        configFilePath: configFilePath,
                        credentialsFilePath: credentialsFilePath
                    ).getIdentity(identityProperties: identityProperties)
                    return Self.prependFeatureIDs(featureIDsToPrepend: credentialFeatureIDs, creds: creds)
                }
            ))
        }

        // 2. Assume role with source_profile => recurse
        if profile.hasSourceProfile() {
            sources.append(Source(kind: .assumeRoleSourceProfile, isEligible: true, resolver:
                ClosureAWSCredentialIdentityResolver { [self] identityProperties in
                    let currentProfile = try Self.freshProfile(
                        named: profileName,
                        configFilePath: configFilePath,
                        credentialsFilePath: credentialsFilePath
                    )
                    let sourceProfileName = try Self.requiredValue(
                        currentProfile, "source_profile", profileName: profileName
                    )
                    let sourceCreds = try await self.resolve(
                        identityProperties: identityProperties,
                        currentProfileName: sourceProfileName,
                        visitedProfiles: visitedProfiles,
                        credentialFeatureIDs: [CredentialFeatureID.CREDENTIALS_PROFILE_SOURCE_PROFILE.rawValue]
                    )
                    return try await STSAssumeRoleAWSCredentialIdentityResolver(
                        awsCredentialIdentityResolver: StaticAWSCredentialIdentityResolver(sourceCreds),
                        roleArn: try Self.requiredValue(currentProfile, "role_arn", profileName: profileName),
                        sessionName: currentProfile.val(for: "role_session_name")
                    ).getIdentity(identityProperties: identityProperties)
                }
            ))
        }

        // 3. Assume role with credential_source
        if profile.hasCredentialSource() {
            sources.append(Source(kind: .assumeRoleCredentialSource, isEligible: true, resolver:
                ClosureAWSCredentialIdentityResolver { identityProperties in
                    let currentProfile = try Self.freshProfile(
                        named: profileName,
                        configFilePath: configFilePath,
                        credentialsFilePath: credentialsFilePath
                    )
                    let credentialSource = try Self.requiredValue(
                        currentProfile, "credential_source", profileName: profileName
                    )
                    let sourceCreds = try await Self.resolveFromCredentialSource(
                        source: credentialSource,
                        identityProperties: identityProperties
                    )
                    let sourceCredsWithUpdatedFeatureIDs = Self.prependFeatureIDs(
                        featureIDsToPrepend: credentialFeatureIDs + [
                            CredentialFeatureID.CREDENTIALS_PROFILE_NAMED_PROVIDER.rawValue
                        ],
                        creds: sourceCreds
                    )
                    return try await STSAssumeRoleAWSCredentialIdentityResolver(
                        awsCredentialIdentityResolver: StaticAWSCredentialIdentityResolver(
                            sourceCredsWithUpdatedFeatureIDs
                        ),
                        roleArn: try Self.requiredValue(currentProfile, "role_arn", profileName: profileName),
                        sessionName: currentProfile.val(for: "role_session_name")
                    ).getIdentity(identityProperties: identityProperties)
                }
            ))
        }

        // 4. Assume role with web identity
        if profile.hasWebIdentityToken() {
            sources.append(Source(kind: .webIdentity, isEligible: true, resolver:
                ClosureAWSCredentialIdentityResolver { identityProperties in
                    try await STSWebIdentityAWSCredentialIdentityResolver(
                        configFilePath: configFilePath,
                        credentialsFilePath: credentialsFilePath,
                        profileName: profileName,
                        credentialFeatureIDs: credentialFeatureIDs
                    ).getIdentity(identityProperties: identityProperties)
                }
            ))
        }

        // 5. SSO role credentials
        if profile.hasSSO() {
            sources.append(Source(kind: .sso, isEligible: true, resolver:
                ClosureAWSCredentialIdentityResolver { identityProperties in
                    try await SSOAWSCredentialIdentityResolver(
                        profileName: profileName,
                        configFilePath: configFilePath,
                        credentialsFilePath: credentialsFilePath,
                        credentialFeatureIDs: credentialFeatureIDs
                    ).getIdentity(identityProperties: identityProperties)
                }
            ))
        }

        // 6. Login (console) credentials
        if profile.hasLogin() {
            sources.append(Source(kind: .login, isEligible: true, resolver:
                ClosureAWSCredentialIdentityResolver { identityProperties in
                    try await LoginAWSCredentialIdentityResolver(
                        profileName: profileName,
                        configFilePath: configFilePath,
                        credentialsFilePath: credentialsFilePath,
                        credentialFeatureIDs: credentialFeatureIDs + [
                            CredentialFeatureID.CREDENTIALS_PROFILE_LOGIN.rawValue
                        ]
                    ).getIdentity(identityProperties: identityProperties)
                }
            ))
        }

        // 7. External process credentials
        if profile.hasExternalProcess() {
            sources.append(Source(kind: .process, isEligible: false, resolver:
                ClosureAWSCredentialIdentityResolver { identityProperties in
                    let creds = try await ProcessAWSCredentialIdentityResolver(
                        profileName: profileName,
                        configFilePath: configFilePath,
                        credentialsFilePath: credentialsFilePath
                    ).getIdentity(identityProperties: identityProperties)
                    return Self.prependFeatureIDs(featureIDsToPrepend: credentialFeatureIDs, creds: creds)
                }
            ))
        }

        return sources
    }
    // swiftlint:enable function_body_length

    /// freshProfile re-reads a profile section from the config and credentials files so an assume-role
    /// source picks up current role_arn, role_session_name, source_profile and credential_source values
    /// when it fetches. It builds its own CRTFileBasedConfiguration rather than the actor's cached one,
    /// so it stays nonisolated for use inside the source closures.
    nonisolated static func freshProfile(
        named profileName: String,
        configFilePath: String?,
        credentialsFilePath: String?
    ) throws -> CRTFileBasedConfigurationSection {
        let config = try CRTFileBasedConfiguration(
            configFilePath: configFilePath,
            credentialsFilePath: credentialsFilePath
        )
        guard let profile = config.getSection(name: profileName, sectionType: .profile) else {
            throw AWSCredentialIdentityResolverError.failedToResolveAWSCredentials(
                "ProfileAWSCredentialIdentityResolver: "
                + "Profile with name \(profileName) doesn't exist."
            )
        }
        return profile
    }

    /// requiredValue returns a profile setting that must be present, throwing a resolve error when it's
    /// missing rather than force-unwrapping.
    nonisolated static func requiredValue(
        _ profile: CRTFileBasedConfigurationSection,
        _ key: String,
        profileName: String
    ) throws -> String {
        guard let value = profile.val(for: key) else {
            throw AWSCredentialIdentityResolverError.failedToResolveAWSCredentials(
                "ProfileAWSCredentialIdentityResolver: "
                + "Profile \(profileName) is missing required setting \(key)."
            )
        }
        return value
    }

    private static func resolveFromCredentialSource(
        source: String,
        identityProperties: Attributes?
    ) async throws -> AWSCredentialIdentity {
        switch source {
        case "Environment":
            return try await EnvironmentAWSCredentialIdentityResolver().getIdentity(
                identityProperties: identityProperties
            )
        case "Ec2InstanceMetadata":
            return try await IMDSAWSCredentialIdentityResolver().getIdentity(
                identityProperties: identityProperties
            )
        case "EcsContainer":
            return try await ECSAWSCredentialIdentityResolver().getIdentity(
                identityProperties: identityProperties
            )
        default:
            throw AWSCredentialIdentityResolverError.failedToResolveAWSCredentials(
                "ProfileAWSCredentialIdentityResolver: "
                + "Unsupported credential_source: \(source)."
            )
        }
    }

    private static func prependFeatureIDs(
        featureIDsToPrepend: [String],
        creds: AWSCredentialIdentity
    ) -> AWSCredentialIdentity {
        let originalFeatureIDs = creds.properties.get(key: AWSIdentityPropertyKeys.credentialFeatureIDs) ?? []
        let newFeatureIDs = featureIDsToPrepend + originalFeatureIDs
        var properties = creds.properties
        properties.set(key: AWSIdentityPropertyKeys.credentialFeatureIDs, value: newFeatureIDs)
        return AWSCredentialIdentity(
            accessKey: creds.accessKey,
            secret: creds.secret,
            accountID: creds.accountID,
            expiration: creds.expiration,
            sessionToken: creds.sessionToken,
            properties: properties
        )
    }
}

/// SourceKind identifies a credential source within a profile, so each source gets its own cache.
enum SourceKind: Hashable {
    case staticCredentials
    case assumeRoleSelfReference
    case assumeRoleSourceProfile
    case assumeRoleCredentialSource
    case webIdentity
    case sso
    case login
    case process
}

/// Source is one credential source a profile can resolve through: its kind, whether it's in scope for
/// the refresh lifecycle, and a resolver that produces its credentials.
struct Source {
    let kind: SourceKind
    let isEligible: Bool
    let resolver: any AWSCredentialIdentityResolver
}

/// CacheKey identifies a per-source cache by the profile the source belongs to and its kind.
private struct CacheKey: Hashable {
    let profileName: String
    let kind: SourceKind
}

// Helper functions for determining where credentials should come from.
private extension CRTFileBasedConfigurationSection {
    func hasStaticCredentials() -> Bool {
        val(for: "aws_access_key_id") != nil && val(for: "aws_secret_access_key") != nil
    }

    func hasSourceProfile() -> Bool {
        val(for: "role_arn") != nil && val(for: "source_profile") != nil
    }

    func hasCredentialSource() -> Bool {
        val(for: "role_arn") != nil && val(for: "credential_source") != nil
    }

    func hasWebIdentityToken() -> Bool {
        val(for: "role_arn") != nil && val(for: "web_identity_token_file") != nil
    }

    func hasSSO() -> Bool {
        val(for: "sso_account_id") != nil &&
        val(for: "sso_role_name") != nil
    }

    func hasLogin() -> Bool {
        val(for: "login_session") != nil
    }

    func hasExternalProcess() -> Bool {
        val(for: "credential_process") != nil
    }

    func val(for key: String) -> String? {
        self.string(for: .init(stringLiteral: key))
    }
}
