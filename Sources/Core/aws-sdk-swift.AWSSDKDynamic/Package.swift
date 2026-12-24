// swift-tools-version: 6.0

import PackageDescription

let sdkVersion: Version = "1.8.55"
let smithySwiftVersion: Version = "0.279.0"
let crtVersion: Version = "0.64.3"

let package = Package(
    name: "AWSSDKDynamic",
    platforms: [
        .macOS(.v11),
        .iOS(.v15),
        .tvOS(.v15),
        .watchOS(.v8),
    ],
    products: [
        .library(name: "AWSSDKDynamic", targets: ["AWSSDKDynamic"]),
    ],
    dependencies: [
    ],
    targets: [
        .target(
            name: "AWSSDKDynamic",
            path: "Sources/AWSSDKDynamic"
        ),
    ]
)
