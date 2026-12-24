// swift-tools-version: 6.0

import PackageDescription

let sdkVersion: Version = "1.8.55"
let smithySwiftVersion: Version = "0.279.0"
let crtVersion: Version = "0.64.3"

let package = Package(
    name: "AWSSDKIdentity",
    platforms: [
        .macOS(.v11),
        .iOS(.v15),
        .tvOS(.v15),
        .watchOS(.v8),
    ],
    products: [
        .library(name: "AWSSDKIdentity", targets: ["AWSSDKIdentity"]),
    ],
    dependencies: [
        .package(id: "aws-sdk-swift.AWSClientRuntime", exact: sdkVersion),
        .package(id: "aws-sdk-swift.AWSSDKCommon", exact: sdkVersion),
        .package(id: "aws-sdk-swift.AWSSDKHTTPAuth", exact: sdkVersion),
        .package(id: "aws-sdk-swift.AWSSDKIdentityAPI", exact: sdkVersion),
        .package(id: "aws-sdk-swift.AWSSDKChecksums", exact: sdkVersion),
        .package(url: "https://github.com/smithy-lang/smithy-swift", exact: smithySwiftVersion),
    ],
    targets: [
        .target(
            name: "AWSSDKIdentity",
            dependencies: [
                .product(name: "AWSSDKIdentityAPI", package: "aws-sdk-swift.AWSSDKIdentityAPI"),
                .product(name: "Smithy", package: "smithy-swift"),
                .product(name: "ClientRuntime", package: "smithy-swift"),
                .product(name: "SmithyIdentity", package: "smithy-swift"),
                .product(name: "SmithyIdentityAPI", package: "smithy-swift"),
                .product(name: "SmithyHTTPAPI", package: "smithy-swift"),
                .product(name: "SmithyHTTPAuthAPI", package: "smithy-swift"),
                .product(name: "AWSSDKCommon", package: "aws-sdk-swift.AWSSDKCommon"),
                "InternalAWSCognitoIdentity",
                "InternalAWSSSO",
                "InternalAWSSSOOIDC",
                "InternalAWSSTS",
                "InternalAWSSignin",
            ],
            path: "Sources/AWSSDKIdentity"
        ),
        .target(
            name: "InternalAWSCognitoIdentity",
            dependencies: [
                .product(name: "AWSClientRuntime", package: "aws-sdk-swift.AWSClientRuntime"),
                .product(name: "AWSSDKChecksums", package: "aws-sdk-swift.AWSSDKChecksums"),
                .product(name: "AWSSDKHTTPAuth", package: "aws-sdk-swift.AWSSDKHTTPAuth"),
                .product(name: "ClientRuntime", package: "smithy-swift"),
                .product(name: "Smithy", package: "smithy-swift"),
                .product(name: "SmithyAWSJSON", package: "smithy-swift"),
                .product(name: "SmithyHTTPAPI", package: "smithy-swift"),
                .product(name: "SmithyHTTPAuthAPI", package: "smithy-swift"),
                .product(name: "SmithyIdentity", package: "smithy-swift"),
                .product(name: "SmithyRetries", package: "smithy-swift"),
                .product(name: "SmithyRetriesAPI", package: "smithy-swift"),
            ],
            path: "InternalClients/InternalAWSCognitoIdentity/Sources/InternalAWSCognitoIdentity"
        ),
        .target(
            name: "InternalAWSSSO",
            dependencies: [
                .product(name: "AWSClientRuntime", package: "aws-sdk-swift.AWSClientRuntime"),
                .product(name: "AWSSDKChecksums", package: "aws-sdk-swift.AWSSDKChecksums"),
                .product(name: "AWSSDKHTTPAuth", package: "aws-sdk-swift.AWSSDKHTTPAuth"),
                .product(name: "ClientRuntime", package: "smithy-swift"),
                .product(name: "Smithy", package: "smithy-swift"),
                .product(name: "SmithyHTTPAPI", package: "smithy-swift"),
                .product(name: "SmithyHTTPAuthAPI", package: "smithy-swift"),
                .product(name: "SmithyIdentity", package: "smithy-swift"),
                .product(name: "SmithyJSON", package: "smithy-swift"),
                .product(name: "SmithyReadWrite", package: "smithy-swift"),
                .product(name: "SmithyRetries", package: "smithy-swift"),
                .product(name: "SmithyRetriesAPI", package: "smithy-swift"),
            ],
            path: "InternalClients/InternalAWSSSO/Sources/InternalAWSSSO"
        ),
        .target(
            name: "InternalAWSSSOOIDC",
            dependencies: [
                .product(name: "AWSClientRuntime", package: "aws-sdk-swift.AWSClientRuntime"),
                .product(name: "AWSSDKChecksums", package: "aws-sdk-swift.AWSSDKChecksums"),
                .product(name: "AWSSDKHTTPAuth", package: "aws-sdk-swift.AWSSDKHTTPAuth"),
                .product(name: "ClientRuntime", package: "smithy-swift"),
                .product(name: "Smithy", package: "smithy-swift"),
                .product(name: "SmithyHTTPAPI", package: "smithy-swift"),
                .product(name: "SmithyHTTPAuthAPI", package: "smithy-swift"),
                .product(name: "SmithyIdentity", package: "smithy-swift"),
                .product(name: "SmithyJSON", package: "smithy-swift"),
                .product(name: "SmithyReadWrite", package: "smithy-swift"),
                .product(name: "SmithyRetries", package: "smithy-swift"),
                .product(name: "SmithyRetriesAPI", package: "smithy-swift"),
            ],
            path: "InternalClients/InternalAWSSSOOIDC/Sources/InternalAWSSSOOIDC"
        ),
        .target(
            name: "InternalAWSSTS",
            dependencies: [
                .product(name: "AWSClientRuntime", package: "aws-sdk-swift.AWSClientRuntime"),
                .product(name: "AWSSDKChecksums", package: "aws-sdk-swift.AWSSDKChecksums"),
                .product(name: "AWSSDKHTTPAuth", package: "aws-sdk-swift.AWSSDKHTTPAuth"),
                .product(name: "ClientRuntime", package: "smithy-swift"),
                .product(name: "Smithy", package: "smithy-swift"),
                .product(name: "SmithyFormURL", package: "smithy-swift"),
                .product(name: "SmithyHTTPAPI", package: "smithy-swift"),
                .product(name: "SmithyHTTPAuthAPI", package: "smithy-swift"),
                .product(name: "SmithyIdentity", package: "smithy-swift"),
                .product(name: "SmithyReadWrite", package: "smithy-swift"),
                .product(name: "SmithyRetries", package: "smithy-swift"),
                .product(name: "SmithyRetriesAPI", package: "smithy-swift"),
                .product(name: "SmithyTimestamps", package: "smithy-swift"),
                .product(name: "SmithyXML", package: "smithy-swift"),
            ],
            path: "InternalClients/InternalAWSSTS/Sources/InternalAWSSTS"
        ),
        .target(
            name: "InternalAWSSignin",
            dependencies: [
                .product(name: "AWSClientRuntime", package: "aws-sdk-swift.AWSClientRuntime"),
                .product(name: "AWSSDKChecksums", package: "aws-sdk-swift.AWSSDKChecksums"),
                .product(name: "AWSSDKHTTPAuth", package: "aws-sdk-swift.AWSSDKHTTPAuth"),
                .product(name: "ClientRuntime", package: "smithy-swift"),
                .product(name: "Smithy", package: "smithy-swift"),
                .product(name: "SmithyHTTPAPI", package: "smithy-swift"),
                .product(name: "SmithyHTTPAuthAPI", package: "smithy-swift"),
                .product(name: "SmithyIdentity", package: "smithy-swift"),
                .product(name: "SmithyJSON", package: "smithy-swift"),
                .product(name: "SmithyReadWrite", package: "smithy-swift"),
                .product(name: "SmithyRetries", package: "smithy-swift"),
                .product(name: "SmithyRetriesAPI", package: "smithy-swift"),
            ],
            path: "InternalClients/InternalAWSSignin/Sources/InternalAWSSignin"
        ),
        .testTarget(
            name: "AWSSDKIdentityTests",
            dependencies: [
                "AWSSDKIdentity",
                .product(name: "ClientRuntime", package: "smithy-swift"),
                .product(name: "Smithy", package: "smithy-swift"),
                .product(name: "SmithyHTTPAPI", package: "smithy-swift"),
                .product(name: "SmithyHTTPAuthAPI", package: "smithy-swift"),
                .product(name: "SmithyIdentity", package: "smithy-swift"),
                .product(name: "SmithyRetries", package: "smithy-swift"),
                .product(name: "SmithyRetriesAPI", package: "smithy-swift"),
            ],
            path: "Tests/AWSSDKIdentityTests",
            resources: [.process("Resources")]
        ),
    ]
)
