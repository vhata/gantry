// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Gantry",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "GantryCore"),
        .executableTarget(name: "Gantry", dependencies: ["GantryCore"]),
        .testTarget(name: "GantryCoreTests", dependencies: ["GantryCore"]),
    ]
)
