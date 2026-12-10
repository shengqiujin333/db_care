import AiShouHuCore
import SwiftUI

/// 设定：全局默认值或单设备覆盖，字段/默认值/优先级与 Android DashboardFragment 一致。
struct SettingsView: View {
    @EnvironmentObject private var appState: AppState

    @State private var scope = "global"
    @State private var tempDrop = ""
    @State private var humidityDrop = ""
    @State private var tempMax = ""
    @State private var tempMin = ""
    @State private var humidityMax = ""
    @State private var humidityMin = ""
    @State private var guardTime = ""
    @State private var delayAlarm = ""
    @State private var dropEnabled = true
    @State private var thresholdEnabled = true
    @State private var vibrationEnabled = true
    @State private var ringEnabled = true
    @State private var message: String?
    @State private var messageIsError = false

    private var params: ParamsBook {
        return appState.localData.paramsBook
    }

    private var devices: [DeviceEntry] {
        return appState.localData.devices
    }

    private var selectedDeviceId: String? {
        return scope == "global" ? nil : scope
    }

    var body: some View {
        Form {
            Section(
                header: Text("参数范围"),
                footer: Text(scopeHint)
            ) {
                Picker("应用范围", selection: $scope) {
                    Text("全局默认值(所有设备)").tag("global")
                    ForEach(devices) { device in
                        Text("\(device.displayName) (\(device.sensorId))").tag(device.sensorId)
                    }
                }
                .onChange(of: scope) { _ in
                    loadValues()
                }
            }

            Section(header: Text("守护")) {
                numberField(title: "守护时间（小时）", text: $guardTime)
                numberField(title: "报警间隔（秒）", text: $delayAlarm)
            }

            Section(header: Text("温湿度下降报警(且)")) {
                numberField(title: "温度下降（℃）", text: $tempDrop)
                numberField(title: "湿度下降（%RH）", text: $humidityDrop)
                Toggle("下降报警开关", isOn: $dropEnabled)
            }

            Section(header: Text("阈值报警(或)")) {
                numberField(title: "温度最大值（℃）", text: $tempMax)
                numberField(title: "温度最小值（℃）", text: $tempMin)
                numberField(title: "湿度最大值（Rh）", text: $humidityMax)
                numberField(title: "湿度最小值（Rh）", text: $humidityMin)
                Toggle("阈值报警开关", isOn: $thresholdEnabled)
            }

            Section(header: Text("报警方式")) {
                Toggle("震动", isOn: $vibrationEnabled)
                Toggle("响铃", isOn: $ringEnabled)
            }

            Section(
                header: Text("保存"),
                footer: Text("「默认值」只重置输入框，不写存储；保存后守护时间从下一次启动守护起生效。")
            ) {
                Button("确定") { save() }
                Button("默认值") { resetForm() }
                    .foregroundColor(BrandPalette.onSurfaceVariant)
                if let message = message {
                    Text(message)
                        .font(BrandFont.caption)
                        .foregroundColor(messageIsError ? BrandPalette.error : BrandPalette.ok)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationBarTitle("设定", displayMode: .inline)
        .onAppear {
            loadValues()
        }
    }

    private var scopeHint: String {
        if let deviceId = selectedDeviceId {
            let name = devices.first { $0.sensorId == deviceId }?.displayName ?? deviceId
            return "正在编辑 [\(name)] 的独立参数。未填写的字段会回退到全局默认值。"
        }
        return "选「全局默认值」会应用到所有未单独设置的设备；选某设备可单独覆盖默认值。"
    }

    private func numberField(title: String, text: Binding<String>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0-100", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 120)
        }
    }

    private func loadValues() {
        let deviceId = selectedDeviceId
        func value(_ parameter: DeviceParameter) -> String {
            let resolved = params.resolvedValue(deviceId: deviceId, parameter: parameter)
            return resolved.isEmpty ? ParameterDefaults.codeDefault(for: parameter) : resolved
        }
        tempDrop = value(.temperatureDrop)
        humidityDrop = value(.humidityDrop)
        tempMax = value(.temperatureMax)
        tempMin = value(.temperatureMin)
        humidityMax = value(.humidityMax)
        humidityMin = value(.humidityMin)
        guardTime = value(.guardTime)
        delayAlarm = value(.delayAlarm)
        dropEnabled = params.isSwitchOn(deviceId: deviceId, parameter: .dropAlarmEnabled)
        thresholdEnabled = params.isSwitchOn(deviceId: deviceId, parameter: .thresholdAlarmEnabled)
        vibrationEnabled = params.isSwitchOn(deviceId: deviceId, parameter: .vibrationEnabled)
        ringEnabled = params.isSwitchOn(deviceId: deviceId, parameter: .ringEnabled)
        message = nil
    }

    private func save() {
        let numbers = [tempDrop, humidityDrop, tempMax, tempMin, humidityMax, humidityMin, guardTime, delayAlarm]
        guard numbers.allSatisfy({ UIParityRules.isValidSettingsNumber($0) }) else {
            message = UIParityRules.settingsInvalidMessage
            messageIsError = true
            return
        }
        let values: [(DeviceParameter, String)] = [
            (.temperatureDrop, tempDrop),
            (.humidityDrop, humidityDrop),
            (.temperatureMax, tempMax),
            (.temperatureMin, tempMin),
            (.humidityMax, humidityMax),
            (.humidityMin, humidityMin),
            (.guardTime, guardTime),
            (.delayAlarm, delayAlarm),
            (.dropAlarmEnabled, dropEnabled ? "1" : "0"),
            (.thresholdAlarmEnabled, thresholdEnabled ? "1" : "0"),
            (.vibrationEnabled, vibrationEnabled ? "1" : "0"),
            (.ringEnabled, ringEnabled ? "1" : "0")
        ]
        if let deviceId = selectedDeviceId {
            for (parameter, value) in values {
                params.setDeviceValue(value, deviceId: deviceId, parameter: parameter.rawValue)
            }
            let name = devices.first { $0.sensorId == deviceId }?.displayName ?? deviceId
            message = "已保存 [\(name)] 的独立参数"
        } else {
            for (parameter, value) in values {
                params.setGlobalValue(value, parameter: parameter.rawValue)
            }
            message = "已保存全局默认参数"
        }
        messageIsError = false
    }

    private func resetForm() {
        tempDrop = "1"
        humidityDrop = "4"
        tempMax = "35"
        tempMin = "29"
        humidityMax = "70"
        humidityMin = "40"
        guardTime = "8"
        delayAlarm = "5"
        dropEnabled = true
        thresholdEnabled = true
        vibrationEnabled = true
        ringEnabled = true
        message = "已重置输入，未保存"
        messageIsError = false
    }
}
