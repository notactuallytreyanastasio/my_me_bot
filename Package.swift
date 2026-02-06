// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MyMeBot",
    platforms: [
        .iOS(.v18),
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "MyMeBotCore",
            targets: ["MyMeBotCore"]
        ),
        .library(
            name: "MyMeBotInference",
            targets: ["MyMeBotInference"]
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
            name: "MyMeBotCore",
            path: "Sources/MyMeBotCore"
        ),
        .target(
            name: "MyMeBotInference",
            dependencies: [
                "MyMeBotCore",
                .product(name: "Llama", package: "llama.swift")
            ],
            path: "Sources/MyMeBotInference",
            swiftSettings: [
                .interoperabilityMode(.Cxx)
            ]
        ),
        .testTarget(
            name: "MyMeBotCoreTests",
            dependencies: ["MyMeBotCore"],
            path: "Tests/MyMeBotCoreTests"
        )
    ]
)
