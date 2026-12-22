// swift-tools-version: 6.0
import PackageDescription

/// The tools this repository checks itself with, pinned so every clone runs the same versions.
///
/// SwiftLucid lints every doc comment and module page, SwiftStepdown puts helpers below their callers,
/// and SwiftWhy checks that the branch's story gives a reason for every change. Run any of them from the
/// repository's root, for example
/// `swift run --quiet -c release --package-path BuildTools swiftlucid --include-tests .`.
let package = Package(
    name: "BuildTools",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/acfriedman/SwiftLucid", exact: "0.2.0"),
        .package(url: "https://github.com/acfriedman/SwiftStepdown", exact: "0.1.1"),
        .package(url: "https://github.com/acfriedman/SwiftWhy", exact: "0.1.0")
    ],
    targets: [.target(name: "BuildTools", path: "", exclude: ["Package.swift"])]
)
