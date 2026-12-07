// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FanControl",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "FanControl", targets: ["FanControl"]),
        .executable(name: "FanControlHelper", targets: ["FanControlHelper"]),
        .executable(name: "fanctl", targets: ["fanctl"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1")
    ],
    targets: [
        .target(name: "CSMC", linkerSettings: [.linkedFramework("IOKit")]),
        .target(name: "FanKit", dependencies: ["CSMC"]),
        .executableTarget(
            name: "FanControl",
            dependencies: [
                "FanKit",
                .product(name: "Sparkle", package: "Sparkle"),
            ]),
        .executableTarget(name: "FanControlHelper", dependencies: ["FanKit"]),
        .executableTarget(name: "fanctl", dependencies: ["FanKit"]),
        .testTarget(name: "FanKitTests", dependencies: ["FanKit"]),
    ],
    swiftLanguageModes: [.v6]
)
