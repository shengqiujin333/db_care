import Foundation

/// 与 Android 同名的偏好键。iOS 使用沙箱内 UserDefaults，键名不改，
/// 便于跨端行为对照与后续增量在 Core 层共享参数语义。
enum PreferencesKeys {
    // 隐私与首次运行
    static let privacyPolicyAccepted = "privacy_policy_accepted"

    // 设备与网关
    static let deviceIdNameMap = "macid_name_map"
    static let gatewayPlatformCode = "mac_addr"
    static let gatewayPeripheralIdentifier = "gateway_peripheral_identifier"
    static let gatewayPeripheralName = "gateway_peripheral_name"

    // 账号
    static let registerPhone = "registerphone"
    static let loginCount = "LOGIN_CNT"

    // 守护（沿用 Android 的反向命名：starting=已停止，stopping=运行中）
    static let measureState = "measure_state"
    static let measureStateStopped = "starting"
    static let measureStateRunning = "stopping"
    static let finishGuardTime = "finish_guard_time"

    // 参数
    static let guardTime = "guardtime"
    static let tempDrop = "tempdrop"
    static let humidityDrop = "humdrop"
    static let tempMax = "tempmax"
    static let tempMin = "tempmin"
    static let humidityMax = "hummax"
    static let humidityMin = "hummin"
    static let delayAlarm = "delayalarm"
    static let dropAlarmEnabled = "dengbeialarm"
    static let thresholdAlarmEnabled = "yuzhialarm"
    static let vibrationEnabled = "zhendongalarm"
    static let ringEnabled = "xianglingalarm"

    // 报告与上传状态
    static let reportTime = "report_time"
    static let lastReportText = "last_report_text"
    static let lastReportTime = "last_report_time"
    static let uploadBlockedReason = "upload_blocked_reason"
    static let uploadBlockedAt = "upload_blocked_at"
    static let uploadLastStatus = "upload_last_status"
    static let uploadPendingCount = "upload_pending_count"

    /// 每设备覆盖键：dev_<8 位大写 HEX>_<参数名>，与 Android 同名。
    static func perDevice(_ parameter: String, deviceId: String) -> String {
        return "dev_\(deviceId)_\(parameter)"
    }
}

/// 有界的偏好读写封装。基线阶段只读设备映射；写入能力由后续增量按需开放。
struct PreferencesStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func bool(forKey key: String) -> Bool {
        return defaults.bool(forKey: key)
    }

    func set(_ value: Bool, forKey key: String) {
        defaults.set(value, forKey: key)
    }

    func string(forKey key: String) -> String? {
        return defaults.string(forKey: key)
    }

    func setString(_ value: String?, forKey key: String) {
        defaults.set(value, forKey: key)
    }

    func integer(forKey key: String) -> Int {
        return defaults.integer(forKey: key)
    }

    /// 读取设备映射（8 位大写 HEX → 别称），按 name → id 排序。
    /// 基线阶段只读；完整校验/增删/容量限制由设备簿增量实现。
    func devices() -> [DeviceSummary] {
        guard
            let json = defaults.string(forKey: PreferencesKeys.deviceIdNameMap),
            let data = json.data(using: .utf8),
            let raw = try? JSONSerialization.jsonObject(with: data) as? [String: String]
        else {
            return []
        }
        return raw
            .map { DeviceSummary(sensorId: $0.key, name: $0.value) }
            .sorted { lhs, rhs in
                if lhs.name == rhs.name {
                    return lhs.sensorId < rhs.sensorId
                }
                return lhs.name < rhs.name
            }
    }

    /// 已绑定设备的展示摘要。基线阶段只用于列表与卡片壳。
    struct DeviceSummary: Identifiable, Equatable {
        let sensorId: String
        let name: String

        var id: String {
            return sensorId
        }

        var displayName: String {
            return name.isEmpty ? sensorId : name
        }
    }
}
