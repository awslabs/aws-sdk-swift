//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import enum AWSSDKChecksums.AWSChecksumCalculationMode
@_spi(FileBasedConfig) import class AWSSDKCommon.CRTFileBasedConfiguration
import struct AWSSDKCommon.FieldResolver
import class ClientRuntime.ClientConfigDefaultsProvider
import struct SmithyRetries.ExponentialBackoffStrategy
import struct SmithyRetriesAPI.RetryStrategyOptions

/// Provides default configuration properties for AWS services.
public class AWSClientConfigDefaultsProvider: ClientConfigDefaultsProvider {
    public static func region(_ region: String? = nil) async throws -> String? {
        let resolvedRegion: String?
        let fileBasedConfig = try await CRTFileBasedConfiguration.makeAsync()
        if let region = region {
            resolvedRegion = region
        } else {
            let regionResolver = try DefaultRegionResolver { _, _ in fileBasedConfig }
            resolvedRegion = await regionResolver.getRegion()
        }

        return resolvedRegion
    }

    public static func appID(_ appID: String? = nil) throws -> String? {
        let fileBasedConfig = try CRTFileBasedConfiguration.make()
        let resolvedAppID: String?
        if let appID = appID {
            resolvedAppID = appID
        } else {
            resolvedAppID = AppIDConfig.appID(
                configValue: nil,
                profileName: nil,
                fileBasedConfig: fileBasedConfig
            )
        }
        return resolvedAppID
    }

    public static func authSchemePreference(_ preference: String? = nil) throws -> [String]? {
        let fileBasedConfig = try CRTFileBasedConfiguration.make()
        let resolvedPreference: [String]?
        if let authSchemePreference = preference {
            resolvedPreference = AuthSchemeConfig.normalizeSchemes(authSchemePreference)
        } else {
            resolvedPreference = AuthSchemeConfig.authSchemePreference(
                configValue: nil,
                profileName: nil,
                fileBasedConfig: fileBasedConfig
            )
        }
        return resolvedPreference
    }

    public static func requestChecksumCalculation(
        _ requestChecksumCalculation: AWSChecksumCalculationMode? = nil
    ) throws -> AWSChecksumCalculationMode {
        let fileBasedConfig = try CRTFileBasedConfiguration.make()
        let resolvedRequestChecksumCalculation: AWSChecksumCalculationMode
        if let requestChecksumCalculation {
            resolvedRequestChecksumCalculation = requestChecksumCalculation
        } else {
            resolvedRequestChecksumCalculation = AWSChecksumsConfig.requestChecksumCalculation(
                configValue: nil,
                profileName: nil,
                fileBasedConfig: fileBasedConfig
            )
        }
        return resolvedRequestChecksumCalculation
    }

    public static func responseChecksumValidation(
        _ responseChecksumValidation: AWSChecksumCalculationMode? = nil
    ) throws -> AWSChecksumCalculationMode {
        let fileBasedConfig = try CRTFileBasedConfiguration.make()
        let resolvedResponseChecksumValidation: AWSChecksumCalculationMode
        if let responseChecksumValidation {
            resolvedResponseChecksumValidation = responseChecksumValidation
        } else {
            resolvedResponseChecksumValidation = AWSChecksumsConfig.responseChecksumValidation(
                configValue: nil,
                profileName: nil,
                fileBasedConfig: fileBasedConfig
            )
        }
        return resolvedResponseChecksumValidation
    }

    public static func retryMode(_ retryMode: AWSRetryMode? = nil) throws -> AWSRetryMode {
        let fileBasedConfig = try CRTFileBasedConfiguration.make()
        let resolvedRetryMode: AWSRetryMode?
        if let retryMode = retryMode {
            resolvedRetryMode = retryMode
        } else {
            resolvedRetryMode = try AWSRetryConfig.retryMode(
                configValue: nil,
                profileName: nil,
                fileBasedConfig: fileBasedConfig
            )
        }
        return resolvedRetryMode!
    }

    /// The max attempts set in code, the environment, or the config file, or `nil` if none is set.
    private static func configuredMaxAttempts(_ maxAttempts: Int? = nil) throws -> Int? {
        if let maxAttempts { return maxAttempts }
        let fileBasedConfig = try CRTFileBasedConfiguration.make()
        return AWSRetryConfig.configuredMaxAttempts(
            configValue: nil,
            profileName: nil,
            fileBasedConfig: fileBasedConfig
        )
    }

    public static func retryStrategyOptions(
        _ retryMode: AWSRetryMode? = nil,
        _ maxAttempts: Int? = nil
    ) throws -> RetryStrategyOptions {
        try retryStrategyOptions(retryMode, maxAttempts, sdkID: nil)
    }

    /// Resolves the retry strategy options for a client.
    ///
    /// All retry modes use Retry Behavior 2.1; for the Swift SDK, `legacy` is the same behavior as `standard`.
    /// DynamoDB and DynamoDB Streams default to 4 max attempts when no max attempts is configured.
    public static func retryStrategyOptions(
        _ retryMode: AWSRetryMode? = nil,
        _ maxAttempts: Int? = nil,
        sdkID: String?
    ) throws -> RetryStrategyOptions {
        let resolvedRetryMode = try self.retryMode(retryMode)

        let resolvedRateLimitingMode: RetryStrategyOptions.RateLimitingMode
        switch resolvedRetryMode {
        case .legacy, .standard:
            resolvedRateLimitingMode = .standard
        case .adaptive:
            resolvedRateLimitingMode = .adaptive
        }

        let defaultMaxAttempts = sdkID.map { Self.isDynamoDB(sdkID: $0) } == true ? 4 : 3
        let resolvedMaxAttempts = try configuredMaxAttempts(maxAttempts) ?? defaultMaxAttempts

        return RetryStrategyOptions(
            backoffStrategy: ExponentialBackoffStrategy(),
            maxRetriesBase: resolvedMaxAttempts - 1,
            rateLimitingMode: resolvedRateLimitingMode,
            useNewRetries2026: true
        )
    }

    static func isDynamoDB(sdkID: String) -> Bool {
        sdkID == "DynamoDB" || sdkID == "DynamoDB Streams"
    }

    public static func configuredEndpoint(
        _ sdkID: String,
        _ ignoreConfiguredEndpointURLs: Bool? = nil
    ) throws -> String? {
        let fileBasedConfig = try CRTFileBasedConfiguration.make()
        return try AWSEndpointConfig.configuredEndpoint(
            sdkID: sdkID,
            ignoreConfiguredEndpointURLs: ignoreConfiguredEndpointURLs,
            fileBasedConfig: fileBasedConfig
        )
    }

    public static func accountIDEndpointMode(
        _ accountIDEndpointMode: AccountIDEndpointMode? = nil
    ) throws -> AccountIDEndpointMode {
        let fileBasedConfig = try CRTFileBasedConfiguration.make()
        if let accountIDEndpointMode {
            return accountIDEndpointMode
        } else {
            return AWSEndpointConfig.accountIDEndpointMode(
                configValue: accountIDEndpointMode,
                profileName: nil,
                fileBasedConfig: fileBasedConfig
            )
        }
    }

    public static func disableS3ExpressSessionAuth(
        _ disableS3ExpressSessionAuth: Bool? = nil
    ) throws -> Bool {
        let fileBasedConfig = try CRTFileBasedConfiguration.make()
        return FieldResolver(
            configValue: disableS3ExpressSessionAuth,
            envVarName: "AWS_S3_DISABLE_EXPRESS_SESSION_AUTH",
            configFieldName: "s3_disable_express_session_auth",
            fileBasedConfig: fileBasedConfig,
            profileName: nil, converter: { value in
                switch value {
                case "true": return true
                case "false": return false
                default: return nil
                }
            }).value ?? false
    }

    /// Resolves whether clock skew correction is disabled.
    ///
    /// The value is taken from the first of these that is set:
    ///   1. `disableClockSkewCorrection`, as passed to the client's configuration.
    ///   2. The `AWS_DISABLE_CLOCK_SKEW_CORRECTION` environment variable.
    ///   3. The `disable_clock_skew_correction` property of the selected shared config profile.
    ///
    /// Clock skew correction is enabled if none are set.
    public static func disableClockSkewCorrection(
        _ disableClockSkewCorrection: Bool? = nil
    ) throws -> Bool {
        let fileBasedConfig = try CRTFileBasedConfiguration.make()
        return FieldResolver(
            configValue: disableClockSkewCorrection,
            envVarName: "AWS_DISABLE_CLOCK_SKEW_CORRECTION",
            configFieldName: "disable_clock_skew_correction",
            fileBasedConfig: fileBasedConfig,
            profileName: nil, converter: { value in
                switch value {
                case "true": return true
                case "false": return false
                default: return nil
                }
            }).value ?? false
    }
}
