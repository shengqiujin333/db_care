import Foundation

/// 每设备可覆盖的参数维度。原始值与 Android `DashboardFragment` / `DeviceParamsBook.PARAMS` 同名，
/// 不改键名、不改单位。
public enum DeviceParameter: String, CaseIterable {
    case temperatureDrop = "tempdrop"
    case humidityDrop = "humdrop"
    case temperatureMax = "tempmax"
    case temperatureMin = "tempmin"
    case humidityMax = "hummax"
    case humidityMin = "hummin"
    case guardTime = "guardtime"
    case delayAlarm = "delayalarm"
    case dropAlarmEnabled = "dengbeialarm"
    case thresholdAlarmEnabled = "yuzhialarm"
    case vibrationEnabled = "zhendongalarm"
    case ringEnabled = "xianglingalarm"

    /// 开关类参数（0/1），其余为数值型文本。
    public var isSwitch: Bool {
        switch self {
        case .dropAlarmEnabled, .thresholdAlarmEnabled, .vibrationEnabled, .ringEnabled:
            return true
        default:
            return false
        }
    }
}

/// 三张默认值表，来源是当前 Android 源码事实，三者用途不同、不能互相替代：
///
/// 1. `firstRun`：首装写入 `MyPrefs` 的有效默认值（`MainActivity.setupDefaultPreferences`）。
/// 2. `codeDefaults`：偏好与每设备覆盖都缺失时的代码兜底（`DashboardFragment.loadCurrentValues` 的 fallback）。
/// 3. `formReset`：设定页「恢复默认」按钮只重置输入框，不写存储（`DashboardFragment.defaultButton`）。
public enum ParameterDefaults {
    /// Android 用 `contains("isFirstRun")` 判断是否已写入首装默认值。
    public static let firstRunFlagKey = "isFirstRun"

    /// 只存在于全局层的键（不属于每设备覆盖维度）。
    public static let reportTimeKey = "report_time"

    public static let reportTimeDefault = "07:00"

    /// 首装有效默认值。注意 `humdrop=0.1` 与 `delayalarm=10` 是与代码兜底不同的产品决定。
    public static let firstRun: [String: String] = [
        "tempdrop": "2",
        "humdrop": "0.1",
        "tempmax": "35",
        "tempmin": "29",
        "hummax": "75",
        "hummin": "40",
        "guardtime": "8",
        "delayalarm": "10",
        "dengbeialarm": "1",
        "yuzhialarm": "1",
        "zhendongalarm": "1",
        "xianglingalarm": "1",
        "report_time": "07:00"
    ]

    /// 代码兜底默认值（与 Android 读取语句里的 fallback 逐项一致）。
    public static let codeDefaults: [String: String] = [
        "tempdrop": "2",
        "humdrop": "1",
        "tempmax": "35",
        "tempmin": "29",
        "hummax": "75",
        "hummin": "40",
        "guardtime": "8",
        "delayalarm": "8",
        "dengbeialarm": "1",
        "yuzhialarm": "1",
        "zhendongalarm": "1",
        "xianglingalarm": "1",
        "report_time": "07:00"
    ]

    /// 设定页「恢复默认」按钮的输入值（不写存储）。
    public static let formReset: [String: String] = [
        "tempdrop": "1",
        "humdrop": "4",
        "tempmax": "35",
        "tempmin": "29",
        "hummax": "70",
        "hummin": "40",
        "guardtime": "8",
        "delayalarm": "5"
    ]

    public static func codeDefault(for parameter: String) -> String? {
        return codeDefaults[parameter]
    }

    public static func codeDefault(for parameter: DeviceParameter) -> String {
        return codeDefaults[parameter.rawValue] ?? ""
    }

    public static func formResetValue(for parameter: String) -> String? {
        return formReset[parameter]
    }
}

/// 参数簿：全局键 + 每设备 `dev_<id>_<param>` 覆盖 + 代码默认。
///
/// 读取顺序与 Android `DeviceParamsBook.getOrGlobal` 一致：
/// `dev_<id>_<param>` → 全局同名键 → 代码默认。
/// 空串/纯空白视作未设置（Android `takeIf { it.isNotBlank() }`）。
public final class ParamsBook {
    public static let deviceKeyPrefix = "dev_"

    private let store: KeyValueStore

    public init(store: KeyValueStore) {
        self.store = store
    }

    public convenience init(defaults: UserDefaults = .standard) {
        self.init(store: UserDefaultsKeyValueStore(defaults: defaults))
    }

    public static func deviceKey(deviceId: String, parameter: String) -> String {
        return "\(deviceKeyPrefix)\(deviceId)_\(parameter)"
    }

    // MARK: - 读取

    public func deviceValue(deviceId: String, parameter: String) -> String? {
        let key = ParamsBook.deviceKey(deviceId: deviceId, parameter: parameter)
        return ParamsBook.nonBlank(store.string(forKey: key))
    }

    public func globalValue(parameter: String) -> String? {
        return ParamsBook.nonBlank(store.string(forKey: parameter))
    }

    /// 三段回退的最终取值；全部缺失时返回空串（调用方按“未设置”显示，不伪造 0）。
    public func resolvedValue(deviceId: String?, parameter: String) -> String {
        if let deviceId = deviceId, let value = deviceValue(deviceId: deviceId, parameter: parameter) {
            return value
        }
        if let value = globalValue(parameter: parameter) {
            return value
        }
        return ParameterDefaults.codeDefault(for: parameter) ?? ""
    }

    public func resolvedValue(deviceId: String?, parameter: DeviceParameter) -> String {
        return resolvedValue(deviceId: deviceId, parameter: parameter.rawValue)
    }

    public func resolvedDouble(deviceId: String?, parameter: DeviceParameter) -> Double? {
        let text = resolvedValue(deviceId: deviceId, parameter: parameter)
        guard let value = Double(text), value.isFinite else { return nil }
        return value
    }

    public func isSwitchOn(deviceId: String?, parameter: DeviceParameter) -> Bool {
        return resolvedValue(deviceId: deviceId, parameter: parameter) == "1"
    }

    /// 该设备是否设过任意参数（Android `hasAnyParams`）。
    public func hasAnyParams(deviceId raw: String) -> Bool {
        let deviceId = ParamsBook.normalizedDeviceId(raw)
        let prefix = ParamsBook.deviceKeyPrefix + deviceId + "_"
        return store.allKeys().contains { $0.hasPrefix(prefix) }
    }

    public func deviceOverrideKeys(deviceId raw: String) -> [String] {
        let deviceId = ParamsBook.normalizedDeviceId(raw)
        let prefix = ParamsBook.deviceKeyPrefix + deviceId + "_"
        return store.allKeys().filter { $0.hasPrefix(prefix) }.sorted()
    }

    // MARK: - 写入

    public func setDeviceValue(_ value: String, deviceId: String, parameter: String) {
        let key = ParamsBook.deviceKey(deviceId: deviceId, parameter: parameter)
        store.setString(value, forKey: key)
    }

    public func setGlobalValue(_ value: String, parameter: String) {
        store.setString(value, forKey: parameter)
    }

    public func removeDeviceValue(deviceId: String, parameter: String) {
        store.removeValue(forKey: ParamsBook.deviceKey(deviceId: deviceId, parameter: parameter))
    }

    /// 删除设备时清理该设备全部 `dev_<id>_*`，返回清理条数（0 表示本来没有覆盖）。
    @discardableResult
    public func clearDevice(deviceId raw: String) -> Int {
        let keys = deviceOverrideKeys(deviceId: raw)
        for key in keys {
            store.removeValue(forKey: key)
        }
        return keys.count
    }

    /// 首装写入有效默认值；已写入过（`isFirstRun` 存在）则不动任何键。
    /// @return true 表示本次确实写入。
    @discardableResult
    public func applyFirstRunDefaultsIfNeeded() -> Bool {
        guard !store.contains(key: ParameterDefaults.firstRunFlagKey) else { return false }
        for (key, value) in ParameterDefaults.firstRun {
            store.setString(value, forKey: key)
        }
        store.setBool(true, forKey: ParameterDefaults.firstRunFlagKey)
        return true
    }

    // MARK: - 内部

    private static func nonBlank(_ value: String?) -> String? {
        guard let value = value else { return nil }
        if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return nil
        }
        return value
    }

    private static func normalizedDeviceId(_ raw: String) -> String {
        return DeviceBook.normalizeId(raw) ?? raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
