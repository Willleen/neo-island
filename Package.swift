// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "NeoIsland",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(
            name: "NeoIsland",
            targets: ["NeoIsland"]
        ),
    ],
    targets: [
        .executableTarget(
            name: "NeoIsland",
            path: "Sources/NeoIsland"
        ),
        .testTarget(
            name: "NeoIslandTests",
            dependencies: ["NeoIsland"],
            path: "Tests/NeoIslandTests"
        ),
    ]
)
