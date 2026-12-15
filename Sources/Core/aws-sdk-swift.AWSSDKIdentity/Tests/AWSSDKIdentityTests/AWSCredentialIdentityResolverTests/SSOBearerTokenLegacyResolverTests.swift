//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import Foundation
import XCTest
@testable import AWSSDKIdentity

class SSOBearerTokenLegacyResolverTests: XCTestCase {
    private var tempDirectory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SSOBearerTokenLegacyResolverTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDirectory {
            try? FileManager.default.removeItem(at: tempDirectory)
        }
        try super.tearDownWithError()
    }

    // An expired legacy token can't be refreshed, so the resolver signals RecoverableWhileCachedValidError:
    // the cache keeps serving still-valid cached role credentials and only surfaces the re-login message once
    // they expire, instead of failing on the early refresh.
    func testExpiredLegacyTokenThrowsRecoverableWhileCachedValid() throws {
        let tokenURL = tempDirectory.appendingPathComponent("token.json")
        try SSOToken(accessToken: "ACCESS_TOKEN", expiresAt: Date(timeIntervalSince1970: 0)).save(to: tokenURL)

        XCTAssertThrowsError(
            try SSOBearerTokenLegacyResolver().bearerTokenIdentity(fromTokenFileURL: tokenURL)
        ) { error in
            XCTAssertTrue(
                error is RecoverableWhileCachedValidError,
                "expected RecoverableWhileCachedValidError, got \(type(of: error))"
            )
        }
    }

    // A legacy token that is still valid resolves to a bearer identity.
    func testValidLegacyTokenReturnsIdentity() throws {
        let tokenURL = tempDirectory.appendingPathComponent("token.json")
        let expiration = Date().addingTimeInterval(3600)
        try SSOToken(accessToken: "ACCESS_TOKEN", expiresAt: expiration).save(to: tokenURL)

        let identity = try SSOBearerTokenLegacyResolver().bearerTokenIdentity(fromTokenFileURL: tokenURL)
        XCTAssertEqual(identity.token, "ACCESS_TOKEN")
    }

    // A missing or unreadable token file can't be loaded at all, which is non-recoverable.
    func testMissingLegacyTokenThrowsNonRecoverable() throws {
        let tokenURL = tempDirectory.appendingPathComponent("does-not-exist.json")

        XCTAssertThrowsError(
            try SSOBearerTokenLegacyResolver().bearerTokenIdentity(fromTokenFileURL: tokenURL)
        ) { error in
            XCTAssertTrue(
                error is NonRecoverableCredentialError,
                "expected NonRecoverableCredentialError, got \(type(of: error))"
            )
        }
    }
}
