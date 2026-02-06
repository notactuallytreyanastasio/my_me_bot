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
        )
    ],
    targets: [
        .target(
            name: "MyMeBotCore",
            path: "Sources/MyMeBotCore"
        ),
        .testTarget(
            name: "MyMeBotCoreTests",
            dependencies: ["MyMeBotCore"],
            path: "Tests/MyMeBotCoreTests"
        )
    ]
)
