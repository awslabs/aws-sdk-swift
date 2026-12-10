//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import XCTest
@testable import struct AWSSDKIdentity.ECSAWSCredentialIdentityResolver
import Foundation
#if os(Linux)
import FoundationNetworking // For URLSession in Linux.
#endif

class ECSAWSCredentialIdentityResolverTests: XCTestCase {
    private var session: URLSession!

    override func setUp() {
        super.setUp()

        // Unset the environment variables before each test
        unsetenv("AWS_CONTAINER_CREDENTIALS_RELATIVE_URI")
        unsetenv("AWS_CONTAINER_CREDENTIALS_FULL_URI")
        unsetenv("AWS_CONTAINER_AUTHORIZATION_TOKEN_FILE")
        unsetenv("AWS_CONTAINER_AUTHORIZATION_TOKEN")

        // Clear out mocked URL protocol's values before each test.
        MockURLProtocol.expectedURL = nil
        MockURLProtocol.expectedHeaders = [:]
        MockURLProtocol.unexpectedHeaders = [:]
        MockURLProtocol.acceptedURLs = []

        // Instantiate URLSession to use.
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        session = URLSession(configuration: config)
    }

    override func tearDown() {
        // Unset the environment variables after each test
        unsetenv("AWS_CONTAINER_CREDENTIALS_RELATIVE_URI")
        unsetenv("AWS_CONTAINER_CREDENTIALS_FULL_URI")
        unsetenv("AWS_CONTAINER_AUTHORIZATION_TOKEN_FILE")
        unsetenv("AWS_CONTAINER_AUTHORIZATION_TOKEN")

        // Clear out mocked URL protocol's values after each test.
        MockURLProtocol.expectedURL = nil
        MockURLProtocol.expectedHeaders = [:]
        MockURLProtocol.unexpectedHeaders = [:]
        MockURLProtocol.acceptedURLs = []
        super.tearDown()
    }

    func testGetCredentialsWithRelativeURIEnv() async throws {
        MockURLProtocol.expectedURL = URL(string: "http://169.254.170.2/subfolder/test.txt")!
        setenv("AWS_CONTAINER_CREDENTIALS_RELATIVE_URI", "/subfolder/test.txt", 1)
        let creds = try await ECSAWSCredentialIdentityResolver(urlSession: session).getIdentity()
        XCTAssertEqual(creds.accessKey, "access-123")
    }

    func testGetCredentialsWithAbsoluteURIEnv() async throws {
        MockURLProtocol.expectedURL = URL(string: "http://127.0.0.1/subfolder/test.txt")!
        setenv("AWS_CONTAINER_CREDENTIALS_FULL_URI", "http://127.0.0.1/subfolder/test.txt", 1)
        let creds = try await ECSAWSCredentialIdentityResolver(urlSession: session).getIdentity()
        XCTAssertEqual(creds.accessKey, "access-123")
    }

    func testGetCredentialsWithInvalidAbsoluteURIEnv() async throws {
        setenv("AWS_CONTAINER_CREDENTIALS_FULL_URI", "test", 1)
        do {
            _ = try await ECSAWSCredentialIdentityResolver(urlSession: session).getIdentity()
            XCTFail()
        } catch {
            // no-op.
        }
    }

    func testGetCredentialsWithMissingURIEnv() async throws {
        do {
            _ = try await ECSAWSCredentialIdentityResolver(urlSession: session).getIdentity()
            XCTFail()
        } catch {
            // no-op.
        }
    }

    func testGetCredentialsWithTokenFile() async throws {
        MockURLProtocol.expectedURL = URL(string: "http://127.0.0.1/subfolder/test.txt")!
        MockURLProtocol.expectedHeaders.updateValue("sample-token", forKey: "Authorization")

        // Simulating a token file
        let tokenFilePath = Bundle.module.url(forResource: "test_token", withExtension: "txt")!.path

        // Set the environment variable to point to the token file
        setenv("AWS_CONTAINER_AUTHORIZATION_TOKEN_FILE", tokenFilePath, 1)
        setenv("AWS_CONTAINER_CREDENTIALS_FULL_URI", "http://127.0.0.1/subfolder/test.txt", 1)

        // Ensure the resolver correctly loads the token from the file
        let creds = try await ECSAWSCredentialIdentityResolver(urlSession: session).getIdentity()
        XCTAssertEqual(creds.accessKey, "access-123")
    }

    func testGetCredentialsWithTokenEnv() async throws {
        MockURLProtocol.expectedURL = URL(string: "http://127.0.0.1/subfolder/test.txt")!
        MockURLProtocol.expectedHeaders.updateValue("env-token", forKey: "Authorization")

        // Set the environment variable directly for the token
        setenv("AWS_CONTAINER_AUTHORIZATION_TOKEN", "env-token", 1)
        setenv("AWS_CONTAINER_CREDENTIALS_FULL_URI", "http://127.0.0.1/subfolder/test.txt", 1)

        // Ensure the resolver correctly loads the token from the environment
        let creds = try await ECSAWSCredentialIdentityResolver(urlSession: session).getIdentity()
        XCTAssertEqual(creds.accessKey, "access-123")
    }

    func testTokenNotResolvedWithRelativeURI() async throws {
        // Checks Authorization token is not used with relative URI
        MockURLProtocol.expectedURL = URL(string: "http://169.254.170.2/subfolder/test.txt")!
        MockURLProtocol.unexpectedHeaders.updateValue("dummy", forKey: "Authorization")
        // Set the environment variable directly for the token
        setenv("AWS_CONTAINER_AUTHORIZATION_TOKEN", "env-token", 1)
        setenv("AWS_CONTAINER_CREDENTIALS_RELATIVE_URI", "/subfolder/test.txt", 1)
        // Pass the token directly to the resolver
        let creds = try await ECSAWSCredentialIdentityResolver(urlSession: session).getIdentity()
        XCTAssertEqual(creds.accessKey, "access-123")
    }

    // MARK: - Full URI host validation

    func testFullURIAllowsEKSContainerHostIPv6() async throws {
        try await assertFullURIAllowed("http://[fd00:ec2::23]/v1/credentials")
        try await assertFullURIAllowed("http://[fd00:ec2::23]:80/v1/credentials")
        try await assertFullURIAllowed("http://[FD00:EC2:0:0:0:0:0:23]/v1/credentials")
    }

    func testFullURIAllowsEKSContainerHostIPv4() async throws {
        try await assertFullURIAllowed("http://169.254.170.23/v1/credentials")
    }

    func testFullURIAllowsECSContainerHost() async throws {
        try await assertFullURIAllowed("http://169.254.170.2/credentials")
    }

    func testFullURIAllowsIPv6Loopback() async throws {
        try await assertFullURIAllowed("http://[::1]/credentials")
        try await assertFullURIAllowed("http://[0:0:0:0:0:0:0:1]:8080/credentials")
    }

    func testFullURIAllowsIPv4LoopbackCIDR() async throws {
        try await assertFullURIAllowed("http://127.0.0.2/credentials")
        try await assertFullURIAllowed("http://127.255.255.254/credentials")
        try await assertFullURIAllowed("http://127.0.0.1:8080/credentials?foo=bar%20baz")
    }

    func testFullURIAllowsAnyHostOverHTTPS() async throws {
        try await assertFullURIAllowed("https://awscredentials.amazonaws.com/credentials")
        try await assertFullURIAllowed("https://192.168.1.1/credentials")
        try await assertFullURIAllowed("HTTPS://192.168.1.1/credentials")
    }

    func testFullURIAllowsHostNameResolvingToAllowedAddresses() async throws {
        let dns = [
            "localhost": ["127.0.0.1", "::1"],
            "creds.internal": ["169.254.170.23", "fd00:ec2::23"],
            "ecs.internal": ["169.254.170.2"],
        ]
        try await assertFullURIAllowed(
            "http://localhost/credentials", dns: dns,
            connectsTo: "http://127.0.0.1/credentials", hostHeader: "localhost"
        )
        try await assertFullURIAllowed(
            "http://localhost:8080/credentials", dns: dns,
            connectsTo: "http://127.0.0.1:8080/credentials", hostHeader: "localhost:8080"
        )
        try await assertFullURIAllowed(
            "http://creds.internal/credentials", dns: dns,
            connectsTo: "http://169.254.170.23/credentials", hostHeader: "creds.internal"
        )
        try await assertFullURIAllowed(
            "http://ecs.internal/credentials", dns: dns,
            connectsTo: "http://169.254.170.2/credentials", hostHeader: "ecs.internal"
        )
    }

    func testFullURIConnectsToValidatedAddressOfHostName() async throws {
        MockURLProtocol.expectedHeaders.updateValue("env-token", forKey: "Authorization")
        setenv("AWS_CONTAINER_AUTHORIZATION_TOKEN", "env-token", 1)
        try await assertFullURIAllowed(
            "http://creds.internal:8080/v1/credentials?a=b%20c", dns: ["creds.internal": ["169.254.170.23"]],
            connectsTo: "http://169.254.170.23:8080/v1/credentials?a=b%20c", hostHeader: "creds.internal:8080"
        )
        try await assertFullURIAllowed(
            "http://creds6.internal/v1/credentials", dns: ["creds6.internal": ["FD00:EC2:0:0:0:0:0:23"]],
            connectsTo: "http://[fd00:ec2::23]/v1/credentials", hostHeader: "creds6.internal"
        )
        try await assertFullURIAllowed(
            "http://mapped.internal/v1/credentials", dns: ["mapped.internal": ["::ffff:127.0.0.1"]],
            connectsTo: "http://127.0.0.1/v1/credentials", hostHeader: "mapped.internal"
        )
    }

    func testFullURIFallsBackToNextValidatedAddress() async throws {
        // The mock fails requests to any URL other than the expected one, so [::1] fails and 127.0.0.1 succeeds.
        try await assertFullURIAllowed(
            "http://localhost/credentials", dns: ["localhost": ["::1", "127.0.0.1", "::1"]],
            connectsTo: "http://127.0.0.1/credentials", hostHeader: "localhost"
        )
    }

    func testFullURIAllowsLocalhostWithDefaultHostResolver() async throws {
        let fullURI = "http://localhost/credentials"
        MockURLProtocol.acceptedURLs = [
            URL(string: "http://127.0.0.1/credentials")!,
            URL(string: "http://[::1]/credentials")!,
        ]
        MockURLProtocol.expectedHeaders.updateValue("localhost", forKey: "Host")
        setenv("AWS_CONTAINER_CREDENTIALS_FULL_URI", fullURI, 1)
        let creds = try await ECSAWSCredentialIdentityResolver(urlSession: session, maxRetries: 0)
            .getIdentity(identityProperties: nil)
        XCTAssertEqual(creds.accessKey, "access-123")
    }

    func testFullURIRejectsDisallowedIPv4Hosts() async throws {
        try await assertFullURIRejected("http://192.168.1.1/endpoint")
        try await assertFullURIRejected("http://169.254.170.3/endpoint")
        try await assertFullURIRejected("http://169.254.171.23/creds")
        try await assertFullURIRejected("http://128.0.0.1/creds")
    }

    func testFullURIRejectsDisallowedIPv6Hosts() async throws {
        try await assertFullURIRejected("http://[fd00:ec2::2]/creds")
        try await assertFullURIRejected("http://[fd00:ec2::254]/creds")
        try await assertFullURIRejected("http://[::2]/creds")
        try await assertFullURIRejected("http://[::]/creds")
    }

    func testFullURIValidatesNonHTTPSSchemes() async throws {
        try await assertFullURIRejected("HTTP://169.254.170.3/creds")
        try await assertFullURIRejected("ftp://192.168.1.1/creds")
    }

    func testFullURIRejectsSchemesOtherThanHTTPAndHTTPS() async throws {
        let dns = ["localhost": ["127.0.0.1"]]
        try await assertFullURIRejected("ftp://localhost/creds", dns: dns)
        try await assertFullURIRejected("ftp://127.0.0.1/creds")
        try await assertFullURIRejected("ws://169.254.170.2/creds")
        try await assertFullURIRejected("file://localhost/creds", dns: dns)
    }

    func testFullURIRejectsLegacyNumericIPv4Forms() async throws {
        // The fake DNS resolves every form to an allowed address, so only the numeric host check can reject them.
        let forms = [
            "127.1", "2130706433", "0x7f.0.0.1", "0x7f000001", "0177.0.0.1", "127.0.0.1.",
            // Leading zeros: `inet_pton` accepts these on Apple platforms, so they must be rejected explicitly.
            "127.000.000.001", "0127.0.0.1", "127.0.0.010", "169.254.170.02",
        ]
        let dns = Dictionary(uniqueKeysWithValues: forms.map { ($0, ["127.0.0.1"]) })
        for host in forms {
            try await assertFullURIRejected("http://\(host)/creds", dns: dns)
        }
        try await assertFullURIRejected("http://[::ffff:0127.0.0.1]/creds")
        try await assertFullURIRejected("http://[::ffff:127.000.000.001]/creds")
    }

    func testFullURIAllowsHostNamesWithNumericOrHexLabels() async throws {
        let dns = [
            "deadbeef": ["127.0.0.1"],
            "123.localhost": ["127.0.0.1"],
            "0xcafe.internal": ["169.254.170.23"],
        ]
        try await assertFullURIAllowed(
            "http://deadbeef/creds", dns: dns, connectsTo: "http://127.0.0.1/creds", hostHeader: "deadbeef"
        )
        try await assertFullURIAllowed(
            "http://123.localhost/creds", dns: dns, connectsTo: "http://127.0.0.1/creds", hostHeader: "123.localhost"
        )
        try await assertFullURIAllowed(
            "http://0xcafe.internal/creds", dns: dns,
            connectsTo: "http://169.254.170.23/creds", hostHeader: "0xcafe.internal"
        )
    }

    func testFullURIAllowsIPv4MappedIPv6Addresses() async throws {
        try await assertFullURIAllowed("http://[::ffff:127.0.0.1]/creds")
        try await assertFullURIAllowed("http://[::ffff:169.254.170.2]/creds")
        try await assertFullURIAllowed("http://[::ffff:a9fe:aa17]/creds") // 169.254.170.23
        try await assertFullURIAllowed(
            "http://mapped.internal/creds", dns: ["mapped.internal": ["::ffff:127.0.0.1"]],
            connectsTo: "http://127.0.0.1/creds", hostHeader: "mapped.internal"
        )
        try await assertFullURIRejected("http://[::ffff:192.168.1.1]/creds")
        try await assertFullURIRejected("http://mapped.example.com/creds", dns: ["mapped.example.com": ["::ffff:10.0.0.1"]])
    }

    func testFullURIHostResolutionPropagatesCancellation() async throws {
        setenv("AWS_CONTAINER_CREDENTIALS_FULL_URI", "http://localhost/creds", 1)
        let resolver = ECSAWSCredentialIdentityResolver(urlSession: session, maxRetries: 0) { _ in
            throw CancellationError()
        }
        do {
            _ = try await resolver.getIdentity(identityProperties: nil)
            XCTFail("Expected CancellationError")
        } catch is CancellationError {
            // Expected.
        }
    }

    func testFullURIRejectsHostNameResolvingToDisallowedAddresses() async throws {
        let dns = [
            "awscredentials.amazonaws.com": ["52.94.0.1"],
            "localhost.example.com": ["93.184.215.14"],
            "mixed.example.com": ["127.0.0.1", "10.0.0.1"],
            "mixed6.example.com": ["::1", "fd00:ec2::2"],
            "empty.example.com": [],
        ]
        try await assertFullURIRejected("http://awscredentials.amazonaws.com/credentials", dns: dns)
        try await assertFullURIRejected("http://localhost.example.com/credentials", dns: dns)
        try await assertFullURIRejected("http://mixed.example.com/credentials", dns: dns)
        try await assertFullURIRejected("http://mixed6.example.com/credentials", dns: dns)
        try await assertFullURIRejected("http://empty.example.com/credentials", dns: dns)
    }

    func testFullURIRejectsHostNameThatFailsToResolve() async throws {
        try await assertFullURIRejected("http://localhostx/credentials")
        try await assertFullURIRejected("http://127.0.0.1.example.com/credentials")
    }

    /// Asserts the full URI is accepted. Hosts are resolved with `dns`, a fake that fails for unlisted hosts,
    /// so with the default empty `dns` this also asserts that no host name resolution is needed.
    ///
    /// - Parameters:
    ///   - connectsTo: The URL the request must be sent to, if not `fullURI` (e.g. a validated IP address).
    ///   - hostHeader: The `Host` header the request must set, if any.
    private func assertFullURIAllowed(
        _ fullURI: String,
        dns: [String: [String]] = [:],
        connectsTo: String? = nil,
        hostHeader: String? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        MockURLProtocol.expectedURL = URL(string: connectsTo ?? fullURI)!
        if let hostHeader {
            MockURLProtocol.expectedHeaders["Host"] = hostHeader
        } else {
            MockURLProtocol.unexpectedHeaders["Host"] = "unexpected"
        }
        defer {
            MockURLProtocol.expectedHeaders["Host"] = nil
            MockURLProtocol.unexpectedHeaders["Host"] = nil
        }
        setenv("AWS_CONTAINER_CREDENTIALS_FULL_URI", fullURI, 1)
        do {
            let creds = try await makeResolver(dns: dns).getIdentity(identityProperties: nil)
            XCTAssertEqual(creds.accessKey, "access-123", file: file, line: line)
        } catch {
            XCTFail("Expected \(fullURI) to be allowed, but got error: \(error)", file: file, line: line)
        }
    }

    private func assertFullURIRejected(
        _ fullURI: String,
        dns: [String: [String]] = [:],
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        // The mock would serve credentials for this URL, so the request is only rejected by URL validation.
        MockURLProtocol.expectedURL = URL(string: fullURI)!
        setenv("AWS_CONTAINER_CREDENTIALS_FULL_URI", fullURI, 1)
        do {
            _ = try await makeResolver(dns: dns).getIdentity(identityProperties: nil)
            XCTFail("Expected \(fullURI) to be rejected", file: file, line: line)
        } catch {
            let message = "\(error)"
            XCTAssertTrue(
                message.contains("The IP address in resolved URL is invalid")
                    || message.contains("The scheme of resolved URL is invalid")
                    || message.contains("is not a valid IP address or host name")
                    || message.contains("does not resolve exclusively to allowed IP addresses")
                    || message.contains("Failed to resolve the host in resolved URL"),
                "Expected \(fullURI) to be rejected by URL validation, but got: \(error)",
                file: file,
                line: line
            )
        }
    }

    private func makeResolver(dns: [String: [String]]) -> ECSAWSCredentialIdentityResolver {
        ECSAWSCredentialIdentityResolver(urlSession: session, maxRetries: 0) { host in
            guard let addresses = dns[host] else { throw URLError(.cannotFindHost) }
            return addresses
        }
    }
}

private class MockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var expectedURL: URL?
    nonisolated(unsafe) static var expectedHeaders: [String: String] = [:]
    nonisolated(unsafe) static var unexpectedHeaders: [String: String] = [:]
    /// URLs accepted in addition to `expectedURL`.
    nonisolated(unsafe) static var acceptedURLs: [URL] = []
    nonisolated(unsafe) static let responseJSON: [String: Any] = [
        "AccessKeyId": "access-123",
        "SecretAccessKey": "secret-123",
        "Token": "token-123",
        "Expiration": "2025-05-28T15:30:00Z",
        "AccountId": "123456789"
    ]

    override class func canInit(with request: URLRequest) -> Bool {
        return true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        return request
    }

    override func startLoading() {
        guard let expectedURL = Self.expectedURL ?? Self.acceptedURLs.first else {
            client?.urlProtocol(self, didFailWithError: NSError(domain: "MockError", code: 1))
            return
        }

        // Validate URL.
        guard request.url == expectedURL || request.url.map(Self.acceptedURLs.contains) == true else {
            client?.urlProtocol(self, didFailWithError: NSError(domain: "InvalidURL", code: 404))
            return
        }

        // Validate headers.
        for (expectedHeaderField, expectedHeaderValue) in Self.expectedHeaders {
            guard request.value(forHTTPHeaderField: expectedHeaderField) == expectedHeaderValue else {
                client?.urlProtocol(self, didFailWithError: NSError(domain: "InvalidHeader", code: 403))
                return
            }
        }
        for (unexpectedHeaderField, _) in Self.unexpectedHeaders {
            guard request.value(forHTTPHeaderField: unexpectedHeaderField) == nil else {
                client?.urlProtocol(self, didFailWithError: NSError(domain: "UnexpectedHeader", code: 403))
                return
            }
        }

        // Return dummy JSON response.
        let data = try! JSONSerialization.data(withJSONObject: Self.responseJSON, options: [])
        let response = HTTPURLResponse(
            url: expectedURL,
            statusCode: 200,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        )!

        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
