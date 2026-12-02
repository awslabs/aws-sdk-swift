//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import XCTest
@testable import AWSClientRuntime

class DisableClockSkewCorrectionConfigTests: XCTestCase {
    private let envVar = "AWS_DISABLE_CLOCK_SKEW_CORRECTION"

    override func setUp() {
        super.setUp()
        setenv("AWS_CONFIG_FILE", Bundle.module.path(forResource: "clock_skew_config_tests", ofType: nil)!, 1)
        unsetenv(envVar)
        unsetenv("AWS_PROFILE")
    }

    override func tearDown() {
        unsetenv("AWS_CONFIG_FILE")
        unsetenv(envVar)
        unsetenv("AWS_PROFILE")
        super.tearDown()
    }

    func test_defaultsToEnabled() throws {
        XCTAssertFalse(try AWSClientConfigDefaultsProvider.disableClockSkewCorrection())
    }

    func test_clientConfigIsUsed() throws {
        XCTAssertTrue(try AWSClientConfigDefaultsProvider.disableClockSkewCorrection(true))
        XCTAssertFalse(try AWSClientConfigDefaultsProvider.disableClockSkewCorrection(false))
    }

    func test_envVarIsUsed() throws {
        setenv(envVar, "true", 1)
        XCTAssertTrue(try AWSClientConfigDefaultsProvider.disableClockSkewCorrection())
    }

    func test_sharedConfigProfileIsUsed() throws {
        setenv("AWS_PROFILE", "disabled", 1)
        XCTAssertTrue(try AWSClientConfigDefaultsProvider.disableClockSkewCorrection())
    }

    func test_clientConfigTakesPrecedenceOverEnvVar() throws {
        setenv(envVar, "true", 1)
        XCTAssertFalse(try AWSClientConfigDefaultsProvider.disableClockSkewCorrection(false))
    }

    func test_envVarTakesPrecedenceOverSharedConfig() throws {
        setenv(envVar, "false", 1)
        setenv("AWS_PROFILE", "disabled", 1)
        XCTAssertFalse(try AWSClientConfigDefaultsProvider.disableClockSkewCorrection())
    }

    func test_profileWithoutTheKeyIsEnabled() throws {
        setenv("AWS_PROFILE", "unset", 1)
        XCTAssertFalse(try AWSClientConfigDefaultsProvider.disableClockSkewCorrection())
    }
}
