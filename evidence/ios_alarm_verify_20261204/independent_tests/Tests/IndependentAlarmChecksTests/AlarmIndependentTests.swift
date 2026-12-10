import XCTest
import AiShouHuCore

/// Independent checks for dengbei14/ios/alarm-silence/v1.
/// Uses only the delivered public AiShouHuCore API and local fakes.
final class AlarmIndependentTests: XCTestCase {

    // MARK: - Evaluator

    private func params(
        dropEnabled: Bool = true,
        thresholdEnabled: Bool = true,
        vibration: Bool = true,
        ring: Bool = true
    ) -> AlarmParameters {
        return AlarmParameters(
            temperatureDrop: 2,
            humidityDrop: 1,
            temperatureMax: 35,
            temperatureMin: 29,
            humidityMax: 75,
            humidityMin: 40,
            dropEnabled: dropEnabled,
            thresholdEnabled: thresholdEnabled,
            vibrationEnabled: vibration,
            ringEnabled: ring
        )
    }

    func testEmergencyStrictBoundaryAndSwitchIndependence() {
        let off = params(dropEnabled: false, thresholdEnabled: false)
        let at65 = AlarmEvaluator.evaluate(
            now: 1_000, temperature: 65.0, humidity: 50, parameters: off, history: []
        )
        XCTAssertEqual(at65.outcome, .notConfigured, "65.0 不触发紧急；开关全关为未设置报警")
        let over = AlarmEvaluator.evaluate(
            now: 1_000, temperature: 65.1, humidity: 50, parameters: off, history: []
        )
        XCTAssertEqual(over.outcome, .emergency)
        XCTAssertEqual(over.severity, .alarm)
        XCTAssertEqual(over.message, "紧急报警，温度超过65度，谨防火灾")
        XCTAssertTrue(over.isEmergency)
    }

    func testThresholdStrictEqualityAndBothSides() {
        let p = params()
        func outcome(_ t: Double, _ h: Double) -> AlarmOutcome {
            return AlarmEvaluator.evaluate(now: 1_000, temperature: t, humidity: h, parameters: p, history: []).outcome
        }
        XCTAssertEqual(outcome(35.0, 50), .none, "温度等于上限不触发")
        XCTAssertEqual(outcome(35.001, 50), .threshold)
        XCTAssertEqual(outcome(29.0, 50), .none, "温度等于下限不触发")
        XCTAssertEqual(outcome(28.999, 50), .threshold)
        XCTAssertEqual(outcome(30, 75.0), .none, "湿度等于上限不触发")
        XCTAssertEqual(outcome(30, 75.001), .threshold)
        XCTAssertEqual(outcome(30, 40.0), .none, "湿度等于下限不触发")
        XCTAssertEqual(outcome(30, 39.999), .threshold)
    }

    func testDropWindowExactBoundsAndLatestSample() {
        let p = params()
        let now: Int64 = 1_000_000
        // 5-min window = [997900, 999700]
        let exactUpper = AlarmEvaluator.matchDropWindow(
            now: now, temperature: 29, humidity: 50, parameters: p,
            history: [AlarmSample(timeSeconds: 999_700, temperature: 32, humidity: 60)]
        )
        XCTAssertEqual(exactUpper, 5)
        let exactLower = AlarmEvaluator.matchDropWindow(
            now: now, temperature: 29, humidity: 50, parameters: p,
            history: [AlarmSample(timeSeconds: 997_900, temperature: 32, humidity: 60)]
        )
        XCTAssertEqual(exactLower, 5)
        let tooNew = AlarmEvaluator.matchDropWindow(
            now: now, temperature: 29, humidity: 50, parameters: p,
            history: [AlarmSample(timeSeconds: 999_701, temperature: 32, humidity: 60)]
        )
        XCTAssertNil(tooNew, "晚于 now-W 的样本不能作为基准")
        let tooOld = AlarmEvaluator.matchDropWindow(
            now: now, temperature: 29, humidity: 50, parameters: p,
            history: [AlarmSample(timeSeconds: 997_299, temperature: 32, humidity: 60)]
        )
        XCTAssertNil(tooOld, "早于所有窗口下界的样本不能作为基准")
        // Latest sample inside the window wins: older would not drop enough.
        let latest = AlarmEvaluator.matchDropWindow(
            now: now, temperature: 29, humidity: 50, parameters: p,
            history: [
                AlarmSample(timeSeconds: 999_000, temperature: 30, humidity: 50),
                AlarmSample(timeSeconds: 999_700, temperature: 32, humidity: 60),
            ]
        )
        XCTAssertEqual(latest, 5)
        // No baseline in any window.
        XCTAssertNil(AlarmEvaluator.matchDropWindow(
            now: now, temperature: 29, humidity: 50, parameters: p, history: []
        ))
    }

    func testDropRequiresBothStrictAndFallsThroughWindows() {
        let p = params()
        let now: Int64 = 1_000_000
        // Only temperature drop: no alarm.
        XCTAssertNil(AlarmEvaluator.matchDropWindow(
            now: now, temperature: 29, humidity: 50, parameters: p,
            history: [AlarmSample(timeSeconds: 999_700, temperature: 32, humidity: 50)]
        ))
        // Only humidity drop: no alarm.
        XCTAssertNil(AlarmEvaluator.matchDropWindow(
            now: now, temperature: 29, humidity: 50, parameters: p,
            history: [AlarmSample(timeSeconds: 999_700, temperature: 30, humidity: 60)]
        ))
        // Exactly equal to both thresholds: strict comparison fails.
        XCTAssertNil(AlarmEvaluator.matchDropWindow(
            now: now, temperature: 30, humidity: 50, parameters: p,
            history: [AlarmSample(timeSeconds: 999_700, temperature: 32, humidity: 51)]
        ))
        // Both strictly exceed: 5-min window.
        XCTAssertEqual(AlarmEvaluator.matchDropWindow(
            now: now, temperature: 29.9, humidity: 49.9, parameters: p,
            history: [AlarmSample(timeSeconds: 999_700, temperature: 32, humidity: 51)]
        ), 5)
        // 5-min empty, 10-min hit (older than the 5-min lower bound).
        let ten = AlarmEvaluator.matchDropWindow(
            now: now, temperature: 29, humidity: 50, parameters: p,
            history: [AlarmSample(timeSeconds: 997_800, temperature: 32, humidity: 60)]
        )
        XCTAssertEqual(ten, 10)
        // 5/10 empty, 15-min hit (older than the 10-min lower bound).
        let fifteen = AlarmEvaluator.matchDropWindow(
            now: now, temperature: 29, humidity: 50, parameters: p,
            history: [AlarmSample(timeSeconds: 997_500, temperature: 32, humidity: 60)]
        )
        XCTAssertEqual(fifteen, 15)
    }

    func testThresholdOverridesDropAndDisabledSwitches() {
        let now: Int64 = 1_000_000
        let both = params()
        let history = [AlarmSample(timeSeconds: 999_700, temperature: 40, humidity: 60)]
        let combined = AlarmEvaluator.evaluate(
            now: now, temperature: 36, humidity: 50, parameters: both, history: history
        )
        XCTAssertEqual(combined.outcome, .threshold, "同时成立时超限文案覆盖下降")
        XCTAssertNil(combined.matchedWindowMinutes)

        let dropOnly = AlarmEvaluator.evaluate(
            now: now, temperature: 36, humidity: 50,
            parameters: params(dropEnabled: true, thresholdEnabled: false), history: history
        )
        XCTAssertEqual(dropOnly.outcome, .drop)
        XCTAssertEqual(dropOnly.matchedWindowMinutes, 5)

        let thresholdOnly = AlarmEvaluator.evaluate(
            now: now, temperature: 29, humidity: 50,
            parameters: params(dropEnabled: false, thresholdEnabled: true), history: history
        )
        XCTAssertEqual(thresholdOnly.outcome, .none, "只开超限时不判下降")

        let none = AlarmEvaluator.evaluate(
            now: now, temperature: 30, humidity: 50,
            parameters: params(dropEnabled: false, thresholdEnabled: false), history: []
        )
        XCTAssertEqual(none.outcome, .notConfigured)
        XCTAssertEqual(none.message, "未设置报警")
    }

    func testNonFiniteValuesDoNotFabricateAlarms() {
        let p = params()
        let nan = AlarmEvaluator.evaluate(
            now: 1_000, temperature: .nan, humidity: 50, parameters: p, history: []
        )
        XCTAssertEqual(nan.outcome, .none)
        let badHistory = AlarmEvaluator.matchDropWindow(
            now: 1_000_000, temperature: 29, humidity: 50, parameters: p,
            history: [AlarmSample(timeSeconds: 999_700, temperature: .nan, humidity: 60)]
        )
        XCTAssertNil(badHistory)
    }

    func testOutcomeMessagesSeverityAndEventWrites() {
        XCTAssertEqual(AlarmOutcome.none.message, "无报警")
        XCTAssertEqual(AlarmOutcome.drop.message, "温度湿度下降报警")
        XCTAssertEqual(AlarmOutcome.threshold.message, "温湿度超限报警")
        XCTAssertEqual(AlarmOutcome.emergency.message, "紧急报警，温度超过65度，谨防火灾")
        XCTAssertFalse(AlarmOutcome.none.writesAlarmEvent)
        XCTAssertFalse(AlarmOutcome.notConfigured.writesAlarmEvent)
        XCTAssertTrue(AlarmOutcome.drop.writesAlarmEvent)
        XCTAssertTrue(AlarmOutcome.threshold.writesAlarmEvent)
        XCTAssertTrue(AlarmOutcome.emergency.writesAlarmEvent)
        XCTAssertEqual(AlarmOutcome.drop.eventType, "drop")
        XCTAssertEqual(AlarmOutcome.threshold.eventType, "threshold")
        XCTAssertEqual(AlarmOutcome.emergency.eventType, "emergency")
        XCTAssertNil(AlarmOutcome.none.eventType)
        XCTAssertEqual(AlarmOutcome.drop.severity, .warning)
        XCTAssertEqual(AlarmOutcome.emergency.severity, .alarm)
        XCTAssertEqual(AlarmOutcome.none.severity, .normal)
    }

    // MARK: - Episode tracker

    private let t0: Int64 = 1_700_000_000_000

    func testEpisodeFirstFireSameKeyAndKeyChanges() {
        let first = AlarmEpisodeTracker.onEvaluation(
            state: nil, outcome: .threshold, temperatureX10: 360, humidityX10: 500,
            nowMilliseconds: t0, guardOn: true
        )
        XCTAssertTrue(first.fireSideEffect)
        XCTAssertEqual(first.reason, .fire)
        XCTAssertEqual(first.nextState.episodeKey, "THRESHOLD|360|500")
        XCTAssertFalse(first.nextState.episodeAlarmed)

        let fired = AlarmEpisodeTracker.onSideEffectFired(first.nextState, nowMilliseconds: t0)
        XCTAssertTrue(fired.episodeAlarmed)
        XCTAssertEqual(fired.lastSideEffectAt, t0)

        let same = AlarmEpisodeTracker.onEvaluation(
            state: fired, outcome: .threshold, temperatureX10: 360, humidityX10: 500,
            nowMilliseconds: t0 + 120_000, guardOn: true
        )
        XCTAssertFalse(same.fireSideEffect)
        XCTAssertEqual(same.reason, .episodeAlreadyAlarmed)

        let changed = AlarmEpisodeTracker.onEvaluation(
            state: fired, outcome: .threshold, temperatureX10: 361, humidityX10: 500,
            nowMilliseconds: t0 + 120_000, guardOn: true
        )
        XCTAssertFalse(changed.fireSideEffect)
        XCTAssertEqual(changed.reason, .floorNotElapsed)
        XCTAssertEqual(changed.nextState.episodeKey, "THRESHOLD|361|500")
        XCTAssertFalse(changed.nextState.episodeAlarmed)

        let typeChanged = AlarmEpisodeTracker.onEvaluation(
            state: fired, outcome: .drop, temperatureX10: 360, humidityX10: 500,
            nowMilliseconds: t0 + 900_000, guardOn: true
        )
        XCTAssertTrue(typeChanged.fireSideEffect, "类型变化且 floor 已过形成新 episode")
        XCTAssertEqual(typeChanged.nextState.episodeKey, "DROP|360|500")
    }

    func testEpisodeFloorBoundaries() {
        func state(last: Int64) -> AlarmEpisodeTracker.State {
            return AlarmEpisodeTracker.State(
                episodeKey: "THRESHOLD|360|500", episodeAlarmed: false,
                lastSideEffectAt: last, updatedAt: t0
            )
        }
        let s = state(last: t0 - 899_999)
        XCTAssertFalse(AlarmEpisodeTracker.onEvaluation(
            state: s, outcome: .threshold, temperatureX10: 360, humidityX10: 500,
            nowMilliseconds: t0, guardOn: true
        ).fireSideEffect)
        let at = state(last: t0 - 900_000)
        XCTAssertTrue(AlarmEpisodeTracker.onEvaluation(
            state: at, outcome: .threshold, temperatureX10: 360, humidityX10: 500,
            nowMilliseconds: t0, guardOn: true
        ).fireSideEffect)
        let over = state(last: t0 - 900_001)
        XCTAssertTrue(AlarmEpisodeTracker.onEvaluation(
            state: over, outcome: .threshold, temperatureX10: 360, humidityX10: 500,
            nowMilliseconds: t0, guardOn: true
        ).fireSideEffect)
        let never = state(last: 0)
        XCTAssertTrue(AlarmEpisodeTracker.onEvaluation(
            state: never, outcome: .threshold, temperatureX10: 360, humidityX10: 500,
            nowMilliseconds: t0, guardOn: true
        ).fireSideEffect)
    }

    func testEpisodeGuardOffDoesNotConsumeAndLaterFires() {
        let off = AlarmEpisodeTracker.onEvaluation(
            state: nil, outcome: .threshold, temperatureX10: 360, humidityX10: 500,
            nowMilliseconds: t0, guardOn: false
        )
        XCTAssertFalse(off.fireSideEffect)
        XCTAssertEqual(off.reason, .guardOff)
        XCTAssertEqual(off.nextState.episodeKey, "THRESHOLD|360|500")
        XCTAssertFalse(off.nextState.episodeAlarmed)
        let on = AlarmEpisodeTracker.onEvaluation(
            state: off.nextState, outcome: .threshold, temperatureX10: 360, humidityX10: 500,
            nowMilliseconds: t0 + 1_000, guardOn: true
        )
        XCTAssertTrue(on.fireSideEffect, "守护重新开启后同 key 仍可触发")
    }

    func testEpisodeNoneClearsPreservesFloorAndEmergencyIsIgnored() {
        let alarmed = AlarmEpisodeTracker.State(
            episodeKey: "DROP|300|500", episodeAlarmed: true,
            lastSideEffectAt: 123, updatedAt: t0
        )
        let none = AlarmEpisodeTracker.onEvaluation(
            state: alarmed, outcome: .none, temperatureX10: nil, humidityX10: nil,
            nowMilliseconds: t0 + 1, guardOn: true
        )
        XCTAssertFalse(none.fireSideEffect)
        XCTAssertNil(none.nextState.episodeKey)
        XCTAssertFalse(none.nextState.episodeAlarmed)
        XCTAssertEqual(none.nextState.lastSideEffectAt, 123, "条件清除保留 floor")

        let notConfigured = AlarmEpisodeTracker.onEvaluation(
            state: alarmed, outcome: .notConfigured, temperatureX10: nil, humidityX10: nil,
            nowMilliseconds: t0 + 2, guardOn: true
        )
        XCTAssertNil(notConfigured.nextState.episodeKey)
        XCTAssertEqual(notConfigured.nextState.lastSideEffectAt, 123)

        let emergency = AlarmEpisodeTracker.onEvaluation(
            state: alarmed, outcome: .emergency, temperatureX10: 660, humidityX10: 500,
            nowMilliseconds: t0 + 3, guardOn: true
        )
        XCTAssertFalse(emergency.fireSideEffect)
        XCTAssertEqual(emergency.nextState.episodeKey, "DROP|300|500")
        XCTAssertTrue(emergency.nextState.episodeAlarmed)
        XCTAssertEqual(emergency.nextState.lastSideEffectAt, 123, "紧急不更新普通 lastSideEffectAt")
    }

    func testEpisode24HourExpiry() {
        let state = AlarmEpisodeTracker.State(
            episodeKey: "THRESHOLD|360|500", episodeAlarmed: true,
            lastSideEffectAt: t0, updatedAt: t0
        )
        XCTAssertFalse(AlarmEpisodeTracker.isExpired(state, nowMilliseconds: t0 + 86_400_000))
        XCTAssertTrue(AlarmEpisodeTracker.isExpired(state, nowMilliseconds: t0 + 86_400_001))
        let expired = AlarmEpisodeTracker.onEvaluation(
            state: state, outcome: .threshold, temperatureX10: 360, humidityX10: 500,
            nowMilliseconds: t0 + 86_400_001, guardOn: true
        )
        XCTAssertTrue(expired.fireSideEffect, "过期后同 key 按新 episode 处理")
        XCTAssertFalse(expired.nextState.episodeAlarmed)
    }

    func testEpisodeEncodingDecodingAndCorruption() {
        let state = AlarmEpisodeTracker.State(
            episodeKey: "DROP|-15|501", episodeAlarmed: true,
            lastSideEffectAt: 100, updatedAt: 200
        )
        XCTAssertEqual(AlarmEpisodeTracker.decode(AlarmEpisodeTracker.encode(state)), state)
        XCTAssertEqual(
            AlarmEpisodeTracker.decode("v1||0|0|0")?.episodeKey,
            nil
        )
        XCTAssertNil(AlarmEpisodeTracker.decode(nil))
        XCTAssertNil(AlarmEpisodeTracker.decode(""))
        XCTAssertNil(AlarmEpisodeTracker.decode("v2|THRESHOLD|360|500|0|0|0"))
        XCTAssertNil(AlarmEpisodeTracker.decode("v1|THRESHOLD|360|500|2|0|0"))
        XCTAssertNil(AlarmEpisodeTracker.decode("v1|THRESHOLD|360|500|1|-1|0"))
        XCTAssertNil(AlarmEpisodeTracker.decode("v1|BAD|360|500|1|0|0"))
        XCTAssertNil(AlarmEpisodeTracker.decode("v1|THRESHOLD|360|500|1|0|0|extra"))
        XCTAssertEqual(AlarmEpisodeTracker.makeKey(outcome: .drop, temperatureX10: -15, humidityX10: 501), "DROP|-15|501")
        XCTAssertEqual(AlarmEpisodeTracker.makeKey(outcome: .threshold, temperatureX10: 1, humidityX10: 2), "THRESHOLD|1|2")
    }

    func testQuantizeX10FiniteAndNegative() {
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(23.1), 231)
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(-0.1), -1)
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(0), 0)
        // D5 regression: Kotlin roundToInt ties toward +infinity, not away from zero.
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(0.15), 2)
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(-0.15), -1)
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(-0.25), -2)
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(-1.5), -15)
        XCTAssertNil(AlarmEpisodeTracker.quantizeX10(.nan))
        XCTAssertNil(AlarmEpisodeTracker.quantizeX10(.infinity))
        XCTAssertNil(AlarmEpisodeTracker.quantizeX10(1e30))
    }

    // MARK: - Episode store

    final class FakeKV: KeyValueStore {
        var strings: [String: String] = [:]
        var bools: [String: Bool] = [:]
        var ints: [String: Int] = [:]
        func string(forKey key: String) -> String? { return strings[key] }
        func setString(_ value: String?, forKey key: String) {
            if let value = value { strings[key] = value } else { strings.removeValue(forKey: key) }
        }
        func bool(forKey key: String) -> Bool { return bools[key] ?? false }
        func setBool(_ value: Bool, forKey key: String) { bools[key] = value }
        func integer(forKey key: String) -> Int { return ints[key] ?? 0 }
        func setInteger(_ value: Int, forKey key: String) { ints[key] = value }
        func removeValue(forKey key: String) {
            strings.removeValue(forKey: key)
            bools.removeValue(forKey: key)
            ints.removeValue(forKey: key)
        }
        func allKeys() -> [String] {
            return Array(strings.keys) + Array(bools.keys) + Array(ints.keys)
        }
        func contains(key: String) -> Bool {
            return strings[key] != nil || bools[key] != nil || ints[key] != nil
        }
    }

    func testEpisodeStoreSaveLoadExpiryAndCorruption() {
        let kv = FakeKV()
        let store = AlarmEpisodeStore(store: kv)
        let state = AlarmEpisodeTracker.State(
            episodeKey: "THRESHOLD|360|500", episodeAlarmed: true,
            lastSideEffectAt: t0, updatedAt: t0
        )
        store.save(deviceId: "01020304", state: state)
        XCTAssertEqual(store.load(deviceId: "01020304", nowMilliseconds: t0 + 1), state)
        XCTAssertNil(store.load(deviceId: "01020304", nowMilliseconds: t0 + 86_400_001))
        XCTAssertFalse(kv.contains(key: "alarm_episode_01020304"), "过期状态应清理")

        kv.setString("garbage", forKey: "alarm_episode_0A0B0C0D")
        XCTAssertNil(store.load(deviceId: "0A0B0C0D", nowMilliseconds: t0))
        XCTAssertFalse(kv.contains(key: "alarm_episode_0A0B0C0D"), "损坏状态应清理")
    }

    func testEpisodeStoreClearPreservesFloor() {
        let kv = FakeKV()
        let store = AlarmEpisodeStore(store: kv)
        store.save(deviceId: "01020304", state: AlarmEpisodeTracker.State(
            episodeKey: "DROP|300|500", episodeAlarmed: true,
            lastSideEffectAt: 777, updatedAt: t0
        ))
        let result = store.clearEpisodes(nowMilliseconds: t0 + 1)
        XCTAssertEqual(result.cleared, 1)
        let loaded = store.load(deviceId: "01020304", nowMilliseconds: t0 + 2)
        XCTAssertNil(loaded?.episodeKey)
        XCTAssertFalse(loaded?.episodeAlarmed ?? true)
        XCTAssertEqual(loaded?.lastSideEffectAt, 777)
    }

    func testEpisodeStoreNineDeviceCapPrunesOldest() {
        let kv = FakeKV()
        let store = AlarmEpisodeStore(store: kv)
        for index in 0..<9 {
            store.save(deviceId: String(format: "0000000%d", index), state: AlarmEpisodeTracker.State(
                episodeKey: "THRESHOLD|\(index)|500", episodeAlarmed: false,
                lastSideEffectAt: 0, updatedAt: t0 + Int64(index)
            ))
        }
        store.save(deviceId: "00000009", state: AlarmEpisodeTracker.State(
            episodeKey: "THRESHOLD|9|500", episodeAlarmed: false,
            lastSideEffectAt: 0, updatedAt: t0 + 9
        ))
        XCTAssertEqual(store.allDeviceIds().count, 9, "第 10 台淘汰后仍为 9 条")
        XCTAssertNil(store.load(deviceId: "00000000", nowMilliseconds: t0 + 10), "最旧 updatedAt 被淘汰")
        XCTAssertNotNil(store.load(deviceId: "00000009", nowMilliseconds: t0 + 10))
    }

    // MARK: - Pipeline

    final class FakeEnv: AlarmPipelineEnvironment {
        var parameters = AlarmParameters(
            temperatureDrop: 2, humidityDrop: 1, temperatureMax: 35, temperatureMin: 29,
            humidityMax: 75, humidityMin: 40,
            dropEnabled: true, thresholdEnabled: true,
            vibrationEnabled: true, ringEnabled: true
        )
        var history: [AlarmSample] = []
        var guardActive = true
        var nowMs: Int64 = 1_700_000_000_000
        var fireResult = true
        var holdMicroseconds: UInt32 = 0
        var episodeStates: [String: AlarmEpisodeTracker.State] = [:]

        private let lock = NSLock()
        private var inside = 0
        private(set) var maxConcurrentInside = 0
        var calls: [String] = []
        var fireCount = 0
        private(set) var lastEvaluation: AlarmEvaluation?
        private(set) var lastAlarmType: String?
        private(set) var lastStoredGuardActive: Bool?
        private(set) var lastSavedState: AlarmEpisodeTracker.State?
        private(set) var lastFireEmergency: Bool?

        func alarmParameters(deviceId: String) -> AlarmParameters { return parameters }
        func baselineSamples(deviceId: String, from: Int64, to: Int64) -> [AlarmSample] {
            enter("baseline")
            defer { leave() }
            return history
        }
        func setCardAlarm(deviceId: String, evaluation: AlarmEvaluation) {
            enter("cardAlarm")
            defer { leave() }
            lastEvaluation = evaluation
        }
        func storeAlarmEvent(deviceId: String, evaluation: AlarmEvaluation, timeSeconds: Int64) {
            enter("alarmEvent")
            defer { leave() }
            lastAlarmType = evaluation.outcome.eventType
        }
        func storeReading(deviceId: String, timeSeconds: Int64, temperature: Double, humidity: Double, guardActive: Bool) {
            enter("storeReading")
            defer { leave() }
            lastStoredGuardActive = guardActive
        }
        func enqueueUpload(deviceId: String, timeSeconds: Int64, temperature: Double, humidity: Double) {
            enter("enqueueUpload")
            defer { leave() }
        }
        func setCardReading(deviceId: String, timeSeconds: Int64, temperature: Double, humidity: Double) {
            enter("cardReading")
            defer { leave() }
        }
        func episodeState(deviceId: String, nowMilliseconds: Int64) -> AlarmEpisodeTracker.State? {
            return episodeStates[deviceId]
        }
        func saveEpisodeState(deviceId: String, state: AlarmEpisodeTracker.State) {
            enter("saveEpisode")
            defer { leave() }
            lastSavedState = state
            episodeStates[deviceId] = state
        }
        func fireAlarm(deviceId: String, evaluation: AlarmEvaluation, emergency: Bool) -> Bool {
            enter("fire")
            defer { leave() }
            fireCount += 1
            lastFireEmergency = emergency
            if holdMicroseconds > 0 { usleep(holdMicroseconds) }
            return fireResult
        }
        func nowMilliseconds() -> Int64 { return nowMs }
        func log(_ message: String) {}

        private func enter(_ call: String) {
            lock.lock()
            inside += 1
            if inside > maxConcurrentInside { maxConcurrentInside = inside }
            calls.append(call)
            lock.unlock()
        }
        private func leave() {
            lock.lock()
            inside -= 1
            lock.unlock()
        }
    }

    func testPipelineOrderAndBaselineBeforeStore() {
        let env = FakeEnv()
        let pipeline = ReadingProcessingPipeline(environment: env)
        _ = pipeline.process(
            deviceId: "01020304", temperature: 36, humidity: 50,
            timeSeconds: 1_700_000_000, source: .ble
        )
        XCTAssertEqual(env.calls, [
            "baseline", "cardAlarm", "alarmEvent", "storeReading",
            "enqueueUpload", "cardReading", "fire", "saveEpisode",
        ])
        XCTAssertEqual(env.lastEvaluation?.outcome, .threshold)
        XCTAssertEqual(env.lastAlarmType, "threshold")
        XCTAssertEqual(env.lastStoredGuardActive, true)
        XCTAssertEqual(env.lastFireEmergency, false)
        XCTAssertTrue(env.lastSavedState?.episodeAlarmed ?? false, "副作用成功后才消费 episode")
    }

    func testPipelineGuardOffAndEmergency() {
        let env = FakeEnv()
        let pipeline = ReadingProcessingPipeline(environment: env)
        env.guardActive = false
        _ = pipeline.process(deviceId: "01020304", temperature: 36, humidity: 50, timeSeconds: 1_000, source: .ble)
        XCTAssertEqual(env.lastStoredGuardActive, false)
        XCTAssertFalse(env.calls.contains("enqueueUpload"))
        XCTAssertFalse(env.calls.contains("fire"))
        XCTAssertEqual(env.lastSavedState?.episodeKey, "THRESHOLD|360|500")
        XCTAssertFalse(env.lastSavedState?.episodeAlarmed ?? true)

        env.guardActive = true
        env.fireCount = 0
        env.calls.removeAll()
        _ = pipeline.process(deviceId: "01020304", temperature: 66, humidity: 50, timeSeconds: 2_000, source: .mqtt)
        _ = pipeline.process(deviceId: "01020304", temperature: 67, humidity: 50, timeSeconds: 2_010, source: .mqtt)
        XCTAssertEqual(env.fireCount, 2, "紧急每次判定都提醒")
        XCTAssertEqual(env.lastFireEmergency, true)
        XCTAssertEqual(env.lastAlarmType, "emergency")
        XCTAssertFalse(env.calls.contains("saveEpisode"), "紧急不进入普通 episode")
    }

    func testPipelineSwitchesOffAndAllFailRetry() {
        let env = FakeEnv()
        let pipeline = ReadingProcessingPipeline(environment: env)
        env.parameters = AlarmParameters(
            temperatureDrop: 2, humidityDrop: 1, temperatureMax: 35, temperatureMin: 29,
            humidityMax: 75, humidityMin: 40,
            dropEnabled: true, thresholdEnabled: true,
            vibrationEnabled: false, ringEnabled: false
        )
        _ = pipeline.process(deviceId: "01020304", temperature: 36, humidity: 50, timeSeconds: 1_000, source: .ble)
        XCTAssertEqual(env.fireCount, 0, "开关全 0 不产生副作用")
        XCTAssertFalse(env.lastSavedState?.episodeAlarmed ?? true)

        env.parameters = AlarmParameters(
            temperatureDrop: 2, humidityDrop: 1, temperatureMax: 35, temperatureMin: 29,
            humidityMax: 75, humidityMin: 40,
            dropEnabled: true, thresholdEnabled: true,
            vibrationEnabled: true, ringEnabled: true
        )
        env.fireResult = false
        _ = pipeline.process(deviceId: "01020304", temperature: 36, humidity: 50, timeSeconds: 1_010, source: .ble)
        XCTAssertEqual(env.fireCount, 1)
        XCTAssertFalse(env.lastSavedState?.episodeAlarmed ?? true, "全部失败不消费")
        env.fireResult = true
        env.nowMs += 1_000
        _ = pipeline.process(deviceId: "01020304", temperature: 36, humidity: 50, timeSeconds: 1_020, source: .ble)
        XCTAssertEqual(env.fireCount, 2, "未消费的 episode 下次同 key 重试")
        XCTAssertTrue(env.lastSavedState?.episodeAlarmed ?? false)
    }

    func testPipelineNormalAndInvalidInputs() {
        let env = FakeEnv()
        let pipeline = ReadingProcessingPipeline(environment: env)
        env.episodeStates["01020304"] = AlarmEpisodeTracker.State(
            episodeKey: "THRESHOLD|360|500", episodeAlarmed: true,
            lastSideEffectAt: 500, updatedAt: env.nowMs
        )
        _ = pipeline.process(deviceId: "01020304", temperature: 30, humidity: 50, timeSeconds: 1_000, source: .ble)
        XCTAssertEqual(env.lastEvaluation?.outcome, AlarmOutcome.none)
        XCTAssertFalse(env.calls.contains("alarmEvent"))
        XCTAssertNil(env.lastSavedState?.episodeKey)
        XCTAssertEqual(env.lastSavedState?.lastSideEffectAt, 500)

        env.calls.removeAll()
        XCTAssertNil(pipeline.process(deviceId: "bad", temperature: 20, humidity: 50, timeSeconds: 1, source: .ble))
        XCTAssertNil(pipeline.process(deviceId: "01020304", temperature: .nan, humidity: 50, timeSeconds: 1, source: .ble))
        XCTAssertTrue(env.calls.isEmpty)
    }

    func testPipelineConcurrencySerialized() {
        let env = FakeEnv()
        let pipeline = ReadingProcessingPipeline(environment: env)
        env.holdMicroseconds = 2_000
        let group = DispatchGroup()
        for index in 0..<20 {
            DispatchQueue.global().async(group: group) {
                _ = pipeline.process(
                    deviceId: "01020304", temperature: 36, humidity: 50,
                    timeSeconds: 1_000 + Int64(index), source: .ble
                )
            }
        }
        XCTAssertEqual(group.wait(timeout: .now() + 10), .success)
        XCTAssertEqual(env.maxConcurrentInside, 1, "管线必须串行")
        XCTAssertLessThanOrEqual(env.fireCount, 1, "同 key 只允许一次副作用")
    }

    // MARK: - Silence controller

    final class FakePort: AlarmSideEffectPort {
        var notificationResult = true
        var audioResult = true
        var vibrationResult = true
        private(set) var notificationCount = 0
        private(set) var audioStarts = 0
        private(set) var vibrationStarts = 0
        private(set) var audioStops = 0
        private(set) var vibrationStops = 0
        private(set) var lastContent: AlarmNotificationContent?

        func startAudio() -> Bool {
            audioStarts += 1
            return audioResult
        }
        func startVibration() -> Bool {
            vibrationStarts += 1
            return vibrationResult
        }
        func stopAudio() { audioStops += 1 }
        func stopVibration() { vibrationStops += 1 }
        func postNotification(_ content: AlarmNotificationContent) -> Bool {
            notificationCount += 1
            lastContent = content
            return notificationResult
        }
    }

    private func evaluation(_ outcome: AlarmOutcome = .threshold) -> AlarmEvaluation {
        return AlarmEvaluation(outcome: outcome, message: outcome.message, severity: outcome.severity)
    }

    func testSilenceFireSwitchSemanticsAndFailure() {
        let port = FakePort()
        let controller = AlarmSilenceController(port: port, clock: { 123 })
        XCTAssertTrue(controller.fire(
            deviceId: "01020304", deviceName: "卧室", evaluation: evaluation(),
            ringEnabled: true, vibrationEnabled: false, emergency: false
        ))
        XCTAssertEqual(port.notificationCount, 1)
        XCTAssertEqual(port.audioStarts, 1)
        XCTAssertEqual(port.vibrationStarts, 0)
        XCTAssertEqual(controller.activeAlarms["01020304"]?.message, "温湿度超限报警")
        XCTAssertTrue(controller.isRinging)

        let port2 = FakePort()
        let controller2 = AlarmSilenceController(port: port2)
        XCTAssertTrue(controller2.fire(
            deviceId: "01020304", deviceName: "", evaluation: evaluation(.emergency),
            ringEnabled: false, vibrationEnabled: false, emergency: true
        ))
        XCTAssertEqual(port2.audioStarts, 1, "紧急忽略响铃开关")
        XCTAssertEqual(port2.vibrationStarts, 1, "紧急忽略震动开关")
        XCTAssertEqual(port2.lastContent?.title, "[01020304] 报警")

        let port3 = FakePort()
        port3.notificationResult = false
        port3.audioResult = false
        port3.vibrationResult = false
        let controller3 = AlarmSilenceController(port: port3)
        XCTAssertFalse(controller3.fire(
            deviceId: "01020304", deviceName: "卧室", evaluation: evaluation(),
            ringEnabled: true, vibrationEnabled: true, emergency: false
        ))
        XCTAssertTrue(controller3.activeAlarms.isEmpty)
        XCTAssertFalse(controller3.isRinging)
    }

    func testSilenceNotificationOnlyAndIdempotency() {
        let port = FakePort()
        port.audioResult = false
        port.vibrationResult = false
        let controller = AlarmSilenceController(port: port)
        XCTAssertTrue(controller.fire(
            deviceId: "01020304", deviceName: "卧室", evaluation: evaluation(),
            ringEnabled: true, vibrationEnabled: true, emergency: false
        ))
        XCTAssertFalse(controller.isRinging)
        XCTAssertNotNil(controller.activeAlarms["01020304"], "仅通知成功也保留卡片报警")
        XCTAssertTrue(controller.silence(reason: .stopButton))
        XCTAssertEqual(port.audioStops, 1)
        XCTAssertEqual(port.vibrationStops, 1)
        XCTAssertTrue(controller.activeAlarms.isEmpty)
        XCTAssertFalse(controller.silence(reason: .userTap), "重复静音为无操作")
        XCTAssertEqual(port.audioStops, 1)
        XCTAssertEqual(controller.silenceCount, 1)
        XCTAssertEqual(controller.lastSilenceReason, .stopButton)
    }

    func testSilenceNoOpAndDiscard() {
        let port = FakePort()
        let controller = AlarmSilenceController(port: port)
        XCTAssertFalse(controller.silence(reason: .userTap))
        XCTAssertEqual(port.audioStops, 0)
        XCTAssertEqual(port.vibrationStops, 0)

        _ = controller.fire(
            deviceId: "A", deviceName: "a", evaluation: evaluation(),
            ringEnabled: true, vibrationEnabled: true, emergency: false
        )
        _ = controller.fire(
            deviceId: "B", deviceName: "b", evaluation: evaluation(),
            ringEnabled: true, vibrationEnabled: true, emergency: false
        )
        controller.discard(deviceId: "A")
        XCTAssertNotNil(controller.activeAlarms["B"])
        XCTAssertEqual(port.audioStops, 0, "仍有其他设备报警时不静音")
        controller.discard(deviceId: "B")
        XCTAssertTrue(controller.activeAlarms.isEmpty)
        XCTAssertEqual(port.audioStops, 1)
    }

    func testNotificationContentRules() {
        let content = AlarmNotificationContent(
            deviceId: "01020304", deviceName: " 卧室 ", message: "温湿度超限报警"
        )
        XCTAssertEqual(content.identifier, "01020304")
        XCTAssertEqual(content.title, "[卧室] 报警")
        XCTAssertEqual(content.body, "温湿度超限报警\n设备: 卧室")
        XCTAssertEqual(content.categoryIdentifier, "alarm")
        XCTAssertEqual(AlarmNotificationContent.categoryIdentifier, "alarm")
        XCTAssertEqual(AlarmNotificationContent.stopActionIdentifier, "stop_alarm")
        let fallback = AlarmNotificationContent(
            deviceId: "01020304", deviceName: "  ", message: "无报警"
        )
        XCTAssertEqual(fallback.title, "[01020304] 报警")
        XCTAssertEqual(fallback.body, "无报警\n设备: 01020304")
    }
}
