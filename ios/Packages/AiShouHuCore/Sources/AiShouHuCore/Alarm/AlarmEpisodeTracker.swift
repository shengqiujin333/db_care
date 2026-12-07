import Foundation

/// 普通报警 episode 去重（移植 Android `telemetry/AlarmEpisodeTracker.kt`）。
///
/// 同一设备、同一报警类型、同一量化读数（×10）构成一个 episode；同一 episode 只产生一次普通副作用。
/// 900 s 只是新 episode 的最小副作用间隔（floor）。紧急报警不进入本模块。
public enum AlarmEpisodeTracker {
    public static let sideEffectFloorSeconds: Int64 = 900
    public static let maxEpisodeAgeSeconds: Int64 = 24 * 60 * 60
    public static let maxTrackedDevices = 9

    public enum Reason: String, Equatable {
        case noAlarm = "NO_ALARM"
        case guardOff = "GUARD_OFF"
        case episodeAlreadyAlarmed = "EPISODE_ALREADY_ALARMED"
        case floorNotElapsed = "FLOOR_NOT_ELAPSED"
        case fire = "FIRE"
    }

    public struct State: Equatable {
        public let episodeKey: String?
        public let episodeAlarmed: Bool
        public let lastSideEffectAt: Int64
        public let updatedAt: Int64

        public init(episodeKey: String?, episodeAlarmed: Bool, lastSideEffectAt: Int64, updatedAt: Int64) {
            self.episodeKey = episodeKey
            self.episodeAlarmed = episodeAlarmed
            self.lastSideEffectAt = lastSideEffectAt
            self.updatedAt = updatedAt
        }
    }

    public struct Decision: Equatable {
        public let fireSideEffect: Bool
        public let nextState: State
        public let reason: Reason
    }

    /// 非有限值返回 nil；其余按 ×10 量化。
    /// 舍入与 Kotlin `roundToInt()` 对齐：0.5 向 +∞ 舍入（`floor(x + 0.5)`），
    /// 而不是 Swift 默认的“远离 0”。一位小数读数在两条实现下结果相同。
    public static func quantizeX10(_ value: Double) -> Int? {
        guard value.isFinite else { return nil }
        let scaled = value * 10.0
        guard scaled <= Double(Int.max), scaled >= Double(Int.min) else { return nil }
        return Int((scaled + 0.5).rounded(.down))
    }

    public static func isExpired(_ state: State, nowMilliseconds: Int64) -> Bool {
        return nowMilliseconds - state.updatedAt > maxEpisodeAgeSeconds * 1000
    }

    /// 一次普通报警判定。调用方只应传 DROP/THRESHOLD/NONE/NOT_CONFIGURED；EMERGENCY 防御性忽略。
    public static func onEvaluation(
        state: State?,
        outcome: AlarmOutcome,
        temperatureX10: Int?,
        humidityX10: Int?,
        nowMilliseconds: Int64,
        guardOn: Bool
    ) -> Decision {
        let effective = state.flatMap { isExpired($0, nowMilliseconds: nowMilliseconds) ? nil : $0 }

        if outcome == .emergency {
            let next = effective.map { State(episodeKey: $0.episodeKey, episodeAlarmed: $0.episodeAlarmed, lastSideEffectAt: $0.lastSideEffectAt, updatedAt: nowMilliseconds) }
                ?? State(episodeKey: nil, episodeAlarmed: false, lastSideEffectAt: 0, updatedAt: nowMilliseconds)
            return Decision(fireSideEffect: false, nextState: next, reason: .noAlarm)
        }

        if outcome == .none || outcome == .notConfigured {
            let next = State(
                episodeKey: nil,
                episodeAlarmed: false,
                lastSideEffectAt: effective?.lastSideEffectAt ?? 0,
                updatedAt: nowMilliseconds
            )
            return Decision(fireSideEffect: false, nextState: next, reason: .noAlarm)
        }

        guard let temperatureX10 = temperatureX10, let humidityX10 = humidityX10 else {
            let next = State(
                episodeKey: nil,
                episodeAlarmed: false,
                lastSideEffectAt: effective?.lastSideEffectAt ?? 0,
                updatedAt: nowMilliseconds
            )
            return Decision(fireSideEffect: false, nextState: next, reason: .noAlarm)
        }

        let key = makeKey(outcome: outcome, temperatureX10: temperatureX10, humidityX10: humidityX10)
        let isNewEpisode = effective?.episodeKey == nil || key != effective?.episodeKey
        let alreadyAlarmed = !isNewEpisode && (effective?.episodeAlarmed ?? false)
        let lastSideEffectAt = effective?.lastSideEffectAt ?? 0

        let next = State(
            episodeKey: key,
            episodeAlarmed: alreadyAlarmed,
            lastSideEffectAt: lastSideEffectAt,
            updatedAt: nowMilliseconds
        )

        if !guardOn {
            return Decision(fireSideEffect: false, nextState: next, reason: .guardOff)
        }
        if alreadyAlarmed {
            return Decision(fireSideEffect: false, nextState: next, reason: .episodeAlreadyAlarmed)
        }
        if !floorElapsed(lastSideEffectAt: lastSideEffectAt, nowMilliseconds: nowMilliseconds) {
            return Decision(fireSideEffect: false, nextState: next, reason: .floorNotElapsed)
        }
        return Decision(fireSideEffect: true, nextState: next, reason: .fire)
    }

    /// 副作用实际成功发出后调用：消费本 episode 并记录时间（无 key 时不消费）。
    public static func onSideEffectFired(_ state: State, nowMilliseconds: Int64) -> State {
        guard state.episodeKey != nil else {
            return State(
                episodeKey: state.episodeKey,
                episodeAlarmed: false,
                lastSideEffectAt: state.lastSideEffectAt,
                updatedAt: nowMilliseconds
            )
        }
        return State(
            episodeKey: state.episodeKey,
            episodeAlarmed: true,
            lastSideEffectAt: nowMilliseconds,
            updatedAt: nowMilliseconds
        )
    }

    /// 显式守护会话边界（启动/停止）：清除 episode key 与消费标记，但保留 lastSideEffectAt（floor 继续生效）。
    public static func cleared(_ state: State, nowMilliseconds: Int64) -> State {
        return State(
            episodeKey: nil,
            episodeAlarmed: false,
            lastSideEffectAt: state.lastSideEffectAt,
            updatedAt: nowMilliseconds
        )
    }

    /// 序列化：`v1|<key>|alarmed|lastSideEffectAt|updatedAt`（key 可含 `|`）。
    public static func encode(_ state: State) -> String {
        let key = state.episodeKey ?? ""
        return "v1|\(key)|\(state.episodeAlarmed ? 1 : 0)|\(state.lastSideEffectAt)|\(state.updatedAt)"
    }

    /// 反序列化；损坏/非法/自相矛盾返回 nil（调用方按空状态处理）。
    public static func decode(_ raw: String?) -> State? {
        guard let raw = raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let parts = raw.components(separatedBy: "|")
        guard parts.count >= 5, parts[0] == "v1" else { return nil }

        let alarmedFlag = parts[parts.count - 3]
        guard let last = Int64(parts[parts.count - 2]), let updated = Int64(parts[parts.count - 1]) else {
            return nil
        }
        guard alarmedFlag == "0" || alarmedFlag == "1" else { return nil }
        guard last >= 0, updated >= 0 else { return nil }

        let key = parts[1..<(parts.count - 3)].joined(separator: "|")
        if key.isEmpty {
            guard alarmedFlag == "0" else { return nil }
            return State(episodeKey: nil, episodeAlarmed: false, lastSideEffectAt: last, updatedAt: updated)
        }
        guard keyPatternMatches(key) else { return nil }
        return State(episodeKey: key, episodeAlarmed: alarmedFlag == "1", lastSideEffectAt: last, updatedAt: updated)
    }

    public static func makeKey(outcome: AlarmOutcome, temperatureX10: Int, humidityX10: Int) -> String {
        let type = outcome == .drop ? "DROP" : "THRESHOLD"
        return "\(type)|\(temperatureX10)|\(humidityX10)"
    }

    private static func floorElapsed(lastSideEffectAt: Int64, nowMilliseconds: Int64) -> Bool {
        return lastSideEffectAt <= 0 || nowMilliseconds - lastSideEffectAt >= sideEffectFloorSeconds * 1000
    }

    /// `^(DROP|THRESHOLD)\|-?\d{1,10}\|-?\d{1,10}$`
    private static func keyPatternMatches(_ key: String) -> Bool {
        let parts = key.components(separatedBy: "|")
        guard parts.count == 3 else { return false }
        guard parts[0] == "DROP" || parts[0] == "THRESHOLD" else { return false }
        for value in parts.dropFirst() {
            guard !value.isEmpty, value.count <= 11 else { return false }
            var digits = value
            if digits.hasPrefix("-") {
                digits.removeFirst()
            }
            guard !digits.isEmpty, digits.count <= 10 else { return false }
            guard digits.allSatisfy({ $0 >= "0" && $0 <= "9" }) else { return false }
        }
        return true
    }
}
