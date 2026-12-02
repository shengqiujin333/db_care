// swift-tools-version:5.7
import PackageDescription

/// Independent verification package for dengbei14/ios/local-data/v1.
/// It only depends on the delivered AiShouHuCore package by path and adds no
/// product sources; it is not part of the app build.
let package = Package(
    name: "IOSLocalDataIndependentChecks",
    platforms: [.macOS(.v11)],
    dependencies: [
        .package(path: "../../../ios/Packages/AiShouHuCore")
    ],
    targets: [
        .target(name: "IndependentChecks"),
        .testTarget(
            name: "IndependentChecksTests",
            dependencies: ["IndependentChecks", "AiShouHuCore"]
        )
    ]
)
