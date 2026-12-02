import Foundation

/// 报警严重度（与 Android Severity 对等）。
public enum AlarmSeverity: String, CaseIterable {
    case normal = "NORMAL"
    case warning = "WARNING"
    case alarm = "ALARM"
}

/// 判定结果。文案与优先级是产品兼容面，不得改写。
public enum AlarmOutcome: String, CaseIterable {
    case notConfigured = "NOT_CONFIGURED"
    case none = "NONE"
    case drop = "DROP"
    case threshold = "THRESHOLD"
    case emergency = "EMERGENCY"

    public var severity: AlarmSeverity {
        switch self {
        case .notConfigured, .none:
            return .normal
        case .drop, .threshold:
            return .warning
        case .emergency:
            return .alarm
        }
    }

    public var message: String {
        switch self {
        case .notConfigured:
            return "未设置报警"
        case .none:
            return "无报警"
        case .drop:
            return "温度湿度下降报警"
        case .threshold:
            return "温湿度超限报警"
        case .emergency:
            return "紧急报警，温度超过65度，谨防火灾"
        }
    }

    /// 只有 WARNING/ALARM 才写 alarm_events；NORMAL 不落库。
    public var writesAlarmEvent: Bool {
        switch self {
        case .drop, .threshold, .emergency:
            return true
        case .notConfigured, .none:
            return false
        }
    }

    /// 数据库/Android 兼容的 alarm_events.type 取值。
    public var eventType: String? {
        switch self {
        case .drop:
            return "drop"
        case .threshold:
            return "threshold"
        case .emergency:
            return "emergency"
        case .notConfigured, .none:
            return nil
        }
    }
}

/// 判定常量（设计 alarm_evaluator / alarm_episode_tracker）。
public enum AlarmRules {
    /// 严格大于该值才触发紧急报警：65.0 不触发，65.1 触发。
    public static let emergencyTemperatureCelsius = 65.0

    /// 下降判定窗口（分钟）。
    public static let dropWindowMinutes = [5, 10, 15]

    /// 下降窗口基线的容差（分钟）：查询区间为 [now - W - 30min, now - W]。
    public static let baselineSlackMinutes = 30

    /// 普通报警 episode 的最小间隔（秒）。
    public static let episodeFloorSeconds = 900

    /// 普通报警 episode 状态过期时间（秒）。
    public static let episodeExpirySeconds = 86_400

    /// 下降判定的基线查询区间：`[now - W - 30min, now - W]`。
    /// W 为判定窗口分钟数（设计 `alarm_evaluator`，例如 5/10/15 分钟）。
    /// `windowMinutes <= 0` 返回 nil，调用方按“无基准”处理，不得兜底成 0 值样本。
    public static func baselineWindow(now: Int64, windowMinutes: Int) -> (from: Int64, to: Int64)? {
        guard windowMinutes > 0 else { return nil }
        let windowSeconds = Int64(windowMinutes) * 60
        let slackSeconds = Int64(baselineSlackMinutes) * 60
        let to = now - windowSeconds
        let from = to - slackSeconds
        return (from: from, to: to)
    }
}
