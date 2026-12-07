import Foundation

/// 静音入口来源（仅用于诊断，不改变语义）。
public enum AlarmSilenceReason: String, Equatable {
    case stopButton
    case guardStopped
    case countdownExpiry
    case userTap
    case notificationAction
}

/// 正在提醒的设备状态（用于横幅/卡片与“停止报警”按钮）。
public struct ActiveAlarm: Equatable {
    public let deviceId: String
    public let message: String
    public let severity: AlarmSeverity
    public let isEmergency: Bool
    public let startedAtMilliseconds: Int64

    public init(
        deviceId: String,
        message: String,
        severity: AlarmSeverity,
        isEmergency: Bool,
        startedAtMilliseconds: Int64
    ) {
        self.deviceId = deviceId
        self.message = message
        self.severity = severity
        self.isEmergency = isEmergency
        self.startedAtMilliseconds = startedAtMilliseconds
    }
}

/// 音频/震动/本地通知端口（App 层使用 AVAudioPlayer / AudioServices / UNUserNotificationCenter）。
public protocol AlarmSideEffectPort: AnyObject {
    @discardableResult func startAudio() -> Bool
    @discardableResult func startVibration() -> Bool
    func stopAudio()
    func stopVibration()
    @discardableResult func postNotification(_ content: AlarmNotificationContent) -> Bool
}

/// 报警副作用状态机 + 唯一静音入口。
///
/// - 紧急报警每次提醒且忽略普通报警开关；普通报警按开关决定响铃/震动；
/// - 只有至少一项副作用成功（通知已投递/音频启动/震动启动）才算 `fire` 成功，
///   调用方据此决定是否消费 episode；
/// - `silence(reason:)` 幂等：重复调用不会重复停音频，也不改变守护状态；
/// - 不撤回已投递通知（与 Android 一致）；不删除 alarm_events。
public final class AlarmSilenceController {
    public private(set) var activeAlarms: [String: ActiveAlarm] = [:]
    public private(set) var isRinging = false
    public private(set) var silenceCount = 0
    public private(set) var lastSilenceReason: AlarmSilenceReason?
    public private(set) var fireCount = 0
    public private(set) var fireFailureCount = 0

    private let port: AlarmSideEffectPort
    private let clock: () -> Int64
    private let log: (String) -> Void
    private let lock = NSRecursiveLock()

    public init(
        port: AlarmSideEffectPort,
        clock: @escaping () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) },
        log: @escaping (String) -> Void = { _ in }
    ) {
        self.port = port
        self.clock = clock
        self.log = log
    }

    /// 产生一次报警副作用。返回 true 表示至少一项成功（用于 episode 消费判定）。
    @discardableResult
    public func fire(
        deviceId: String,
        deviceName: String,
        evaluation: AlarmEvaluation,
        ringEnabled: Bool,
        vibrationEnabled: Bool,
        emergency: Bool
    ) -> Bool {
        lock.lock()
        defer { lock.unlock() }

        let content = AlarmNotificationContent(
            deviceId: deviceId,
            deviceName: deviceName,
            message: evaluation.message
        )
        let notified = port.postNotification(content)
        let audioStarted = (emergency || ringEnabled) && port.startAudio()
        let vibrationStarted = (emergency || vibrationEnabled) && port.startVibration()
        let anySideEffect = notified || audioStarted || vibrationStarted

        fireCount += 1
        if anySideEffect {
            activeAlarms[deviceId] = ActiveAlarm(
                deviceId: deviceId,
                message: evaluation.message,
                severity: evaluation.severity,
                isEmergency: emergency || evaluation.isEmergency,
                startedAtMilliseconds: clock()
            )
            // isRinging 只表示前台音频/震动正在循环；仅通知成功时仍保留卡片报警状态。
            isRinging = audioStarted || vibrationStarted
        } else {
            fireFailureCount += 1
        }
        log(
            "alarm fire dev=\(deviceId) emergency=\(emergency) notify=\(notified) " +
                "audio=\(audioStarted) vibration=\(vibrationStarted) success=\(anySideEffect)"
        )
        return anySideEffect
    }

    /// 统一静音：停止音频与震动、清空卡片报警状态；重复调用为无操作。
    /// 不撤回已投递通知、不改守护状态、不删除 alarm_events。
    @discardableResult
    public func silence(reason: AlarmSilenceReason) -> Bool {
        lock.lock()
        defer { lock.unlock() }

        guard isRinging || !activeAlarms.isEmpty else {
            log("alarm silence no-op reason=\(reason.rawValue)")
            return false
        }
        port.stopAudio()
        port.stopVibration()
        activeAlarms.removeAll()
        isRinging = false
        silenceCount += 1
        lastSilenceReason = reason
        log("alarm silenced reason=\(reason.rawValue)")
        return true
    }

    /// 设备删除时只移除卡片报警状态（若正在响铃且无其他设备，则一并静音）。
    public func discard(deviceId: String) {
        lock.lock()
        defer { lock.unlock() }
        activeAlarms.removeValue(forKey: deviceId)
        if activeAlarms.isEmpty && isRinging {
            port.stopAudio()
            port.stopVibration()
            isRinging = false
        }
    }

    /// 加锁读取当前状态（App 层镜像到 @Published 时使用，避免与读数线程并发读写字典）。
    public func snapshot() -> (activeAlarms: [String: ActiveAlarm], isRinging: Bool) {
        lock.lock()
        defer { lock.unlock() }
        return (activeAlarms, isRinging)
    }

    public func activeAlarm(deviceId: String) -> ActiveAlarm? {
        lock.lock()
        defer { lock.unlock() }
        return activeAlarms[deviceId]
    }
}
