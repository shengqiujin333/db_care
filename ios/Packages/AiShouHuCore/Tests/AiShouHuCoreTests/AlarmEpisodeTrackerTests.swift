import XCTest
@testable import AiShouHuCore

/// 普通报警 episode 去重矩阵（同值/变值/类型/清除/守护关闭/900 s floor/24 h 过期/损坏/紧急排除）。
final class AlarmEpisodeTrackerTests: XCTestCase {
    private let baseNow: Int64 = 1_700_000_000_000 // ms
    private let keyThreshold = "THRESHOLD|234|358"

    private func evaluate(
        state: AlarmEpisodeTracker.State?,
        outcome: AlarmOutcome = .threshold,
        t10: Int? = 234,
        h10: Int? = 358,
        now: Int64? = nil,
        guardOn: Bool = true
    ) -> AlarmEpisodeTracker.Decision {
        return AlarmEpisodeTracker.onEvaluation(
            state: state,
            outcome: outcome,
            temperatureX10: t10,
            humidityX10: h10,
            nowMilliseconds: now ?? baseNow,
            guardOn: guardOn
        )
    }

    func testFirstOrdinaryAlarmFiresAndSecondDoesNot() {
        let first = evaluate(state: nil)
        XCTAssertTrue(first.fireSideEffect)
        XCTAssertEqual(first.reason, .fire)
        XCTAssertEqual(first.nextState.episodeKey, keyThreshold)
        XCTAssertFalse(first.nextState.episodeAlarmed)

        let fired = AlarmEpisodeTracker.onSideEffectFired(first.nextState, nowMilliseconds: baseNow)
        XCTAssertTrue(fired.episodeAlarmed)
        XCTAssertEqual(fired.lastSideEffectAt, baseNow)

        let second = evaluate(state: fired)
        XCTAssertFalse(second.fireSideEffect)
        XCTAssertEqual(second.reason, .episodeAlreadyAlarmed)
        XCTAssertEqual(second.nextState.episodeKey, keyThreshold)
    }

    func testDifferentQuantizedValueCreatesNewEpisodeButHonorsFloor() {
        let fired = AlarmEpisodeTracker.onSideEffectFired(evaluate(state: nil).nextState, nowMilliseconds: baseNow)

        // 温度 ×10 变化 1 → 新 key；但 floor 未到（<900 s）。
        let changed = evaluate(state: fired, t10: 235, now: baseNow + 100_000)
        XCTAssertTrue(changed.fireSideEffect == false)
        XCTAssertEqual(changed.reason, .floorNotElapsed)
        XCTAssertEqual(changed.nextState.episodeKey, "THRESHOLD|235|358")

        // 900 s 后新 key 可以触发。
        let afterFloor = evaluate(state: fired, t10: 235, now: baseNow + 900_000)
        XCTAssertTrue(afterFloor.fireSideEffect)
    }

    func testTypeChangeCreatesNewEpisode() {
        let fired = AlarmEpisodeTracker.onSideEffectFired(evaluate(state: nil).nextState, nowMilliseconds: baseNow)
        let drop = evaluate(state: fired, outcome: .drop, now: baseNow + 900_000)
        XCTAssertTrue(drop.fireSideEffect)
        XCTAssertEqual(drop.nextState.episodeKey, "DROP|234|358")
    }

    func testGuardOffRecordsKeyWithoutConsuming() {
        let decision = evaluate(state: nil, guardOn: false)
        XCTAssertFalse(decision.fireSideEffect)
        XCTAssertEqual(decision.reason, .guardOff)
        XCTAssertEqual(decision.nextState.episodeKey, keyThreshold)
        XCTAssertFalse(decision.nextState.episodeAlarmed)
        XCTAssertEqual(decision.nextState.lastSideEffectAt, 0)

        // 守护恢复后同 key 仍可触发（未被消费）。
        let after = evaluate(state: decision.nextState, guardOn: true)
        XCTAssertTrue(after.fireSideEffect)
    }

    func testFloorBoundaries() {
        let fired = AlarmEpisodeTracker.onSideEffectFired(evaluate(state: nil).nextState, nowMilliseconds: baseNow)

        XCTAssertFalse(evaluate(state: fired, t10: 240, now: baseNow + 899_999).fireSideEffect)
        XCTAssertTrue(evaluate(state: fired, t10: 241, now: baseNow + 900_000).fireSideEffect)
        XCTAssertTrue(evaluate(state: fired, t10: 242, now: baseNow + 900_001).fireSideEffect)
    }

    func testClearingResetsKeyButKeepsLastSideEffect() {
        let fired = AlarmEpisodeTracker.onSideEffectFired(evaluate(state: nil).nextState, nowMilliseconds: baseNow)
        let cleared = AlarmEpisodeTracker.cleared(fired, nowMilliseconds: baseNow + 1000)
        XCTAssertNil(cleared.episodeKey)
        XCTAssertFalse(cleared.episodeAlarmed)
        XCTAssertEqual(cleared.lastSideEffectAt, baseNow, "900 s floor 继续生效")

        // 清除后同 key 立即读取：floor 未到 → 不触发。
        let immediate = evaluate(state: cleared, now: baseNow + 2000)
        XCTAssertFalse(immediate.fireSideEffect)
        XCTAssertEqual(immediate.reason, .floorNotElapsed)
    }

    func testNormalOutcomeClearsEpisodeButKeepsLastSideEffect() {
        let fired = AlarmEpisodeTracker.onSideEffectFired(evaluate(state: nil).nextState, nowMilliseconds: baseNow)
        let normal = evaluate(state: fired, outcome: .none, now: baseNow + 1000)
        XCTAssertFalse(normal.fireSideEffect)
        XCTAssertEqual(normal.reason, .noAlarm)
        XCTAssertNil(normal.nextState.episodeKey)
        XCTAssertEqual(normal.nextState.lastSideEffectAt, baseNow)
    }

    func testNotConfiguredClearsEpisode() {
        let fired = AlarmEpisodeTracker.onSideEffectFired(evaluate(state: nil).nextState, nowMilliseconds: baseNow)
        let notConfigured = evaluate(state: fired, outcome: .notConfigured, now: baseNow + 1000)
        XCTAssertNil(notConfigured.nextState.episodeKey)
        XCTAssertFalse(notConfigured.nextState.episodeAlarmed)
    }

    func testExpiredStateIsTreatedAsEmpty() {
        let old = AlarmEpisodeTracker.State(
            episodeKey: keyThreshold,
            episodeAlarmed: true,
            lastSideEffectAt: baseNow,
            updatedAt: baseNow
        )
        // 超过 24 h → 过期；即使 floor 已过也应视为新 episode。
        let now = baseNow + 24 * 60 * 60 * 1000 + 1
        let decision = evaluate(state: old, now: now)
        XCTAssertEqual(decision.reason, .fire, "过期状态不得永久抑制")
        XCTAssertTrue(decision.fireSideEffect)
    }

    func testCorruptedStateTextIsRejected() {
        XCTAssertNil(AlarmEpisodeTracker.decode(nil))
        XCTAssertNil(AlarmEpisodeTracker.decode(""))
        XCTAssertNil(AlarmEpisodeTracker.decode("v2|THRESHOLD|1|2|0|1|2"))
        XCTAssertNil(AlarmEpisodeTracker.decode("v1|THRESHOLD|1|2|0|x|2"))
        XCTAssertNil(AlarmEpisodeTracker.decode("v1||1|5|6"), "alarmed=1 且无 key 自相矛盾")
        XCTAssertNil(AlarmEpisodeTracker.decode("v1|OTHER|1|2|0|5|6"))
        XCTAssertNil(AlarmEpisodeTracker.decode("v1|THRESHOLD|a|b|0|5|6"))
    }

    func testEncodeDecodeRoundTrip() throws {
        let state = AlarmEpisodeTracker.State(
            episodeKey: "DROP|-50|358",
            episodeAlarmed: true,
            lastSideEffectAt: 1234,
            updatedAt: 5678
        )
        let encoded = AlarmEpisodeTracker.encode(state)
        XCTAssertEqual(encoded, "v1|DROP|-50|358|1|1234|5678")
        XCTAssertEqual(AlarmEpisodeTracker.decode(encoded), state)

        let empty = AlarmEpisodeTracker.State(episodeKey: nil, episodeAlarmed: false, lastSideEffectAt: 0, updatedAt: 9)
        XCTAssertEqual(AlarmEpisodeTracker.decode(AlarmEpisodeTracker.encode(empty)), empty)
    }

    func testEmergencyIsExcludedFromOrdinaryEpisode() {
        let fired = AlarmEpisodeTracker.onSideEffectFired(evaluate(state: nil).nextState, nowMilliseconds: baseNow)
        let emergency = evaluate(state: fired, outcome: .emergency, t10: 660, h10: 550)
        XCTAssertFalse(emergency.fireSideEffect)
        XCTAssertEqual(emergency.reason, .noAlarm)
        XCTAssertEqual(emergency.nextState.episodeKey, keyThreshold, "紧急不改变普通 episode")
        XCTAssertEqual(emergency.nextState.episodeAlarmed, true)
        XCTAssertEqual(emergency.nextState.lastSideEffectAt, baseNow, "紧急不更新普通 lastSideEffectAt")
    }

    func testNonFiniteValuesDoNotCreateEpisode() {
        let decision = evaluate(state: nil, t10: nil, h10: 358)
        XCTAssertFalse(decision.fireSideEffect)
        XCTAssertNil(decision.nextState.episodeKey)
        XCTAssertNil(AlarmEpisodeTracker.quantizeX10(.nan))
        XCTAssertNil(AlarmEpisodeTracker.quantizeX10(.infinity))
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(23.15), 232)
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(-0.5), -5)
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(0), 0)
        // Kotlin roundToInt 语义：半值向 +∞（Swift 默认远离 0 在负半值上不同）。
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(-0.15), -1)
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(0.15), 2)
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(-1.5), -15)
    }
}
