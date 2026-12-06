// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "EdgeGlide",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "EdgeGlide", targets: ["EdgeGlide"])],
    targets: [
        .executableTarget(name: "EdgeGlide"),
        .testTarget(name: "EdgeGlideTests", dependencies: ["EdgeGlide"])
    ]
)
