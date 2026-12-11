import AiShouHuCore
import AVFoundation
import AudioToolbox
import Combine
import Foundation
import UserNotifications

/// 前台报警副作用：随包报警音循环 + 约 1.7 s 周期系统震动 + 本地通知。
/// 锁屏/后台/勿扰下不承诺必响；不声明 critical alert，也不撤回已投递通知。
final class SystemAlarmSideEffectPort: NSObject, AlarmSideEffectPort {
    private var player: AVAudioPlayer?
    private var fallbackSoundTimer: Timer?
    private var vibrationTimer: Timer?
    private var sessionConfigured = false

    /// 随包资源 `alarm.wav`（自生成，无版权依赖）。
    static let soundResourceName = "alarm"

    func startAudio() -> Bool {
        if let player = player, player.isPlaying {
            return true
        }
        guard let url = Bundle.main.url(forResource: SystemAlarmSideEffectPort.soundResourceName, withExtension: "wav") else {
            // 资源缺失时降级为系统提示音并记录；仍返回是否成功启动。
            return startFallbackSystemSound()
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.duckOthers])
            try session.setActive(true)
            sessionConfigured = true
            let player = try AVAudioPlayer(contentsOf: url)
            player.numberOfLoops = -1
            player.volume = 1.0
            guard player.prepareToPlay(), player.play() else {
                AppLog.alarm.error("alarm audio failed to start")
                return false
            }
            self.player = player
            return true
        } catch {
            AppLog.alarm.error("alarm audio session failed code=\((error as NSError).code)")
            return false
        }
    }

    func stopAudio() {
        player?.stop()
        player = nil
        fallbackSoundTimer?.invalidate()
        fallbackSoundTimer = nil
        if sessionConfigured {
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
            sessionConfigured = false
        }
    }

    /// 随包报警音不可用时的降级：系统提示音（1005）循环，直到静音。
    /// 系统提示音无法被程序停止，只能取消后续重放；返回 true 表示已启动降级音频。
    private func startFallbackSystemSound() -> Bool {
        guard fallbackSoundTimer == nil else { return true }
        AppLog.alarm.error("alarm.wav unavailable; degraded to system sound 1005")
        AudioServicesPlaySystemSound(1005)
        let timer = Timer(timeInterval: 1.2, repeats: true) { _ in
            AudioServicesPlaySystemSound(1005)
        }
        RunLoop.main.add(timer, forMode: .common)
        fallbackSoundTimer = timer
        return true
    }

    func startVibration() -> Bool {
        if vibrationTimer != nil {
            return true
        }
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        let timer = Timer(timeInterval: 1.7, repeats: true) { _ in
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        }
        RunLoop.main.add(timer, forMode: .common)
        vibrationTimer = timer
        return true
    }

    func stopVibration() {
        // 系统不提供“停止震动”API：取消计时器后不再有新的震动请求。
        vibrationTimer?.invalidate()
        vibrationTimer = nil
    }

    /// 同设备重复报警使用同一 identifier（更新同一条）。
    /// 前台由 delegate 只展示横幅/列表，避免与 App 内循环音重复；后台按系统策略播放提示音。
    ///
    /// 只有“通知权限允许且系统接受请求”才返回 true；权限被拒/状态未知/投递失败返回 false，
    /// 供 `AlarmSilenceController` 正确判断是否仍有其他副作用成功（避免谎报导致 episode 被消费）。
    func postNotification(_ content: AlarmNotificationContent) -> Bool {
        switch notificationAuthorizationStatus() {
        case .authorized, .provisional, .ephemeral:
            break
        case .denied:
            AppLog.alarm.error("alarm notification denied by permission; treated as failed")
            return false
        case .notDetermined:
            AppLog.alarm.error("alarm notification permission notDetermined; treated as failed")
            return false
        @unknown default:
            AppLog.alarm.error("alarm notification permission unknown; treated as failed")
            return false
        }

        let notification = UNMutableNotificationContent()
        notification.title = content.title
        notification.body = content.body
        notification.categoryIdentifier = content.categoryIdentifier
        notification.sound = .default
        let request = UNNotificationRequest(
            identifier: content.identifier,
            content: notification,
            trigger: nil
        )

        let semaphore = DispatchSemaphore(value: 0)
        var accepted = false
        UNUserNotificationCenter.current().add(request) { error in
            accepted = error == nil
            if let error = error {
                AppLog.alarm.error("alarm notification add failed code=\((error as NSError).code)")
            }
            semaphore.signal()
        }
        guard waitForCallback(semaphore) else {
            AppLog.alarm.error("alarm notification add timed out; treated as failed")
            return false
        }
        return accepted
    }

    /// 读取通知授权状态（有界等待；超时按失败处理，不假定成功）。
    private func notificationAuthorizationStatus() -> UNAuthorizationStatus {
        let semaphore = DispatchSemaphore(value: 0)
        var status: UNAuthorizationStatus = .notDetermined
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            status = settings.authorizationStatus
            semaphore.signal()
        }
        guard waitForCallback(semaphore) else {
            AppLog.alarm.error("alarm notification settings timed out")
            return .notDetermined
        }
        return status
    }

    /// 有界等待系统回调：主线程上运行 RunLoop，避免回调派发到主线程时死等。
    private func waitForCallback(_ semaphore: DispatchSemaphore, timeout: TimeInterval = 1.0) -> Bool {
        if Thread.isMainThread {
            let deadline = Date().addingTimeInterval(timeout)
            while Date() < deadline {
                if semaphore.wait(timeout: .now()) == .success { return true }
                RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.02))
            }
            return false
        }
        return semaphore.wait(timeout: .now() + timeout) == .success
    }
}

/// 报警控制器（App 层）：把 Core 的状态机接到系统音频/震动/通知，并镜像卡片报警状态。
/// 所有静音入口都走 `silence(_:)`。
final class AlarmController: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published private(set) var activeAlarms: [String: ActiveAlarm] = [:]
    @Published private(set) var isRinging = false

    /// 任一次静音（含通知动作）后回调，用于清除卡片的报警消息/严重级别。
    var onSilenced: (() -> Void)?
    /// 点击通知（默认点击或“停止报警”）后回调，用于切回首页/卡片墙。
    var onNotificationOpened: (() -> Void)?

    private let port = SystemAlarmSideEffectPort()
    private lazy var core = AlarmSilenceController(
        port: port,
        log: { message in AppLog.alarm.info("\(message, privacy: .public)") }
    )
    private var setupDone = false

    override init() {
        super.init()
        setupNotifications()
    }

    /// 注册通知类别与 delegate；必须在应用启动早期调用（AppState 初始化时）。
    func setupNotifications() {
        guard !setupDone else { return }
        setupDone = true
        let stop = UNNotificationAction(
            identifier: AlarmNotificationContent.stopActionIdentifier,
            title: "停止报警",
            options: [.foreground]
        )
        let category = UNNotificationCategory(
            identifier: AlarmNotificationContent.categoryIdentifier,
            actions: [stop],
            intentIdentifiers: [],
            options: []
        )
        let center = UNUserNotificationCenter.current()
        center.setNotificationCategories([category])
        center.delegate = self
    }

    /// 由读数管线调用；返回是否至少一项副作用成功（决定 episode 消费）。
    func fire(
        deviceId: String,
        deviceName: String,
        evaluation: AlarmEvaluation,
        parameters: AlarmParameters
    ) -> Bool {
        let success = core.fire(
            deviceId: deviceId,
            deviceName: deviceName,
            evaluation: evaluation,
            ringEnabled: parameters.ringEnabled,
            vibrationEnabled: parameters.vibrationEnabled,
            emergency: evaluation.isEmergency
        )
        publish()
        return success
    }

    /// 统一静音：停止按钮、守护停止、倒计时到期、任意界面点击、通知动作。
    func silence(_ reason: AlarmSilenceReason) {
        _ = core.silence(reason: reason)
        publish()
        onSilenced?()
    }

    func discard(deviceId: String) {
        core.discard(deviceId: deviceId)
        publish()
    }

    private func publish() {
        let snapshot = core.snapshot()
        let alarms = snapshot.activeAlarms
        let ringing = snapshot.isRinging
        if Thread.isMainThread {
            activeAlarms = alarms
            isRinging = ringing
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.activeAlarms = alarms
                self?.isRinging = ringing
            }
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// 前台只展示横幅/列表：声音与震动由 App 内循环负责，避免重复。
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if #available(iOS 14.0, *) {
            completionHandler([.banner, .list])
        } else {
            completionHandler([.alert])
        }
    }

    /// 点击通知（含“停止报警”动作）打开 App、静音并切回首页/卡片墙；不删除历史。
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if ReportCoordinator.shared.handleNotificationResponse(response) {
            completionHandler()
            return
        }
        silence(.notificationAction)
        onNotificationOpened?()
        completionHandler()
    }
}
