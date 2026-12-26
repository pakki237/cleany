// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Cleany",
    platforms: [.macOS(.v14)],
    targets: [
        // Finds and removes junk. No UI, so a future iPhone companion can drive it.
        .target(name: "CleanyCore"),
        .executableTarget(name: "Cleany", dependencies: ["CleanyCore"]),
        .testTarget(name: "CleanyCoreTests", dependencies: ["CleanyCore"]),
    ]
)
