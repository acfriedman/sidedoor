// swift-tools-version: 6.0
import PackageDescription

/// Sidedoor: changes a running app's Core Data store from the command line, so its screens react live.
///
/// Layers, each depending only on the ones before it: SidedoorWire holds the messages both sides speak;
/// SidedoorData answers them against a Core Data container; SidedoorKit serves those answers from inside
/// a debug app; SidedoorClient finds a running app and asks. The `sidedoor` CLI puts the client in a
/// terminal. An app links SidedoorKit alone, and the package has no dependencies to resolve.
let package = Package(
    name: "Sidedoor",
    platforms: [.iOS(.v15), .macOS(.v14)],
    products: [
        .library(name: "SidedoorKit", targets: ["SidedoorKit"]),
        .executable(name: "sidedoor", targets: ["sidedoor"])
    ],
    targets: [
        // Each module's README is its page, which SwiftLucid reads and the build leaves out.
        .target(name: "SidedoorWire", exclude: ["README.md"]),
        // Objective-C, because Swift can't catch the exceptions Core Data raises for a bad predicate.
        .target(name: "SidedoorCatch"),
        .target(name: "SidedoorData", dependencies: ["SidedoorWire", "SidedoorCatch"], exclude: ["README.md"]),
        .target(name: "SidedoorKit", dependencies: ["SidedoorWire", "SidedoorData"], exclude: ["README.md"]),
        .target(name: "SidedoorClient", dependencies: ["SidedoorWire"], exclude: ["README.md"]),
        .executableTarget(name: "sidedoor", dependencies: ["SidedoorWire", "SidedoorClient"], exclude: ["README.md"]),
        .testTarget(
            name: "SidedoorTests",
            dependencies: ["SidedoorWire", "SidedoorData", "SidedoorKit", "SidedoorClient"]
        )
    ]
)
