// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SweepSpace",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "SweepSpace", targets: ["SweepSpace"]),
        .library(name: "SweepSpaceCore", targets: ["SweepSpaceCore"]),
    ],
    targets: [
        .target(
            name: "SweepSpaceCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "SweepSpace",
            dependencies: ["SweepSpaceCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "SweepSpaceTests",
            dependencies: ["SweepSpaceCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
