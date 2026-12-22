// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Switchyard",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "SwitchyardCore"),
        .executableTarget(name: "Switchyard", dependencies: ["SwitchyardCore"]),
        .testTarget(name: "SwitchyardCoreTests", dependencies: ["SwitchyardCore"]),
    ]
)
