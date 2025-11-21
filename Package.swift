// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Videoer",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Videoer", targets: ["Videoer"])
    ],
    targets: [
        .executableTarget(
            name: "Videoer",
            dependencies: [],
            path: "Sources/Videoer",
            resources: [
                .process("Resources")
            ]
        )
    ]
)
