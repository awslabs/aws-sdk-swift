// swift-tools-version: 6.0

import PackageDescription

let sdkVersion: Version = "1.8.55"
let smithySwiftVersion: Version = "0.279.0"
let crtVersion: Version = "0.64.3"

let package = Package(
    name: "AWSSDKEventStreamsAuth",
    platforms: [
        .macOS(.v11),
        .iOS(.v15),
        .tvOS(.v15),
        .watchOS(.v8),
    ],
    products: [
        .library(name: "AWSSDKEventStreamsAuth", targets: ["AWSSDKEventStreamsAuth"]),
    ],
    dependencies: [
        .package(id: "aws-sdk-swift.AWSSDKHTTPAuth", exact: sdkVersion),
        .package(url: "https://github.com/awslabs/aws-crt-swift", exact: crtVersion),
        .package(url: "https://github.com/smithy-lang/smithy-swift", exact: smithySwiftVersion),
    ],
    targets: [
        .target(
            name: "AWSSDKEventStreamsAuth",
            dependencies: [
                .product(name: "SmithyEventStreamsAPI", package: "smithy-swift"),
                .product(name: "SmithyEventStreamsAuthAPI", package: "smithy-swift"),
                .product(name: "SmithyEventStreams", package: "smithy-swift"),
                .product(name: "AwsCommonRuntimeKit", package: "aws-crt-swift"),
                .product(name: "AWSSDKHTTPAuth", package: "aws-sdk-swift.AWSSDKHTTPAuth"),
            ],
            path: "Sources/AWSSDKEventStreamsAuth"
        ),
        .testTarget(
            name: "AWSSDKEventStreamsAuthTests",
            dependencies: [
                "AWSSDKEventStreamsAuth",
                .product(name: "SmithyStreams", package: "smithy-swift"),
                .product(name: "SmithyTestUtil", package: "smithy-swift"),
            ],
            path: "Tests/AWSSDKEventStreamsAuthTests"
        ),
    ]
)
