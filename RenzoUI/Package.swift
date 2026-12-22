// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "RenzoUI",
    platforms: [.iOS(.v27)],
    products: [.library(name: "RenzoUI", targets: ["RenzoUI"])],
    dependencies: [.package(path: "../RenzoCore")],
    targets: [
        .target(name: "RenzoUI", dependencies: ["RenzoCore"]),
        .testTarget(name: "RenzoUITests", dependencies: ["RenzoUI"]),
    ]
)
