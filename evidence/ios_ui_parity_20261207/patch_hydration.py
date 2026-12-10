from pathlib import Path

# LocalDataStore: 启动时从 SQLite 恢复每设备最新读数（只用于展示，不产生新读数）。
p = Path('ios/AiShouHu/Platform/Storage/LocalDataStore.swift')
t = p.read_text(encoding='utf-8')
old = """    /// 生成昨日（本地 00:00–24:00）报告文本并写入缓存键；无设备返回 nil（保留既有缓存）。
"""
new = """    /// 从 SQLite 读取每设备最新一条读数，转换为展示模型；没有数据返回空。
    func latestReadingDisplays() -> [String: GatewayReadingDisplay] {
        guard let database = database else { return [:] }
        var result: [String: GatewayReadingDisplay] = [:]
        for (deviceId, reading) in database.latestReadings() {
            result[deviceId] = GatewayReadingDisplay(
                sensorId: deviceId,
                temperatureX10: Int((reading.temperature * 10).rounded()),
                humidityX10: Int((reading.humidity * 10).rounded()),
                receivedAtUnixSeconds: reading.time
            )
        }
        return result
    }

    /// 生成昨日（本地 00:00–24:00）报告文本并写入缓存键；无设备返回 nil（保留既有缓存）。
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# ReadingPipeline: hydrate 展示缓存
p = Path('ios/AiShouHu/Platform/Reading/ReadingPipeline.swift')
t = p.read_text(encoding='utf-8')
old = """    func discard(deviceId: String) {
        display.discard(sensorId: deviceId)
        readingsByDevice = display.allReadings()
    }
"""
new = """    /// 启动时用 SQLite 的最新读数填充展示缓存；只展示已入库真实读数，不触发报警/上传。
    func hydrate(latest: [String: GatewayReadingDisplay]) {
        for (deviceId, reading) in latest {
            display.upsert(
                sensorId: deviceId,
                temperatureX10: reading.temperatureX10,
                humidityX10: reading.humidityX10,
                receivedAtUnixSeconds: reading.receivedAtUnixSeconds
            )
        }
        readingsByDevice = display.allReadings()
    }

    func discard(deviceId: String) {
        display.discard(sensorId: deviceId)
        readingsByDevice = display.allReadings()
    }
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# AppState: 初始化后 hydrate
p = Path('ios/AiShouHu/App/AppState.swift')
t = p.read_text(encoding='utf-8')
old = """        self.readings = readings

        let alarms = AlarmController()
"""
new = """        self.readings = readings
        readings.hydrate(latest: localData.latestReadingDisplays())

        let alarms = AlarmController()
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# Detail: 默认范围在 onAppear 归一为 24h，避免初始化毫秒差导致超限。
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

# Report button label
p = Path('ios/AiShouHu/Features/Profile/ReportView.swift')
t = p.read_text(encoding='utf-8')
old = """                Button(generating ? "生成中…" : "重新生成") {
"""
new = """                Button(generating ? "生成中…" : (cachedText.isEmpty ? "生成报告" : "重新生成")) {
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# Home: 未配置网关时提供明确入口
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

print('hydration/detail/report/home patched')
