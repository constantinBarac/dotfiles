// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HerdrIsland",
    platforms: [.macOS(.v12)],
    products: [
        .library(name: "HerdrIslandCore", targets: ["HerdrIslandCore"]),
        .executable(name: "HerdrIsland", targets: ["HerdrIsland"])
    ],
    targets: [
        .target(name: "HerdrIslandCore"),
        .executableTarget(name: "HerdrIsland", dependencies: ["HerdrIslandCore"]),
        .testTarget(name: "HerdrIslandCoreTests", dependencies: ["HerdrIslandCore"])
    ]
)
