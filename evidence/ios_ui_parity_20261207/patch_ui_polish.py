from pathlib import Path

# ReportView: 在主线程查询，避免与读数写入并发访问 SQLite。
p = Path('ios/AiShouHu/Features/Profile/ReportView.swift')
t = p.read_text(encoding='utf-8')
old = """        DispatchQueue.global(qos: .userInitiated).async {
            let text = appState.localData.generateAndCacheDailyReport()
            DispatchQueue.main.async {
                generating = false
                if let text = text {
                    cachedText = text
                    cachedTime = appState.preferences.string(forKey: ReportRules.cachedTimeKey) ?? ""
                } else {
                    message = appState.localData.devices.isEmpty
                        ? "暂无设备数据。"
                        : "报告生成失败，请稍后重试"
                }
            }
        }
"""
new = """        DispatchQueue.main.async {
            let text = appState.localData.generateAndCacheDailyReport()
            generating = false
            if let text = text {
                cachedText = text
                cachedTime = appState.preferences.string(forKey: ReportRules.cachedTimeKey) ?? ""
            } else {
                message = appState.localData.devices.isEmpty
                    ? "暂无设备数据。"
                    : "报告生成失败，请稍后重试"
            }
        }
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# SensorListView: 计数
p = Path('ios/AiShouHu/Features/Profile/SensorListView.swift')
t = p.read_text(encoding='utf-8')
old = """                if devices.isEmpty {
                    Text("还没有传感器")
                        .font(BrandFont.body)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                } else {
"""
new = """                Text("已保存 \\(devices.count) / \\(DeviceBook.maximumDevices) 台")
                    .font(BrandFont.caption)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
                if devices.isEmpty {
                    Text("还没有传感器")
                        .font(BrandFont.body)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                } else {
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# Detail chart: 同一秒可能有多条，用 offset 作为 id。
p = Path('ios/AiShouHu/Features/Detail/DeviceDetailView.swift')
t = p.read_text(encoding='utf-8')
old = """                ForEach(samples, id: \\.time) { sample in
"""
new = """                ForEach(Array(samples.enumerated()), id: \\.offset) { _, sample in
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# AccountView: 登录/退出/注销按钮始终可见，按模式禁用（与 Android 一致）。
p = Path('ios/AiShouHu/Features/Profile/AccountView.swift')
t = p.read_text(encoding='utf-8')
old = """            Section {
                if mode == .login {
                    Button(submitting ? "登录中…" : "登录") { login() }
                        .disabled(submitting)
                    Button("退出") { logout() }
                    Button("忘记/修改密码") {
                        show(UIParityRules.forgotPasswordMessage, isError: false)
                    }
                    Button("注销") { cancelAccount() }
                        .foregroundColor(BrandPalette.error)
                } else {
                    Button(submitting ? "注册中…" : "注册") { register() }
                        .disabled(submitting)
                }
                if let message = message {
"""
new = """            Section {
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
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

print('ui polish patched')
