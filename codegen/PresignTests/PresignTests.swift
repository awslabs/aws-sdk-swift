//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
import Smithy
import SmithyIdentity
import PresignS3
import PresignPolly
import PresignSTS

/// Generates presigned URLs and requests, and checks them against expected results, once the time-dependent
/// parts are masked.
///
/// The expected results were captured from the SDK before it moved to schema-based serde, so that presigning
/// keeps its behavior; for instance, a presigned `GetObject` URL carries every input member, header & label
/// members included, as a query item named for the member.
final class PresignTests: XCTestCase {
    private let region = "us-east-1"
    private let expiration: TimeInterval = 900

    private var resolver: StaticAWSCredentialIdentityResolver {
        StaticAWSCredentialIdentityResolver(
            AWSCredentialIdentity(accessKey: "AKIDEXAMPLE", secret: "wJalrXUtnFEMI/K7MDENG+bPxRfiCYEXAMPLEKEY")
        )
    }

    // MARK: - S3

    private func s3() async throws -> S3Client {
        S3Client(config: try await S3Client.S3ClientConfig(awsCredentialIdentityResolver: resolver, region: region))
    }

    func test_s3_getObject() async throws {
        let input = GetObjectInput(
            bucket: "amzn-s3-demo-bucket", checksumMode: .enabled, expectedBucketOwner: "111122223333",
            ifMatch: "\"etag\"", key: "folder/my file+name.txt", partNumber: 2, range: "bytes=0-9",
            responseContentType: "text/plain", versionId: "v1"
        )
        let client = try await s3()
        let url = try await client.presignedURLForGetObject(input: input, expiration: expiration)
        XCTAssertEqual(normalize(url: url), expectedS3GetObjectURL)
        let request = try await client.presignedRequestForGetObject(input: input, expiration: expiration)
        XCTAssertEqual(normalize(request: request), expectedS3GetObjectRequest)
    }

    func test_s3_putObject() async throws {
        let input = PutObjectInput(
            acl: .bucketOwnerFullControl, body: .data(Data("hello, world".utf8)), bucket: "amzn-s3-demo-bucket",
            contentType: "text/plain", key: "folder/my file.txt",
            metadata: ["color": "blue", "size": "large"], tagging: "a=b&c=d"
        )
        let client = try await s3()
        let url = try await client.presignedURLForPutObject(input: input, expiration: expiration)
        XCTAssertEqual(normalize(url: url), expectedS3PutObjectURL)
        let request = try await client.presignedRequestForPutObject(input: input, expiration: expiration)
        XCTAssertEqual(normalize(request: request), expectedS3PutObjectRequest)
    }

    func test_s3_uploadPart() async throws {
        let input = UploadPartInput(
            body: .data(Data("part data".utf8)), bucket: "amzn-s3-demo-bucket", key: "big.bin", partNumber: 3,
            uploadId: "upload/id=1"
        )
        let client = try await s3()
        let url = try await client.presignedURLForUploadPart(input: input, expiration: expiration)
        XCTAssertEqual(normalize(url: url), expectedS3UploadPartURL)
        let request = try await client.presignedRequestForUploadPart(input: input, expiration: expiration)
        XCTAssertEqual(normalize(request: request), expectedS3UploadPartRequest)
    }

    func test_s3_getPart() async throws {
        let input = GetPartInput(
            bucket: "amzn-s3-demo-bucket", checksumMode: .enabled, expectedBucketOwner: "111122223333",
            key: "big.bin", partNumber: 2, range: "bytes=0-9", uploadId: "upload/id=1"
        )
        let client = try await s3()
        let url = try await client.presignedURLForGetPart(input: input, expiration: expiration)
        XCTAssertEqual(normalize(url: url), expectedS3GetPartURL)
        let request = try await client.presignedRequestForGetPart(input: input, expiration: expiration)
        XCTAssertEqual(normalize(request: request), expectedS3GetPartRequest)
    }

    // MARK: - Polly

    func test_polly_synthesizeSpeech() async throws {
        let input = SynthesizeSpeechInput(
            engine: .neural, lexiconNames: ["lexA", "lexB"], outputFormat: .json,
            speechMarkTypes: [.sentence, .word], text: "Hello & goodbye, world!", voiceId: .joanna
        )
        let client = PollyClient(
            config: try await PollyClient.PollyClientConfig(awsCredentialIdentityResolver: resolver, region: region)
        )
        let url = try await client.presignedURLForSynthesizeSpeech(input: input, expiration: expiration)
        XCTAssertEqual(normalize(url: url), expectedPollySynthesizeSpeechURL)
        let request = try await client.presignedRequestForSynthesizeSpeech(input: input, expiration: expiration)
        XCTAssertEqual(normalize(request: request), expectedPollySynthesizeSpeechRequest)
    }

    // MARK: - STS

    func test_sts_getCallerIdentity() async throws {
        let client = STSClient(
            config: try await STSClient.STSClientConfig(awsCredentialIdentityResolver: resolver, region: region)
        )
        let request = try await client.presignedRequestForGetCallerIdentity(
            input: GetCallerIdentityInput(), expiration: expiration
        )
        XCTAssertEqual(normalize(request: request), expectedSTSGetCallerIdentityRequest)
    }

    // MARK: - Normalization

    private func normalize(request: URLRequest) -> String {
        let ignoredHeaders: Set<String> = ["x-amz-date", "amz-sdk-invocation-id", "user-agent", "x-amz-user-agent"]
        let headers = (request.allHTTPHeaderFields ?? [:])
            .filter { !ignoredHeaders.contains($0.key.lowercased()) }
            .map { "\($0.key.lowercased()): \(normalize(header: $0.value))" }
            .sorted()
        let body = request.httpBody.map { normalize(body: $0) } ?? "<none>"
        return """
        \(request.httpMethod ?? "<nil>") \(request.url.map { normalize(url: $0) } ?? "<nil>")
        \(headers.joined(separator: "\n"))
        body: \(body)
        """
    }

    /// The URL with its query items sorted, and the time-dependent ones removed or masked.
    private func normalize(url: URL) -> String {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url.absoluteString }
        let ignored: Set<String> = ["X-Amz-Date", "X-Amz-Signature"]
        let query = (components.percentEncodedQueryItems ?? [])
            .filter { !ignored.contains($0.name) }
            .map { item in
                let value = item.name == "X-Amz-Credential" ? stripCredentialDate(item.value ?? "") : item.value
                return value.map { "\(item.name)=\($0)" } ?? item.name
            }
            .sorted()
        components.percentEncodedQuery = nil
        let base = components.string ?? url.absoluteString
        return query.isEmpty ? base : base + "?" + query.joined(separator: "&")
    }

    /// A JSON body with its keys sorted, since JSON object member order is not significant; any other body as text.
    private func normalize(body: Data) -> String {
        guard let json = try? JSONSerialization.jsonObject(with: body),
              let sorted = try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys, .withoutEscapingSlashes])
        else { return String(decoding: body, as: UTF8.self) }
        return String(decoding: sorted, as: UTF8.self)
    }

    private func normalize(header value: String) -> String {
        guard value.hasPrefix("AWS4-HMAC-SHA256") else { return value }
        return value
            .replacingOccurrences(of: #"Signature=[0-9a-f]+"#, with: "Signature=<sig>", options: .regularExpression)
            .replacingOccurrences(of: #"/\d{8}/"#, with: "/<date>/", options: .regularExpression)
    }

    /// `AKID/20260101/us-east-1/s3/aws4_request`, with either `/` or `%2F` separators.
    private func stripCredentialDate(_ value: String) -> String {
        value.replacingOccurrences(of: #"(/|%2F)\d{8}(/|%2F)"#, with: "$1<date>$2", options: .regularExpression)
    }
}

// MARK: - Expected results
//
// Captured from legacy serde, with the time-dependent parts masked as `<date>` & `<sig>`.

private let expectedPollySynthesizeSpeechURL = #"""
    https://polly.us-east-1.amazonaws.com/v1/speech?Engine=neural&LexiconNames=lexA&LexiconNames=lexB&OutputFormat=json&SpeechMarkTypes=sentence&SpeechMarkTypes=word&Text=Hello%20%26%20goodbye%2C%20world%21&VoiceId=Joanna&X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=AKIDEXAMPLE%2F<date>%2Fus-east-1%2Fpolly%2Faws4_request&X-Amz-Expires=900&X-Amz-SignedHeaders=host
    """#

private let expectedPollySynthesizeSpeechRequest = #"""
    POST https://polly.us-east-1.amazonaws.com/v1/speech
    amz-sdk-request: attempt=1; max=3
    authorization: AWS4-HMAC-SHA256 Credential=AKIDEXAMPLE/<date>/us-east-1/polly/aws4_request, SignedHeaders=amz-sdk-invocation-id;amz-sdk-request;content-type;host;x-amz-date, Signature=<sig>
    content-length: 162
    content-type: application/json
    host: polly.us-east-1.amazonaws.com
    body: {"Engine":"neural","LexiconNames":["lexA","lexB"],"OutputFormat":"json","SpeechMarkTypes":["sentence","word"],"Text":"Hello & goodbye, world!","VoiceId":"Joanna"}
    """#

private let expectedS3GetObjectURL = #"""
    https://amzn-s3-demo-bucket.s3.us-east-1.amazonaws.com/folder/my%20file%2Bname.txt?Bucket=amzn-s3-demo-bucket&ChecksumMode=ENABLED&ExpectedBucketOwner=111122223333&IfMatch=%22etag%22&Key=folder%2Fmy%20file%2Bname.txt&Range=bytes%3D0-9&X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=AKIDEXAMPLE%2F<date>%2Fus-east-1%2Fs3%2Faws4_request&X-Amz-Expires=900&X-Amz-SignedHeaders=host&response-content-type=text%2Fplain&versionId=v1
    """#

private let expectedS3GetObjectRequest = #"""
    GET https://amzn-s3-demo-bucket.s3.us-east-1.amazonaws.com/folder/my%20file%2Bname.txt?partNumber=2&response-content-type=text%2Fplain&versionId=v1&x-id=GetObject
    amz-sdk-request: attempt=1; max=3
    authorization: AWS4-HMAC-SHA256 Credential=AKIDEXAMPLE/<date>/us-east-1/s3/aws4_request, SignedHeaders=amz-sdk-invocation-id;amz-sdk-request;host;if-match;range;x-amz-checksum-mode;x-amz-content-sha256;x-amz-date;x-amz-expected-bucket-owner, Signature=<sig>
    host: amzn-s3-demo-bucket.s3.us-east-1.amazonaws.com
    if-match: "etag"
    range: bytes=0-9
    x-amz-checksum-mode: ENABLED
    x-amz-content-sha256: e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
    x-amz-expected-bucket-owner: 111122223333
    body: <none>
    """#

private let expectedS3PutObjectURL = #"""
    https://amzn-s3-demo-bucket.s3.us-east-1.amazonaws.com/folder/my%20file.txt?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=AKIDEXAMPLE%2F<date>%2Fus-east-1%2Fs3%2Faws4_request&X-Amz-Expires=900&X-Amz-SignedHeaders=host&x-amz-meta-color=blue&x-amz-meta-size=large
    """#

private let expectedS3PutObjectRequest = #"""
    PUT https://amzn-s3-demo-bucket.s3.us-east-1.amazonaws.com/folder/my%20file.txt?x-id=PutObject
    amz-sdk-request: attempt=1; max=3
    authorization: AWS4-HMAC-SHA256 Credential=AKIDEXAMPLE/<date>/us-east-1/s3/aws4_request, SignedHeaders=amz-sdk-invocation-id;amz-sdk-request;content-type;host;x-amz-acl;x-amz-checksum-crc32;x-amz-content-sha256;x-amz-date;x-amz-meta-color;x-amz-meta-size;x-amz-sdk-checksum-algorithm;x-amz-tagging, Signature=<sig>
    content-length: 12
    content-type: text/plain
    host: amzn-s3-demo-bucket.s3.us-east-1.amazonaws.com
    x-amz-acl: bucket-owner-full-control
    x-amz-checksum-crc32: /6tyOg==
    x-amz-content-sha256: 09ca7e4eaa6e8ae9c7d261167129184883644d07dfba7cbfbc4c8a2e08360d5b
    x-amz-meta-color: blue
    x-amz-meta-size: large
    x-amz-sdk-checksum-algorithm: crc32
    x-amz-tagging: a=b&c=d
    body: hello, world
    """#

private let expectedS3UploadPartURL = #"""
    https://amzn-s3-demo-bucket.s3.us-east-1.amazonaws.com/big.bin?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=AKIDEXAMPLE%2F<date>%2Fus-east-1%2Fs3%2Faws4_request&X-Amz-Expires=900&X-Amz-SignedHeaders=host&partNumber=3&uploadId=upload%2Fid%3D1&x-id=UploadPart
    """#

private let expectedS3UploadPartRequest = #"""
    PUT https://amzn-s3-demo-bucket.s3.us-east-1.amazonaws.com/big.bin?partNumber=3&uploadId=upload%2Fid%3D1&x-id=UploadPart
    amz-sdk-request: attempt=1; max=3
    authorization: AWS4-HMAC-SHA256 Credential=AKIDEXAMPLE/<date>/us-east-1/s3/aws4_request, SignedHeaders=amz-sdk-invocation-id;amz-sdk-request;content-type;host;x-amz-checksum-crc32;x-amz-content-sha256;x-amz-date;x-amz-sdk-checksum-algorithm, Signature=<sig>
    content-length: 9
    content-type: application/octet-stream
    host: amzn-s3-demo-bucket.s3.us-east-1.amazonaws.com
    x-amz-checksum-crc32: rNn68A==
    x-amz-content-sha256: e3b43d40f88d539cd08706de227b65a393fd2b239cfc3ef777c6a04ed754ed22
    x-amz-sdk-checksum-algorithm: crc32
    body: part data
    """#

private let expectedSTSGetCallerIdentityRequest = #"""
    POST https://sts.us-east-1.amazonaws.com/
    amz-sdk-request: attempt=1; max=3
    authorization: AWS4-HMAC-SHA256 Credential=AKIDEXAMPLE/<date>/us-east-1/sts/aws4_request, SignedHeaders=amz-sdk-invocation-id;amz-sdk-request;content-type;host;x-amz-date, Signature=<sig>
    content-length: 43
    content-type: application/x-www-form-urlencoded
    host: sts.us-east-1.amazonaws.com
    body: Action=GetCallerIdentity&Version=2011-06-15
    """#

private let expectedS3GetPartURL = #"""
    https://amzn-s3-demo-bucket.s3.us-east-1.amazonaws.com/big.bin?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=AKIDEXAMPLE%2F<date>%2Fus-east-1%2Fs3%2Faws4_request&X-Amz-Expires=900&X-Amz-SignedHeaders=host&part=&partNumber=2&uploadId=upload%2Fid%3D1
    """#

private let expectedS3GetPartRequest = #"""
    GET https://amzn-s3-demo-bucket.s3.us-east-1.amazonaws.com/big.bin?part&partNumber=2&uploadId=upload%2Fid%3D1
    amz-sdk-request: attempt=1; max=3
    authorization: AWS4-HMAC-SHA256 Credential=AKIDEXAMPLE/<date>/us-east-1/s3/aws4_request, SignedHeaders=amz-sdk-invocation-id;amz-sdk-request;host;range;x-amz-checksum-mode;x-amz-content-sha256;x-amz-date;x-amz-expected-bucket-owner, Signature=<sig>
    host: amzn-s3-demo-bucket.s3.us-east-1.amazonaws.com
    range: bytes=0-9
    x-amz-checksum-mode: ENABLED
    x-amz-content-sha256: e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
    x-amz-expected-bucket-owner: 111122223333
    body: <none>
    """#
