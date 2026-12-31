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
import SmithyTestUtil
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

    // MARK: - Order among other interceptors

    func test_unknownError_itIsConvertedBeforeTheHooksThatReadIt() async throws {
        let builder = builder(throwing: UnknownHTTPServiceError(httpResponse: response([:]), typeName: "SlowDown"))
        let errors = Errors()
        // These are added before the plugin's interceptor, as a customer's interceptors are.
        builder.interceptors.addReadAfterAttempt { context in
            errors.add("readAfterAttempt", Result { try context.getOutput() })
        }
        builder.interceptors.addModifyBeforeCompletion { context in
            errors.add("modifyBeforeCompletion", Result { try context.getOutput() })
        }
        builder.interceptors.add(ErrorInterceptor<String, String, HTTPRequest, HTTPResponse>())

        do {
            _ = try await builder.build().execute(input: "")
            XCTFail("Expected an error")
        } catch {
            XCTAssertEqual((error as? AWSServiceError)?.typeName, "SlowDown")
        }

        XCTAssertEqual(errors.hooks, ["readAfterAttempt", "modifyBeforeCompletion"])
        for error in errors.errors {
            XCTAssertEqual((error as? AWSServiceError)?.typeName, "SlowDown", "\(String(describing: error))")
        }
    }

    func test_otherErrors_itKeepsTheOutputSetByALaterInterceptor() async throws {
        let builder = builder(throwing: UnrelatedError())
        builder.interceptors.add(ErrorInterceptor<String, String, HTTPRequest, HTTPResponse>())
        builder.interceptors.addModifyBeforeAttemptCompletion { context in
            context.updateOutput(updated: "recovered")
        }

        let output = try await builder.build().execute(input: "")

        XCTAssertEqual(output, "recovered")
    }

    // MARK: - Private methods

    private func builder(
        throwing error: any Error
    ) -> OrchestratorBuilder<String, String, HTTPRequest, HTTPResponse> {
        let response = response([:])
        return TestOrchestrator.httpBuilder()
            .attributes(ContextBuilder().build())
            .deserialize({ _, _ in throw error })
            .executeRequest({ _, _ in response })
    }

    /// Runs the plugin's interceptor on a context holding the passed error, and returns the resulting error.
    private func intercept(_ error: any Error) async throws -> (any Error)? {
        let context = DefaultInterceptorContext<String, String, HTTPRequest, HTTPResponse>(
            input: "", attributes: ContextBuilder().build()
        )
        context.updateError(updated: error)

        try await ErrorInterceptor<String, String, HTTPRequest, HTTPResponse>()
            .modifyBeforeAttemptCompletion(context: context)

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

/// Collects the errors seen by interceptor hooks.
private final class Errors: @unchecked Sendable {
    private(set) var hooks = [String]()
    private(set) var errors = [(any Error)?]()

    func add(_ hook: String, _ result: Result<String, any Error>) {
        hooks.append(hook)
        if case .failure(let error) = result { errors.append(error) } else { errors.append(nil) }
    }
}
