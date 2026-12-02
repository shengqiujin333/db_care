import Foundation

/// 已保存的一台设备（8 位大写 HEX + 别称）。
public struct DeviceEntry: Equatable, Identifiable {
    public let sensorId: String
    public let name: String

    public init(sensorId: String, name: String) {
        self.sensorId = sensorId
        self.name = name
    }

    public var id: String {
        return sensorId
    }

    public var displayName: String {
        return name.isEmpty ? sensorId : name
    }
}

/// 新增设备被拒绝的原因。文案是用户可见提示，容量提示单独给出。
public enum DeviceAddFailure: String, Equatable {
    case invalidId
    case invalidName
    case duplicate
    case capacityReached
    case storageFailed

    public var message: String {
        switch self {
        case .invalidId:
            return "设备编码必须是 8 位十六进制（0-9、A-F）"
        case .invalidName:
            return "别称需为中文 1-3 字，或英文/数字 1-8 位；不能中英混合或含符号空格"
        case .duplicate:
            return "该设备编码已存在"
        case .capacityReached:
            return "最多支持 \(DeviceBook.maximumDevices) 台设备，请先删除一台再添加"
        case .storageFailed:
            return "无法写入本地存储，请重试"
        }
    }
}

public enum DeviceAddResult: Equatable {
    case added(DeviceEntry)
    case rejected(DeviceAddFailure)

    public var entry: DeviceEntry? {
        if case .added(let entry) = self {
            return entry
        }
        return nil
    }

    public var failure: DeviceAddFailure? {
        if case .rejected(let failure) = self {
            return failure
        }
        return nil
    }
}

/// 设备簿：`id → 别称` 映射的校验与持久化。
///
/// 与当前 Android `MacIdBook` 对等：
/// - ID：去首尾空白后必须正好 8 位 HEX，统一大写存储；
/// - 别称：含汉字则必须全汉字且 ≤3 字；否则统一小写后必须匹配 `[a-z0-9]{1,8}`；
/// - 只允许新增/删除/清空/读取，不提供改名；
/// - 存储在 `macid_name_map` 的 JSON 映射里（`{"A1B2C3D4": "别名"}`）；
/// - 读取按 name → id 排序。
///
/// iOS 差异：容量上限 9 台在此处显式拒绝第 10 台并给出容量提示（Android 的
/// `MacIdBook.add` 本身不校验容量）。
public final class DeviceBook {
    public static let mapKey = "macid_name_map"
    public static let maximumDevices = GatewayCapacity.maxBoundDevices
    public static let maximumHanNameCharacters = 3
    public static let maximumLatinNameCharacters = 8

    private let store: KeyValueStore

    /// 最近一次序列化/写入失败的原因；成功路径保持 nil。
    public private(set) var lastError: String?

    public init(store: KeyValueStore) {
        self.store = store
    }

    public convenience init(defaults: UserDefaults = .standard) {
        self.init(store: UserDefaultsKeyValueStore(defaults: defaults))
    }

    // MARK: - 规则校验

    /// ID 规范化：去首尾空白、8 位 HEX、大写。复用协议层的设备 ID 规则，避免两处定义。
    public static func normalizeId(_ raw: String) -> String? {
        return GatewayIdentity.normalizeSensorId(raw)
    }

    public static func isValidId(_ raw: String) -> Bool {
        return normalizeId(raw) != nil
    }

    /// 别称规范化：返回落库形态（汉字原样，英数转小写）；非法返回 nil。
    public static func normalizeName(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let scalars = Array(trimmed.unicodeScalars)
        let hasHan = scalars.contains { isHan($0) }
        if hasHan {
            guard scalars.allSatisfy({ isHan($0) }) else { return nil }
            guard scalars.count <= maximumHanNameCharacters else { return nil }
            return trimmed
        }

        let lowered = trimmed.lowercased()
        let loweredScalars = Array(lowered.unicodeScalars)
        guard loweredScalars.count >= 1, loweredScalars.count <= maximumLatinNameCharacters else {
            return nil
        }
        guard loweredScalars.allSatisfy({ isLatinLowercase($0) || isAsciiDigit($0) }) else {
            return nil
        }
        return lowered
    }

    public static func isValidName(_ raw: String) -> Bool {
        return normalizeName(raw) != nil
    }

    /// 与 Android `Char.isHan()` 同一区间（CJK 统一表意文字 + 扩展 A）。
    private static func isHan(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        return (value >= 0x4E00 && value <= 0x9FFF) || (value >= 0x3400 && value <= 0x4DBF)
    }

    private static func isLatinLowercase(_ scalar: Unicode.Scalar) -> Bool {
        return scalar.value >= 0x61 && scalar.value <= 0x7A
    }

    private static func isAsciiDigit(_ scalar: Unicode.Scalar) -> Bool {
        return scalar.value >= 0x30 && scalar.value <= 0x39
    }

    // MARK: - 读取

    /// 全部设备，按 name → id 升序。
    public func all() -> [DeviceEntry] {
        let map = loadMap()
        return map
            .map { DeviceEntry(sensorId: $0.key, name: $0.value) }
            .sorted(by: DeviceBook.isOrderedBefore)
    }

    public func count() -> Int {
        return loadMap().count
    }

    public func contains(id raw: String) -> Bool {
        guard let id = DeviceBook.normalizeId(raw) else { return false }
        return loadMap()[id] != nil
    }

    public func name(forDeviceId raw: String) -> String? {
        guard let id = DeviceBook.normalizeId(raw) else { return nil }
        return loadMap()[id]
    }

    /// 是否已满 9 台（容量提示用）。
    public var isAtCapacity: Bool {
        return count() >= DeviceBook.maximumDevices
    }

    public var capacityMessage: String {
        return DeviceAddFailure.capacityReached.message
    }

    // MARK: - 写入

    /// 新增设备。校验顺序：ID → 别称 → 重复 → 容量。
    @discardableResult
    public func add(id rawId: String, name rawName: String) -> DeviceAddResult {
        guard let id = DeviceBook.normalizeId(rawId) else {
            return .rejected(.invalidId)
        }
        guard let name = DeviceBook.normalizeName(rawName) else {
            return .rejected(.invalidName)
        }

        var map = loadMap()
        if map[id] != nil {
            return .rejected(.duplicate)
        }
        if map.count >= DeviceBook.maximumDevices {
            return .rejected(.capacityReached)
        }

        map[id] = name
        guard saveMap(map) else {
            return .rejected(.storageFailed)
        }
        return .added(DeviceEntry(sensorId: id, name: name))
    }

    /// 按 ID 删除。返回被删除的设备，未命中返回 nil。
    /// 每设备参数与卡片清理由 `DeviceRegistry` 负责（本类型只管映射本身）。
    @discardableResult
    public func remove(id raw: String) -> DeviceEntry? {
        guard let id = DeviceBook.normalizeId(raw) else { return nil }
        var map = loadMap()
        guard let name = map.removeValue(forKey: id) else { return nil }
        // 写失败时不返回成功：调用方看到的仍是存储实况（设备未删除）。
        guard saveMap(map) else { return nil }
        return DeviceEntry(sensorId: id, name: name)
    }

    /// 清空全部设备。
    @discardableResult
    public func clear() -> Bool {
        return saveMap([:])
    }

    // MARK: - 存储底层

    /// 读取 JSON 映射。损坏 JSON / 非对象 / 非字符串值一律按缺失处理，不抛出、不清库。
    private func loadMap() -> [String: String] {
        guard let json = store.string(forKey: DeviceBook.mapKey), !json.isEmpty else {
            return [:]
        }
        guard let data = json.data(using: .utf8) else { return [:] }
        guard let object = try? JSONSerialization.jsonObject(with: data, options: []) else {
            return [:]
        }
        guard let raw = object as? [String: Any] else { return [:] }

        var map: [String: String] = [:]
        for (key, value) in raw {
            if let name = value as? String {
                map[key] = name
            }
        }
        return map
    }

    private func saveMap(_ map: [String: String]) -> Bool {
        guard JSONSerialization.isValidJSONObject(map) else {
            lastError = "device map is not a valid JSON object"
            return false
        }
        guard
            let data = try? JSONSerialization.data(withJSONObject: map, options: []),
            let json = String(data: data, encoding: .utf8)
        else {
            lastError = "device map serialization failed"
            return false
        }
        store.setString(json, forKey: DeviceBook.mapKey)
        lastError = nil
        return true
    }

    private static func isOrderedBefore(_ lhs: DeviceEntry, _ rhs: DeviceEntry) -> Bool {
        if lhs.name == rhs.name {
            return lhs.sensorId < rhs.sensorId
        }
        return lhs.name < rhs.name
    }
}

/// 设备域统一入口：新增/删除设备时同时清理该设备的 `dev_<id>_*` 参数，
/// 并立即通知观察者移除卡片与 sparkline（iOS 明确差异：Android `removeDevice` 未接线，
/// 卡片会留到重启；iOS 删除即生效）。
public final class DeviceRegistry {
    public let deviceBook: DeviceBook
    public let paramsBook: ParamsBook

    /// 设备被删除后的回调（App 用它刷新卡片墙 / 清理 sparkline 缓存）。
    public var onDeviceRemoved: ((DeviceEntry) -> Void)?

    public init(deviceBook: DeviceBook, paramsBook: ParamsBook) {
        self.deviceBook = deviceBook
        self.paramsBook = paramsBook
    }

    public func devices() -> [DeviceEntry] {
        return deviceBook.all()
    }

    public func add(id: String, name: String) -> DeviceAddResult {
        let result = deviceBook.add(id: id, name: name)
        // iOS 明确差异：新设备不把全局参数快照复制成 dev_<id>_* 覆盖（Android
        // `DeviceParamsBook.initFromGlobalIfAbsent` 会复制）。读取按
        // dev_<id>_<param> → 全局 → 代码默认 回退，行为对用户等价且不会冻结旧默认值。
        return result
    }

    /// 删除设备：映射 → 每设备参数 → 卡片/sparkline 回调。三步都不依赖后一步成功。
    @discardableResult
    public func remove(id: String) -> DeviceEntry? {
        guard let entry = deviceBook.remove(id: id) else { return nil }
        _ = paramsBook.clearDevice(deviceId: entry.sensorId)
        onDeviceRemoved?(entry)
        return entry
    }
}
