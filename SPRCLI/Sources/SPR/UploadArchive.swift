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

    mutating func uploadArchive() async throws {
        let archiveFileURL = try createArchive()
        guard FileManager.default.fileExists(atPath: urlPath(archiveFileURL)) else {
            throw Error("Archive process succeeded but archive does not exist.")
        }
        let checksumProcess = Process.SPR.checksum(archiveFileURL: archiveFileURL)
        let checksumStdout = try _runReturningStdOut(checksumProcess)
        guard let checksum = checksumStdout?.split(separator: " ").first else {
            throw Error("Checksum could not be parsed. Output: \(checksumStdout ?? "<none>")")
        }
        self.checksum = String(checksum)
        let s3Client = try S3Client(region: region)
        let isReplacing = try await verify(s3Client: s3Client)
        try await upload(s3Client: s3Client, archiveFileURL: archiveFileURL)
        // CloudFront caches this object as immutable, so a replaced one must be invalidated.
        if isReplacing { invalidations.append(archiveKey) }
    }

    /// Creates the source archive in the working directory & returns its URL.
    ///
    /// When signing, also sets `signature` to the archive's detached signature, and leaves the signed
    /// `Package.swift` (the one in the archive) in the working directory for `uploadManifest()`.
    private mutating func createArchive() throws -> URL {
        guard signingOptions.isSigning else {
            let archiveFileURL = workingDirectoryURL.appendingPathComponent("\(name)-\(version).zip")
            let archiveProcess = Process.SPR.archive(name: name, packagePath: path, archiveFileURL: archiveFileURL)
            _ = try _runReturningStdOut(archiveProcess)
            return archiveFileURL
        }
        let id = "\(scope).\(name)"
        let signedArchiveProcess = Process.SPR.signedArchive(
            id: id,
            version: version,
            registryURL: url,
            packagePath: path,
            workingDirectoryURL: workingDirectoryURL,
            signingArguments: signingOptions.swiftPMArguments
        )
        _ = try _runReturningStdOut(signedArchiveProcess)
        let signatureFileURL = workingDirectoryURL.appendingPathComponent("\(id)-\(version).sig")
        signature = try Data(contentsOf: signatureFileURL)
        return workingDirectoryURL.appendingPathComponent("\(id)-\(version).zip")
    }

    /// Returns `true` if the object already exists & will be replaced.
    private func verify(s3Client: S3Client) async throws -> Bool {
        do {
            let input = GetObjectInput(bucket: bucket, key: archiveKey)
            _ = try await s3Client.getObject(input: input)
            // If getObject did not throw, the archive must already exist.
            guard replace else {
                throw Error("Archive for this version already exists.")
            }
            return true
        } catch is NoSuchKey {
            // This is expected.  Any other error is unexpected and should
            // throw back to the caller.
            return false
        }
    }

    private func upload(s3Client: S3Client, archiveFileURL: URL) async throws {
        let fileHandle = try FileHandle(forReadingFrom: archiveFileURL)
        let stream = FileStream(fileHandle: fileHandle)
        let body = ByteStream.stream(stream)
        let input = PutObjectInput(body: body, bucket: bucket, cacheControl: "public, immutable", contentType: "application/zip", key: archiveKey)
        _ = try await s3Client.putObject(input: input)
    }

    private var archiveKey: String {
        (keyPrefix + [scope, name, "\(version).zip"]).joined(separator: "/")
    }
}
