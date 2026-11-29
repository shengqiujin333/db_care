import SwiftUI

/// 设定（基线壳）：按 Android 同名键读取当前值并展示。
/// 参数编辑、输入校验与保存由后续增量实现；此处不写入任何值，避免与后续实现产生两份默认值来源。
struct SettingsView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        List {
            Section(
                header: Text("守护"),
                footer: Text("守护时长从启动时刻起算；到期望剩余时间恢复由后续增量接入。")
            ) {
                row(title: "守护时间", value: value(PreferencesKeys.guardTime, fallback: "8") + " 小时")
                row(title: "报警间隔", value: value(PreferencesKeys.delayAlarm, fallback: "10") + " 秒")
            }

            Section(header: Text("下降报警（且）")) {
                row(title: "温度下降", value: value(PreferencesKeys.tempDrop, fallback: "2") + " ℃")
                row(title: "湿度下降", value: value(PreferencesKeys.humidityDrop, fallback: "0.1") + " %RH")
                row(title: "开关", value: switchText(PreferencesKeys.dropAlarmEnabled))
            }

            Section(header: Text("阈值报警（或）")) {
                row(
                    title: "温度范围",
                    value: value(PreferencesKeys.tempMin, fallback: "29") + " – "
                        + value(PreferencesKeys.tempMax, fallback: "35") + " ℃"
                )
                row(
                    title: "湿度范围",
                    value: value(PreferencesKeys.humidityMin, fallback: "40") + " – "
                        + value(PreferencesKeys.humidityMax, fallback: "75") + " %RH"
                )
                row(title: "开关", value: switchText(PreferencesKeys.thresholdAlarmEnabled))
            }

            Section(header: Text("报警方式")) {
                row(title: "震动", value: switchText(PreferencesKeys.vibrationEnabled))
                row(title: "响铃", value: switchText(PreferencesKeys.ringEnabled))
            }

            Section(
                footer: Text("工程基线：以上为按 Android 同名键读取的当前值；编辑、校验与每设备覆盖将在后续增量交付。当前页面不会修改存储。")
            ) {
                EmptyView()
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationBarTitle("设定", displayMode: .inline)
    }

    private func row(title: String, value: String) -> some View {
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

    private func value(_ key: String, fallback: String) -> String {
        guard let raw = appState.preferences.string(forKey: key), !raw.isEmpty else {
            return fallback
        }
        return raw
    }

    private func switchText(_ key: String) -> String {
        let raw = appState.preferences.string(forKey: key) ?? "1"
        return raw == "0" ? "关" : "开"
    }
}
