from pathlib import Path

# 1) AppState 转发 alarms 变化
p = Path('ios/AiShouHu/App/AppState.swift')
t = p.read_text(encoding='utf-8')
old = """        mqtt.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
"""
new = """        mqtt.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        alarms.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8')

# 2) HomeView：报警横幅、卡片严重级别、详情页真实报警记录
p = Path('ios/AiShouHu/Features/Home/HomeView.swift')
t = p.read_text(encoding='utf-8')

old = """            VStack(spacing: BrandMetrics.spacingMD) {
                guardCard
                linkCard
"""
new = """            VStack(spacing: BrandMetrics.spacingMD) {
                alarmBanner
                guardCard
                linkCard
"""
assert old in t
t = t.replace(old, new, 1)

old = """                        NavigationLink(destination: DeviceDetailPlaceholderView(device: device, reading: readings[device.sensorId])) {
                            DeviceCardView(
                                name: device.name,
                                sensorId: device.sensorId,
                                reading: readings[device.sensorId]
                            )
                        }
"""
new = """                        NavigationLink(destination: DeviceDetailPlaceholderView(device: device, reading: readings[device.sensorId])) {
                            DeviceCardView(
                                name: device.name,
                                sensorId: device.sensorId,
                                reading: readings[device.sensorId],
                                alarm: appState.alarms.activeAlarms[device.sensorId]
                            )
                        }
"""
assert old in t
t = t.replace(old, new, 1)

# 插入报警横幅属性（guardCard 之前）
old = """    private var guardCard: some View {
"""
new = """    /// 首页报警横幅：显示全部正在提醒的设备，提供统一“停止报警”入口。
    @ViewBuilder
    private var alarmBanner: some View {
        let active = appState.alarms.activeAlarms.values.sorted { $0.deviceId < $1.deviceId }
        if !active.isEmpty {
            BrandCard {
                VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                    HStack {
                        Text("报警中")
                            .font(BrandFont.title)
                            .foregroundColor(BrandPalette.error)
                        Spacer()
                        Button(action: { appState.alarms.silence(.stopButton) }) {
                            Text("停止报警")
                                .font(BrandFont.body.weight(.semibold))
                                .padding(.horizontal, BrandMetrics.spacingMD)
                                .padding(.vertical, BrandMetrics.spacingSM)
                                .background(BrandPalette.error)
                                .foregroundColor(BrandPalette.onPrimary)
                                .cornerRadius(8)
                        }
                    }
                    ForEach(active, id: \\.deviceId) { alarm in
                        Text(alarmTitle(alarm))
                            .font(BrandFont.body)
                            .foregroundColor(BrandPalette.onSurface)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("停止后不会撤回已投递的通知，也不删除报警记录；后台/锁屏不保证循环音与震动。")
                        .font(BrandFont.caption)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func alarmTitle(_ alarm: ActiveAlarm) -> String {
        let name = appState.localData.deviceName(for: alarm.deviceId) ?? alarm.deviceId
        return "[" + name + "] " + alarm.message
    }

    private var guardCard: some View {
"""
assert old in t
t = t.replace(old, new, 1)

# 守护说明去掉“后续增量接入”旧文案
t = t.replace(
    "结束时间由本地存储恢复；后台/锁屏不保证准点，回前台后按剩余时间重新判定。读数、报警与静音由后续增量接入。",
    "结束时间由本地存储恢复；后台/锁屏不保证准点，回前台后按剩余时间重新判定。守护停止或到期会静音。",
    1,
)
t = t.replace(
    "启动后按「设定」里的守护时长写入结束时间，到期自动停止。读数、报警与静音由后续增量接入。",
    "启动后按「设定」里的守护时长写入结束时间，到期自动停止；报警只在守护中产生普通副作用，紧急报警不受限制。",
    1,
)

# DeviceCardView 增加报警参数与严重级别
old = """struct DeviceCardView: View {
    let name: String
    let sensorId: String
    var reading: GatewayReadingDisplay?

    init(name: String, sensorId: String, reading: GatewayReadingDisplay? = nil) {
        self.name = name
        self.sensorId = sensorId
        self.reading = reading
    }
"""
new = """struct DeviceCardView: View {
    let name: String
    let sensorId: String
    var reading: GatewayReadingDisplay?
    var alarm: ActiveAlarm?

    init(
        name: String,
        sensorId: String,
        reading: GatewayReadingDisplay? = nil,
        alarm: ActiveAlarm? = nil
    ) {
        self.name = name
        self.sensorId = sensorId
        self.reading = reading
        self.alarm = alarm
    }
"""
assert old in t
t = t.replace(old, new, 1)

old = """                    Spacer()
                    SeverityChip(severity: .normal, hasReading: reading != nil)
"""
new = """                    Spacer()
                    SeverityChip(severity: alarm?.severity ?? .normal, hasReading: reading != nil)
"""
assert old in t
t = t.replace(old, new, 1)

old = """                Text(captionText)
                    .font(BrandFont.caption)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
"""
new = """                if let alarm = alarm {
                    Text(alarm.message)
                        .font(BrandFont.caption.weight(.semibold))
                        .foregroundColor(BrandPalette.error)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(captionText)
                    .font(BrandFont.caption)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
"""
assert old in t
t = t.replace(old, new, 1)

# 详情页：真实 24h 报警记录
old = """struct DeviceDetailPlaceholderView: View {
    let device: DeviceEntry
    var reading: GatewayReadingDisplay?

    init(device: DeviceEntry, reading: GatewayReadingDisplay? = nil) {
        self.device = device
        self.reading = reading
    }
"""
new = """struct DeviceDetailPlaceholderView: View {
    @EnvironmentObject private var appState: AppState

    let device: DeviceEntry
    var reading: GatewayReadingDisplay?

    init(device: DeviceEntry, reading: GatewayReadingDisplay? = nil) {
        self.device = device
        self.reading = reading
    }

    private var alarmRecords: [AlarmRecord] {
        return appState.localData.recentAlarmRecords(deviceId: device.sensorId)
    }
"""
assert old in t
t = t.replace(old, new, 1)

old = """                        Text("最近 24 小时无报警")
                            .font(BrandFont.body)
                            .foregroundColor(BrandPalette.onSurfaceVariant)
"""
new = """                        if let notice = appState.localData.storageNotice {
                            Text(notice)
                                .font(BrandFont.body)
                                .foregroundColor(BrandPalette.warning)
                        } else if alarmRecords.isEmpty {
                            Text("最近 24 小时无报警")
                                .font(BrandFont.body)
                                .foregroundColor(BrandPalette.onSurfaceVariant)
                        } else {
                            ForEach(alarmRecords, id: \\.id) { record in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(record.message)
                                        .font(BrandFont.body)
                                        .foregroundColor(BrandPalette.onSurface)
                                    Text(alarmTypeText(record.type) + " · " + alarmTimeText(record.time))
                                        .font(BrandFont.caption)
                                        .foregroundColor(BrandPalette.onSurfaceVariant)
                                }
                            }
                        }
"""
assert old in t
t = t.replace(old, new, 1)

# 详情页辅助函数（放在结构体结束前）
old = """        .background(BrandPalette.surfaceVariant.opacity(0.35).edgesIgnoringSafeArea(.all))
        .navigationBarTitle(device.displayName, displayMode: .inline)
    }
}
"""
new = """        .background(BrandPalette.surfaceVariant.opacity(0.35).edgesIgnoringSafeArea(.all))
        .navigationBarTitle(device.displayName, displayMode: .inline)
    }

    private func alarmTypeText(_ type: String) -> String {
        switch type {
        case "drop": return "下降报警"
        case "threshold": return "超限报警"
        case "emergency": return "紧急报警"
        default: return type
        }
    }

    private func alarmTimeText(_ unixSeconds: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MM-dd HH:mm:ss"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(unixSeconds)))
    }
}
"""
assert old in t
t = t.replace(old, new, 1)

p.write_text(t, encoding='utf-8')
print('HomeView patched')
