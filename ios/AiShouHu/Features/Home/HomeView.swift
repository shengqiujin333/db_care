import AiShouHuCore
import SwiftUI
import UIKit

/// 首页（基线壳）：
/// - 守护状态与入口（守护计时/报警副作用由后续增量接入，此处不伪造运行状态）；
/// - 链路状态；
/// - 权限降级提示；
/// - 设备卡片墙 / 空态（空态可导航到传感器列表）；
/// - 未收到数据一律显示 `--`，不显示占位 0 ℃ / 0 %RH。
struct HomeView: View {
    @EnvironmentObject private var appState: AppState

    private var devices: [PreferencesStore.DeviceSummary] {
        return appState.preferences.devices()
    }

    private var gatewayConfigured: Bool {
        let code = appState.preferences.string(forKey: PreferencesKeys.gatewayPlatformCode) ?? ""
        return !code.isEmpty
    }

    private var gatewayBound: Bool {
        let identifier = appState.preferences.string(forKey: PreferencesKeys.gatewayPeripheralIdentifier) ?? ""
        return !identifier.isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(spacing: BrandMetrics.spacingMD) {
                guardCard
                linkCard
                permissionNotices
                if devices.isEmpty {
                    emptyState
                } else {
                    ForEach(devices) { device in
                        NavigationLink(destination: DeviceDetailPlaceholderView(device: device)) {
                            DeviceCardView(name: device.name, sensorId: device.sensorId)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
            .padding(.horizontal, BrandMetrics.spacingMD)
            .padding(.vertical, BrandMetrics.spacingSM)
        }
        .background(BrandPalette.surfaceVariant.opacity(0.35).edgesIgnoringSafeArea(.all))
        .navigationBarTitle("爱守护", displayMode: .inline)
        .onAppear {
            appState.refreshPermissions()
        }
    }

    private var guardCard: some View {
        BrandCard {
            VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                HStack {
                    VStack(alignment: .leading, spacing: BrandMetrics.spacingXS) {
                        Text("守护")
                            .font(BrandFont.title)
                            .foregroundColor(BrandPalette.onSurface)
                        Text("未启动")
                            .font(BrandFont.caption)
                            .foregroundColor(BrandPalette.onSurfaceVariant)
                    }
                    Spacer()
                    Text("启动")
                        .font(BrandFont.body.weight(.semibold))
                        .padding(.horizontal, BrandMetrics.spacingMD)
                        .padding(.vertical, BrandMetrics.spacingSM)
                        .background(BrandPalette.surfaceVariant)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                        .cornerRadius(8)
                }
                Text("工程基线：守护计时、报警与静音流程将在后续增量接入，此按钮暂不改变状态。")
                    .font(BrandFont.caption)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
        if !gatewayConfigured { return GatewayLinkState.gatewayUnset.rawValue }
        if !gatewayBound { return "未绑定设备" }
        return GatewayLinkState.gatewayNoData.rawValue
    }

    private var linkTint: Color {
        if !gatewayConfigured || !gatewayBound { return BrandPalette.warning }
        return BrandPalette.onSurfaceVariant
    }

    private var linkDetail: String {
        if !gatewayConfigured {
            return "尚未设置网关编码。收到网关快照前不会产生任何温湿度读数。"
        }
        if !gatewayBound {
            return "已设置网关编码，尚未选择蓝牙网关。iOS 使用系统外设标识连接，不使用 MAC 地址。"
        }
        return "最近一次读取状态会显示在这里；当前基线未接入 BLE 读取，状态不作为测量结果。"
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
}

/// 设备卡片。基线阶段没有读数，因此温度/湿度显示 `--`，chip 为“未收到”。
struct DeviceCardView: View {
    let name: String
    let sensorId: String

    var body: some View {
        BrandCard {
            VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                HStack(alignment: .center) {
                    Text(name.isEmpty ? sensorId : name)
                        .font(BrandFont.title)
                        .foregroundColor(BrandPalette.onSurface)
                    Spacer()
                    SeverityChip(severity: .normal, hasReading: false)
                }
                HStack(alignment: .bottom, spacing: BrandMetrics.spacingLG) {
                    metric(value: "--", unit: "℃")
                    metric(value: "--", unit: "%RH")
                    Spacer()
                }
                Text("尚未收到读数 · 按条件上报，可能长时间无数据")
                    .font(BrandFont.caption)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
            }
        }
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
    let device: PreferencesStore.DeviceSummary

    var body: some View {
        ScrollView {
            VStack(spacing: BrandMetrics.spacingMD) {
                BrandCard {
                    VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                        Text("最新读数")
                            .font(BrandFont.title)
                            .foregroundColor(BrandPalette.onSurface)
                        Text("最新读数：--")
                            .font(BrandFont.headline)
                            .foregroundColor(BrandPalette.onSurface)
                        Text("尚未收到该设备的读数。")
                            .font(BrandFont.caption)
                            .foregroundColor(BrandPalette.onSurfaceVariant)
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
                        Text("最近 24 小时无报警")
                            .font(BrandFont.body)
                            .foregroundColor(BrandPalette.onSurfaceVariant)
                    }
                }
            }
            .padding(BrandMetrics.spacingMD)
        }
        .background(BrandPalette.surfaceVariant.opacity(0.35).edgesIgnoringSafeArea(.all))
        .navigationBarTitle(device.displayName, displayMode: .inline)
    }
}
