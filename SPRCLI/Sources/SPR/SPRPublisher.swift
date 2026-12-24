//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import Foundation
import AWSCLIUtils
import ClientRuntime

public struct SPRPublisher {

    public var scope: String
    public var name: String
    public var version: String
    public var path: String
    public var region: String
    public var bucket: String
    public var url: URL
    public var distributionID: String?
    public var replace = false
    public var signingOptions: SigningOptions

    var checksum = ""
    /// The detached signature of the source archive.  Set by `uploadArchive()` when signing.
    var signature: Data?
    /// Temporary directory for the archive & other working files.  Removed after `run()`.
    let workingDirectoryURL = FileManager.default.temporaryDirectory.appendingPathComponent("spr-\(UUID().uuidString)")
    public var invalidations = [String]()

    public init(
        scope: String,
        name: String,
        version: String,
        path: String,
        region: String,
        bucket: String?,
        url: String,
        distributionID: String?,
        replace: Bool,
        signingOptions: SigningOptions
    ) throws {
        let env = ProcessInfo.processInfo.environment
        guard let url = URL(string: url) else {
            throw Error("`url` param is not a valid URL")
        }
        guard let bucket = bucket ?? env["AWS_SDK_SPR_BUCKET"], !bucket.isEmpty else {
            throw Error("`bucket` param was not provided")
        }
        self.scope = scope
        self.name = name
        self.version = version
        self.path = path
        self.region = region
        self.bucket = bucket
        self.url = url
        self.distributionID = distributionID
        self.replace = replace
        self.signingOptions = signingOptions
    }

    public mutating func run() async throws {
        try FileManager.default.createDirectory(at: workingDirectoryURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workingDirectoryURL) }
        print("    Verifying package...               ", terminator: "")
        try verifyPackage()
        print("[done]")
        print("    Generating & uploading archive...  ", terminator: "")
        try await uploadArchive()
        print(signature == nil ? "[done]" : "[done, signed]")
        print("    Uploading Package.swift...         ", terminator: "")
        try await uploadManifest()
        print("[done]")
        print("    Uploading package metadata...      ", terminator: "")
        try await uploadMetadata()
        print("[done]")
        print("    Updating package list...           ", terminator: "")
        try await updateList()
        print("[done]")
    }

    var keyPrefix: [String] {
        url.pathComponents.filter { $0 != "/" }
    }

    private mutating func setOptions() async {
        await SDKLoggingSystem().initialize(logLevel: .error)
        let env = ProcessInfo.processInfo.environment
        if region.isEmpty {
            region = env["AWS_SDK_SPR_REGION"] ?? "us-east-1"
        }
        distributionID = Self.resolvedDistributionID(from: distributionID)
    }

    static func resolvedDistributionID(from distributionID: String?) -> String? {
        let env = ProcessInfo.processInfo.environment
        return distributionID ?? env["AWS_SDK_SPR_DISTRIBUTION_ID"]
    }
}
