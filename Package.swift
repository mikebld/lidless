// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Lidless",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "LidlessCore"),
        .executableTarget(name: "Lidless", dependencies: ["LidlessCore"]),
        .testTarget(name: "LidlessCoreTests", dependencies: ["LidlessCore"]),
    ]
)
