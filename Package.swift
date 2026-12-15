// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "WindowGrip",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "WindowGrip", targets: ["WindowGrip"])],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.0")
    ],
    targets: [
        .executableTarget(
            name: "WindowGrip",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            // build.sh embeds Sparkle.framework in Contents/Frameworks.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "WindowGripTests", dependencies: ["WindowGrip"])
    ]
)
