// swift-tools-version: 6.0

import PackageDescription

let sdkVersion: Version = "1.8.55"
let smithySwiftVersion: Version = "0.279.0"
let crtVersion: Version = "0.64.3"

let package = Package(
    name: "AWSSDKCommon",
    platforms: [
        .macOS(.v11),
        .iOS(.v15),
        .tvOS(.v15),
        .watchOS(.v8),
    ],
    products: [
        .library(name: "AWSSDKCommon", targets: ["AWSSDKCommon"]),
    ],
    dependencies: [
        .package(url: "https://github.com/awslabs/aws-crt-swift", exact: crtVersion),
    ],
    targets: [
        .target(
            name: "AWSSDKCommon",
            dependencies: [
                .product(name: "AwsCommonRuntimeKit", package: "aws-crt-swift"),
            ],
            path: "Sources/AWSSDKCommon"
        ),
    ]
)
