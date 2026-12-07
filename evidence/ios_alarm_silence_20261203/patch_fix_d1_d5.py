from pathlib import Path

# ---------- D1 + D2: notification truthful result, audio fallback ----------
p = Path('ios/AiShouHu/Platform/Alarm/AlarmController.swift')
t = p.read_text(encoding='utf-8')

old = """    private var player: AVAudioPlayer?
    private var vibrationTimer: Timer?
    private var sessionConfigured = false
"""
new = """    private var player: AVAudioPlayer?
    private var fallbackSoundTimer: Timer?
    private var vibrationTimer: Timer?
    private var sessionConfigured = false
"""
assert old in t
t = t.replace(old, new, 1)

old = """        guard let url = Bundle.main.url(forResource: SystemAlarmSideEffectPort.soundResourceName, withExtension: "wav") else {
            AppLog.alarm.error("alarm.wav missing from bundle")
            return false
        }
"""
new = """        guard let url = Bundle.main.url(forResource: SystemAlarmSideEffectPort.soundResourceName, withExtension: "wav") else {
            // 资源缺失时降级为系统提示音并记录；仍返回是否成功启动。
            return startFallbackSystemSound()
        }
"""
assert old in t
t = t.replace(old, new, 1)

old = """    func stopAudio() {
        player?.stop()
        player = nil
        if sessionConfigured {
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
            sessionConfigured = false
        }
    }
"""
new = """    func stopAudio() {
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
"""
assert old in t
t = t.replace(old, new, 1)

old = """    /// 同设备重复报警使用同一 identifier（更新同一条）。
    /// 前台由 delegate 只展示横幅/列表，避免与 App 内循环音重复；后台按系统策略播放提示音。
    func postNotification(_ content: AlarmNotificationContent) -> Bool {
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
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                AppLog.alarm.error("alarm notification add failed code=\\((error as NSError).code)")
            }
        }
        return true
    }
"""
new = """    /// 同设备重复报警使用同一 identifier（更新同一条）。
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
                AppLog.alarm.error("alarm notification add failed code=\\((error as NSError).code)")
            }
            semaphore.signal()
        }
        if semaphore.wait(timeout: .now() + 1.0) == .timedOut {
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
        if semaphore.wait(timeout: .now() + 1.0) == .timedOut {
            AppLog.alarm.error("alarm notification settings timed out")
            return .notDetermined
        }
        return status
    }
"""
assert old in t
t = t.replace(old, new, 1)

# D3: notification open route callback
old = """    /// 任一次静音（含通知动作）后回调，用于清除卡片的报警消息/严重级别。
    var onSilenced: (() -> Void)?
"""
new = """    /// 任一次静音（含通知动作）后回调，用于清除卡片的报警消息/严重级别。
    var onSilenced: (() -> Void)?
    /// 点击通知（默认点击或“停止报警”）后回调，用于切回首页/卡片墙。
    var onNotificationOpened: (() -> Void)?
"""
assert old in t
t = t.replace(old, new, 1)

old = """    /// 点击通知（含“停止报警”动作）打开 App 并静音；不删除历史。
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        silence(.notificationAction)
        completionHandler()
    }
"""
new = """    /// 点击通知（含“停止报警”动作）打开 App、静音并切回首页/卡片墙；不删除历史。
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        silence(.notificationAction)
        onNotificationOpened?()
        completionHandler()
    }
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# ---------- D3: selected tab binding ----------
p = Path('ios/AiShouHu/App/MainTabView.swift')
t = p.read_text(encoding='utf-8')
old = """struct MainTabView: View {
    var body: some View {
        TabView {
            NavigationView {
                HomeView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
            .tabItem {
                Label("首页", systemImage: "house.fill")
            }

            NavigationView {
                SettingsView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
            .tabItem {
                Label("设定", systemImage: "slider.horizontal.3")
            }

            NavigationView {
                ProfileView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
            .tabItem {
                Label("我的", systemImage: "person.crop.circle")
            }
        }
        .accentColor(BrandPalette.primary)
    }
}
"""
new = """struct MainTabView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        TabView(selection: $appState.selectedTab) {
            NavigationView {
                HomeView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
            .tabItem {
                Label("首页", systemImage: "house.fill")
            }
            .tag(0)

            NavigationView {
                SettingsView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
            .tabItem {
                Label("设定", systemImage: "slider.horizontal.3")
            }
            .tag(1)

            NavigationView {
                ProfileView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
            .tabItem {
                Label("我的", systemImage: "person.crop.circle")
            }
            .tag(2)
        }
        .accentColor(BrandPalette.primary)
    }
}
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# AppState: selected tab + notification route
p = Path('ios/AiShouHu/App/AppState.swift')
t = p.read_text(encoding='utf-8')
old = """    @Published private(set) var isPrivacyAccepted: Bool
    @Published private(set) var privacyConsent: PrivacyConsentState
    @Published private(set) var permissions = PermissionSnapshot()
"""
new = """    @Published private(set) var isPrivacyAccepted: Bool
    @Published private(set) var privacyConsent: PrivacyConsentState
    @Published private(set) var permissions = PermissionSnapshot()
    /// 当前页签（0=首页/卡片墙，1=设定，2=我的）；通知点击时切回首页。
    @Published var selectedTab: Int = 0
"""
assert old in t
t = t.replace(old, new, 1)

old = """        alarms.onSilenced = { [weak readings] in
            readings?.clearCardAlarms()
        }
"""
new = """        alarms.onSilenced = { [weak readings] in
            readings?.clearCardAlarms()
        }
        alarms.onNotificationOpened = { [weak self] in
            self?.selectedTab = 0
        }
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# ---------- D4: silence before stopping guard ----------
p = Path('ios/AiShouHu/Features/Home/HomeView.swift')
t = p.read_text(encoding='utf-8')
old = """    private func toggleGuard() {
        if appState.localData.guardStatus.isRunning {
            appState.localData.stopGuard(now: now)
            guardNotice = nil
"""
new = """    private func toggleGuard() {
        if appState.localData.guardStatus.isRunning {
            // 先静音再关守护；静音失败只记录，不阻断守护状态切换。
            appState.alarms.silence(.stopButton)
            appState.localData.stopGuard(now: now)
            guardNotice = nil
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# ---------- D5: Kotlin roundToInt-compatible quantization ----------
p = Path('ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmEpisodeTracker.swift')
t = p.read_text(encoding='utf-8')
old = """    /// 非有限值返回 nil；其余按 ×10 四舍五入（支持负数与 0.1）。
    public static func quantizeX10(_ value: Double) -> Int? {
        guard value.isFinite else { return nil }
        let scaled = value * 10.0
        guard scaled <= Double(Int.max), scaled >= Double(Int.min) else { return nil }
        return Int(scaled.rounded())
    }
"""
new = """    /// 非有限值返回 nil；其余按 ×10 量化。
    /// 舍入与 Kotlin `roundToInt()` 对齐：0.5 向 +∞ 舍入（`floor(x + 0.5)`），
    /// 而不是 Swift 默认的“远离 0”。一位小数读数在两条实现下结果相同。
    public static func quantizeX10(_ value: Double) -> Int? {
        guard value.isFinite else { return nil }
        let scaled = value * 10.0
        guard scaled <= Double(Int.max), scaled >= Double(Int.min) else { return nil }
        return Int((scaled + 0.5).rounded(.down))
    }
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

print('D1-D5 patched')
