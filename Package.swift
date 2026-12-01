// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "reconnected",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "reconnected", targets: ["reconnected"])],
    targets: [
        .target(name: "ReconnectedCore"),
        .executableTarget(name: "reconnected", dependencies: ["ReconnectedCore"]),
        .testTarget(name: "ReconnectedCoreTests", dependencies: ["ReconnectedCore"])
    ]
)
