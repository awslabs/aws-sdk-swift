//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import struct Foundation.Date
import class Foundation.FileManager
import class Foundation.NSLock
import struct Foundation.TimeInterval
import struct Foundation.UUID
import struct Smithy.Attributes
import struct SmithyIdentity.AWSCredentialIdentity
import protocol SmithyIdentity.AWSCredentialIdentityResolver
@_spi(FileBasedConfig) import AWSSDKCommon
@testable import AWSSDKIdentity
import XCTest

final class ProfileCredentialCachesTests: XCTestCase {

    // MARK: - (A) Each source declares the right eligibility

    func testSourcesDeclareEligibilityPerKind() throws {
        let configPath = try writeTempConfig("""
        [profile staticp]
        aws_access_key_id = ak
        aws_secret_access_key = sk

        [profile sourceprofilep]
        role_arn = arn:aws:iam::111122223333:role/R
        source_profile = staticp

        [profile credsourcep]
        role_arn = arn:aws:iam::111122223333:role/R
        credential_source = Environment

        [profile webidp]
        role_arn = arn:aws:iam::111122223333:role/R
        web_identity_token_file = /tmp/token

        [profile ssop]
        sso_account_id = 111122223333
        sso_role_name = Role
        sso_region = us-east-1
        sso_start_url = https://example.com/start

        [profile loginp]
        login_session = sess

        [profile processp]
        credential_process = /bin/true
        """)

        try assertSingleSource(configPath, profile: "staticp", kind: .staticCredentials, eligible: false)
        try assertSingleSource(configPath, profile: "sourceprofilep", kind: .assumeRoleSourceProfile, eligible: true)
        try assertSingleSource(configPath, profile: "credsourcep", kind: .assumeRoleCredentialSource, eligible: true)
        try assertSingleSource(configPath, profile: "webidp", kind: .webIdentity, eligible: true)
        try assertSingleSource(configPath, profile: "ssop", kind: .sso, eligible: true)
        try assertSingleSource(configPath, profile: "loginp", kind: .login, eligible: true)
        try assertSingleSource(configPath, profile: "processp", kind: .process, eligible: false)
    }

    // MARK: - (B) In-scope sources get a refreshing cache; out-of-scope get plain expiry caching

    func testInScopeSourceIsWrappedInRefreshingCacheAndReused() async throws {
        let clock = TestClock()
        let subject = ProfileCredentialCaches(
            profileName: nil, configFilePath: nil, credentialsFilePath: nil, now: { clock.now }
        )
        let counter = CountingResolver(expiration: clock.now.addingTimeInterval(3600)) // 1h out
        let source = Source(kind: .sso, isEligible: true, resolver: counter)

        let cache = await subject.cache(for: source, profileName: "p")
        XCTAssertTrue(cache is CredentialsCache)

        _ = try await cache.getIdentity(identityProperties: nil)
        // A second cache(for:) with the same kind must return the same cache, so no extra source hit.
        let again = await subject.cache(for: source, profileName: "p")
        _ = try await again.getIdentity(identityProperties: nil)

        XCTAssertEqual(counter.count, 1)
    }

    func testOutOfScopeSourceUsesPlainExpiryCaching() async throws {
        let clock = TestClock()
        let subject = ProfileCredentialCaches(
            profileName: nil, configFilePath: nil, credentialsFilePath: nil, now: { clock.now }
        )
        // Credentials that expire in 10 minutes.
        let counter = CountingResolver(expiration: clock.now.addingTimeInterval(600))
        let source = Source(kind: .staticCredentials, isEligible: false, resolver: counter)

        let cache = await subject.cache(for: source, profileName: "p")
        XCTAssertTrue(cache is PlainExpiryCache)

        _ = try await cache.getIdentity(identityProperties: nil) // fetch + cache
        _ = try await cache.getIdentity(identityProperties: nil) // still cached
        XCTAssertEqual(counter.count, 1)

        // Advance to within 5 minutes of expiry: plain cache refetches.
        clock.advance(by: 6 * 60)
        _ = try await cache.getIdentity(identityProperties: nil)
        XCTAssertEqual(counter.count, 2)
    }

    func testDifferentSourceKindsGetSeparateCaches() async throws {
        let subject = ProfileCredentialCaches(
            profileName: nil, configFilePath: nil, credentialsFilePath: nil, now: { Date() }
        )
        let sso = Source(kind: .sso, isEligible: true, resolver: CountingResolver(expiration: nil))
        let stat = Source(kind: .staticCredentials, isEligible: false, resolver: CountingResolver(expiration: nil))

        let ssoCache = await subject.cache(for: sso, profileName: "p")
        let statCache = await subject.cache(for: stat, profileName: "p")
        XCTAssertTrue(ssoCache is CredentialsCache)
        XCTAssertTrue(statCache is PlainExpiryCache)
    }

    // MARK: - (C) The config files are parsed once and reused across requests

    func testConfigParsedOnceAndReusedAcrossRequests() async throws {
        let configPath = try writeTempConfig("""
        [profile default]
        aws_access_key_id = ak
        aws_secret_access_key = sk
        """)
        let subject = ProfileCredentialCaches(
            profileName: "default", configFilePath: configPath, credentialsFilePath: configPath, now: { Date() }
        )

        // The first resolve parses the files and caches both the parsed config and the credentials.
        let first = try await subject.getIdentity(identityProperties: nil)
        XCTAssertEqual(first.accessKey, "ak")

        // Delete the config file. If resolve re-read the files on every request the next lookup would
        // fail to find the profile. Because the parse is cached and the static credentials (which never
        // expire) are still cached, resolution keeps working without touching the filesystem again.
        try FileManager.default.removeItem(atPath: configPath)

        let second = try await subject.getIdentity(identityProperties: nil)
        XCTAssertEqual(second.accessKey, "ak")
    }

    // MARK: - Helpers

    private func assertSingleSource(
        _ configPath: String, profile: String, kind: SourceKind, eligible: Bool,
        file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let subject = ProfileCredentialCaches(
            profileName: nil, configFilePath: configPath, credentialsFilePath: configPath, now: { Date() }
        )
        let config = try CRTFileBasedConfiguration(configFilePath: configPath, credentialsFilePath: configPath)
        let section = try XCTUnwrap(config.getSection(name: profile, sectionType: .profile), file: file, line: line)
        let sources = subject.sources(profile: section, visitedProfiles: [profile], credentialFeatureIDs: [])
        XCTAssertEqual(sources.count, 1, file: file, line: line)
        XCTAssertEqual(sources.first?.kind, kind, file: file, line: line)
        XCTAssertEqual(sources.first?.isEligible, eligible, file: file, line: line)
    }

    private func writeTempConfig(_ contents: String) throws -> String {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("profile-caches-\(UUID().uuidString).ini")
        try contents.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }
}

private final class CountingResolver: AWSCredentialIdentityResolver, @unchecked Sendable {
    private let lock = NSLock()
    private var _count = 0
    var count: Int { lock.withLock { _count } }
    private let creds: AWSCredentialIdentity

    init(expiration: Date?) {
        self.creds = AWSCredentialIdentity(accessKey: "ak", secret: "sk", expiration: expiration)
    }

    func getIdentity(identityProperties: Attributes?) async throws -> AWSCredentialIdentity {
        lock.withLock { _count += 1 }
        return creds
    }
}

private final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date
    init(start: Date = Date()) { self.current = start }
    var now: Date { lock.withLock { current } }
    func advance(by seconds: TimeInterval) { lock.withLock { current = current.addingTimeInterval(seconds) } }
}
