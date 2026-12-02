import AiShouHuCore
import SwiftUI

/// 设定：按 Android 同名键读取当前全局参数。默认值来源唯一（`ParameterDefaults`）。
/// 参数编辑、每设备覆盖与输入校验由后续增量接入；此处不写入任何值。
struct SettingsView: View {
    @EnvironmentObject private var appState: AppState

    private var params: ParamsBook {
        return appState.localData.paramsBook
    }

    var body: some View {
        List {
            Section(
                header: Text("守护"),
                footer: Text("守护时长从启动时刻起算；剩余时间按结束时间减当前时间计算（不乘 60）。")
            ) {
                row(title: "守护时间", value: value(.guardTime) + " 小时")
                row(title: "报警间隔", value: value(.delayAlarm) + " 秒")
            }

            Section(header: Text("下降报警（且）")) {
                row(title: "温度下降", value: value(.temperatureDrop) + " ℃")
                row(title: "湿度下降", value: value(.humidityDrop) + " %RH")
                row(title: "开关", value: switchText(.dropAlarmEnabled))
            }

            Section(header: Text("阈值报警（或）")) {
                row(
                    title: "温度范围",
                    value: value(.temperatureMin) + " – " + value(.temperatureMax) + " ℃"
                )
                row(
                    title: "湿度范围",
                    value: value(.humidityMin) + " – " + value(.humidityMax) + " %RH"
                )
                row(title: "开关", value: switchText(.thresholdAlarmEnabled))
            }

            Section(header: Text("报警方式")) {
                row(title: "震动", value: switchText(.vibrationEnabled))
                row(title: "响铃", value: switchText(.ringEnabled))
            }

            Section(
                footer: Text(
                    "首装已写入有效默认值；未单独设置时按「全局 → 代码默认」回退。编辑与每设备覆盖将在后续增量交付，当前页面不会修改存储。"
                )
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

    private func value(_ parameter: DeviceParameter) -> String {
        let resolved = params.resolvedValue(deviceId: nil, parameter: parameter)
        return resolved.isEmpty ? "未设置" : resolved
    }

    private func switchText(_ parameter: DeviceParameter) -> String {
        return params.isSwitchOn(deviceId: nil, parameter: parameter) ? "开" : "关"
    }
}
