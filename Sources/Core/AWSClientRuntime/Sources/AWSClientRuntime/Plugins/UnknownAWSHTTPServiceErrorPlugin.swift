//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import protocol ClientRuntime.ClientConfiguration
import protocol ClientRuntime.DefaultClientConfiguration
import protocol ClientRuntime.Interceptor
import protocol ClientRuntime.InterceptorProvider
import protocol ClientRuntime.MutableOutputAfterAttempt
import protocol ClientRuntime.Plugin
import struct ClientRuntime.UnknownHTTPServiceError
import protocol Smithy.RequestMessage
import protocol Smithy.ResponseMessage

public struct UnknownAWSHTTPServiceErrorPlugin: Plugin {

    public init() {}

    public func configureClient<Config: ClientConfiguration>(clientConfiguration: inout Config) async throws {
        guard var defaultConfig = clientConfiguration as? DefaultClientConfiguration else { return }
        defaultConfig.addInterceptorProvider(ErrorInterceptorProvider())
        guard let modifiedConfig = defaultConfig as? Config else { return }
        clientConfiguration = modifiedConfig
    }
}

private struct ErrorInterceptorProvider: InterceptorProvider {

    func create<InputType, OutputType, RequestType: RequestMessage, ResponseType: ResponseMessage>(
    ) -> any Interceptor<InputType, OutputType, RequestType, ResponseType> {
        ErrorInterceptor()
    }
}

struct ErrorInterceptor<
    InputType, OutputType, RequestType: RequestMessage, ResponseType: ResponseMessage
>: Interceptor {

    // This is the first hook to run after an error is deserialized, so the hooks after it, i.e. `readAfterAttempt`
    // & `modifyBeforeCompletion`, and the retry strategy get the AWS error.
    func modifyBeforeAttemptCompletion(
        context: some MutableOutputAfterAttempt<InputType, OutputType, RequestType, ResponseType>
    ) async throws {

        // If the response is an error AND the error type is UnknownHTTPServiceError,
        // then replace it with an AWS unknown error, or the AWS error type for its error code.
        // If the response is success or is any other type of error, leave it unmodified.
        do {
            _ = try context.getOutput()
        } catch let smithyUnknownError as UnknownHTTPServiceError {
            // An error code with a candidate type, i.e. `InvalidAccessKeyId`, is replaced with that type.
            let awsUnknownError = UnknownAWSHTTPServiceError.makeError(
                httpResponse: smithyUnknownError.httpResponse,
                message: smithyUnknownError.message,
                // The client protocol sets the request ID from the response body or headers, as the protocol
                // specifies.  If it is nil, the UnknownAWSHTTPServiceError reads it from the response headers.
                requestID: smithyUnknownError.requestID,
                requestID2: smithyUnknownError.httpResponse.requestID2,
                typeName: smithyUnknownError.typeName
            )
            context.updateError(updated: awsUnknownError)
        } catch {
            // Rethrowing the error would replace the result set by any interceptor that runs after this one.
            return
        }
    }
}
