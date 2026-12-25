// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "AmmoniteCore",
    platforms: [.macOS("27.0")],
    products: [.library(name: "AmmoniteCore", targets: ["AmmoniteCore"])],
    targets: [
        .target(name: "AmmoniteCore"),
        .testTarget(name: "AmmoniteCoreTests", dependencies: ["AmmoniteCore"]),
    ]
)
