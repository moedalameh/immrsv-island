// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Island",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Island", swiftSettings: [.swiftLanguageMode(.v5)])
    ]
)
