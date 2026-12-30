// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Multiview",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Multiview", targets: ["MultiviewApp"])
    ],
    targets: [
        .target(name: "MultiviewCore"),
        .executableTarget(name: "MultiviewApp", dependencies: ["MultiviewCore"]),
        .testTarget(name: "MultiviewCoreTests", dependencies: ["MultiviewCore"])
    ]
)
