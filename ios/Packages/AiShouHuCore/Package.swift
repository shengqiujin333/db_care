// swift-tools-version:5.7
// AiShouHuCore：爱守护 iOS 的核心纯逻辑包。
// 约束：不依赖 UIKit / CoreBluetooth / CocoaMQTT，可在 macOS 上用 `swift test` 直接运行。
import PackageDescription

let package = Package(
    name: "AiShouHuCore",
    platforms: [
        .iOS(.v14),
        .macOS(.v11)
    ],
    products: [
        .library(name: "AiShouHuCore", targets: ["AiShouHuCore"])
    ],
    dependencies: [],
    targets: [
        .target(
            name: "AiShouHuCore",
            path: "Sources/AiShouHuCore"
        ),
        .testTarget(
            name: "AiShouHuCoreTests",
            dependencies: ["AiShouHuCore"],
            path: "Tests/AiShouHuCoreTests",
            resources: [.copy("Fixtures")]
        )
    ]
)
