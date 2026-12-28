//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import AWSClientRuntime
import ClientRuntime
import XCTest

class AWSClockSkewErrorClassifierTests: XCTestCase {

    func test_classifier_acceptsEveryClockSkewErrorCodeInTheRetrySEP() {
        let classifier = AWSClockSkewErrorClassifier.classifier()
        let codes = [
            "InvalidSignatureException",
            "SignatureDoesNotMatch",
            "AuthFailure",
            "RequestTimeTooSkewed",
            "AccessDeniedException",
        ]
        for code in codes {
            XCTAssertTrue(classifier(TestServiceError(typeName: code)), code)
        }
    }

    func test_classifier_rejectsOtherErrorCodes() {
        let classifier = AWSClockSkewErrorClassifier.classifier()
        let codes = ["ThrottlingException", "InternalError", "ExpiredToken", "NotAClockSkewError", ""]
        for code in codes {
            XCTAssertFalse(classifier(TestServiceError(typeName: code)), code)
        }
    }

    func test_classifier_rejectsErrorsWithoutACode() {
        let classifier = AWSClockSkewErrorClassifier.classifier()
        XCTAssertFalse(classifier(TestServiceError(typeName: nil)))
        XCTAssertFalse(classifier(NotAServiceError()))
    }

    func test_classifier_acceptsModeledErrorsByTypeName() {
        let classifier = AWSClockSkewErrorClassifier.classifier()
        XCTAssertTrue(classifier(AccessDeniedException()))
        XCTAssertFalse(classifier(ResourceNotFoundException()))
    }

    // Before the Clock Skew Correction SEP, these were treated as definite clock skew errors.
    // They are not clock skew error codes in the Retry Behavior SEP.
    func test_classifier_rejectsCodesThatAreNotInTheRetrySEP() {
        let classifier = AWSClockSkewErrorClassifier.classifier()
        XCTAssertFalse(classifier(TestServiceError(typeName: "RequestExpired")))
        XCTAssertFalse(classifier(TestServiceError(typeName: "RequestInTheFuture")))
    }
}

private struct TestServiceError: Error, ServiceError {
    var typeName: String?
    var message: String? = ""
}

private struct NotAServiceError: Error {}

private struct AccessDeniedException: Error, ModeledError {
    static var typeName: String { "AccessDeniedException" }
    static var fault: ErrorFault { .client }
    static var isRetryable: Bool { false }
    static var isThrottling: Bool { false }
    var requestID: String?
}

private struct ResourceNotFoundException: Error, ModeledError {
    static var typeName: String { "ResourceNotFoundException" }
    static var fault: ErrorFault { .client }
    static var isRetryable: Bool { false }
    static var isThrottling: Bool { false }
    var requestID: String?
}
