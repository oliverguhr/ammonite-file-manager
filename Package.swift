// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Ammonite",
    defaultLocalization: "en",
    platforms: [.macOS("27.0")],
    dependencies: [.package(path: "AmmoniteCore")],
    targets: [
        // scripts/build.sh turns the executable into Ammonite.app. The UI tests are part of the
        // target because they run inside the app; they are compiled into debug builds only.
        .executableTarget(
            name: "Ammonite",
            dependencies: ["AmmoniteCore"],
            path: "App",
            exclude: ["Info.plist", "Resources"],
            sources: ["Sources", "UITests"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
