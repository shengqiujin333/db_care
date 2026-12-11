import Foundation

/// 报告统计窗口：昨日 00:00:00 至今日 00:00:00（调用方传入的本地时区 Calendar）。
public struct ReportWindow: Equatable {
    public let start: Date
    public let end: Date
    /// 昨日日期 `yyyy-MM-dd`（本地时区）。
    public let dateText: String

    public init(start: Date, end: Date, dateText: String) {
        self.start = start
        self.end = end
        self.dateText = dateText
    }

    public var startUnixSeconds: Int64 { return Int64(start.timeIntervalSince1970) }
    public var endUnixSeconds: Int64 { return Int64(end.timeIntervalSince1970) }
}

/// 报告时间/窗口的纯规则（便于宿主测试跨日、月末、时区与 07:00 调度）。
public enum ReportScheduleRules {
    public static let defaultReportTime = "07:00"
    public static let maxReportTimeMinutes = 24 * 60 - 1

    /// 昨日窗口。使用日历的 `startOfDay`/`date(byAdding:)`，避免 DST/月末用固定 86400 秒推导。
    public static func yesterdayWindow(now: Date, calendar: Calendar = .current) -> ReportWindow {
        let todayStart = calendar.startOfDay(for: now)
        let yesterdayStart = calendar.date(byAdding: .day, value: -1, to: todayStart) ?? todayStart
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return ReportWindow(
            start: yesterdayStart,
            end: todayStart,
            dateText: formatter.string(from: yesterdayStart)
        )
    }

    /// 本地日期键（用于同日去重）。
    public static func dayKey(now: Date, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: now)
    }

    /// 解析 `HH:mm`；非法/越界返回 nil。
    public static func parseReportTime(_ raw: String?) -> (hour: Int, minute: Int)? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let parts = raw.components(separatedBy: ":")
        guard parts.count == 2,
              let hour = Int(parts[0]), let minute = Int(parts[1]),
              hour >= 0, hour <= 23, minute >= 0, minute <= 59 else {
            return nil
        }
        return (hour, minute)
    }

    /// 下一次报告时刻：今日 HH:mm，若已过则明日 HH:mm。
    public static func nextReportDate(
        now: Date,
        reportTime: String?,
        calendar: Calendar = .current
    ) -> Date {
        let parsed = parseReportTime(reportTime) ?? parseReportTime(defaultReportTime)!
        var components = calendar.dateComponents([.year, .month, .day], from: now)
        components.hour = parsed.hour
        components.minute = parsed.minute
        components.second = 0
        components.nanosecond = 0
        let today = calendar.date(from: components) ?? now
        if today > now {
            return today
        }
        return calendar.date(byAdding: .day, value: 1, to: today) ?? today
    }

    /// 是否应在当前时刻补做：尚未生成过今日报告，且已到 report_time。
    public static func shouldCatchUp(
        now: Date,
        reportTime: String?,
        lastGeneratedDay: String?,
        calendar: Calendar = .current
    ) -> Bool {
        let today = dayKey(now: now, calendar: calendar)
        guard lastGeneratedDay != today else { return false }
        let parsed = parseReportTime(reportTime) ?? parseReportTime(defaultReportTime)!
        let current = calendar.dateComponents([.hour, .minute], from: now)
        let nowMinutes = (current.hour ?? 0) * 60 + (current.minute ?? 0)
        return nowMinutes >= parsed.hour * 60 + parsed.minute
    }
}
