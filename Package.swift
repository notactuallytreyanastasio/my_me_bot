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
        ),
        .library(
            name: "PocketMonsterInference",
            targets: ["PocketMonsterInference"]
        )
    ],
    dependencies: [
        .package(
            url: "https://github.com/mattt/llama.swift",
            .upToNextMajor(from: "1.7205.0")
        )
    ],
    targets: [
        .target(
            name: "PocketMonsterCore",
            path: "Sources/PocketMonsterCore"
        ),
        .target(
            name: "PocketMonsterInference",
            dependencies: [
                "PocketMonsterCore",
                .product(name: "Llama", package: "llama.swift")
            ],
            path: "Sources/PocketMonsterInference",
            swiftSettings: [
                .interoperabilityMode(.Cxx)
            ]
        ),
        .testTarget(
            name: "PocketMonsterCoreTests",
            dependencies: ["PocketMonsterCore"],
            path: "Tests/PocketMonsterCoreTests"
        )
    ]
)
