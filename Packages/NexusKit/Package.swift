// swift-tools-version: 6.0
import PackageDescription

// One local package, several modules. Each module only sees the modules listed
// in its `dependencies`, so the layering in docs/ARCHITECTURE.md is enforced by
// the compiler. There are deliberately no third-party dependencies.
let package = Package(
    name: "NexusKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "NexusCore", targets: ["NexusCore"]),
        .library(name: "NexusDesignSystem", targets: ["NexusDesignSystem"]),
        .library(name: "NexusNetworking", targets: ["NexusNetworking"]),
        .library(name: "NexusSecurity", targets: ["NexusSecurity"]),
        .library(name: "NexusBitcoin", targets: ["NexusBitcoin"]),
        .library(name: "NexusStorage", targets: ["NexusStorage"]),
        .library(name: "NexusFeatures", targets: ["NexusFeatures"]),
        .library(name: "NexusAppUI", targets: ["NexusAppUI"]),
    ],
    targets: [
        .target(name: "NexusCore"),
        .target(name: "NexusDesignSystem", dependencies: ["NexusCore"]),
        .target(name: "NexusNetworking", dependencies: ["NexusCore", "NexusSecurity"]),
        .target(name: "NexusSecurity"),
        .target(name: "NexusBitcoin", dependencies: ["NexusCore", "NexusNetworking", "NexusSecurity"]),
        .target(name: "NexusStorage", dependencies: ["NexusCore"]),
        .target(
            name: "NexusFeatures",
            dependencies: ["NexusCore", "NexusNetworking", "NexusSecurity", "NexusBitcoin", "NexusStorage"]
        ),
        .target(
            name: "NexusAppUI",
            dependencies: ["NexusCore", "NexusDesignSystem", "NexusBitcoin", "NexusStorage", "NexusFeatures"]
        ),

        .testTarget(name: "NexusCoreTests", dependencies: ["NexusCore"]),
        .testTarget(name: "NexusDesignSystemTests", dependencies: ["NexusDesignSystem"]),
        .testTarget(name: "NexusNetworkingTests", dependencies: ["NexusCore", "NexusNetworking"]),
        .testTarget(name: "NexusSecurityTests", dependencies: ["NexusSecurity"]),
        .testTarget(name: "NexusBitcoinTests", dependencies: ["NexusBitcoin", "NexusSecurity"]),
        .testTarget(name: "NexusStorageTests", dependencies: ["NexusStorage"]),
        .testTarget(name: "NexusFeaturesTests", dependencies: ["NexusFeatures"]),
    ],
    swiftLanguageModes: [.v6]
)
