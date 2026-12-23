// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "RenzoCore",
    // macOS hanya supaya `swift test` jalan tanpa simulator; app tetap khusus iPhone.
    platforms: [.iOS(.v27), .macOS(.v27)],
    products: [.library(name: "RenzoCore", targets: ["RenzoCore"])],
    targets: [
        .target(name: "RenzoCore"),
        .testTarget(name: "RenzoCoreTests", dependencies: ["RenzoCore"], resources: [.copy("Fixtures")]),
    ]
)
