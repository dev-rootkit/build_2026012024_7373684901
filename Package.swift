// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "EXTREME",

    platforms: [
        .iOS(.v15),
        .macOS(.v12)
    ],

    products: [
        .library(
            name: "EXTREME",
            targets: ["EXTREME"]
        )
    ],

    targets: [
        .target(
            name: "EXTREME",
            path: "Sources/EXTREME"
        ),

        .testTarget(
            name: "EXTREMETests",
            dependencies: ["EXTREME"],
            path: "Tests/EXTREMETests"
        )
    ]
)
