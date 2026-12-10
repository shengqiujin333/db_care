from pathlib import Path

# ---------- LocalDataStore: report generation ----------
p = Path('ios/AiShouHu/Platform/Storage/LocalDataStore.swift')
t = p.read_text(encoding='utf-8')
old = """    /// 近 24 小时报警记录（详情页展示真实记录，不伪称“无报警”）。
    func recentAlarmRecords(deviceId: String, now: Date = Date()) -> [AlarmRecord] {
"""
new = """    /// 生成昨日（本地 00:00–24:00）报告文本并写入缓存键；无设备返回 nil（保留既有缓存）。
    /// 统计/报警都来自真实数据库；无样本设备不构造 0 值统计。
    @discardableResult
    func generateAndCacheDailyReport(now: Date = Date()) -> String? {
        guard let database = database, !devices.isEmpty else { return nil }
        let calendar = Calendar.current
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

        let inputs = devices.map { device -> ReportDeviceInput in
            let stats = database.dailyStats(deviceId: device.sensorId, dayStart: from, dayEnd: to)
            let types = database.alarmEvents(deviceId: device.sensorId, from: from, to: to).map { $0.type }
            return ReportDeviceInput(
                deviceId: device.sensorId,
                displayName: device.displayName,
                stats: stats,
                alarmTypes: types
            )
        }
        let text = DailyReportGenerator.generate(dateText: dateText, devices: inputs)
        let generatedFormatter = DateFormatter()
        generatedFormatter.locale = Locale(identifier: "en_US_POSIX")
        generatedFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        keyValue.setString(text, forKey: ReportRules.cachedTextKey)
        keyValue.setString(generatedFormatter.string(from: now), forKey: ReportRules.cachedTimeKey)
        return text
    }

    /// 近 24 小时报警记录（详情页展示真实记录，不伪称“无报警”）。
    func recentAlarmRecords(deviceId: String, now: Date = Date()) -> [AlarmRecord] {
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# ---------- ReportView ----------
p = Path('ios/AiShouHu/Features/Profile/ReportView.swift')
t = p.read_text(encoding='utf-8')
old = """/// 报告页（基线壳）：只显示已缓存报告；没有缓存时给出明确空态。
/// 生成、后台调度与通知由后续增量接入，这里不生成伪报告，也不写入缓存键。
struct ReportView: View {
    @EnvironmentObject private var appState: AppState

    private var cachedText: String {
        return appState.preferences.string(forKey: ReportRules.cachedTextKey) ?? ""
    }

    private var cachedTime: String {
        return appState.preferences.string(forKey: ReportRules.cachedTimeKey) ?? ""
    }
"""
new = """/// 报告页：展示缓存报告，支持手动重新生成；无设备时保留既有缓存/空态。
/// 后台定时与通知由后续增量接入；本页只使用真实数据库统计，不伪造 0 值。
struct ReportView: View {
    @EnvironmentObject private var appState: AppState

    @State private var generating = false
    @State private var message: String?
    @State private var cachedText = ""
    @State private var cachedTime = ""

    private func loadCache() {
        cachedText = appState.preferences.string(forKey: ReportRules.cachedTextKey) ?? ""
        cachedTime = appState.preferences.string(forKey: ReportRules.cachedTimeKey) ?? ""
    }
"""
assert old in t
t = t.replace(old, new, 1)

old = """                if cachedText.isEmpty {
                    BrandCard {
                        VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                            Text("暂无报告")
                                .font(BrandFont.title)
                                .foregroundColor(BrandPalette.onSurface)
                            Text("早起报告统计昨日 00:00–24:00 的温湿度与报警次数；生成与通知将在后续增量接入。")
                                .font(BrandFont.body)
                                .foregroundColor(BrandPalette.onSurfaceVariant)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } else {
                    BrandCard {
                        VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                            Text(ReportRules.title)
                                .font(BrandFont.title)
                                .foregroundColor(BrandPalette.onSurface)
                            if !cachedTime.isEmpty {
                                Text("生成时间：\\(cachedTime)")
                                    .font(BrandFont.caption)
                                    .foregroundColor(BrandPalette.onSurfaceVariant)
                            }
                            Text(cachedText)
                                .font(BrandFont.body)
                                .foregroundColor(BrandPalette.onSurface)
                        }
                    }
                }
"""
new = """                if cachedText.isEmpty {
                    BrandCard {
                        VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                            Text("暂无报告")
                                .font(BrandFont.title)
                                .foregroundColor(BrandPalette.onSurface)
                            Text("早起报告统计昨日 00:00–24:00 的温湿度与报警次数。点击下方按钮生成。")
                                .font(BrandFont.body)
                                .foregroundColor(BrandPalette.onSurfaceVariant)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } else {
                    BrandCard {
                        VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                            Text(ReportRules.title)
                                .font(BrandFont.title)
                                .foregroundColor(BrandPalette.onSurface)
                            if !cachedTime.isEmpty {
                                Text("生成时间：\\(cachedTime)")
                                    .font(BrandFont.caption)
                                    .foregroundColor(BrandPalette.onSurfaceVariant)
                            }
                            Text(cachedText)
                                .font(BrandFont.body)
                                .foregroundColor(BrandPalette.onSurface)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                Button(generating ? "生成中…" : "重新生成") {
                    generate()
                }
                .disabled(generating)
                if let message = message {
                    Text(message)
                        .font(BrandFont.caption)
                        .foregroundColor(BrandPalette.warning)
                }
"""
assert old in t
t = t.replace(old, new, 1)

old = """        .background(BrandPalette.surfaceVariant.opacity(0.35).edgesIgnoringSafeArea(.all))
        .navigationBarTitle("早起报告", displayMode: .inline)
    }
}
"""
new = """        .background(BrandPalette.surfaceVariant.opacity(0.35).edgesIgnoringSafeArea(.all))
        .navigationBarTitle("早起报告", displayMode: .inline)
        .onAppear {
            loadCache()
        }
    }

    private func generate() {
        guard !generating else { return }
        generating = true
        message = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let text = appState.localData.generateAndCacheDailyReport()
            DispatchQueue.main.async {
                generating = false
                if let text = text {
                    cachedText = text
                    cachedTime = appState.preferences.string(forKey: ReportRules.cachedTimeKey) ?? ""
                } else {
                    message = appState.localData.devices.isEmpty
                        ? "暂无设备数据。"
                        : "报告生成失败，请稍后重试"
                }
            }
        }
    }
}
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')
print('report patched')
