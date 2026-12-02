import Foundation

/// 读取触发来源。`periodic` 受 180 s 前台节拍约束，其余均为立即触发。
public enum GatewayReadTrigger: String, CaseIterable, Equatable {
    case periodic
    case foreground
    case gatewaySaved
    case gatewayCleared
    case guardStarted
    case manual

    public var isImmediate: Bool {
        return self != .periodic
    }
}

/// 前台读取节拍（对等 Android `READ_INTERVAL_MS = 180 s`）。
///
/// 纯逻辑、时间可注入，便于宿主测试：
/// - 前台每 180 s 一轮；进入前台/保存或清除网关/启动守护/手动刷新立即读取；
/// - 停止守护不影响读取（沿用 Android 现状）；
/// - 后台节拍由系统决定，不在此承诺固定间隔（调用方只在 active 时推进）。
public struct GatewayReadScheduler: Equatable {
    public static let foregroundIntervalSeconds: Int64 = 180

    public let intervalSeconds: Int64
    public private(set) var lastAttemptAt: Int64?

    public init(intervalSeconds: Int64 = GatewayReadScheduler.foregroundIntervalSeconds) {
        self.intervalSeconds = max(intervalSeconds, 0)
        self.lastAttemptAt = nil
    }

    /// 是否应该立刻发起一轮读取。
    public mutating func shouldRead(trigger: GatewayReadTrigger, now: Int64) -> Bool {
        if trigger.isImmediate {
            return true
        }
        guard let last = lastAttemptAt else { return true }
        return now - last >= intervalSeconds
    }

    /// 记录一轮读取开始时刻（无论成功/失败都推进节拍）。
    public mutating func markAttempt(now: Int64) {
        lastAttemptAt = now
    }

    /// 距离下一轮周期读取的剩余秒数；尚未读取时为 0。
    public func secondsUntilNextPeriodicRead(now: Int64) -> Int64 {
        guard let last = lastAttemptAt else { return 0 }
        return max(0, intervalSeconds - (now - last))
    }

    public mutating func reset() {
        lastAttemptAt = nil
    }
}
