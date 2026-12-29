//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

@_spi(S3RemoveBucketFromPathMiddleware) @testable import AWSClientRuntime
import Smithy
import SmithyHTTPAPI
import XCTest

final class S3RemoveBucketFromPathMiddlewareTests: XCTestCase {
    private let subject = S3RemoveBucketFromPathMiddleware<String>()

    func test_apply_removesTheBucketFromTheStartOfThePath() throws {
        let (builder, context) = try apply(path: "/amzn-s3-demo-bucket/folder/my%20file.txt")

        XCTAssertEqual(builder.path, "/folder/my%20file.txt")
        XCTAssertEqual(context.path, "/folder/my%20file.txt")
    }

    func test_apply_leavesTheRootPathWhenThePathIsOnlyTheBucket() throws {
        let (builder, context) = try apply(path: "/amzn-s3-demo-bucket")

        XCTAssertEqual(builder.path, "/")
        XCTAssertEqual(context.path, "/")
    }

    func test_apply_keepsATrailingSlashAfterTheBucket() throws {
        let (builder, _) = try apply(path: "/amzn-s3-demo-bucket/")

        XCTAssertEqual(builder.path, "/")
    }

    func test_apply_removesAPercentEncodedARNBucket() throws {
        let bucket = "arn%3Aaws%3As3%3Aus-west-2%3A123456789012%3Aaccesspoint%2Fmy-ap"
        let (builder, _) = try apply(path: "/\(bucket)/key")

        XCTAssertEqual(builder.path, "/key")
    }

    private func apply(path: String) throws -> (HTTPRequestBuilder, Context) {
        let builder = HTTPRequestBuilder().withPath(path)
        let context = Context(attributes: Attributes())
        try subject.apply(input: "", builder: builder, attributes: context)
        return (builder, context)
    }
}
