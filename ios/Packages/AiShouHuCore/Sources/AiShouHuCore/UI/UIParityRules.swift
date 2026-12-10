import Foundation

/// UI 与表单的纯规则（便于宿主测试，不依赖 UIKit）。
public enum UIParityRules {
    public static let settingsInvalidMessage = "输入 0 到 100的整数或者一位小数."
    public static let detailRangeMessage = "时间范围必须在 24 小时以内"
    public static let alreadyLoggedInMessage = "您已经登录了，请勿再次登录"
    public static let loginCountExceededMessage = "您登录/退出次数太多，需要重新安装软件"
    public static let forgotPasswordMessage = "忘记或者修改密码，请用相同手机号重新注册"
    public static let supportEmail = "snack_yx@126.com"

    /// 设定页数值：0..100，最多两位小数（Android 的提示文案保留原文）。
    public static func isValidSettingsNumber(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        guard trimmed.range(of: "^[0-9]+(\\.[0-9]{1,2})?$", options: .regularExpression) != nil else {
            return false
        }
        guard let value = Double(trimmed), value.isFinite else { return false }
        return value >= 0 && value <= 100
    }

    /// 详情页时间范围：结束必须晚于开始，且跨度不超过 24 h；非法返回原文提示。
    public static func detailRangeError(start: Date, end: Date) -> String? {
        let interval = end.timeIntervalSince(start)
        guard interval > 0, interval <= 24 * 60 * 60 else {
            return detailRangeMessage
        }
        return nil
    }

    /// 手机号：`1[3-9]\d{9}`。
    public static func isValidPhone(_ text: String) -> Bool {
        return text.range(of: "^1[3-9][0-9]{9}$", options: .regularExpression) != nil
    }

    /// 6 位数字验证码。
    public static func isValidVerificationCode(_ text: String) -> Bool {
        return text.range(of: "^[0-9]{6}$", options: .regularExpression) != nil
    }

    /// 密码 6-16 位，允许 Android 同款字符集。
    public static func isValidPassword(_ text: String) -> Bool {
        guard text.count >= 6, text.count <= 16 else { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!@#$%^&*()_+,./<>?;':\"{}|[]\\-=`~")
        return text.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    /// 时间范围显示用：`MM-dd HH:mm`。
    public static func rangeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: date)
    }
}

/// 早起报告的纯文本生成（与 Android `ReportGenerator` 对齐）。
public struct ReportDeviceInput: Equatable {
    public let deviceId: String
    public let displayName: String
    public let stats: DailyStats?
    public let alarmTypes: [String]

    public init(deviceId: String, displayName: String, stats: DailyStats?, alarmTypes: [String]) {
        self.deviceId = deviceId
        self.displayName = displayName
        self.stats = stats
        self.alarmTypes = alarmTypes
    }
}

public enum DailyReportGenerator {
    public static let title = "爱守护 - 早起报告"
    public static let noDeviceText = "暂无设备数据。"
    public static let noDataText = "昨日无上报"

    /// - Parameter dateText: 昨日日期 `yyyy-MM-dd`（本地时区由调用方决定）。
    public static func generate(dateText: String, devices: [ReportDeviceInput]) -> String {
        let totalSamples = devices.reduce(0) { $0 + ($1.stats?.count ?? 0) }
        let totalAlarms = devices.reduce(0) { $0 + $1.alarmTypes.count }
        var lines: [String] = []
        lines.append(title)
        lines.append("")
        lines.append(
            "昨日(\(dateText))共上报 \(totalSamples) 条数据（按条件上报，条数非等间隔），触发 \(totalAlarms) 次报警。"
        )
        lines.append("")
        if devices.isEmpty {
            lines.append(noDeviceText)
            return lines.joined(separator: "\n") + "\n"
        }

        let sorted = devices.sorted { $0.deviceId < $1.deviceId }
        for device in sorted {
            let name = device.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            lines.append("【\(name.isEmpty ? device.deviceId : name)】")
            if let stats = device.stats {
                lines.append("  - 采样 \(stats.count) 条")
                lines.append(
                    "  - 温度:最低 \(fmt(stats.minTemperature))°C,最高 \(fmt(stats.maxTemperature))°C,平均 \(fmt(stats.averageTemperature))°C"
                )
                lines.append(
                    "  - 湿度:最低 \(fmt(stats.minHumidity))%,最高 \(fmt(stats.maxHumidity))%,平均 \(fmt(stats.averageHumidity))%"
                )
            } else {
                lines.append("  - " + noDataText)
            }
            if !device.alarmTypes.isEmpty {
                lines.append("  - 报警 \(device.alarmTypes.count) 次")
            }
            lines.append("")
        }

        var suggestions: [String] = []
        for device in sorted {
            let name = device.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            let display = name.isEmpty ? device.deviceId : name
            let emergency = device.alarmTypes.filter { $0 == "emergency" }.count
            let drop = device.alarmTypes.filter { $0 == "drop" }.count
            let threshold = device.alarmTypes.filter { $0 == "threshold" }.count
            if emergency > 0 {
                suggestions.append("[\(display)] 检测到 \(emergency) 次紧急报警(温度超 65°C),建议立即排查火源")
            }
            if drop >= 3 {
                suggestions.append("[\(display)] 温湿度下降报警 \(drop) 次,建议检查卧室通风和门窗密封")
            }
            if threshold >= 5 {
                suggestions.append("[\(display)] 温湿度超限报警 \(threshold) 次,建议检查是否需要调整报警阈值或环境")
            }
            if let stats = device.stats, stats.count < 24 {
                suggestions.append("[\(display)] 昨日上报 \(stats.count) 条；按条件上报且非等间隔，条数偏少不一定异常")
            }
        }
        if !suggestions.isEmpty {
            lines.append("建议:")
            for suggestion in suggestions {
                lines.append("  - " + suggestion)
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func fmt(_ value: Double) -> String {
        return String(format: "%.1f", value)
    }
}
