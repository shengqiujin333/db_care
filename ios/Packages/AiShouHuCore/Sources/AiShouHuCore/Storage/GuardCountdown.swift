import Foundation

/// 守护状态编码。沿用 Android 的反向命名，键名与取值都不改：
/// `measure_state == "stopping"` 表示守护运行中，`"starting"` 表示已停止。
public enum GuardState: String, CaseIterable, Equatable {
    case stopped = "starting"
    case running = "stopping"

    /// 解析存储值：缺失或未知一律按已停止处理（与 Android `restoreGuardState` 的 else 分支一致）。
    public init(stored raw: String?) {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == GuardState.running.rawValue {
            self = .running
        } else {
            self = .stopped
        }
    }
}

/// 倒计时评估结果。`remainingSeconds` 是真实的 `finish - now` 秒数，不是分钟。
public enum GuardStatus: Equatable {
    case stopped
    case running(remainingSeconds: Int64)
    case expired(overdueSeconds: Int64)
    case invalidFinishTime(raw: String)

    public var isRunning: Bool {
        if case .running = self {
            return true
        }
        return false
    }
}

/// 守护状态转换结果（要写回偏好的 `measure_state` 与 `finish_guard_time`）。
public struct GuardTransition: Equatable {
    public let state: GuardState
    public let finishTime: String

    public init(state: GuardState, finishTime: String) {
        self.state = state
        self.finishTime = finishTime
    }
}

/// 守护倒计时计算与状态编码。
///
/// 与 Android 的差异（设计 IA-002 `guard_countdown.divergence`，缺陷 P-09）：
/// Android `HomeFragment.restoreGuardState` 把 `calculateMinutesDifference(...)` 的结果
/// 再 `* 3600000L`，把分钟当成小时，恢复后的倒计时被放大约 60 倍。iOS 在这里直接用
/// `finish - now` 的秒数，不做任何换算放大；本能力不修改 Android。
public enum GuardCountdown {
    public static let measureStateKey = "measure_state"
    public static let finishTimeKey = "finish_guard_time"
    public static let timeFormat = "yyyy-MM-dd HH:mm:ss"

    /// 与 Android `SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.getDefault())` 同一格式、
    /// 同一本地时区；iOS 固定 POSIX locale 以避免用户区域设置改变数字/分隔符。
    public static func formatter(timeZone: TimeZone = .current) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = timeFormat
        formatter.isLenient = false
        return formatter
    }

    public static func format(date: Date, timeZone: TimeZone = .current) -> String {
        return formatter(timeZone: timeZone).string(from: date)
    }

    /// 解析 `finish_guard_time`。空串、格式不符、非法日期返回 nil（调用方按异常处理）。
    ///
    /// 先用固定形状校验再交给 `DateFormatter`：Foundation 在 macOS 上会宽容地接受
    /// 分隔符差异（例如 `2026/12/02 22:00:00`）并对非法日期做进位，与 Android
    /// `SimpleDateFormat` 不一致。这里要求“规范化输出 == 输入”，两侧行为一致。
    public static func parse(_ raw: String, timeZone: TimeZone = .current) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, hasExpectedShape(trimmed) else { return nil }
        let formatter = self.formatter(timeZone: timeZone)
        guard let date = formatter.date(from: trimmed) else { return nil }
        guard formatter.string(from: date) == trimmed else { return nil }
        return date
    }

    /// `yyyy-MM-dd HH:mm:ss` 的形状校验（长度 19，固定分隔符位置，其余为 ASCII 数字）。
    private static func hasExpectedShape(_ text: String) -> Bool {
        let scalars = Array(text.unicodeScalars)
        guard scalars.count == 19 else { return false }
        for (index, scalar) in scalars.enumerated() {
            switch index {
            case 4, 7:
                if scalar != "-" { return false }
            case 10:
                if scalar != " " { return false }
            case 13, 16:
                if scalar != ":" { return false }
            default:
                if scalar.value < 0x30 || scalar.value > 0x39 { return false }
            }
        }
        return true
    }

    /// 启动守护时计算结束时刻。
    ///
    /// 小时可以带一位小数：与 Android `addHoursToCurrentTime` 一样按
    /// `小时整数部分` + `小数部分 * 60 分钟（截断）` 相加，跨日由日历自动进位。
    public static func finishDate(
        startingAt now: Date,
        hours: Double,
        timeZone: TimeZone = .current
    ) -> Date? {
        guard hours.isFinite, hours >= 0 else { return nil }
        let wholeHours = Int(hours)
        let minutes = Int((hours - Double(wholeHours)) * 60)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let hourAdded = calendar.date(byAdding: .hour, value: wholeHours, to: now) else {
            return nil
        }
        return calendar.date(byAdding: .minute, value: minutes, to: hourAdded)
    }

    /// 剩余秒数 = 结束时刻 - 当前时刻。**不做分钟→毫秒换算，不乘 60。**
    public static func remainingSeconds(finish: Date, now: Date) -> Int64 {
        let finishSeconds = Int64(finish.timeIntervalSince1970.rounded(.towardZero))
        let nowSeconds = Int64(now.timeIntervalSince1970.rounded(.towardZero))
        return finishSeconds - nowSeconds
    }

    /// 按存储值评估倒计时。
    ///
    /// - `measure_state` 非运行中 → `.stopped`（不读取 `finish_guard_time`）；
    /// - 运行中但结束时间缺失/非法 → `.invalidFinishTime`（调用方按“已停止”落库并记录）；
    /// - 到期/已过期 → `.expired`（含跨日结束时间：解析本身带完整日期）；
    /// - 其余 → `.running(remainingSeconds:)`。
    public static func status(
        storedMeasureState: String?,
        storedFinishTime: String?,
        now: Date,
        timeZone: TimeZone = .current
    ) -> GuardStatus {
        guard GuardState(stored: storedMeasureState) == .running else {
            return .stopped
        }
        guard
            let raw = storedFinishTime,
            let finish = parse(raw, timeZone: timeZone)
        else {
            return .invalidFinishTime(raw: storedFinishTime ?? "")
        }
        let remaining = remainingSeconds(finish: finish, now: now)
        if remaining <= 0 {
            return .expired(overdueSeconds: -remaining)
        }
        return .running(remainingSeconds: remaining)
    }

    // MARK: - 状态转换

    /// 启动：`measure_state=stopping`，`finish_guard_time=now+guardtime`。
    public static func startTransition(
        now: Date,
        hours: Double,
        timeZone: TimeZone = .current
    ) -> GuardTransition? {
        guard let finish = finishDate(startingAt: now, hours: hours, timeZone: timeZone) else {
            return nil
        }
        return GuardTransition(state: .running, finishTime: format(date: finish, timeZone: timeZone))
    }

    /// 停止（含到期与非法字符串兜底）：`measure_state=starting`，`finish_guard_time=now`。
    public static func stopTransition(now: Date, timeZone: TimeZone = .current) -> GuardTransition {
        return GuardTransition(state: .stopped, finishTime: format(date: now, timeZone: timeZone))
    }

    /// 倒计时展示：`HH:MM:SS`，负值按 0 处理（到期后由 `stopTransition` 落停止态）。
    public static func displayText(remainingSeconds: Int64) -> String {
        let total = remainingSeconds > 0 ? remainingSeconds : 0
        let hours = Int(total / 3600)
        let minutes = Int((total % 3600) / 60)
        let seconds = Int(total % 60)
        return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }
}
