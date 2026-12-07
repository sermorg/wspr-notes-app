// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WsprCore",
    platforms: [.iOS(.v18), .watchOS(.v11), .macOS(.v15)],
    products: [.library(name: "WsprCore", targets: ["WsprCore"])],
    targets: [
        .target(name: "WsprCore"),
        .testTarget(name: "WsprCoreTests", dependencies: ["WsprCore"])
    ]
)
