//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import AWSClientRuntime
import AWSS3
import AwsCommonRuntimeKit
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SmithyHTTPAPI
import SmithyIdentity
import SmithyIdentityAPI
import XCTest

/// Exercises clock skew correction through a real S3 client, using a mock HTTP engine as a service
/// whose clock is ahead of the client's.
class S3ClockSkewTests: XCTestCase {
    private static let skew: TimeInterval = 600

    private let skewedErrorBody = """
        <Error>
            <Code>RequestTimeTooSkewed</Code>
            <Message>The difference between the request time and the current time is too large.</Message>
            <RequestId>REQID</RequestId>
            <HostId>HOSTID</HostId>
        </Error>
        """

    private let listBucketsBody = """
        <ListAllMyBucketsResult xmlns="http://s3.amazonaws.com/doc/2006-03-01/">
            <Owner><ID>id</ID><DisplayName>name</DisplayName></Owner>
            <Buckets></Buckets>
        </ListAllMyBucketsResult>
        """

    override class func setUp() {
        AwsCommonRuntimeKit.CommonRuntimeKit.initialize()
    }

    /// A service whose clock is `skew` seconds ahead of this machine's clock.
    /// It rejects requests whose `X-Amz-Date` is more than 4 minutes away from its own time.
    private final class SkewedService: SmithyHTTPAPI.HTTPClient, @unchecked Sendable {
        private let skew: TimeInterval
        private let errorBody: String
        private let okBody: String
        private let lock = NSLock()
        private var _signingTimes: [Date] = []

        var signingTimes: [Date] {
            lock.lock()
            defer { lock.unlock() }
            return _signingTimes
        }

        private func record(_ signedAt: Date) {
            lock.lock()
            defer { lock.unlock() }
            _signingTimes.append(signedAt)
        }

        init(skew: TimeInterval, errorBody: String, okBody: String) {
            self.skew = skew
            self.errorBody = errorBody
            self.okBody = okBody
        }

        func send(request: SmithyHTTPAPI.HTTPRequest) async throws -> SmithyHTTPAPI.HTTPResponse {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(identifier: "UTC")
            formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            let signedAt = request.headers.value(for: "X-Amz-Date").flatMap { formatter.date(from: $0) }
            if let signedAt { record(signedAt) }

            let serverNow = Date().addingTimeInterval(skew)
            let dateHeader = serverNow.httpDateString
            let withinWindow = signedAt.map { abs($0.timeIntervalSince(serverNow)) < 240 } ?? false
            return SmithyHTTPAPI.HTTPResponse(
                headers: Headers(["Date": dateHeader]),
                body: .data((withinWindow ? okBody : errorBody).data(using: .utf8)),
                statusCode: withinWindow ? .ok : .forbidden
            )
        }
    }

    private func makeClient(service: SkewedService, disableClockSkewCorrection: Bool = false) async throws -> S3Client {
        let credentials = AWSCredentialIdentity(accessKey: "AKIDEXAMPLE", secret: "wJalrXUtnFEMI/K7MDENG+bPxRfiCYEXAMPLEKEY")
        var config = try await S3Client.S3ClientConfig(
            awsCredentialIdentityResolver: StaticAWSCredentialIdentityResolver(credentials),
            region: "us-west-2",
            disableClockSkewCorrection: disableClockSkewCorrection
        )
        config.httpClientEngine = service
        return S3Client(config: config)
    }

    private func signedAt(of url: URL) throws -> Date {
        let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        return try parseAmzDate(try XCTUnwrap(items.first { $0.name == "X-Amz-Date" }?.value))
    }

    private func signedAt(of request: URLRequest) throws -> Date {
        // Request presigning signs with headers, URL presigning signs with query parameters.
        if let header = request.value(forHTTPHeaderField: "X-Amz-Date") {
            return try parseAmzDate(header)
        }
        return try signedAt(of: try XCTUnwrap(request.url))
    }

    private func parseAmzDate(_ value: String) throws -> Date {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return try XCTUnwrap(formatter.date(from: value))
    }

    func test_skewErrorIsRetriedWithCorrectedSigningTimeAndSkewPersistsToTheNextOperation() async throws {
        let service = SkewedService(skew: Self.skew, errorBody: skewedErrorBody, okBody: listBucketsBody)
        let client = try await makeClient(service: service)

        _ = try await client.listBuckets(input: .init())

        // The first attempt is signed with the unadjusted clock and rejected. The retry is signed with the
        // service's time.
        var times = service.signingTimes
        XCTAssertEqual(times.count, 2)
        XCTAssertEqual(times[1].timeIntervalSince(times[0]), Self.skew, accuracy: 5)

        // ClientSkew carries over, so the next operation succeeds on its first attempt.
        _ = try await client.listBuckets(input: .init())
        times = service.signingTimes
        XCTAssertEqual(times.count, 3)
        XCTAssertEqual(times[2].timeIntervalSince(times[0]), Self.skew, accuracy: 10)
    }

    func test_clientSkewIsPerClient() async throws {
        let service = SkewedService(skew: Self.skew, errorBody: skewedErrorBody, okBody: listBucketsBody)
        let first = try await makeClient(service: service)
        _ = try await first.listBuckets(input: .init())
        XCTAssertEqual(service.signingTimes.count, 2)

        // A second client has not seen the service's clock yet, so its first attempt is rejected too.
        let second = try await makeClient(service: service)
        _ = try await second.listBuckets(input: .init())
        XCTAssertEqual(service.signingTimes.count, 4)
    }

    func test_presignedUrlUsesTheSkewTheClientHasLearned() async throws {
        let service = SkewedService(skew: Self.skew, errorBody: skewedErrorBody, okBody: listBucketsBody)
        let client = try await makeClient(service: service)
        let input = GetObjectInput(bucket: "bucket", key: "key")

        // Before the client has seen the service's clock, URLs are signed with the local clock.
        let beforeLearning = try await client.presignedURLForGetObject(input: input, expiration: 300)
        XCTAssertEqual(try signedAt(of: beforeLearning).timeIntervalSinceNow, 0, accuracy: 10)

        _ = try await client.listBuckets(input: .init())

        let afterLearning = try await client.presignedURLForGetObject(input: input, expiration: 300)
        XCTAssertEqual(try signedAt(of: afterLearning).timeIntervalSinceNow, Self.skew, accuracy: 10)

        let presignedRequest = try await client.presignedRequestForGetObject(input: input, expiration: 300)
        XCTAssertEqual(try signedAt(of: presignedRequest).timeIntervalSinceNow, Self.skew, accuracy: 10)

        // The skew belongs to the client: another client has not learned it.
        let other = try await makeClient(service: service)
        let otherURL = try await other.presignedURLForGetObject(input: input, expiration: 300)
        XCTAssertEqual(try signedAt(of: otherURL).timeIntervalSinceNow, 0, accuracy: 10)
    }

    func test_disabledClockSkewCorrectionDoesNotAdjustOrRetry() async throws {
        let service = SkewedService(skew: Self.skew, errorBody: skewedErrorBody, okBody: listBucketsBody)
        let client = try await makeClient(service: service, disableClockSkewCorrection: true)

        do {
            _ = try await client.listBuckets(input: .init())
            XCTFail("Expected the skewed request to fail")
        } catch {
            // expected
        }
        XCTAssertEqual(service.signingTimes.count, 1)

        // Nothing was learned from the response, so the next request is still signed with the local clock.
        _ = try? await client.listBuckets(input: .init())
        let times = service.signingTimes
        XCTAssertEqual(times.count, 2)
        XCTAssertEqual(times[1].timeIntervalSince(times[0]), 0, accuracy: 10)
    }
}

private extension Date {
    var httpDateString: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return formatter.string(from: self)
    }
}
