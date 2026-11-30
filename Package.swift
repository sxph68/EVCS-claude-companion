// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "EVCS",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "EVCS", targets: ["EVCS"]),
    ],
    targets: [
        .target(name: "EVCSCore"),
        .executableTarget(name: "EVCS", dependencies: ["EVCSCore"]),
        .testTarget(name: "EVCSCoreTests", dependencies: ["EVCSCore"]),
    ]
)
