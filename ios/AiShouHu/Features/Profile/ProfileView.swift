import AiShouHuCore
import SwiftUI

/// 我的：账户、网关编码/扫码、传感器注册/列表、报告、网关与上传设置、协议入口。
struct ProfileView: View {
    @EnvironmentObject private var appState: AppState

    @State private var gatewayInput = ""
    @State private var gatewayMessage: String?
    @State private var gatewayMessageIsError = false
    @State private var sensorIdInput = ""
    @State private var sensorNameInput = ""
    @State private var sensorMessage: String?
    @State private var sensorMessageIsError = false
    @State private var showGatewayScanner = false
    @State private var showSensorScanner = false

    private var phone: String {
        return appState.preferences.string(forKey: PreferencesKeys.registerPhone) ?? ""
    }

    private var gatewayCode: String {
        return appState.preferences.string(forKey: PreferencesKeys.gatewayPlatformCode) ?? ""
    }

    private var boundGateway: String {
        return appState.preferences.string(forKey: PreferencesKeys.gatewayPeripheralName) ?? ""
    }

    var body: some View {
        Form {
            Section(header: Text("账户")) {
                HStack {
                    Text("登录状态")
                    Spacer()
                    Text(phone.isEmpty ? "未登录" : "已登录 · 后 4 位 " + String(phone.suffix(4)))
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                }
                NavigationLink(destination: AccountView()) {
                    Text(phone.isEmpty ? "注册 / 登录" : "账户管理")
                }
            }

            Section(
                header: Text("网关编码"),
                footer: Text("输入网关机身 12 位编码；已登录时同时提交 /setmac，未登录仅保存本机并提示。")
            ) {
                TextField("请输入网关编码（12 位）", text: $gatewayInput)
                    .autocapitalization(.allCharacters)
                    .disableAutocorrection(true)
                HStack {
                    Button("保存") { saveGatewayCode() }
                        .buttonStyle(BorderlessButtonStyle())
                    Button("扫码") { showGatewayScanner = true }
                        .buttonStyle(BorderlessButtonStyle())
                    Spacer()
                    if !gatewayCode.isEmpty {
                        Text(gatewayCode)
                            .font(BrandFont.caption)
                            .foregroundColor(BrandPalette.onSurfaceVariant)
                    }
                }
                if !gatewayCode.isEmpty {
                    Button("清除网关编码") {
                        appState.preferences.setString(nil, forKey: PreferencesKeys.gatewayPlatformCode)
                        gatewayInput = ""
                        gatewayMessage = "已清除网关编码"
                        gatewayMessageIsError = false
                        appState.refreshMqtt()
                    }
                    .foregroundColor(BrandPalette.error)
                }
                if let message = gatewayMessage {
                    Text(message)
                        .font(BrandFont.caption)
                        .foregroundColor(gatewayMessageIsError ? BrandPalette.error : BrandPalette.ok)
                }
                HStack {
                    Text("蓝牙网关")
                    Spacer()
                    Text(boundGateway.isEmpty ? "未选择" : boundGateway)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                }
                HStack {
                    Text("MQTT")
                    Spacer()
                    Text(appState.mqtt.status.displayTitle)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                }
                NavigationLink(destination: GatewaySettingsView()) {
                    Text("网关与上传设置")
                }
            }

            Section(
                header: Text("注册传感器"),
                footer: Text("编码 8 位十六进制；别称中文 1-3 字或英文/数字 1-8 位；最多 \(DeviceBook.maximumDevices) 台。")
            ) {
                TextField("传感器编码（8 位 HEX）", text: $sensorIdInput)
                    .autocapitalization(.allCharacters)
                    .disableAutocorrection(true)
                TextField("传感器别称", text: $sensorNameInput)
                    .disableAutocorrection(true)
                HStack {
                    Button("注册") { registerSensor() }
                        .buttonStyle(BorderlessButtonStyle())
                    Button("扫码") { showSensorScanner = true }
                        .buttonStyle(BorderlessButtonStyle())
                }
                if let message = sensorMessage {
                    Text(message)
                        .font(BrandFont.caption)
                        .foregroundColor(sensorMessageIsError ? BrandPalette.error : BrandPalette.ok)
                }
                NavigationLink(destination: SensorListView()) {
                    Text("打开传感器列表")
                }
            }

            Section(header: Text("报告")) {
                Button("查看今日报告") {
                    // 手动入口：先生成/刷新报告，再打开报告页。
                    appState.report.generateNow { _ in
                        appState.reportOpenRequested = true
                    }
                }
            }

            Section(header: Text("关于")) {
                NavigationLink(destination: LegalDocumentView(document: .privacyPolicy)) {
                    Text("隐私协议")
                }
                NavigationLink(destination: LegalDocumentView(document: .termsOfService)) {
                    Text("服务条款")
                }
                HStack {
                    Text("疑问与反馈")
                    Spacer()
                    Text(UIParityRules.supportEmail)
                        .font(BrandFont.caption)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                }
                HStack {
                    Text("版本")
                    Spacer()
                    Text(appVersion)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationBarTitle("我的", displayMode: .inline)
        .background(
            NavigationLink(
                destination: ReportView(),
                isActive: Binding(
                    get: { appState.reportOpenRequested },
                    set: { value in appState.reportOpenRequested = value }
                )
            ) {
                EmptyView()
            }
            .hidden()
        )
        .onAppear {
            gatewayInput = gatewayCode
        }
        .sheet(isPresented: $showGatewayScanner) {
            NavigationView {
                CodeScannerView { code in
                    gatewayInput = code.trimmingCharacters(in: .whitespacesAndNewlines)
                    gatewayMessage = "扫描完成"
                    gatewayMessageIsError = false
                }
            }
        }
        .sheet(isPresented: $showSensorScanner) {
            NavigationView {
                CodeScannerView { code in
                    sensorIdInput = code.trimmingCharacters(in: .whitespacesAndNewlines)
                    sensorMessage = "扫描完成"
                    sensorMessageIsError = false
                }
            }
        }
    }

    private func saveGatewayCode() {
        guard let code = GatewayIdentity.normalizeGatewayPlatformCode(gatewayInput) else {
            gatewayMessage = "请输入12个字符"
            gatewayMessageIsError = true
            return
        }
        appState.preferences.setString(code, forKey: PreferencesKeys.gatewayPlatformCode)
        gatewayInput = code
        appState.refreshMqtt()
        guard !phone.isEmpty else {
            gatewayMessage = "mac 设置失败，请先登录"
            gatewayMessageIsError = true
            return
        }
        AccountService.shared.setMac(phone: phone, mac: code) { success in
            gatewayMessage = success ? "已保存网关编码" : "mac 设置失败，请稍后重试"
            gatewayMessageIsError = !success
        }
    }

    private func registerSensor() {
        let id = sensorIdInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = sensorNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty, !name.isEmpty else {
            sensorMessage = "请输入传感器编码和别称"
            sensorMessageIsError = true
            return
        }
        let result = appState.localData.addDevice(id: id, name: name)
        switch result {
        case .added(let entry):
            sensorIdInput = ""
            sensorNameInput = ""
            sensorMessage = "添加传感器成功：\(entry.displayName)（\(entry.sensorId)）"
            sensorMessageIsError = false
        case .rejected(let failure):
            sensorMessage = failure.message
            sensorMessageIsError = true
        }
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "-"
        return "\(version) (\(build))"
    }
}
