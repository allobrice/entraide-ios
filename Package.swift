// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "EntraideCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "EntraideCore", targets: ["EntraideCore"]),
    ],
    targets: [
        .target(name: "EntraideCore"),
        .testTarget(name: "EntraideCoreTests", dependencies: ["EntraideCore"]),
    ]
)
