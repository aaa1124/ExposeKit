// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "ExposeKit",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "ExposeKit", targets: ["ExposeKit"]),
        .library(name: "ExposeKitCore", targets: ["ExposeKitCore"]),
    ],
    targets: [
        .target(
            name: "ExposeKitCore",
            path: "Sources/ExposeKitCore"
        ),
        .executableTarget(
            name: "ExposeKit",
            dependencies: ["ExposeKitCore"],
            path: "Sources/ExposeKit"
        ),
        .testTarget(
            name: "ExposeKitCoreTests",
            dependencies: ["ExposeKitCore"],
            path: "Tests/ExposeKitCoreTests"
        ),
    ]
)
