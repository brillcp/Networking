// swift-tools-version: 6.0
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Networking",
    platforms: [.macOS(.v15),
                .iOS(.v18),
                .tvOS(.v18),
                .watchOS(.v11)],
    products: [
        .library(
            name: "Networking",
            targets: ["Networking"]),
    ],
    dependencies: [],
    targets: [
        .target(
            name: "Networking",
            dependencies: [],
            path: "Sources",
            sources: [
                "Extensions",
                "HTTP",
                "Logger",
                "Protocols",
                "Requests",
                "ServerConfig",
                "Service"
            ]
        ),
        .testTarget(
            name: "NetworkingTests",
            dependencies: ["Networking"]),
    ],
    swiftLanguageModes: [.v6]
)
