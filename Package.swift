// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Blurr",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "BlurrCore"),
        .executableTarget(name: "Blurr", dependencies: ["BlurrCore"]),
        .testTarget(name: "BlurrCoreTests", dependencies: ["BlurrCore"]),
    ],
    swiftLanguageModes: [.v5]
)
