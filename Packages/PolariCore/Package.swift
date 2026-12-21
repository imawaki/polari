// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PolariCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "PolariCore", targets: ["PolariCore"])
    ],
    targets: [
        .target(name: "PolariCore"),
        .testTarget(
            name: "PolariCoreTests",
            dependencies: ["PolariCore"]
        )
    ]
)
