// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PatternKit",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "PatternKit", targets: ["PatternKit"]),
    ],
    targets: [
        .target(name: "PatternKit"),
        .testTarget(name: "PatternKitTests", dependencies: ["PatternKit"]),
    ]
)
