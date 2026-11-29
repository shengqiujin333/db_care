import Foundation

/// 单设备单日统计（昨日 00:00–24:00 本地时区）。
/// 无样本时不构造该结构，不用 0 填充伪造数据。
public struct DailyStats: Equatable {
    public let deviceId: String
    public let count: Int
    public let minTemperature: Double
    public let maxTemperature: Double
    public let averageTemperature: Double
    public let minHumidity: Double
    public let maxHumidity: Double
    public let averageHumidity: Double

    public init(
        deviceId: String,
        count: Int,
        minTemperature: Double,
        maxTemperature: Double,
        averageTemperature: Double,
        minHumidity: Double,
        maxHumidity: Double,
        averageHumidity: Double
    ) {
        self.deviceId = deviceId
        self.count = count
        self.minTemperature = minTemperature
        self.maxTemperature = maxTemperature
        self.averageTemperature = averageTemperature
        self.minHumidity = minHumidity
        self.maxHumidity = maxHumidity
        self.averageHumidity = averageHumidity
    }
}

/// 报告文案与缓存键（与 Android 同名，不在实现里改名）。
public enum ReportRules {
    public static let title = "爱守护 - 早起报告"
    public static let noDeviceText = "暂无设备数据。"
    public static let noDataText = "昨日无上报"
    public static let defaultReportTime = "07:00"
    public static let cachedTextKey = "last_report_text"
    public static let cachedTimeKey = "last_report_time"
}
