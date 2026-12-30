// swift-tools-version:6.0

//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import PackageDescription

// MARK: - Target dependencies

extension Target.Dependency {
    // aws-sdk-swift modules
    static var awsClientRuntime: Self { .product(name: "AWSClientRuntime", package: "aws-sdk-swift") }
    static var awsSDKCommon: Self { .product(name: "AWSSDKCommon", package: "aws-sdk-swift") }
    static var awsSDKEventStreamsAuth: Self { .product(name: "AWSSDKEventStreamsAuth", package: "aws-sdk-swift") }
    static var awsSDKHTTPAuth: Self { .product(name: "AWSSDKHTTPAuth", package: "aws-sdk-swift") }
    static var awsSDKIdentity: Self { .product(name: "AWSSDKIdentity", package: "aws-sdk-swift") }
    static var awsSDKChecksums: Self { .product(name: "AWSSDKChecksums", package: "aws-sdk-swift") }

    // smithy-swift modules
    static var clientRuntime: Self { .product(name: "ClientRuntime", package: "smithy-swift") }
    static var smithy: Self { .product(name: "Smithy", package: "smithy-swift") }
    static var smithyChecksumsAPI: Self { .product(name: "SmithyChecksumsAPI", package: "smithy-swift") }
    static var smithyChecksums: Self { .product(name: "SmithyChecksums", package: "smithy-swift") }
    static var smithyEventStreams: Self { .product(name: "SmithyEventStreams", package: "smithy-swift") }
    static var smithyEventStreamsAPI: Self { .product(name: "SmithyEventStreamsAPI", package: "smithy-swift") }
    static var smithyEventStreamsAuthAPI: Self { .product(name: "SmithyEventStreamsAuthAPI", package: "smithy-swift") }
    static var smithyHTTPAPI: Self { .product(name: "SmithyHTTPAPI", package: "smithy-swift") }
    static var smithyHTTPAuth: Self { .product(name: "SmithyHTTPAuth", package: "smithy-swift") }
    static var smithyIdentity: Self { .product(name: "SmithyIdentity", package: "smithy-swift") }
    static var smithyIdentityAPI: Self { .product(name: "SmithyIdentityAPI", package: "smithy-swift") }
    static var smithyRetries: Self { .product(name: "SmithyRetries", package: "smithy-swift") }
    static var smithyRetriesAPI: Self { .product(name: "SmithyRetriesAPI", package: "smithy-swift") }
    static var smithySerialization: Self { .product(name: "SmithySerialization", package: "smithy-swift") }
    static var smithyWaitersAPI: Self { .product(name: "SmithyWaitersAPI", package: "smithy-swift") }
    static var smithyTestUtils: Self { .product(name: "SmithyTestUtil", package: "smithy-swift") }
    static var smithyStreams: Self { .product(name: "SmithyStreams", package: "smithy-swift") }
    static var smithyAWSJSON: Self { .product(name: "SmithyAWSJSON", package: "smithy-swift") }
    static var smithyAWSQuery: Self { .product(name: "SmithyAWSQuery", package: "smithy-swift") }
    static var smithyEC2Query: Self { .product(name: "SmithyEC2Query", package: "smithy-swift") }
    static var smithyRPCv2CBOR: Self { .product(name: "SmithyRPCv2CBOR", package: "smithy-swift") }
    static var smithyRPCv2JSON: Self { .product(name: "SmithyRPCv2JSON", package: "smithy-swift") }
    static var smithyRestJSON1: Self { .product(name: "SmithyRestJSON1", package: "smithy-swift") }
    static var smithyRestXML: Self { .product(name: "SmithyRestXML", package: "smithy-swift") }
}

// MARK: - Base Package

let package = Package(
    name: "aws-sdk-swift-protocol-tests",
    platforms: [
        .macOS(.v11),
        .iOS(.v15),
        .tvOS(.v15),
        .watchOS(.v8),
    ],
    dependencies: [
        .package(path: "../../smithy-swift"),
        .package(path: "../../aws-sdk-swift"),
    ],
    targets: protocolTestTargets + [presignTestsTarget]
)

private var protocolTestTargets: [Target] {

    struct ProtocolTest {
        let name: String
        let basePath: String
        let buildOnly: Bool

        init(name: String, basePath: String, buildOnly: Bool = false) {
            self.name = name
            self.basePath = basePath
            self.buildOnly = buildOnly
        }

        var plugins: [Target.PluginUsage] {
            return [.plugin(name: "SmithyCodeGeneratorPlugin", package: "smithy-swift")]
        }

        var sourcePath: String {
            "\(basePath)/\(name)"
        }
    }

    let baseDir = "../codegen/protocol-test-codegen/build/smithyprojections/protocol-test-codegen"
    let baseDirLocal = "../codegen/protocol-test-codegen-local/build/smithyprojections/protocol-test-codegen-local"

    let protocolTests: [ProtocolTest] = [
        .init(name: "AWSRestJsonTestSDK", basePath: baseDir),
        .init(name: "AWSRestJsonTestSDKSchemaBased", basePath: baseDir),
        .init(name: "AWSRestJsonValidationTestSDK", basePath: baseDir),
        .init(name: "AWSRestJsonValidationTestSDKSchemaBased", basePath: baseDir),
        .init(name: "AWSJson10TestSDK", basePath: baseDir),
        .init(name: "AWSJson11TestSDK", basePath: baseDir),
        .init(name: "RestXmlTestSDK", basePath: baseDir),
        .init(name: "RestXmlTestSDKSchemaBased", basePath: baseDir),
        .init(name: "RestXmlWithNamespaceTestSDK", basePath: baseDir),
        .init(name: "RestXmlWithNamespaceTestSDKSchemaBased", basePath: baseDir),
        .init(name: "Ec2QueryTestSDK", basePath: baseDir),
        .init(name: "AWSQueryTestSDK", basePath: baseDir),
        .init(name: "AWSQueryTestSDKSchemaBased", basePath: baseDir),
        .init(name: "APIGatewayTestSDK", basePath: baseDir),
        .init(name: "APIGatewayTestSDKSchemaBased", basePath: baseDir),
        .init(name: "GlacierTestSDK", basePath: baseDir),
        .init(name: "GlacierTestSDKSchemaBased", basePath: baseDir),
        .init(name: "MachineLearningTestSDK", basePath: baseDir),
        .init(name: "S3TestSDK", basePath: baseDir),
        .init(name: "S3TestSDKSchemaBased", basePath: baseDir),
        .init(name: "RestJsonExtras", basePath: baseDirLocal),
        .init(name: "RestJsonExtrasSchemaBased", basePath: baseDirLocal),
        .init(name: "AwsQueryExtras", basePath: baseDirLocal),
        .init(name: "AwsQueryExtrasSchemaBased", basePath: baseDirLocal),
        .init(name: "StringArrayEndpointParam", basePath: baseDirLocal),
        .init(name: "StringArrayEndpointParamSchemaBased", basePath: baseDirLocal),
        .init(name: "EndpointBDD", basePath: baseDirLocal),
        .init(name: "PresignS3", basePath: baseDirLocal, buildOnly: true),
        .init(name: "PresignS3SchemaBased", basePath: baseDirLocal, buildOnly: true),
        .init(name: "PresignPolly", basePath: baseDirLocal, buildOnly: true),
        .init(name: "PresignPollySchemaBased", basePath: baseDirLocal, buildOnly: true),
        .init(name: "PresignSTS", basePath: baseDirLocal, buildOnly: true),
        .init(name: "PresignSTSSchemaBased", basePath: baseDirLocal, buildOnly: true),
        .init(name: "RPCV2CBORTestSDK", basePath: baseDir),
        .init(name: "RPCV2CBORTestQueryCompatSDK", basePath: baseDir),
        .init(name: "RPCV2CBORTestNonQueryCompatSDK", basePath: baseDir),
        .init(name: "RPCV2CBORCorpusTestSDK", basePath: baseDir),
        .init(name: "RPCV2JSONTestSDK", basePath: baseDir),
        .init(name: "RPCV2JSONCorpusTestSDK", basePath: baseDir),
        .init(name: "AWSJson10TestQueryCompatSDK", basePath: baseDir),
    ]
    return protocolTests.flatMap { protocolTest in
        let target = Target.target(
            name: protocolTest.name,
            dependencies: [
                .clientRuntime,
                .awsClientRuntime,
                .smithyAWSJSON,
                .smithyAWSQuery,
                .smithyEC2Query,
                .smithyRPCv2CBOR,
                .smithyRPCv2JSON,
                .smithyRestJSON1,
                .smithyRestXML,
                .smithyRetriesAPI,
                .smithyRetries,
                .smithy,
                .smithyIdentity,
                .smithyIdentityAPI,
                .smithyHTTPAPI,
                .smithyHTTPAuth,
                .smithyEventStreamsAPI,
                .smithyEventStreamsAuthAPI,
                .smithyEventStreams,
                .smithyChecksumsAPI,
                .smithyChecksums,
                .smithySerialization,
                .smithyWaitersAPI,
                .awsSDKCommon,
                .awsSDKIdentity,
                .awsSDKHTTPAuth,
                .awsSDKEventStreamsAuth,
                .awsSDKChecksums,
            ],
            path: "\(protocolTest.sourcePath)/swift-codegen/\(protocolTest.name)/Sources/\(protocolTest.name)",
            plugins: protocolTest.plugins
        )
        let testTarget = protocolTest.buildOnly ? nil : Target.testTarget(
            name: "\(protocolTest.name)Tests",
            dependencies: [
                .smithyTestUtils,
                .smithyStreams,
                .byNameItem(name: protocolTest.name, condition: nil)
            ],
            path: "\(protocolTest.sourcePath)/swift-codegen/\(protocolTest.name)/Tests/\(protocolTest.name)Tests"
        )
        return [target, testTarget].compactMap { $0 }
    }
}

/// Tests that presigned requests & URLs are the same with legacy & schema-based serde.
/// The SDKs are generated by codegen/protocol-test-codegen-local.
private var presignTestsTarget: Target {
    .testTarget(
        name: "PresignTests",
        dependencies: [
            .smithyTestUtils,
            .awsClientRuntime,
            .awsSDKIdentity,
            .smithyHTTPAPI,
            .smithy,
            .smithyIdentity,
            "PresignS3",
            "PresignS3SchemaBased",
            "PresignPolly",
            "PresignPollySchemaBased",
            "PresignSTS",
            "PresignSTSSchemaBased",
        ],
        path: "protocol-test-codegen-local/PresignTests"
    )
}
