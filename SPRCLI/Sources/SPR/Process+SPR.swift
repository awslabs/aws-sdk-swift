//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import Foundation
import AWSCLIUtils

extension Process {

    enum SPR {
        /// Returns a process for executing `swift describe --type json` in a relative path
        static func describe(packagePath: String) -> Process {
            let process = Process(["swift", "package", "describe", "--type", "json"])
            process.currentDirectoryURL = packageFileURL(packagePath: packagePath)
            return process
        }

        static func archive(name: String, packagePath: String, archiveFileURL: URL) -> Process {
            let process = Process(["swift", "package", "archive-source", "--output", urlPath(archiveFileURL)])
            process.currentDirectoryURL = packageFileURL(packagePath: packagePath)
            return process
        }

        /// Returns a process that uses SwiftPM to prepare a signed release without publishing it.
        ///
        /// SwiftPM signs each manifest and embeds its signature in it, archives the package with the signed
        /// manifests, then signs the archive.  It writes `<id>-<version>.zip`, its detached signature
        /// `<id>-<version>.sig`, and the signed manifest(s) into `workingDirectoryURL`, which must exist
        /// and is emptied first.
        static func signedArchive(
            id: String,
            version: String,
            registryURL: URL,
            packagePath: String,
            workingDirectoryURL: URL,
            signingArguments: [String]
        ) -> Process {
            var arguments = [
                "swift", "package-registry", "publish", id, version,
                "--dry-run",
                "--url", registryURL.absoluteString,
                "--scratch-directory", urlPath(workingDirectoryURL),
            ]
            if registryURL.scheme == "http" {
                arguments.append("--allow-insecure-http")
            }
            let process = Process(arguments + signingArguments)
            process.currentDirectoryURL = packageFileURL(packagePath: packagePath)
            return process
        }

        static func checksum(archiveFileURL: URL) -> Process {
            Process(["shasum", "-b", "-a", "256", urlPath(archiveFileURL)])
        }

        private static func packageFileURL(packagePath: String) -> URL {
            URL(fileURLWithPath: packagePath).standardizedFileURL
        }
    }
}
