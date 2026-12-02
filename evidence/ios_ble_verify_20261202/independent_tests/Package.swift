// swift-tools-version:5.7
import PackageDescription

/// Independent verification package for dengbei14/ios/ble-link/v1.
/// It only depends on the delivered AiShouHuCore by path; no product sources.
let package = Package(
    name: "IOSBleIndependentChecks",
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
