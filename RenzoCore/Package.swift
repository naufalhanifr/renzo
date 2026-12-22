// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "RenzoCore",
    platforms: [.iOS(.v27)],
    products: [.library(name: "RenzoCore", targets: ["RenzoCore"])],
    targets: [
        .target(name: "RenzoCore"),
        .testTarget(name: "RenzoCoreTests", dependencies: ["RenzoCore"]),
    ]
)
