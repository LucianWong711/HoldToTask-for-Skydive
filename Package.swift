// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "HoldToTask",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "HoldToTask", targets: ["HoldToTask"])
    ],
    targets: [
        .target(name: "RemoteCore"),
        .executableTarget(name: "HoldToTask", dependencies: ["RemoteCore"]),
        .testTarget(name: "RemoteCoreTests", dependencies: ["RemoteCore"])
    ]
)
