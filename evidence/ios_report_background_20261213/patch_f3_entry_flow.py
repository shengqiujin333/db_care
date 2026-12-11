from pathlib import Path

# F3: entry opens page; page shows cache/empty then generates if no cache.
p = Path('ios/AiShouHu/Features/Profile/ProfileView.swift')
t = p.read_text(encoding='utf-8')
t = t.replace('''    @State private var reportEntryGenerating = false
''', '', 1)
old = '''                Button(reportEntryGenerating ? "生成中…" : "查看今日报告") {
                    guard !reportEntryGenerating else { return }
                    reportEntryGenerating = true
                    appState.report.refreshCache()
                    // 先让界面渲染“生成中…/禁用”，再执行同步 SQLite 统计。
                    DispatchQueue.global().asyncAfter(deadline: .now() + 0.6) {
                        DispatchQueue.main.async {
                            appState.report.generateNow { _ in
                                reportEntryGenerating = false
                                appState.reportOpenRequested = true
                            }
                        }
                    }
                }
                .disabled(reportEntryGenerating)
'''
new = '''                Button("查看今日报告") {
                    // 打开报告页；页面先显示缓存/空态，若无缓存再显示生成进度并生成。
                    appState.report.refreshCache()
                    appState.reportOpenRequested = true
                }
'''
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

p = Path('ios/AiShouHu/Features/Profile/ReportView.swift')
t = p.read_text(encoding='utf-8')
old = '''        .onAppear {
            loadCache()
        }
'''
new = '''        .onAppear {
            loadCache()
            if cachedText.isEmpty {
                generate()
            }
        }
'''
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')
print('entry/page flow changed')
