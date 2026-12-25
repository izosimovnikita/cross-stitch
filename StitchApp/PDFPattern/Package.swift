// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PDFPattern",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "PDFPattern", targets: ["PDFPattern"]),
    ],
    dependencies: [
        .package(path: "../PatternKit"),
    ],
    targets: [
        .target(name: "PDFPattern", dependencies: ["PatternKit"]),
        .testTarget(name: "PDFPatternTests", dependencies: ["PDFPattern"]),
    ]
)
