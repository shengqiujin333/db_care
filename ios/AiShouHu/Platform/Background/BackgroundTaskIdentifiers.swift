import Foundation

/// BGTaskScheduler 标识。Info.plist 的 BGTaskSchedulerPermittedIdentifiers 使用
/// `$(PRODUCT_BUNDLE_IDENTIFIER).report.refresh` / `.processing`，这里用同一规则推导，
/// 避免修改 Bundle ID 后标识不一致。
enum BackgroundTaskIdentifiers {
    static let reportRefresh = "\(base).report.refresh"
    static let reportProcessing = "\(base).report.processing"

    private static var base: String {
        return Bundle.main.bundleIdentifier ?? "com.jinyuni.aishouhu"
    }

    /// 供 Info.plist/构建记录核对使用（默认 Bundle ID 下为
    /// com.jinyuni.aishouhu.report.refresh / com.jinyuni.aishouhu.report.processing）。
    static var all: [String] {
        return [reportRefresh, reportProcessing]
    }
}
