// swift-tools-version: 6.0

import PackageDescription

let sdkVersion: Version = "1.8.11"
let smithySwiftVersion: Version = "0.259.0"
let crtVersion: Version = "0.64.0"

let package = Package(
    name: "AWSSDKHTTPAuth",
    platforms: [
        .macOS(.v11),
        .iOS(.v15),
        .tvOS(.v15),
        .watchOS(.v8),
    ],
    products: [
        .library(name: "AWSSDKHTTPAuth", targets: ["AWSSDKHTTPAuth"]),
    ],
    dependencies: [
        .package(id: "aws-sdk-swift.AWSSDKIdentityAPI", exact: sdkVersion),
        .package(id: "aws-sdk-swift.AWSSDKChecksums", exact: sdkVersion),
        .package(url: "https://github.com/awslabs/aws-crt-swift", exact: crtVersion),
        .package(url: "https://github.com/smithy-lang/smithy-swift", exact: smithySwiftVersion),
    ],
    targets: [
        .target(
            name: "AWSSDKHTTPAuth",
            dependencies: [
                .product(name: "AwsCommonRuntimeKit", package: "aws-crt-swift"),
                .product(name: "Smithy", package: "smithy-swift"),
                .product(name: "SmithyHTTPAuth", package: "smithy-swift"),
                .product(name: "AWSSDKIdentityAPI", package: "aws-sdk-swift.AWSSDKIdentityAPI"),
                .product(name: "AWSSDKChecksums", package: "aws-sdk-swift.AWSSDKChecksums"),
            ],
            path: "Sources/AWSSDKHTTPAuth"
        ),
        .testTarget(
            name: "AWSSDKHTTPAuthTests",
            dependencies: [
                "AWSSDKHTTPAuth",
                .product(name: "AwsCommonRuntimeKit", package: "aws-crt-swift"),
                .product(name: "SmithyTestUtil", package: "smithy-swift"),
            ],
            path: "Tests/AWSSDKHTTPAuthTests"
        ),
    ]
)
