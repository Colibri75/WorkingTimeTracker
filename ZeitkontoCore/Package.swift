// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ZeitkontoCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "ZeitkontoCore", targets: ["ZeitkontoCore"]),
    ],
    targets: [
        .target(name: "ZeitkontoCore"),
        .testTarget(name: "ZeitkontoCoreTests", dependencies: ["ZeitkontoCore"]),
    ]
)
