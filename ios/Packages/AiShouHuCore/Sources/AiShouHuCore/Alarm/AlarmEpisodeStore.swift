import Foundation

/// 普通报警 episode 状态的持久化适配器（每设备一条，键 `alarm_episode_<devId>`）。
///
/// - 损坏/缺失/过期状态按空处理并清理该键，不崩溃、不永久抑制；
/// - 键数量上限 9：新增第 10 台时淘汰 updatedAt 最旧（损坏条目优先）的一条。
public final class AlarmEpisodeStore {
    public static let keyPrefix = "alarm_episode_"

    private let store: KeyValueStore
    private let log: (String) -> Void

    public init(store: KeyValueStore, log: @escaping (String) -> Void = { _ in }) {
        self.store = store
        self.log = log
    }

    /// 缺失/损坏/过期返回 nil（损坏与过期会删除该键）。
    public func load(deviceId: String, nowMilliseconds: Int64) -> AlarmEpisodeTracker.State? {
        let key = AlarmEpisodeStore.keyPrefix + deviceId
        guard let raw = store.string(forKey: key) else { return nil }
        guard let state = AlarmEpisodeTracker.decode(raw) else {
            log("alarm_episode corrupted dev=\(deviceId) -> treated as empty")
            store.removeValue(forKey: key)
            return nil
        }
        if AlarmEpisodeTracker.isExpired(state, nowMilliseconds: nowMilliseconds) {
            log("alarm_episode expired dev=\(deviceId) -> treated as empty")
            store.removeValue(forKey: key)
            return nil
        }
        return state
    }

    public func save(deviceId: String, state: AlarmEpisodeTracker.State) {
        let key = AlarmEpisodeStore.keyPrefix + deviceId
        if store.string(forKey: key) == nil {
            pruneIfNeeded(incomingKey: key)
        }
        store.setString(AlarmEpisodeTracker.encode(state), forKey: key)
    }

    /// 显式守护会话边界：清除全部设备的 episode key/消费标记，保留 lastSideEffectAt。
    /// 过期或损坏条目直接删除；返回 (cleared, removed)。
    @discardableResult
    public func clearEpisodes(nowMilliseconds: Int64) -> (cleared: Int, removed: Int) {
        var cleared = 0
        var removed = 0
        for key in store.allKeys() where key.hasPrefix(AlarmEpisodeStore.keyPrefix) {
            guard let raw = store.string(forKey: key), let state = AlarmEpisodeTracker.decode(raw),
                  !AlarmEpisodeTracker.isExpired(state, nowMilliseconds: nowMilliseconds) else {
                store.removeValue(forKey: key)
                removed += 1
                continue
            }
            store.setString(
                AlarmEpisodeTracker.encode(AlarmEpisodeTracker.cleared(state, nowMilliseconds: nowMilliseconds)),
                forKey: key
            )
            cleared += 1
        }
        log("alarm_episode cleared=\(cleared) removed=\(removed)")
        return (cleared, removed)
    }

    public func allDeviceIds() -> [String] {
        return store.allKeys()
            .filter { $0.hasPrefix(AlarmEpisodeStore.keyPrefix) }
            .map { String($0.dropFirst(AlarmEpisodeStore.keyPrefix.count)) }
            .sorted()
    }

    private func pruneIfNeeded(incomingKey: String) {
        let keys = store.allKeys().filter {
            $0.hasPrefix(AlarmEpisodeStore.keyPrefix) && $0 != incomingKey
        }
        guard keys.count >= AlarmEpisodeTracker.maxTrackedDevices else { return }

        var oldestKey: String?
        var oldestUpdatedAt = Int64.max
        for key in keys {
            guard let raw = store.string(forKey: key), let state = AlarmEpisodeTracker.decode(raw) else {
                oldestKey = key
                break
            }
            if state.updatedAt < oldestUpdatedAt {
                oldestUpdatedAt = state.updatedAt
                oldestKey = key
            }
        }
        if let oldestKey = oldestKey {
            store.removeValue(forKey: oldestKey)
            log("alarm_episode pruned key=\(oldestKey) (max=\(AlarmEpisodeTracker.maxTrackedDevices))")
        }
    }
}
