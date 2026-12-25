// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SagaDize",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "SagaDize", targets: ["SagaDize"]),
    ],
    dependencies: [
        .package(path: "../PatternKit"),
    ],
    targets: [
        .target(name: "SagaDize", dependencies: ["PatternKit"]),
        .testTarget(
            name: "SagaDizeTests",
            dependencies: ["SagaDize"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
