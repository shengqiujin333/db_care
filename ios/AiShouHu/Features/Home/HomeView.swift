import AiShouHuCore
import Combine
import SwiftUI
import UIKit

/// 首页：
/// - 守护状态与倒计时（`measure_state` + `finish_guard_time`，remaining=finish-now）；
/// - 链路状态；
/// - 权限降级提示；
/// - 设备卡片墙 / 空态（设备来自 `LocalDataStore`，删除后立即消失）；
/// - 未收到数据一律显示 `--`，不显示占位 0 ℃ / 0 %RH。
struct HomeView: View {
    @EnvironmentObject private var appState: AppState
    @State private var now = Date()
    @State private var guardNotice: String?

    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var devices: [DeviceEntry] {
        return appState.localData.devices
    }

    private var gatewayStatus: GatewayRuntimeStatus {
        return appState.gateway.status
    }

    var body: some View {
        ScrollView {
            VStack(spacing: BrandMetrics.spacingMD) {
                alarmBanner
                guardCard
                linkCard
                permissionNotices
                if devices.isEmpty {
                    emptyState
                } else {
                    ForEach(devices) { device in
                        NavigationLink(destination: DeviceDetailPlaceholderView(device: device, reading: readings[device.sensorId])) {
                            DeviceCardView(
                                name: device.name,
                                sensorId: device.sensorId,
                                reading: readings[device.sensorId],
                                alarm: appState.alarms.activeAlarms[device.sensorId],
                                alarmState: appState.readings.alarmStates[device.sensorId]
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                if !unknownReadings.isEmpty {
                    unknownReadingsSection
                }
            }
            .padding(.horizontal, BrandMetrics.spacingMD)
            .padding(.vertical, BrandMetrics.spacingSM)
        }
        .background(BrandPalette.surfaceVariant.opacity(0.35).edgesIgnoringSafeArea(.all))
        .navigationBarTitle("爱守护", displayMode: .inline)
        .onAppear {
            appState.refreshPermissions()
            appState.localData.refreshGuardStatus(now: now)
        }
        .onReceive(clock) { value in
            now = value
            // 到期/非法字符串会在这里落 stopped 并写回本地存储。
            appState.localData.refreshGuardStatus(now: value)
        }
    }

    /// 首页报警横幅：显示全部正在提醒的设备，提供统一“停止报警”入口。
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
                    ForEach(active, id: \.deviceId) { alarm in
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
        BrandCard {
            VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                HStack {
                    VStack(alignment: .leading, spacing: BrandMetrics.spacingXS) {
                        Text("守护")
                            .font(BrandFont.title)
                            .foregroundColor(BrandPalette.onSurface)
                        Text(guardSubtitle)
                            .font(BrandFont.caption)
                            .foregroundColor(BrandPalette.onSurfaceVariant)
                    }
                    Spacer()
                    Button(action: toggleGuard) {
                        Text(guardButtonTitle)
                            .font(BrandFont.body.weight(.semibold))
                            .padding(.horizontal, BrandMetrics.spacingMD)
                            .padding(.vertical, BrandMetrics.spacingSM)
                            .background(guardButtonColor)
                            .foregroundColor(BrandPalette.onPrimary)
                            .cornerRadius(8)
                    }
                }
                Text(guardDetail)
                    .font(BrandFont.caption)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                if let notice = appState.localData.storageNotice {
                    Text(notice)
                        .font(BrandFont.caption)
                        .foregroundColor(BrandPalette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var guardSubtitle: String {
        switch appState.localData.guardStatus {
        case .running(let seconds):
            return "守护中 · 剩余 " + GuardCountdown.displayText(remainingSeconds: seconds)
        case .expired(let overdue):
            return "已到期（超时 \(overdue) 秒）"
        case .invalidFinishTime:
            return "守护中 · 结束时间无法解析"
        case .stopped:
            return "未启动"
        }
    }

    private var guardButtonTitle: String {
        return appState.localData.guardStatus.isRunning ? "停止" : "启动"
    }

    private var guardButtonColor: Color {
        return appState.localData.guardStatus.isRunning ? BrandPalette.error : BrandPalette.primary
    }

    private var guardDetail: String {
        if let guardNotice = guardNotice {
            return guardNotice
        }
        if appState.localData.guardStatus.isRunning {
            return "结束时间由本地存储恢复；后台/锁屏不保证准点，回前台后按剩余时间重新判定。守护停止或到期会静音。"
        }
        return "启动后按「设定」里的守护时长写入结束时间，到期自动停止；报警只在守护中产生普通副作用，紧急报警不受限制。"
    }

    private func toggleGuard() {
        if appState.localData.guardStatus.isRunning {
            // 先静音再关守护；静音失败只记录，不阻断守护状态切换。
            appState.alarms.silence(.stopButton)
            appState.localData.stopGuard(now: now)
            guardNotice = nil
        } else if appState.localData.startGuard(now: now) {
            guardNotice = nil
            // 启动守护立即读一轮（不等 180 s 节拍）。
            appState.gateway.noteGuardStarted()
        } else {
            guardNotice = "守护时长无效：请在「设定」页填写 0 到 100 的数字。"
        }
    }

    private var linkCard: some View {
        BrandCard {
            VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                HStack {
                    Text("网关链路")
                        .font(BrandFont.title)
                        .foregroundColor(BrandPalette.onSurface)
                    Spacer()
                    Text(linkTitle)
                        .font(BrandFont.caption.weight(.semibold))
                        .foregroundColor(linkTint)
                }
                Text(linkDetail)
                    .font(BrandFont.caption)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                NavigationLink(destination: GatewaySettingsView()) {
                    Text("网关与上传设置")
                        .font(BrandFont.caption.weight(.semibold))
                        .foregroundColor(BrandPalette.primary)
                }
            }
        }
    }

    private var linkTitle: String {
        return gatewayStatus.state.displayTitle
    }

    private var linkTint: Color {
        switch gatewayStatus.state {
        case .dataOK:
            return BrandPalette.ok
        case .gatewayNoData, .gatewayNoDevice, .gatewayUnset, .connecting:
            return BrandPalette.onSurfaceVariant
        default:
            return BrandPalette.warning
        }
    }

    private var linkDetail: String {
        if appState.gateway.savedIdentifier == nil {
            return "尚未绑定蓝牙网关。蓝牙外设身份与网关编码分开保存，清除后不会回退默认地址。"
        }
        if let last = appState.gateway.lastReadAt {
            return gatewayStatus.detail + "（最近读取 " + timeText(last) + "）"
        }
        return gatewayStatus.detail
    }

    private func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }

    @ViewBuilder
    private var permissionNotices: some View {
        if appState.permissions.notificationDenied {
            InlineNotice(
                message: "通知权限未授予：报警与早起报告提醒可能无法显示。",
                actionTitle: "打开系统设置",
                action: openSystemSettings
            )
        }
        if appState.permissions.bluetoothDenied {
            InlineNotice(
                message: "蓝牙权限未授予：无法读取网关数据。",
                actionTitle: "打开系统设置",
                action: openSystemSettings
            )
        }
        if appState.permissions.bluetoothOff {
            InlineNotice(
                message: "蓝牙已关闭：请打开系统蓝牙后重试。",
                actionTitle: nil,
                action: nil
            )
        }
    }

    private var emptyState: some View {
        BrandCard {
            VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                Text("还没有传感器")
                    .font(BrandFont.title)
                    .foregroundColor(BrandPalette.onSurface)
                Text("已绑定的传感器会显示在这里。传感器按条件上报，可能长时间没有新数据。")
                    .font(BrandFont.body)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                NavigationLink(destination: SensorListView()) {
                    Text("去添加")
                        .font(BrandFont.body.weight(.semibold))
                        .padding(.horizontal, BrandMetrics.spacingMD)
                        .padding(.vertical, BrandMetrics.spacingSM)
                        .background(BrandPalette.primary)
                        .foregroundColor(BrandPalette.onPrimary)
                        .cornerRadius(8)
                }
            }
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }

    private var readings: [String: GatewayReadingDisplay] {
        return appState.readings.readingsByDevice
    }

    private var unknownReadings: [GatewayReadingDisplay] {
        return appState.readings.unknownReadings(boundSensorIds: devices.map { $0.sensorId })
    }

    /// 网关上报但未绑定的合法 ID：只做本地展示，不归因、不参与整批转发。
    private var unknownReadingsSection: some View {
        VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
            Text("未绑定设备（仅本地展示）")
                .font(BrandFont.title)
                .foregroundColor(BrandPalette.onSurface)
            Text("网关上报的合法 ID 不在绑定列表中：本地显示，但不参与整批转发，也不会归因到其他设备。")
                .font(BrandFont.caption)
                .foregroundColor(BrandPalette.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(unknownReadings) { reading in
                DeviceCardView(
                    name: reading.sensorId,
                    sensorId: reading.sensorId,
                    reading: reading,
                    alarm: appState.alarms.activeAlarms[reading.sensorId],
                    alarmState: appState.readings.alarmStates[reading.sensorId]
                )
            }
        }
    }
}

/// 接收时刻（本地时区 HH:mm:ss）。只描述“最近接收”，不据此推断在线/离线。
private func receivedAtText(_ unixSeconds: Int64) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "HH:mm:ss"
    return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(unixSeconds)))
}

/// 设备卡片：有读数时显示温度（一位小数）/湿度（整数）与最近接收时间；
/// 未收到时显示 `--`，不显示 0 值，也不推断“离线”。
struct DeviceCardView: View {
    let name: String
    let sensorId: String
    var reading: GatewayReadingDisplay?
    var alarm: ActiveAlarm?
    var alarmState: AlarmEvaluation?

    init(
        name: String,
        sensorId: String,
        reading: GatewayReadingDisplay? = nil,
        alarm: ActiveAlarm? = nil,
        alarmState: AlarmEvaluation? = nil
    ) {
        self.name = name
        self.sensorId = sensorId
        self.reading = reading
        self.alarm = alarm
        self.alarmState = alarmState
    }

    private var effectiveSeverity: AlarmSeverity {
        return alarm?.severity ?? alarmState?.severity ?? .normal
    }

    private var alarmMessage: String? {
        return alarm?.message ?? alarmState?.message
    }

    var body: some View {
        BrandCard {
            VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                HStack(alignment: .center) {
                    Text(name.isEmpty ? sensorId : name)
                        .font(BrandFont.title)
                        .foregroundColor(BrandPalette.onSurface)
                    Spacer()
                    SeverityChip(severity: effectiveSeverity, hasReading: reading != nil)
                }
                HStack(alignment: .bottom, spacing: BrandMetrics.spacingLG) {
                    metric(value: temperatureText, unit: "℃")
                    metric(value: humidityText, unit: "%RH")
                    Spacer()
                }
                if let message = alarmMessage, effectiveSeverity != .normal {
                    Text(message)
                        .font(BrandFont.caption.weight(.semibold))
                        .foregroundColor(effectiveSeverity == .alarm ? BrandPalette.error : BrandPalette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(captionText)
                    .font(BrandFont.caption)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var temperatureText: String {
        guard let reading = reading else { return "--" }
        return reading.temperatureText
    }

    private var humidityText: String {
        guard let reading = reading else { return "--" }
        return reading.humidityText
    }

    private var captionText: String {
        guard let reading = reading else {
            return "尚未收到读数 · 按条件上报，可能长时间无数据"
        }
        return "最近接收 " + receivedAtText(reading.receivedAtUnixSeconds) + " · 按条件上报，可能长时间无数据"
    }

    private func metric(value: String, unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(value)
                .font(BrandFont.headlineCard)
                .foregroundColor(BrandPalette.onSurface)
            Text(unit)
                .font(BrandFont.caption)
                .foregroundColor(BrandPalette.onSurfaceVariant)
        }
    }
}

/// 详情页在基线阶段只保证可达与明确的空态，不绘制伪造图表数据。
struct DeviceDetailPlaceholderView: View {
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

    var body: some View {
        ScrollView {
            VStack(spacing: BrandMetrics.spacingMD) {
                BrandCard {
                    VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                        Text("最新读数")
                            .font(BrandFont.title)
                            .foregroundColor(BrandPalette.onSurface)
                        if let reading = reading {
                            Text(reading.temperatureText + " ℃ · " + reading.humidityText + " %RH")
                            .font(BrandFont.headline)
                            .foregroundColor(BrandPalette.onSurface)
                            Text("最近接收 " + receivedAtText(reading.receivedAtUnixSeconds))
                                .font(BrandFont.caption)
                                .foregroundColor(BrandPalette.onSurfaceVariant)
                        } else {
                            Text("最新读数：--")
                                .font(BrandFont.headline)
                                .foregroundColor(BrandPalette.onSurface)
                            Text("尚未收到该设备的读数。")
                                .font(BrandFont.caption)
                                .foregroundColor(BrandPalette.onSurfaceVariant)
                        }
                    }
                }
                BrandCard {
                    VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                        Text("上报规则")
                            .font(BrandFont.title)
                            .foregroundColor(BrandPalette.onSurface)
                        Text("传感器每 3 分钟采样；升温 > 0.9 ℃ 且无光，或温度 > 35 ℃ 时经网关上报。按条件上报，可能长时间没有新数据。")
                            .font(BrandFont.body)
                            .foregroundColor(BrandPalette.onSurfaceVariant)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                BrandCard {
                    VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                        Text("报警记录")
                            .font(BrandFont.title)
                            .foregroundColor(BrandPalette.onSurface)
                        if let notice = appState.localData.storageNotice {
                            Text(notice)
                                .font(BrandFont.body)
                                .foregroundColor(BrandPalette.warning)
                        } else if alarmRecords.isEmpty {
                            Text("最近 24 小时无报警")
                                .font(BrandFont.body)
                                .foregroundColor(BrandPalette.onSurfaceVariant)
                        } else {
                            ForEach(alarmRecords, id: \.id) { record in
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
                    }
                }
            }
            .padding(BrandMetrics.spacingMD)
        }
        .background(BrandPalette.surfaceVariant.opacity(0.35).edgesIgnoringSafeArea(.all))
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
