// swift-tools-version: 6.0
import PackageDescription

// The server between the apps and Bitcoin Core. A separate package, so none of
// its dependencies can end up in the apps.
let package = Package(
    name: "NexusBackend",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(path: "../Packages/NexusKit"),
        .package(url: "https://github.com/hummingbird-project/hummingbird.git", from: "2.29.0"),
        .package(url: "https://github.com/swift-server/swift-service-lifecycle.git", from: "2.13.0"),
        .package(url: "https://github.com/apple/swift-log.git", from: "1.18.0"),
        .package(url: "https://github.com/apple/swift-crypto.git", "3.0.0"..<"6.0.0"),
    ],
    targets: [
        // Linux: apt-get install libsqlite3-dev. macOS includes SQLite.
        .systemLibrary(name: "CSQLite", providers: [.apt(["libsqlite3-dev"])]),
        .target(
            name: "NexusBackend",
            dependencies: [
                "CSQLite",
                .product(name: "NexusCore", package: "NexusKit"),
                .product(name: "NexusNetworking", package: "NexusKit"),
                .product(name: "NexusSecurity", package: "NexusKit"),
                .product(name: "NexusBitcoin", package: "NexusKit"),
                .product(name: "Hummingbird", package: "hummingbird"),
                .product(name: "ServiceLifecycle", package: "swift-service-lifecycle"),
                .product(name: "Logging", package: "swift-log"),
                .product(name: "Crypto", package: "swift-crypto"),
            ]
        ),
        .executableTarget(name: "nexus-backend", dependencies: ["NexusBackend"]),
        .testTarget(
            name: "NexusBackendTests",
            dependencies: [
                "NexusBackend", .product(name: "NexusSigning", package: "NexusKit"),
                .product(name: "HummingbirdTesting", package: "hummingbird"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
