from pathlib import Path

# F2: entry progress/disabled + delayed generation
p = Path('ios/AiShouHu/Features/Profile/ProfileView.swift')
t = p.read_text(encoding='utf-8')
old = """    @State private var showGatewayScanner = false
    @State private var showSensorScanner = false
"""
new = """    @State private var showGatewayScanner = false
    @State private var showSensorScanner = false
    @State private var reportEntryGenerating = false
"""
assert old in t
t = t.replace(old, new, 1)

old = """                Button(\"查看今日报告\") {
                    // 手动入口：先生成/刷新报告，再打开报告页。
                    appState.report.generateNow { _ in
                        appState.reportOpenRequested = true
                    }
                }
"""
new = """                Button(reportEntryGenerating ? \"生成中…\" : \"查看今日报告\") {
                    guard !reportEntryGenerating else { return }
                    reportEntryGenerating = true
                    appState.report.refreshCache()
                    // 先让界面渲染“生成中…/禁用”，再执行同步 SQLite 统计。
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        appState.report.generateNow { _ in
                            reportEntryGenerating = false
                            appState.reportOpenRequested = true
                        }
                    }
                }
                .disabled(reportEntryGenerating)
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# F3 title duplicate + F2 page progress
p = Path('ios/AiShouHu/Features/Profile/ReportView.swift')
t = p.read_text(encoding='utf-8')
old = """                    BrandCard {
                        VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                            Text(ReportRules.title)
                                .font(BrandFont.title)
                                .foregroundColor(BrandPalette.onSurface)
                            if !cachedTime.isEmpty {
"""
new = """                    BrandCard {
                        VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                            if !cachedTime.isEmpty {
"""
assert old in t
t = t.replace(old, new, 1)

old = """        generating = true
        message = nil
        appState.report.generateNow { text in
            generating = false
            if let text = text {
                cachedText = text
                cachedTime = appState.preferences.string(forKey: ReportRules.cachedTimeKey) ?? \"\"
            } else {
                message = appState.report.lastMessage
                    ?? (appState.localData.devices.isEmpty ? \"暂无设备数据。\" : \"报告生成失败，请稍后重试\")
            }
        }
"""
new = """        generating = true
        message = nil
        // 先让 SwiftUI 渲染“生成中…”并禁用按钮，再执行同步数据库统计。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            appState.report.generateNow { text in
                generating = false
                if let text = text {
                    cachedText = text
                    cachedTime = appState.preferences.string(forKey: ReportRules.cachedTimeKey) ?? \"\"
                } else {
                    message = appState.report.lastMessage
                        ?? (appState.localData.devices.isEmpty ? \"暂无设备数据。\" : \"报告生成失败，请稍后重试\")
                }
            }
        }
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

print('F2/F3 patched')
