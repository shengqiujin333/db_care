import AiShouHuCore
import SwiftUI
import UIKit

/// 网关与上传设置：网关平台编码（MQTT/上传身份）、蓝牙外设、有界扫描、链路终态，
/// 以及 MQTT 连接状态与云上传待发/阻塞状态。上传 2xx 仅表示 HTTP 受理。
struct GatewaySettingsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var expandSearch = false
    @State private var gatewayCodeInput = ""
    @State private var identityMessage: String?

    private var gateway: GatewayCoordinator {
        return appState.gateway
    }

    private var gatewayCode: String {
        return appState.preferences.string(forKey: PreferencesKeys.gatewayPlatformCode) ?? ""
    }

    private var mqttStatus: MqttStatusSnapshot {
        return appState.mqtt.status
    }

    private var uploadSnapshot: UploadStatusSnapshot {
        return appState.upload.snapshot
    }

    var body: some View {
        List {
            Section(
                header: Text("网关身份").onTapGesture {
                    hideKeyboard()
                },
                footer: Text("网关编码用于 MQTT 用户名与 /upload_data.mac（12 位，与 Android 校验一致）；蓝牙连接只使用系统外设标识，不使用 MAC。")
            ) {
                TextField("网关编码（12 位）", text: $gatewayCodeInput)
                    .autocapitalization(.allCharacters)
                    .disableAutocorrection(true)
                HStack {
                    Button("保存网关编码") {
                        saveGatewayCode()
                    }
                    Spacer()
                    if !gatewayCode.isEmpty {
                        Text("当前：" + gatewayCode)
                            .font(BrandFont.caption)
                            .foregroundColor(BrandPalette.onSurfaceVariant)
                    }
                }
                if let identityMessage = identityMessage {
                    Text(identityMessage)
                        .font(BrandFont.caption)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                }
                if !gatewayCode.isEmpty {
                    Button("清除网关编码") {
                        appState.preferences.setString(nil, forKey: PreferencesKeys.gatewayPlatformCode)
                        gatewayCodeInput = ""
                        identityMessage = "已清除网关编码"
                        appState.refreshMqtt()
                    }
                    .foregroundColor(BrandPalette.error)
                }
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
                    .buttonStyle(BorderlessButtonStyle())
                    Spacer()
                    if gateway.scan.isScanning {
                        Button("停止") {
                            gateway.stopScan()
                        }
                        .buttonStyle(BorderlessButtonStyle())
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

            Section(
                header: Text("MQTT"),
                footer: Text("TLS 1.2 + 随包 CA；用户名/密码使用网关编码，日志不记录口令。连接状态区分未配置/连接中/已联网/断网/认证失败。")
            ) {
                statusRow(title: "状态", value: mqttStatus.displayTitle)
                Text(mqttStatus.detail)
                    .font(BrandFont.caption)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                if let connAck = mqttStatus.connAck {
                    statusRow(title: "CONNACK", value: connAck)
                }
                if let stage = mqttStatus.lastErrorStage {
                    statusRow(title: "失败阶段", value: stage)
                }
                if !gatewayCode.isEmpty {
                    Button("重新连接 MQTT") {
                        appState.refreshMqtt()
                    }
                    .foregroundColor(BrandPalette.primary)
                }
            }

            Section(
                header: Text("云上传"),
                footer: Text("门控：守护运行中且已注册手机号。2xx 仅表示 HTTP 受理，不代表服务端已持久化。")
            ) {
                statusRow(title: "待发条数", value: "\(uploadSnapshot.pendingCount)")
                statusRow(title: "最近结果", value: uploadSnapshot.displayStatus)
                if !uploadSnapshot.lastStatus.isEmpty {
                    statusRow(title: "最近 HTTP/状态", value: uploadSnapshot.lastStatus)
                }
                if let unavailable = appState.upload.unavailableReason {
                    Text(unavailable)
                        .font(BrandFont.caption)
                        .foregroundColor(BrandPalette.error)
                }
                if uploadSnapshot.isBlocked {
                    statusRow(title: "被拒时间", value: timeText(uploadSnapshot.blockedAt))
                    Button("重试上传") {
                        appState.upload.retry()
                    }
                    .foregroundColor(BrandPalette.primary)
                }
                statusRow(
                    title: "门控",
                    value: appState.localData.guardStatus.isRunning ? "守护中" : "守护未启动"
                )
            }

            if appState.permissions.bluetoothDenied || appState.permissions.bluetoothOff {
                Section {
                    InlineNotice(message: bluetoothNotice, actionTitle: nil, action: nil)
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationBarTitle("网关与上传设置", displayMode: .inline)
        .onAppear {
            gatewayCodeInput = gatewayCode
            appState.upload.refresh()
        }
        .onDisappear {
            // 页面销毁时停止扫描并释放回调（不自动连接）。
            appState.gateway.stopScan()
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }

    private func saveGatewayCode() {
        guard let code = GatewayIdentity.normalizeGatewayPlatformCode(gatewayCodeInput) else {
            identityMessage = "网关编码需要正好 12 位字符（与 Android 校验一致）"
            return
        }
        appState.preferences.setString(code, forKey: PreferencesKeys.gatewayPlatformCode)
        gatewayCodeInput = code
        identityMessage = "已保存网关编码"
        appState.refreshMqtt()
    }

    private func timeText(_ unixSeconds: Int64) -> String {
        guard unixSeconds > 0 else { return "-" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MM-dd HH:mm:ss"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(unixSeconds)))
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
