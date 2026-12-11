from pathlib import Path

# LocalDataStore：统计窗口改用 ReportScheduleRules（本地日历，含 DST/月末）
p = Path('ios/AiShouHu/Platform/Storage/LocalDataStore.swift')
t = p.read_text(encoding='utf-8')
old = """        let calendar = Calendar.current
        let yesterdayStart = calendar.startOfDay(for: now.addingTimeInterval(-24 * 60 * 60))
        guard let yesterdayEnd = calendar.date(byAdding: .day, value: 1, to: yesterdayStart) else {
            return nil
        }
        let from = Int64(yesterdayStart.timeIntervalSince1970)
        let to = Int64(yesterdayEnd.timeIntervalSince1970)
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let dateText = dateFormatter.string(from: yesterdayStart)
"""
new = """        let window = ReportScheduleRules.yesterdayWindow(now: now, calendar: Calendar.current)
        let from = window.startUnixSeconds
        let to = window.endUnixSeconds
        let dateText = window.dateText
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# Preferences key for day dedupe
p = Path('ios/AiShouHu/Platform/Preferences/PreferencesStore.swift')
t = p.read_text(encoding='utf-8')
old = """    static let lastReportText = ReportRules.cachedTextKey
    static let lastReportTime = ReportRules.cachedTimeKey
"""
new = """    static let lastReportText = ReportRules.cachedTextKey
    static let lastReportTime = ReportRules.cachedTimeKey
    /// 内部同日去重键（不改变 Android 的 last_report_text/time 语义）。
    static let lastReportGeneratedDay = "last_report_generated_day"
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

print('local data + prefs patched')
