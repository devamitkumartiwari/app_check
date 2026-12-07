// swift-tools-version: 5.9
// app_check ships through Swift Package Manager only (no CocoaPods / podspec).

import PackageDescription

let package = Package(
    name: "app_check",
    platforms: [
        .iOS("16.0"),
        .macOS("13.0"),
    ],
    products: [
        .library(name: "app-check", targets: ["app_check"]),
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
    ],
    targets: [
        .target(
            name: "app_check",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy"),
            ]
        ),
    ]
)
