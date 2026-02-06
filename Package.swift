// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "PocketMonster",
    platforms: [
        .iOS(.v18),
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "PocketMonsterCore",
            targets: ["PocketMonsterCore"]
        )
    ],
    targets: [
        .target(
            name: "PocketMonsterCore",
            path: "Sources/PocketMonsterCore"
        ),
        .testTarget(
            name: "PocketMonsterCoreTests",
            dependencies: ["PocketMonsterCore"],
            path: "Tests/PocketMonsterCoreTests"
        )
    ]
)
