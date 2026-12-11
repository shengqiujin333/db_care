import AiShouHuCore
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
    static let measureState = GuardCountdown.measureStateKey
    static let measureStateStopped = GuardState.stopped.rawValue
    static let measureStateRunning = GuardState.running.rawValue
    static let finishGuardTime = GuardCountdown.finishTimeKey

    // 参数（键名与 Core 的 DeviceParameter/ParameterDefaults 同源，避免字符串漂移）
    static let guardTime = DeviceParameter.guardTime.rawValue
    static let tempDrop = DeviceParameter.temperatureDrop.rawValue
    static let humidityDrop = DeviceParameter.humidityDrop.rawValue
    static let tempMax = DeviceParameter.temperatureMax.rawValue
    static let tempMin = DeviceParameter.temperatureMin.rawValue
    static let humidityMax = DeviceParameter.humidityMax.rawValue
    static let humidityMin = DeviceParameter.humidityMin.rawValue
    static let delayAlarm = DeviceParameter.delayAlarm.rawValue
    static let dropAlarmEnabled = DeviceParameter.dropAlarmEnabled.rawValue
    static let thresholdAlarmEnabled = DeviceParameter.thresholdAlarmEnabled.rawValue
    static let vibrationEnabled = DeviceParameter.vibrationEnabled.rawValue
    static let ringEnabled = DeviceParameter.ringEnabled.rawValue

    // 报告与上传状态
    static let reportTime = ParameterDefaults.reportTimeKey
    static let lastReportText = ReportRules.cachedTextKey
    static let lastReportTime = ReportRules.cachedTimeKey
    /// 内部同日去重键（不改变 Android 的 last_report_text/time 语义）。
    static let lastReportGeneratedDay = "last_report_generated_day"
    static let uploadBlockedReason = "upload_blocked_reason"
    static let uploadBlockedAt = "upload_blocked_at"
    static let uploadLastStatus = "upload_last_status"
    static let uploadPendingCount = "upload_pending_count"

    /// 每设备覆盖键：dev_<8 位大写 HEX>_<参数名>，与 Android 同名。
    static func perDevice(_ parameter: String, deviceId: String) -> String {
        return ParamsBook.deviceKey(deviceId: deviceId, parameter: parameter)
    }
}

/// 有界的偏好读写封装。键名与 Android 同名；设备映射的校验/排序/容量统一由
/// `AiShouHuCore.DeviceBook` 负责，本类型不再重复实现一份解析逻辑。
struct PreferencesStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 交给 Core 的存储抽象（与 App 使用的 UserDefaults 是同一份数据）。
    var keyValueStore: KeyValueStore {
        return UserDefaultsKeyValueStore(defaults: defaults)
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

    func set(_ value: Int, forKey key: String) {
        defaults.set(value, forKey: key)
    }

    /// 读取设备映射（8 位大写 HEX → 别称），按 name → id 排序。
    /// 读取路径只做解析；新增/删除/容量请使用 `LocalDataStore`（同一份存储）。
    func devices() -> [DeviceEntry] {
        return DeviceBook(store: keyValueStore).all()
    }
}
