from pathlib import Path

p = Path('ios/AiShouHu/Platform/Report/ReportCoordinator.swift')
t = p.read_text(encoding='utf-8')

old = """    /// 手动生成：即使今日已生成也重新生成；不发送本地通知。
    func generateNow(now: Date = Date(), completion: ((String?) -> Void)? = nil) {
        generate(manual: true, now: now, completion: completion)
    }
"""
new = """    /// 手动生成：即使今日已生成也重新生成；不发送本地通知。
    func generateNow(now: Date = Date(), completion: ((String?) -> Void)? = nil) {
        generate(manual: true, now: now) { text, _ in
            completion?(text)
        }
    }
"""
assert old in t
t = t.replace(old, new, 1)

old = """        task.expirationHandler = {
            AppLog.report.error("report background task expired before completion")
            finish(false)
        }
        generate(manual: false, now: Date()) { text in
            finish(text != nil)
        }
"""
new = """        task.expirationHandler = {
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
"""
assert old in t
t = t.replace(old, new, 1)

old = """    private func generate(manual: Bool, now: Date, completion: ((String?) -> Void)?) {
        guard let localData = localData, let preferences = preferences else {
            completion?(nil)
            return
        }
        guard !generationInFlight else {
            lastMessage = "报告生成中，请稍候"
            completion?(nil)
            return
        }
        guard !localData.devices.isEmpty else {
            lastMessage = "暂无设备数据。"
            completion?(nil)
            return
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
            } else {
                self.lastMessage = "报告生成失败，请稍后重试"
            }
            completion?(text)
        }
    }
"""
new = """    private func generate(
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
"""
assert old in t
t = t.replace(old, new, 1)

p.write_text(t, encoding='utf-8', newline='\n')
print('report outcome patched')
