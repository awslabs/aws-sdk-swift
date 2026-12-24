//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import Foundation
import AWSS3
import Smithy
import SmithyStreams
import AWSCLIUtils

extension SPRPublisher {

    mutating func uploadManifest() async throws {
        // A signed release's manifest must carry its embedded signature, so upload the signed copy
        // that SwiftPM left in the working directory instead of the package's own manifest.
        let manifestDirectoryURL = signingOptions.isSigning
            ? workingDirectoryURL
            : URL(fileURLWithPath: path).standardizedFileURL
        let manifestFileURL = manifestDirectoryURL.appendingPathComponent("Package.swift")
        let s3Client = try S3Client(region: region)
        let isReplacing = try await verify(s3Client: s3Client)
        try await upload(s3Client: s3Client, manifestFileURL: manifestFileURL)
        // CloudFront caches this object as immutable, so a replaced one must be invalidated.
        if isReplacing { invalidations.append(manifestKey) }
    }

    /// Returns `true` if the object already exists & will be replaced.
    private func verify(s3Client: S3Client) async throws -> Bool {
        do {
            let input = GetObjectInput(bucket: bucket, key: manifestKey)
            _ = try await s3Client.getObject(input: input)
            guard replace else {
                throw Error("Package.swift for this version already exists.")
            }
            return true
        } catch is NoSuchKey {
            // This is expected.  Any other error is unexpected and should
            // throw back to the caller.
            return false
        }
    }

    private func upload(s3Client: S3Client, manifestFileURL: URL) async throws {
        let fileHandle = try FileHandle(forReadingFrom: manifestFileURL)
        let stream = FileStream(fileHandle: fileHandle)
        let body = ByteStream.stream(stream)
        let input = PutObjectInput(body: body, bucket: bucket, cacheControl: "public, immutable", contentType: "text/x-swift", key: manifestKey)
        _ = try await s3Client.putObject(input: input)
    }

    private var manifestKey: String {
        (keyPrefix + [scope, name, version, "Package.swift"]).joined(separator: "/")
    }
}
