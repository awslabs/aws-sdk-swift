//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

@_spi(UnknownAWSHTTPServiceError) @testable import AWSClientRuntime
import ClientRuntime
import Smithy
import SmithyHTTPAPI
import XCTest

final class UnknownAWSHTTPServiceErrorPluginTests: XCTestCase {

    func test_unknownError_itKeepsTheRequestIDSetByTheClientProtocol() async throws {
        let smithyError = UnknownHTTPServiceError(
            httpResponse: response(["x-amz-request-id": "header-id"]),
            message: "Hi",
            typeName: "NotModeledError",
            requestID: "body-id"
        )

        let error = try await intercept(smithyError)

        let awsError = try XCTUnwrap(error as? UnknownAWSHTTPServiceError)
        XCTAssertEqual(awsError.requestID, "body-id")
        XCTAssertEqual(awsError.typeName, "NotModeledError")
        XCTAssertEqual(awsError.message, "Hi")
    }

    func test_unknownError_itReadsTheAmzRequestIDHeaderWhenTheClientProtocolSetNoRequestID() async throws {
        let smithyError = UnknownHTTPServiceError(httpResponse: response(["x-amz-request-id": "header-id"]))

        let error = try await intercept(smithyError)

        XCTAssertEqual(try XCTUnwrap(error as? UnknownAWSHTTPServiceError).requestID, "header-id")
    }

    func test_unknownError_itKeepsTheRequestID2Header() async throws {
        let smithyError = UnknownHTTPServiceError(httpResponse: response(["x-amz-id-2": "id-2"]), requestID: "id")

        let error = try await intercept(smithyError)

        XCTAssertEqual(try XCTUnwrap(error as? UnknownAWSHTTPServiceError).requestID2, "id-2")
    }

    func test_otherErrors_areLeftUnchanged() async throws {
        let error = try await intercept(UnrelatedError())

        XCTAssertNotNil(error as? UnrelatedError)
    }

    // MARK: - Private methods

    /// Runs the plugin's interceptor on a context holding the passed error, and returns the resulting error.
    ///
    /// The interceptor replaces an `UnknownHTTPServiceError` in the context, and rethrows any other error, so the
    /// resulting error is the one thrown by the interceptor if it throws, else the one in the context.
    private func intercept(_ error: any Error) async throws -> (any Error)? {
        let context = DefaultInterceptorContext<String, String, HTTPRequest, HTTPResponse>(
            input: "", attributes: ContextBuilder().build()
        )
        context.updateError(updated: error)

        do {
            try await ErrorInterceptor<String, String, HTTPRequest, HTTPResponse>()
                .modifyBeforeCompletion(context: context)
        } catch {
            return error
        }

        do {
            _ = try context.getOutput()
            return nil
        } catch {
            return error
        }
    }

    private func response(_ headers: [String: String]) -> HTTPResponse {
        HTTPResponse(headers: Headers(headers), body: .noStream, statusCode: .badRequest)
    }
}

private struct UnrelatedError: Error {}
