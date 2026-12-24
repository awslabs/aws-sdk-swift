//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import Foundation
import ArgumentParser
import SPR

@main
struct SPRPublish: AsyncParsableCommand, Configurable {

    static var configuration = CommandConfiguration(
        commandName: "spr-publish",
        abstract: "Publishes a new version of a package to SPR."
    )

    @Option(help: "The ID of the package being published.  Must meet the requirements of the Swift Package Registry spec.")
    var scope: String

    @Option(help: "The name of the package being published.  Must match the name defined in the package's Package.swift.")
    var name: String

    @Option(help: "The version of the package to be published, i.e. \"1.2.3\".  The version must be valid per Semantic Versioning 2.0 (https://semver.org/).")
    var version: String

    @Option(help: "The path to the Swift package being published.")
    var path: String

    @Option(help: "The AWS region in which the registry is located.  Alternate to this option, the region may be obtained from environment var AWS_SDK_SPR_REGION.  Defaults to us-east-1.")
    var region: String = ""

    @Option(help: "The bucket name for the S3 bucket hosting the Registry. Alternate to this option, the bucket may be obtained from environment var AWS_SDK_SPR_BUCKET.")
    public var bucket: String

    @Option(help: "The base URL for the registry.")
    var url: String

    @Option(help: "The CloudFront distribution ID for the registry.  Alternate to this option, the distribution ID may be obtained from environment var AWS_SDK_SPR_DISTRIBUTION_ID.")
    var distributionID: String?

    @Option(help: "If true, any existing release matching this version will be replaced.  If false and the selected version already exists, the publish command fails.  Defaults to false.")
    var replace = false

    @OptionGroup(title: "Signing")
    var signingOptions: SigningOptions

    mutating func run() async throws {
        try await setOptions()
        let start = Date()
        print("Package: \(name)")
        var publisher = try SPRPublisher(
            scope: scope,
            name: name,
            version: version,
            path: path,
            region: region,
            bucket: bucket,
            url: url,
            distributionID: distributionID,
            replace: replace,
            signingOptions: signingOptions
        )
        do {
            try await publisher.run()
        } catch {
            // Invalidate anything already replaced before the failure.
            try await SPRPublisher.invalidate(region: region, distributionID: distributionID, invalidations: publisher.invalidations)
            throw error
        }
        try await SPRPublisher.invalidate(region: region, distributionID: distributionID, invalidations: publisher.invalidations)

        let elapsed = Date().timeIntervalSince(start)
        print("Time elapsed: \(String(format: "%.2f", elapsed)) sec")
    }
}
