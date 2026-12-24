// swift-tools-version: 6.0

import PackageDescription

let sdkVersion: Version = "1.8.55"
let smithySwiftVersion: Version = "0.279.0"
let crtVersion: Version = "0.64.3"

let package = Package(
    name: "AWSSDKIdentityAPI",
    platforms: [
        .macOS(.v11),
        .iOS(.v15),
        .tvOS(.v15),
        .watchOS(.v8),
    ],
    products: [
        .library(name: "AWSSDKIdentityAPI", targets: ["AWSSDKIdentityAPI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/smithy-lang/smithy-swift", exact: smithySwiftVersion),
    ],
    targets: [
        .target(
            name: "AWSSDKIdentityAPI",
            dependencies: [
                .product(name: "Smithy", package: "smithy-swift"),
                .product(name: "SmithyIdentityAPI", package: "smithy-swift"),
            ],
            path: "Sources/AWSSDKIdentityAPI"
        ),
    ]
)
