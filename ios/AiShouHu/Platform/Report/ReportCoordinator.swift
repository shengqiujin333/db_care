import AiShouHuCore
import BackgroundTasks
import Combine
import Foundation
import UserNotifications

/// 早起报告协调器：昨日统计窗口、缓存、07:00 调度、启动/回前台补做、本地通知。
///
/// 明确的非承诺：BGTaskScheduler 的实际触发由系统决定，不保证 07:00 准点、不保证必达；
/// 任务未运行时不写“已生成”。无设备时保留既有缓存/空态，不伪造空报告。
final class ReportCoordinator: ObservableObject {
    static let shared = ReportCoordinator()

    static let notificationIdentifier = "daily_report"

    @Published private(set) var cachedText: String = ""
    @Published private(set) var cachedTime: String = ""
    @Published private(set) var generating: Bool = false
    @Published private(set) var lastMessage: String?

    /// 报告通知被点击时由 AppState 接到“我的 → 报告”路由。
    var onOpenReport: (() -> Void)?

    private var localData: LocalDataStore?
    private var preferences: PreferencesStore?
    private var registered = false
    private var generationInFlight = false
    private var notificationCategoryRegistered = false

    private init() {}

    func configure(localData: LocalDataStore, preferences: PreferencesStore) {
        self.localData = localData
        self.preferences = preferences
        refreshCache()
        registerBackgroundTasks()
    }

    func refreshCache() {
        cachedText = preferences?.string(forKey: ReportRules.cachedTextKey) ?? ""
        cachedTime = preferences?.string(forKey: ReportRules.cachedTimeKey) ?? ""
    }

    /// App 前台/启动：刷新缓存，补做今日报告（已生成则跳过）。
    func onForeground(now: Date = Date()) {
        guard let preferences = preferences else { return }
        refreshCache()
        registerBackgroundTasks()
        scheduleNextBackgroundTask(now: now)
        let reportTime = preferences.string(forKey: ParameterDefaults.reportTimeKey)
        let lastDay = preferences.string(forKey: PreferencesKeys.lastReportGeneratedDay)
        guard ReportScheduleRules.shouldCatchUp(
            now: now,
            reportTime: reportTime,
            lastGeneratedDay: lastDay,
            calendar: Calendar.current
        ) else {
            return
        }
        generate(manual: false, now: now, completion: nil)
    }

    /// App 进入后台：注册下一次后台任务（有界；重复调用先取消旧请求）。
    func onBackground(now: Date = Date()) {
        scheduleNextBackgroundTask(now: now)
    }

    /// 手动生成：即使今日已生成也重新生成；不发送本地通知。
    func generateNow(now: Date = Date(), completion: ((String?) -> Void)? = nil) {
        generate(manual: true, now: now) { text, _ in
            completion?(text)
        }
    }

    // MARK: - BGTaskScheduler

    /// 必须在 App 启动完成前调用；重复调用幂等。模拟器无 BGTaskScheduler，明确跳过。
    func registerBackgroundTasks() {
        guard !registered else { return }
        #if targetEnvironment(simulator)
        AppLog.report.info("BGTaskScheduler skipped on simulator; manual report generation remains available")
        registered = true
        return
        #else
        let refreshOK = BGTaskScheduler.shared.register(
            forTaskWithIdentifier: BackgroundTaskIdentifiers.reportRefresh,
            using: nil
        ) { [weak self] task in
            self?.handle(task: task)
        }
        let processingOK = BGTaskScheduler.shared.register(
            forTaskWithIdentifier: BackgroundTaskIdentifiers.reportProcessing,
            using: nil
        ) { [weak self] task in
            self?.handle(task: task)
        }
        registered = true
        if !refreshOK || !processingOK {
            AppLog.report.error("BGTaskScheduler registration partial refresh=\(refreshOK) processing=\(processingOK)")
        }
        #endif
    }

    /// 取消并重新提交下一次 refresh/processing；失败只记录，不伪造已调度。
    func scheduleNextBackgroundTask(now: Date = Date()) {
        #if targetEnvironment(simulator)
        return
        #else
        guard let preferences = preferences else { return }
        let reportTime = preferences.string(forKey: ParameterDefaults.reportTimeKey)
        let next = ReportScheduleRules.nextReportDate(
            now: now,
            reportTime: reportTime,
            calendar: Calendar.current
        )
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: BackgroundTaskIdentifiers.reportRefresh)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: BackgroundTaskIdentifiers.reportProcessing)

        let refresh = BGAppRefreshTaskRequest(identifier: BackgroundTaskIdentifiers.reportRefresh)
        refresh.earliestBeginDate = next
        do {
            try BGTaskScheduler.shared.submit(refresh)
            AppLog.report.info("scheduled report refresh earliest=\(next.timeIntervalSince1970, privacy: .public)")
        } catch {
            AppLog.report.error("report refresh scheduling failed: \(error.localizedDescription, privacy: .public)")
        }

        let processing = BGProcessingTaskRequest(identifier: BackgroundTaskIdentifiers.reportProcessing)
        processing.earliestBeginDate = next
        processing.requiresExternalPower = false
        processing.requiresNetworkConnectivity = false
        do {
            try BGTaskScheduler.shared.submit(processing)
        } catch {
            AppLog.report.error("report processing scheduling failed: \(error.localizedDescription, privacy: .public)")
        }
        #endif
    }

    /// 供设置/诊断取消已排定任务（不删除缓存与历史）。
    func cancelScheduledReports() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: BackgroundTaskIdentifiers.reportRefresh)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: BackgroundTaskIdentifiers.reportProcessing)
    }

    private func handle(task: BGTask) {
        scheduleNextBackgroundTask()
        var completed = false
        let finish: (Bool) -> Void = { success in
            guard !completed else { return }
            completed = true
            task.setTaskCompleted(success: success)
        }
        task.expirationHandler = {
            AppLog.report.error("report background task expired before completion")
            finish(false)
        }
        if localData?.devices.isEmpty ?? true {
            AppLog.report.info("report background task skipped: no devices")
            finish(true)
            return
        }
        generate(manual: false, now: Date()) { _, success in
            finish(success)
        }
    }

    // MARK: - 生成与通知

    private func generate(
        manual: Bool,
        now: Date,
        completion: ((String?, Bool) -> Void)?
    ) {
        guard let localData = localData, let preferences = preferences else {
            completion?(nil, false)
            return
        }
        guard !generationInFlight else {
            lastMessage = "报告生成中，请稍候"
            completion?(nil, false)
            return
        }
        guard !localData.devices.isEmpty else {
            lastMessage = "暂无设备数据。"
            completion?(nil, true)
            return
        }
        if !manual {
            let today = ReportScheduleRules.dayKey(now: now, calendar: Calendar.current)
            if preferences.string(forKey: PreferencesKeys.lastReportGeneratedDay) == today {
                AppLog.report.info("report already generated today; skip")
                completion?(nil, true)
                return
            }
        }
        generationInFlight = true
        generating = true
        DispatchQueue.main.async {
            let text = localData.generateAndCacheDailyReport(now: now)
            self.generationInFlight = false
            self.generating = false
            if let text = text {
                self.cachedText = text
                self.cachedTime = preferences.string(forKey: ReportRules.cachedTimeKey) ?? ""
                preferences.setString(
                    ReportScheduleRules.dayKey(now: now, calendar: Calendar.current),
                    forKey: PreferencesKeys.lastReportGeneratedDay
                )
                self.lastMessage = manual ? "报告已生成" : "早起报告已生成"
                if !manual {
                    self.postNotificationIfUseful(text: text)
                }
                completion?(text, true)
            } else {
                self.lastMessage = "报告生成失败，请稍后重试"
                completion?(nil, false)
            }
        }
    }

    /// 无设备已在生成前跳过；无样本（0 条）也不发“空报告”通知，但保留缓存供页面查看。
    private func postNotificationIfUseful(text: String) {
        if sampleCount(in: text) == 0 {
            AppLog.report.info("report generated with 0 samples; notification skipped")
            return
        }
        let title = ReportRules.title
        let body = summaryLine(in: text)
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.userInfo = ["report": "1"]
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: ReportCoordinator.notificationIdentifier,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized
                    || settings.authorizationStatus == .provisional
                    || settings.authorizationStatus == .ephemeral else {
                AppLog.report.info("report notification skipped: authorization=\(settings.authorizationStatus.rawValue)")
                return
            }
            UNUserNotificationCenter.current().add(request) { error in
                if let error = error {
                    AppLog.report.error("report notification failed: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    private func summaryLine(in text: String) -> String {
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.contains("共上报") {
                return trimmed
            }
        }
        return "昨日报告已生成"
    }

    private func sampleCount(in text: String) -> Int {
        guard let range = text.range(of: "共上报 ") else { return 0 }
        let remainder = text[range.upperBound...]
        guard let end = remainder.range(of: " 条") else { return 0 }
        return Int(remainder[..<end.lowerBound]) ?? 0
    }

    /// 报告通知点击路由；不是报告通知时返回 false，交回报警通知处理。
    @discardableResult
    func handleNotificationResponse(_ response: UNNotificationResponse) -> Bool {
        let userInfo = response.notification.request.content.userInfo
        guard (userInfo["report"] as? String) == "1" else { return false }
        DispatchQueue.main.async { [weak self] in
            self?.onOpenReport?()
        }
        return true
    }
}
