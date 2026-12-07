// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Fanwise",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Fanwise", targets: ["Fanwise"]),
        .executable(name: "FanwiseHelper", targets: ["FanwiseHelper"]),
        .executable(name: "fanctl", targets: ["fanctl"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1")
    ],
    targets: [
        .target(name: "CSMC", linkerSettings: [.linkedFramework("IOKit")]),
        .target(name: "FanKit", dependencies: ["CSMC"]),
        .executableTarget(
            name: "Fanwise",
            dependencies: [
                "FanKit",
                .product(name: "Sparkle", package: "Sparkle"),
            ]),
        .executableTarget(name: "FanwiseHelper", dependencies: ["FanKit"]),
        .executableTarget(name: "fanctl", dependencies: ["FanKit"]),
        .testTarget(name: "FanKitTests", dependencies: ["FanKit"]),
    ],
    swiftLanguageModes: [.v6]
)
