//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import XCTest
import SmithyHTTPAPI
@_spi(UnknownAWSHTTPServiceError) @testable import AWSClientRuntime

final class UnknownAWSHTTPServiceErrorTests: XCTestCase {
    private let httpResponse = HTTPResponse(body: .noStream, statusCode: .forbidden)

    func test_makeError_returnsTheCandidateTypeForItsErrorCode() throws {
        let error = UnknownAWSHTTPServiceError.makeError(
            httpResponse: httpResponse,
            message: "The AWS Access Key Id you provided does not exist in our records.",
            requestID: "abc",
            requestID2: "def",
            typeName: "InvalidAccessKeyId"
        )

        let invalidAccessKeyID = try XCTUnwrap(error as? InvalidAccessKeyId)
        XCTAssertEqual(invalidAccessKeyID.message, "The AWS Access Key Id you provided does not exist in our records.")
        XCTAssertEqual(invalidAccessKeyID.requestID, "abc")
        XCTAssertEqual(invalidAccessKeyID.requestID2, "def")
        XCTAssertEqual(invalidAccessKeyID.httpResponse.statusCode, .forbidden)
    }

    func test_makeError_returnsAnUnknownErrorForOtherErrorCodes() throws {
        let error = UnknownAWSHTTPServiceError.makeError(
            httpResponse: httpResponse, message: "nope", requestID: "abc", typeName: "SomethingElse"
        )

        let unknownError = try XCTUnwrap(error as? UnknownAWSHTTPServiceError)
        XCTAssertEqual(unknownError.typeName, "SomethingElse")
        XCTAssertEqual(unknownError.message, "nope")
        XCTAssertEqual(unknownError.requestID, "abc")
    }

    func test_makeError_returnsAnUnknownErrorWithoutAnErrorCode() throws {
        let error = UnknownAWSHTTPServiceError.makeError(
            httpResponse: httpResponse, message: nil, requestID: nil, typeName: nil
        )

        XCTAssertNil(try XCTUnwrap(error as? UnknownAWSHTTPServiceError).typeName)
    }
}
