from pathlib import Path

p = Path('ios/AiShouHu/App/AppState.swift')
t = p.read_text(encoding='utf-8')
old = """        self.readings = readings

        alarms.onSilenced = { [weak readings] in
"""
new = """        self.readings = readings
        readings.hydrate(latest: localData.latestReadingDisplays())

        alarms.onSilenced = { [weak readings] in
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

p = Path('ios/AiShouHu/Features/Detail/DeviceDetailView.swift')
t = p.read_text(encoding='utf-8')
old = """        .onAppear {
            loadAlarms()
            queryRange()
        }
"""
new = """        .onAppear {
            startDate = endDate.addingTimeInterval(-24 * 60 * 60)
            loadAlarms()
            queryRange()
        }
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

p = Path('ios/AiShouHu/Features/Profile/ReportView.swift')
t = p.read_text(encoding='utf-8')
old = """                Button(generating ? "生成中…" : "重新生成") {
"""
new = """                Button(generating ? "生成中…" : (cachedText.isEmpty ? "生成报告" : "重新生成")) {
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

p = Path('ios/AiShouHu/Features/Home/HomeView.swift')
t = p.read_text(encoding='utf-8')
old = """                NavigationLink(destination: GatewaySettingsView()) {
                    Text("网关与上传设置")
                        .font(BrandFont.caption.weight(.semibold))
                        .foregroundColor(BrandPalette.primary)
                }
"""
new = """                NavigationLink(destination: GatewaySettingsView()) {
                    Text(appState.gateway.savedIdentifier == nil ? "去配置网关" : "网关与上传设置")
                        .font(BrandFont.caption.weight(.semibold))
                        .foregroundColor(BrandPalette.primary)
                }
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

print('remaining hydration patches applied')
