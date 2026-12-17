//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import XCTest
import ClientRuntime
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

    func test_makeErrorFromBaseError_takesTheRequestIDFromTheBaseErrorAndRequestID2FromTheHeaders() throws {
        let baseError = TestBaseError(
            httpResponse: HTTPResponse(
                headers: Headers(["x-amz-request-id": "header-id", "x-amz-id-2": "def"]),
                body: .noStream,
                statusCode: .forbidden
            ),
            code: "SomethingElse",
            message: "nope",
            requestID: "body-id"
        )

        let error = try UnknownAWSHTTPServiceError.makeError(baseError: baseError)

        let unknownError = try XCTUnwrap(error as? UnknownAWSHTTPServiceError)
        XCTAssertEqual(unknownError.requestID, "body-id")
        XCTAssertEqual(unknownError.requestID2, "def")
        XCTAssertEqual((error as? any HTTPError)?.requestID, "body-id")
        XCTAssertEqual((error as? any HTTPError)?.requestID2, "def")
    }
}

private struct TestBaseError: BaseError {
    let httpResponse: HTTPResponse
    let code: String
    let message: String?
    let requestID: String?
}
