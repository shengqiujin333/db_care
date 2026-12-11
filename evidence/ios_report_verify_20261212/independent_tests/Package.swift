// swift-tools-version:5.7
import PackageDescription

/// Independent verification package for dengbei14/ios/report-background/v1.
/// Path-only dependency on the delivered AiShouHuCore; no product sources here.
let package = Package(
    name: "IndependentReportChecks",
    platforms: [.macOS(.v11)],
    dependencies: [
        .package(path: "../../../ios/Packages/AiShouHuCore")
    ],
    targets: [
        .testTarget(
            name: "IndependentReportChecksTests",
            dependencies: [.product(name: "AiShouHuCore", package: "AiShouHuCore")],
            path: "Tests/IndependentReportChecksTests"
        )
    ]
)
