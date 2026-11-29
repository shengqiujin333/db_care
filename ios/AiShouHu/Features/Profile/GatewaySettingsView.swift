import SwiftUI

/// 网关与上传设置（基线壳）：显示当前配置与链路/上传状态，不提供未实现的保存动作。
/// 有界扫描、候选选择、0xA1 绑定与上传重试由后续增量接入。
struct GatewaySettingsView: View {
    @EnvironmentObject private var appState: AppState

    private var gatewayCode: String {
        return appState.preferences.string(forKey: PreferencesKeys.gatewayPlatformCode) ?? ""
    }

    private var peripheralIdentifier: String {
        return appState.preferences.string(forKey: PreferencesKeys.gatewayPeripheralIdentifier) ?? ""
    }

    private var peripheralName: String {
        return appState.preferences.string(forKey: PreferencesKeys.gatewayPeripheralName) ?? ""
    }

    var body: some View {
        List {
            Section(
                header: Text("网关身份"),
                footer: Text("网关编码用于 MQTT 与云端上传身份；蓝牙连接使用系统外设标识，两者不互相推导。")
            ) {
                statusRow(title: "网关编码", value: gatewayCode.isEmpty ? "未设置" : gatewayCode)
                statusRow(title: "蓝牙外设", value: peripheralSummary)
            }

            Section(header: Text("蓝牙扫描")) {
                Text("有界扫描（10 秒）、候选排序与保存将在后续增量接入；当前不会发起扫描。")
                    .font(BrandFont.body)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
            }

            Section(header: Text("联网与上传")) {
                statusRow(title: "MQTT", value: mqttStatus)
                statusRow(title: "待发条数", value: "0")
                statusRow(title: "最近结果", value: "尚无上传")
                Text("上传状态只描述 HTTP 受理结果；2xx 不等于服务端已持久化。")
                    .font(BrandFont.caption)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
            }

            if appState.permissions.bluetoothDenied || appState.permissions.bluetoothOff {
                Section {
                    InlineNotice(message: bluetoothNotice, actionTitle: nil, action: nil)
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationBarTitle("网关与上传设置", displayMode: .inline)
    }

    private var peripheralSummary: String {
        if !peripheralName.isEmpty {
            return peripheralName
        }
        guard !peripheralIdentifier.isEmpty else { return "未选择" }
        return "…" + peripheralIdentifier.suffix(4)
    }

    private var mqttStatus: String {
        if gatewayCode.isEmpty { return "未配置" }
        return "未连接"
    }

    private var bluetoothNotice: String {
        if appState.permissions.bluetoothDenied {
            return "蓝牙权限未授予：无法发现或连接网关。"
        }
        return "蓝牙已关闭：请打开系统蓝牙后重试。"
    }

    private func statusRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(BrandFont.body)
                .foregroundColor(BrandPalette.onSurface)
            Spacer()
            Text(value)
                .font(BrandFont.body)
                .foregroundColor(BrandPalette.onSurfaceVariant)
        }
    }
}
