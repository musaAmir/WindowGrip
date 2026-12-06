// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "WindowGrip",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "WindowGrip", targets: ["WindowGrip"])],
    targets: [
        .executableTarget(name: "WindowGrip"),
        .testTarget(name: "WindowGripTests", dependencies: ["WindowGrip"])
    ]
)
