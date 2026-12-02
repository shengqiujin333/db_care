import SwiftUI

/// 我的（基线壳）：账号、网关、传感器列表、报告、协议入口。
/// 账号注册/登录、扫码、网关发现与保存由后续增量接入；此处只显示明确状态，不伪造登录或绑定结果。
struct ProfileView: View {
    @EnvironmentObject private var appState: AppState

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
        List {
            Section(header: Text("账户")) {
                HStack {
                    Text("登录状态")
                        .font(BrandFont.body)
                    Spacer()
                    Text(phone.isEmpty ? "未登录" : maskedPhone(phone))
                        .font(BrandFont.body)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                }
                NavigationLink(destination: AccountPlaceholderView()) {
                    Text("注册 / 登录")
                        .font(BrandFont.body)
                }
            }

            Section(header: Text("网关")) {
                HStack {
                    Text("网关编码")
                        .font(BrandFont.body)
                    Spacer()
                    Text(gatewayCode.isEmpty ? "未设置" : gatewayCode)
                        .font(BrandFont.body)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                }
                HStack {
                    Text("MQTT")
                        .font(BrandFont.body)
                    Spacer()
                    Text(appState.mqtt.status.displayTitle)
                        .font(BrandFont.body)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                }
                HStack {
                    Text("蓝牙网关")
                        .font(BrandFont.body)
                    Spacer()
                    Text(boundGateway.isEmpty ? "未选择" : boundGateway)
                        .font(BrandFont.body)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                }
                NavigationLink(destination: GatewaySettingsView()) {
                    Text("网关与上传设置")
                        .font(BrandFont.body)
                }
            }

            Section(header: Text("传感器")) {
                NavigationLink(destination: SensorListView()) {
                    Text("传感器列表")
                        .font(BrandFont.body)
                }
                NavigationLink(destination: SensorListView()) {
                    Text("注册传感器")
                        .font(BrandFont.body)
                }
            }

            Section(header: Text("报告")) {
                NavigationLink(destination: ReportView()) {
                    Text("查看今日报告")
                        .font(BrandFont.body)
                }
            }

            Section(header: Text("关于")) {
                NavigationLink(destination: LegalDocumentView(document: .privacyPolicy)) {
                    Text("隐私政策")
                        .font(BrandFont.body)
                }
                NavigationLink(destination: LegalDocumentView(document: .termsOfService)) {
                    Text("服务条款")
                        .font(BrandFont.body)
                }
                HStack {
                    Text("疑问与反馈")
                        .font(BrandFont.body)
                    Spacer()
                    Text("snack_yx@126.com")
                        .font(BrandFont.caption)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                }
                HStack {
                    Text("版本")
                        .font(BrandFont.body)
                    Spacer()
                    Text(appVersion)
                        .font(BrandFont.body)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationBarTitle("我的", displayMode: .inline)
    }

    /// 手机号在界面上只显示后 4 位，避免完整号码出现在截图/日志。
    private func maskedPhone(_ raw: String) -> String {
        guard raw.count > 4 else { return "已登录" }
        return "已登录 · " + String(raw.suffix(4))
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "-"
        return "\(version) (\(build))"
    }
}

/// 账号页占位：明确说明尚未接入，不提供假的登录成功路径。
struct AccountPlaceholderView: View {
    var body: some View {
        ScrollView {
            BrandCard {
                VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                    Text("账户功能")
                        .font(BrandFont.title)
                        .foregroundColor(BrandPalette.onSurface)
                    Text("注册、登录、退出与注销将在后续增量接入；当前基线不写入登录状态，也不请求账号接口。")
                        .font(BrandFont.body)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(BrandMetrics.spacingMD)
        }
        .background(BrandPalette.surfaceVariant.opacity(0.35).edgesIgnoringSafeArea(.all))
        .navigationBarTitle("注册 / 登录", displayMode: .inline)
    }
}
