// swift-tools-version: 6.0
import PackageDescription

// One local package, several modules. Each module only sees the modules listed
// in its `dependencies`, so the layering in docs/ARCHITECTURE.md is enforced by
// the compiler. The only third-party code is Bitcoin Core's elliptic curve library,
// copied into Sources/Csecp256k1 so that nothing is downloaded.
let package = Package(
    name: "NexusKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "NexusCore", targets: ["NexusCore"]),
        .library(name: "NexusDesignSystem", targets: ["NexusDesignSystem"]),
        .library(name: "NexusNetworking", targets: ["NexusNetworking"]),
        .library(name: "NexusSecurity", targets: ["NexusSecurity"]),
        .library(name: "NexusBitcoin", targets: ["NexusBitcoin"]),
        .library(name: "NexusSigning", targets: ["NexusSigning"]),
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
        .target(
            name: "Csecp256k1", exclude: ["COPYING", "README.md"],
            // Xcode's default warnings differ from those the library is written for.
            cSettings: [.unsafeFlags(["-Wno-shorten-64-to-32"])]
        ),
        // The only module that handles private keys.
        .target(name: "NexusSigning", dependencies: ["Csecp256k1", "NexusCore", "NexusSecurity", "NexusBitcoin"]),
        .target(name: "NexusStorage", dependencies: ["NexusCore"]),
        .target(
            name: "NexusFeatures",
            dependencies: [
                "NexusCore", "NexusNetworking", "NexusSecurity", "NexusBitcoin", "NexusSigning", "NexusStorage",
            ]
        ),
        .target(
            name: "NexusAppUI",
            dependencies: [
                "NexusCore", "NexusDesignSystem", "NexusSecurity", "NexusBitcoin", "NexusSigning", "NexusStorage",
                "NexusFeatures",
            ]
        ),

        .testTarget(name: "NexusCoreTests", dependencies: ["NexusCore"]),
        .testTarget(name: "NexusDesignSystemTests", dependencies: ["NexusDesignSystem"]),
        .testTarget(name: "NexusNetworkingTests", dependencies: ["NexusCore", "NexusNetworking"]),
        .testTarget(name: "NexusSecurityTests", dependencies: ["NexusSecurity"]),
        .testTarget(name: "NexusBitcoinTests", dependencies: ["NexusBitcoin", "NexusSecurity"]),
        .testTarget(
            name: "NexusSigningTests", dependencies: ["NexusSigning"], resources: [.process("Resources")]
        ),
        .testTarget(name: "NexusStorageTests", dependencies: ["NexusStorage"]),
        .testTarget(name: "NexusFeaturesTests", dependencies: ["NexusFeatures", "NexusSigning"]),
    ],
    swiftLanguageModes: [.v6]
)
