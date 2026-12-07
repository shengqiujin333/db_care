// swift-tools-version:5.7
import PackageDescription

/// Independent verification package for dengbei14/ios/alarm-silence/v1.
/// Path-only dependency on the delivered AiShouHuCore; no product sources here.
let package = Package(
    name: "IOSAlarmIndependentChecks",
    platforms: [.macOS(.v11)],
    dependencies: [
        .package(path: "../../../ios/Packages/AiShouHuCore")
    ],
    targets: [
        .target(name: "IndependentAlarmChecks"),
        .testTarget(
            name: "IndependentAlarmChecksTests",
            dependencies: ["IndependentAlarmChecks", "AiShouHuCore"]
        )
    ]
)
