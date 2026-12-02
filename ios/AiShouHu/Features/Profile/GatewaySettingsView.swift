import AiShouHuCore
import SwiftUI

/// 网关与上传设置：蓝牙外设身份（CBPeripheral.identifier）、有界扫描、链路终态与绑定写入结果。
/// 上传状态仍为后续增量；MQTT/上传的可用性不在此伪造。
struct GatewaySettingsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var expandSearch = false

    private var gateway: GatewayCoordinator {
        return appState.gateway
    }

    private var gatewayCode: String {
        return appState.preferences.string(forKey: PreferencesKeys.gatewayPlatformCode) ?? ""
    }

    var body: some View {
        List {
            Section(
                header: Text("网关身份"),
                footer: Text("蓝牙连接只使用系统外设标识（CBPeripheral.identifier），不使用 MAC；清除后不会回退任何默认地址。")
            ) {
                statusRow(title: "网关编码", value: gatewayCode.isEmpty ? "未设置" : gatewayCode)
                statusRow(title: "蓝牙外设", value: gateway.savedDisplay)
                if gateway.savedIdentifier != nil {
                    Button("清除网关身份") {
                        gateway.clear()
                    }
                    .foregroundColor(BrandPalette.error)
                }
            }

            Section(
                header: Text("蓝牙扫描"),
                footer: Text("扫描上限 10 秒；默认只按 FFE0 过滤，可切换为不过滤。扫描不会自动连接，保存后才连接读取。")
            ) {
                Toggle("扩大搜索（不过滤 FFE0）", isOn: $expandSearch)
                HStack {
                    Button(gateway.scan.isScanning ? "重新扫描" : "开始扫描") {
                        gateway.startScan(expandSearch: expandSearch)
                    }
                    Spacer()
                    if gateway.scan.isScanning {
                        Button("停止") {
                            gateway.stopScan()
                        }
                        .foregroundColor(BrandPalette.error)
                    }
                }
                Text(gateway.scan.message)
                    .font(BrandFont.caption)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                if let notice = gateway.capacityNotice {
                    Text(notice)
                        .font(BrandFont.caption)
                        .foregroundColor(BrandPalette.error)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if gateway.candidates.isEmpty {
                    if gateway.scan.isScanning {
                        Text("正在搜索…")
                            .font(BrandFont.caption)
                            .foregroundColor(BrandPalette.onSurfaceVariant)
                    }
                } else {
                    ForEach(gateway.candidates) { candidate in
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: BrandMetrics.spacingXS) {
                                Text(candidate.displayName)
                                    .font(BrandFont.body)
                                    .foregroundColor(BrandPalette.onSurface)
                                Text(
                                    "…" + candidate.identifierSuffix
                                        + (candidate.advertisesService ? " · 含 FFE0" : " · 未广播 FFE0")
                                )
                                .font(BrandFont.caption)
                                .foregroundColor(BrandPalette.onSurfaceVariant)
                                Text("RSSI \(candidate.rssi) dBm")
                                    .font(BrandFont.caption)
                                    .foregroundColor(BrandPalette.onSurfaceVariant)
                            }
                            Spacer()
                            Button("保存") {
                                gateway.save(candidate: candidate)
                            }
                        }
                    }
                }
            }

            Section(header: Text("链路状态")) {
                statusRow(title: "状态", value: gateway.status.state.displayTitle)
                Text(gateway.status.detail)
                    .font(BrandFont.caption)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                if let diagnostics = gateway.lastDiagnostics {
                    statusRow(
                        title: "最近读取",
                        value: "\(diagnostics.state) · \(diagnostics.returnedBytes) B · N=\(diagnostics.deviceCount)"
                    )
                    statusRow(title: "诊断", value: diagnostics.logLine)
                }
                statusRow(title: "绑定写入", value: gateway.lastBindWrite.summary)
                if gateway.savedIdentifier != nil {
                    Button("立即读取一次") {
                        gateway.trigger(.manual)
                    }
                    .foregroundColor(BrandPalette.primary)
                }
            }

            Section(header: Text("联网与上传")) {
                statusRow(title: "MQTT", value: gatewayCode.isEmpty ? "未配置" : "未连接")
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
        .onDisappear {
            // 页面销毁时停止扫描并释放回调（不自动连接）。
            appState.gateway.stopScan()
        }
    }

    private var bluetoothNotice: String {
        if appState.permissions.bluetoothDenied {
            return "蓝牙权限未授予：无法发现或连接网关。"
        }
        return "蓝牙已关闭：请打开系统蓝牙后重试。"
    }

    private func statusRow(title: String, value: String) -> some View {
        HStack(alignment: .top) {
            Text(title)
                .font(BrandFont.body)
                .foregroundColor(BrandPalette.onSurface)
            Spacer()
            Text(value)
                .font(BrandFont.body)
                .foregroundColor(BrandPalette.onSurfaceVariant)
                .multilineTextAlignment(.trailing)
        }
    }
}
