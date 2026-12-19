// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "SwiftScanKit",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v16)
    ],
    products: [
        .library(
            name: "SwiftScanKit",
            targets: ["SwiftScanKit"]
        )
    ],
    targets: [
        .target(
            name: "SwiftScanKit",
            resources: [
                .copy("PrivacyInfo.xcprivacy"),
                .process("Resources")
            ],
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "SwiftScanKitTests",
            dependencies: ["SwiftScanKit"],
            resources: [
                .process("Fixtures")
            ]
        )
    ]
)
