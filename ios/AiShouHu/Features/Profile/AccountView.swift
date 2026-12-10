import AiShouHuCore
import SwiftUI

/// 注册 / 登录 / 退出 / 注销（与 Android ZhuCeFragment 的校验、文案、限制一致）。
struct AccountView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.presentationMode) private var presentationMode

    private enum Mode: String {
        case login
        case register
    }

    @State private var mode: Mode = .login
    @State private var phone = ""
    @State private var code = ""
    @State private var password = ""
    @State private var passwordConfirm = ""
    @State private var message: String?
    @State private var messageIsError = false
    @State private var sendingCode = false
    @State private var submitting = false
    @State private var secondsRemaining = 0
    @State private var cancelClicks = 0

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var loggedInPhone: String {
        return appState.preferences.string(forKey: PreferencesKeys.registerPhone) ?? ""
    }

    var body: some View {
        Form {
            Section(header: Text("账户")) {
                Text(loggedInPhone.isEmpty ? "当前未登录" : "当前已登录 · 后 4 位 " + String(loggedInPhone.suffix(4)))
                    .font(BrandFont.body)
                HStack(spacing: BrandMetrics.spacingLG) {
                    modeToggle(title: "登录", selected: mode == .login) {
                        mode = .login
                    }
                    modeToggle(title: "注册", selected: mode == .register) {
                        mode = .register
                    }
                }
            }

            Section(header: Text("手机号与验证码")) {
                TextField("请输入手机号码", text: $phone)
                    .keyboardType(.phonePad)
                    .disableAutocorrection(true)
                HStack {
                    TextField("请输入验证码", text: $code)
                        .keyboardType(.numberPad)
                        .disabled(mode == .login)
                    Button(secondsRemaining > 0 ? "重新发送(\(secondsRemaining))" : "获取验证码") {
                        requestCode()
                    }
                    .disabled(mode == .login || sendingCode || secondsRemaining > 0)
                }
            }

            Section(header: Text("密码")) {
                SecureField("请输入密码", text: $password)
                SecureField("请再次输入密码", text: $passwordConfirm)
                    .disabled(mode == .login)
            }

            Section {
                Button(submitting && mode == .login ? "登录中…" : "登录") { login() }
                    .disabled(submitting || mode != .login)
                Button("退出") { logout() }
                    .disabled(mode != .login)
                Button("忘记/修改密码") {
                    show(UIParityRules.forgotPasswordMessage, isError: false)
                }
                .disabled(mode != .login)
                Button("注销") { cancelAccount() }
                    .foregroundColor(BrandPalette.error)
                    .disabled(mode != .login)
                Button(submitting && mode == .register ? "注册中…" : "注册") { register() }
                    .disabled(submitting || mode != .register)
                if let message = message {
                    Text(message)
                        .font(BrandFont.caption)
                        .foregroundColor(messageIsError ? BrandPalette.error : BrandPalette.ok)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section(header: Text("帮助")) {
                Button("联系：" + UIParityRules.supportEmail) {
                    show("请联系:" + UIParityRules.supportEmail, isError: false)
                }
                NavigationLink(destination: LegalDocumentView(document: .privacyPolicy)) {
                    Text("隐私协议")
                }
                NavigationLink(destination: LegalDocumentView(document: .termsOfService)) {
                    Text("服务条款")
                }
            }
        }
        .navigationBarTitle("注册 / 登录", displayMode: .inline)
        .onReceive(timer) { _ in
            if secondsRemaining > 0 {
                secondsRemaining -= 1
            }
        }
    }

    private func modeToggle(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: BrandMetrics.spacingXS) {
                Image(systemName: selected ? "checkmark.square.fill" : "square")
                    .foregroundColor(selected ? BrandPalette.primary : BrandPalette.onSurfaceVariant)
                Text(title)
                    .foregroundColor(BrandPalette.onSurface)
            }
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func requestCode() {
        guard UIParityRules.isValidPhone(phone) else {
            show("请输入正确的手机号", isError: true)
            return
        }
        sendingCode = true
        AccountService.shared.sendVerificationCode(phone: phone) { success in
            sendingCode = false
            if success {
                show("验证码已发送，有效期5分钟", isError: false)
                secondsRemaining = 60
            } else {
                show("验证码发送失败", isError: true)
            }
        }
    }

    private func register() {
        guard UIParityRules.isValidPhone(phone) else {
            show("请输入正确的手机号", isError: true)
            return
        }
        guard UIParityRules.isValidVerificationCode(code) else {
            show("请输入有效的验证码", isError: true)
            return
        }
        guard UIParityRules.isValidPassword(password) else {
            show("密码格式不正确,6-16个字母或符号", isError: true)
            return
        }
        guard password == passwordConfirm else {
            show("两次输入的密码不一致", isError: true)
            return
        }
        submitting = true
        AccountService.shared.verifyCode(phone: phone, code: code) { verified in
            guard verified else {
                submitting = false
                appState.preferences.setString("", forKey: PreferencesKeys.registerPhone)
                show("验证码错误或者超时", isError: true)
                return
            }
            AccountService.shared.register(phone: phone, password: password) { success in
                submitting = false
                if success {
                    appState.preferences.setString(phone, forKey: PreferencesKeys.registerPhone)
                    appState.upload.trigger()
                    show("注册成功,已登录。", isError: false)
                    presentationMode.wrappedValue.dismiss()
                } else {
                    appState.preferences.setString("", forKey: PreferencesKeys.registerPhone)
                    show("注册失败", isError: true)
                }
            }
        }
    }

    private func login() {
        guard UIParityRules.isValidPhone(phone) else {
            show("请输入正确的手机号", isError: true)
            return
        }
        guard UIParityRules.isValidPassword(password) else {
            show("密码格式不正确,6-16个字母或符号", isError: true)
            return
        }
        guard loggedInPhone.isEmpty else {
            show(UIParityRules.alreadyLoggedInMessage, isError: true)
            return
        }
        let count = appState.preferences.integer(forKey: PreferencesKeys.loginCount) + 1
        appState.preferences.set(count, forKey: PreferencesKeys.loginCount)
        guard count <= 30 else {
            show(UIParityRules.loginCountExceededMessage, isError: true)
            return
        }
        submitting = true
        AccountService.shared.login(phone: phone, password: password) { success in
            submitting = false
            if success {
                appState.preferences.setString(phone, forKey: PreferencesKeys.registerPhone)
                appState.upload.trigger()
                show("登录成功", isError: false)
                presentationMode.wrappedValue.dismiss()
            } else {
                appState.preferences.setString("", forKey: PreferencesKeys.registerPhone)
                show("登录失败，请检查手机号或密码是否正确", isError: true)
            }
        }
    }

    private func logout() {
        guard !loggedInPhone.isEmpty else {
            show("用户未登录，不用退出", isError: false)
            return
        }
        appState.preferences.setString("", forKey: PreferencesKeys.registerPhone)
        appState.upload.trigger()
        show("用户已退出", isError: false)
    }

    /// 连续点击“注销”超过 3 次才触发；与 Android 一致使用固定替换口令改密注销。
    private func cancelAccount() {
        cancelClicks += 1
        guard cancelClicks > 3 else {
            show("请点击3次注销", isError: false)
            return
        }
        guard !loggedInPhone.isEmpty else {
            show("注销前请登录", isError: true)
            return
        }
        submitting = true
        AccountService.shared.register(phone: loggedInPhone, password: cancelReplacementPassword) { success in
            submitting = false
            if success {
                appState.preferences.setString("", forKey: PreferencesKeys.registerPhone)
                appState.upload.trigger()
                show("注销成功", isError: false)
                presentationMode.wrappedValue.dismiss()
            } else {
                show("注销失败", isError: true)
            }
        }
    }

    private func show(_ text: String, isError: Bool) {
        message = text
        messageIsError = isError
    }

    /// 固定替换口令：仅存在于源码（与 Android 当前实现一致），不写日志/文档/证据。
    private var cancelReplacementPassword: String {
        return "jiEwql!@:zA>"
    }
}
