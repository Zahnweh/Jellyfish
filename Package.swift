// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Jellyfish",
    platforms: [.macOS(.v13)],
    dependencies: [],
    targets: [
        .executableTarget(
            name: "Jellyfish",
            dependencies: [],
            path: "Sources/Jellyfish",
        ),
        .testTarget(
            name: "JellyfishTests",
            dependencies: ["Jellyfish"],
            path: "Tests/JellyfishTests"
        )
    ]
)
