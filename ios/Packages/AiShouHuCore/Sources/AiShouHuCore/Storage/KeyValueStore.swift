import Foundation

/// 偏好读写抽象：生产实现是 App 沙箱内的 `UserDefaults`，宿主测试用内存实现。
///
/// 只暴露与 Android `SharedPreferences` 同名键所需的读写，不引入额外语义：
/// 键名、字符串值形态与布尔标志位全部沿用 Android 现状，便于跨端行为对照。
public protocol KeyValueStore: AnyObject {
    func string(forKey key: String) -> String?
    func setString(_ value: String?, forKey key: String)
    func bool(forKey key: String) -> Bool
    func setBool(_ value: Bool, forKey key: String)
    func integer(forKey key: String) -> Int
    func setInteger(_ value: Int, forKey key: String)
    func removeValue(forKey key: String)
    func allKeys() -> [String]

    /// 键是否真实存在（对应 Android `SharedPreferences.contains`）。
    /// 不能只用 `bool(forKey:)` 判断：缺失键与 `false` 无法区分。
    func contains(key: String) -> Bool
}

/// `UserDefaults` 适配器。App 只使用标准 `UserDefaults`（沙箱），不使用 App Group。
public final class UserDefaultsKeyValueStore: KeyValueStore {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func string(forKey key: String) -> String? {
        return defaults.string(forKey: key)
    }

    public func setString(_ value: String?, forKey key: String) {
        if let value = value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    public func bool(forKey key: String) -> Bool {
        return defaults.bool(forKey: key)
    }

    public func setBool(_ value: Bool, forKey key: String) {
        defaults.set(value, forKey: key)
    }

    public func integer(forKey key: String) -> Int {
        return defaults.integer(forKey: key)
    }

    public func setInteger(_ value: Int, forKey key: String) {
        defaults.set(value, forKey: key)
    }

    public func removeValue(forKey key: String) {
        defaults.removeObject(forKey: key)
    }

    public func allKeys() -> [String] {
        return Array(defaults.dictionaryRepresentation().keys)
    }

    public func contains(key: String) -> Bool {
        return defaults.object(forKey: key) != nil
    }
}
