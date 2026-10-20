// swift-tools-version: 6.0

import PackageDescription

let sdkVersion: Version = "1.8.11"
let smithySwiftVersion: Version = "0.259.0"
let crtVersion: Version = "0.64.0"

let package = Package(
    name: "AWSSDKChecksums",
    platforms: [
        .macOS(.v11),
        .iOS(.v15),
        .tvOS(.v15),
        .watchOS(.v8),
    ],
    products: [
        .library(name: "AWSSDKChecksums", targets: ["AWSSDKChecksums"]),
    ],
    dependencies: [
        .package(url: "https://github.com/awslabs/aws-crt-swift", exact: crtVersion),
        .package(url: "https://github.com/smithy-lang/smithy-swift", exact: smithySwiftVersion),
    ],
    targets: [
        .target(
            name: "AWSSDKChecksums",
            dependencies: [
                .product(name: "AwsCommonRuntimeKit", package: "aws-crt-swift"),
                .product(name: "Smithy", package: "smithy-swift"),
                .product(name: "SmithyChecksums", package: "smithy-swift"),
                .product(name: "SmithyHTTPAPI", package: "smithy-swift"),
            ],
            path: "Sources/AWSSDKChecksums"
        ),
    ]
)
