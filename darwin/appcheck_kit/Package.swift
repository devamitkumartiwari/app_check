// swift-tools-version: 5.9
// appcheck_kit ships through Swift Package Manager only (no CocoaPods / podspec).

import PackageDescription

let package = Package(
    name: "appcheck_kit",
    platforms: [
        .iOS("16.0"),
        .macOS("13.0"),
    ],
    products: [
        .library(name: "appcheck-kit", targets: ["appcheck_kit"]),
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
    ],
    targets: [
        .target(
            name: "appcheck_kit",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy"),
            ]
        ),
    ]
)
