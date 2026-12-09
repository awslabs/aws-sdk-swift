//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Foundation
import XCTest
import AWSPolly

/// Tests presigned requests & presigned URLs using Polly::SynthesizeSpeech.
class PollyPresignTests: XCTestCase {
    private let region = "us-east-1"
    private var client: PollyClient!

    // Includes characters that must be percent-encoded when sent in a URL query.
    private let input = SynthesizeSpeechInput(
        outputFormat: .mp3,
        text: "Hello & welcome to the AWS SDK for Swift + Polly!",
        voiceId: .joanna
    )

    override func setUp() async throws {
        try await super.setUp()
        client = try PollyClient(region: region)
    }

    func test_synthesizeSpeech_synthesizesSpeechWithPresignedURL() async throws {
        let url = try await client.presignedURLForSynthesizeSpeech(input: input, expiration: 600.0)

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        let (data, response) = try await perform(urlRequest: request)

        XCTAssertEqual(response.value(forHTTPHeaderField: "Content-Type"), "audio/mpeg")
        XCTAssertFalse(data.isEmpty)
    }

    func test_synthesizeSpeech_presignedURLContainsInputAsQueryItems() async throws {
        let url = try await client.presignedURLForSynthesizeSpeech(input: input, expiration: 600.0)

        let queryItems = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertTrue(queryItems.contains(URLQueryItem(name: "OutputFormat", value: "mp3")))
        XCTAssertTrue(queryItems.contains(URLQueryItem(name: "Text", value: input.text)))
        XCTAssertTrue(queryItems.contains(URLQueryItem(name: "VoiceId", value: "Joanna")))
        XCTAssertTrue(queryItems.contains(URLQueryItem(name: "X-Amz-Expires", value: "600")))
        XCTAssertNotNil(queryItems.first { $0.name == "X-Amz-Signature" })
    }

    func test_synthesizeSpeech_synthesizesSpeechWithPresignedRequest() async throws {
        let request = try await client.presignedRequestForSynthesizeSpeech(input: input, expiration: 600.0)

        XCTAssertEqual(request.httpMethod, "POST")
        let (data, response) = try await perform(urlRequest: request)

        XCTAssertEqual(response.value(forHTTPHeaderField: "Content-Type"), "audio/mpeg")
        XCTAssertFalse(data.isEmpty)
    }

    // MARK: - Private methods

    private func perform(urlRequest: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try await withCheckedThrowingContinuation { continuation in
            let task = URLSession.shared.dataTask(with: urlRequest) { data, urlResponse, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let response = urlResponse as? HTTPURLResponse {
                    if (200...299).contains(response.statusCode) {
                        continuation.resume(returning: (data ?? Data(), response))
                    } else {
                        let body = data.map { String(decoding: $0, as: UTF8.self) } ?? ""
                        continuation.resume(throwing: PresignTestError.httpError(response.statusCode, body))
                    }
                } else {
                    continuation.resume(throwing: PresignTestError.noHTTPResponse)
                }
            }
            task.resume()
        }
    }

    private enum PresignTestError: Error {
        case httpError(Int, String)
        case noHTTPResponse
    }
}
