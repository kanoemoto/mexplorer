// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "MExplorer",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "MExplorerCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "MExplorer",
            dependencies: ["MExplorerCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "MExplorerCoreTests",
            dependencies: ["MExplorerCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
