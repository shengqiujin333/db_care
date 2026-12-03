// swift-tools-version:5.7
import PackageDescription

/// Independent verification package for dengbei14/ios/mqtt-upload/v1.
/// Path-only dependency on the delivered AiShouHuCore; no product sources here.
let package = Package(
    name: "IOSCloudIndependentChecks",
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
