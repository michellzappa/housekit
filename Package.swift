// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "HouseKit",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
        .watchOS(.v10)
    ],
    products: [
        .library(name: "HouseKit", targets: ["HouseKit"]),
        // Foundation only, every platform: the rating prompt pacing engine.
        .library(name: "HouseKitCore", targets: ["HouseKitCore"]),
        // SwiftUI and StoreKit, iOS and macOS: the OS rating sheet.
        .library(name: "HouseKitUI", targets: ["HouseKitUI"]),
        // Sparkle updates behind HouseKit's `UpdateChecking`. A separate
        // product, so an app that does not use it does not link Sparkle.
        .library(name: "HouseKitSparkle", targets: ["HouseKitSparkle"]),
        .executable(name: "housekit-icon", targets: ["housekit-icon"])
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.1")
    ],
    targets: [
        .target(name: "HouseKit", path: "Sources/HouseKit"),
        .target(name: "HouseKitCore", path: "Sources/HouseKitCore"),
        .target(name: "HouseKitUI", dependencies: ["HouseKitCore"], path: "Sources/HouseKitUI"),
        .target(
            name: "HouseKitSparkle",
            dependencies: ["HouseKit", .product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/HouseKitSparkle"
        ),
        .executableTarget(name: "housekit-icon", dependencies: ["HouseKit"], path: "Sources/housekit-icon"),
        .testTarget(name: "HouseKitTests", dependencies: ["HouseKit", "HouseKitSparkle"], path: "Tests/HouseKitTests"),
        .testTarget(name: "HouseKitCoreTests", dependencies: ["HouseKitCore"], path: "Tests/HouseKitCoreTests")
    ]
)
