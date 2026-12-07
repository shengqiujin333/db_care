import XCTest
@testable import AiShouHuCore

/// 读数管线顺序、门控、episode 副作用消费与并发串行。
final class ReadingProcessingPipelineTests: XCTestCase {
    private var environment: FakeAlarmEnvironment!
    private var pipeline: ReadingProcessingPipeline!

    override func setUp() {
        super.setUp()
        environment = FakeAlarmEnvironment()
        pipeline = ReadingProcessingPipeline(environment: environment)
    }

    func testOrderMatchesDesign() {
        environment.parameters = thresholdParameters()
        _ = pipeline.process(
            deviceId: "01020304",
            temperature: 36,
            humidity: 50,
            timeSeconds: 1_700_000_000,
            source: .ble
        )
        XCTAssertEqual(
            environment.calls,
            ["baseline", "cardAlarm", "alarmEvent", "storeReading", "enqueueUpload", "cardReading", "fire", "saveEpisode"]
        )
        XCTAssertEqual(environment.lastEvaluation?.outcome, .threshold)
        XCTAssertEqual(environment.lastAlarmType, "threshold")
        XCTAssertEqual(environment.lastStoredGuardActive, true)
        XCTAssertEqual(environment.lastFireEmergency, false)
        XCTAssertEqual(environment.lastSavedState?.episodeAlarmed, true, "副作用成功后才消费 episode")
    }

    func testGuardOffStoresNothingAndDoesNotFire() {
        environment.parameters = thresholdParameters()
        environment.guardActive = false
        _ = pipeline.process(deviceId: "01020304", temperature: 36, humidity: 50, timeSeconds: 1000, source: .ble)

        XCTAssertEqual(environment.lastStoredGuardActive, false)
        XCTAssertFalse(environment.calls.contains("enqueueUpload"), "守护关闭不入上传待发箱")
        XCTAssertFalse(environment.calls.contains("fire"), "守护关闭不产生副作用")
        XCTAssertEqual(environment.lastSavedState?.episodeKey, "THRESHOLD|360|500")
        XCTAssertFalse(environment.lastSavedState?.episodeAlarmed ?? true, "守护关闭不消耗 episode")
    }

    func testEmergencyFiresEveryTimeWithoutEpisode() {
        environment.parameters = thresholdParameters()
        environment.episodeStates["01020304"] = AlarmEpisodeTracker.State(
            episodeKey: "THRESHOLD|234|358",
            episodeAlarmed: true,
            lastSideEffectAt: 1_000,
            updatedAt: 1_000
        )
        _ = pipeline.process(deviceId: "01020304", temperature: 66, humidity: 50, timeSeconds: 1000, source: .mqtt)
        _ = pipeline.process(deviceId: "01020304", temperature: 67, humidity: 50, timeSeconds: 1010, source: .mqtt)

        XCTAssertEqual(environment.fireCount, 2, "紧急每次判定都提醒")
        XCTAssertEqual(environment.lastFireEmergency, true)
        XCTAssertEqual(environment.lastAlarmType, "emergency")
        XCTAssertFalse(environment.calls.contains("saveEpisode"), "紧急不进入普通 episode")
        XCTAssertEqual(environment.lastSavedState, nil)
    }

    func testSwitchesOffDoNotConsumeEpisode() {
        environment.parameters = thresholdParameters(vibration: false, ring: false)
        _ = pipeline.process(deviceId: "01020304", temperature: 36, humidity: 50, timeSeconds: 1000, source: .ble)

        XCTAssertEqual(environment.fireCount, 0, "开关全 0 不产生副作用")
        XCTAssertEqual(environment.lastSavedState?.episodeKey, "THRESHOLD|360|500")
        XCTAssertFalse(environment.lastSavedState?.episodeAlarmed ?? true)
        XCTAssertEqual(environment.lastSavedState?.lastSideEffectAt, 0)
    }

    func testAllSideEffectsFailureDoesNotConsumeEpisode() {
        environment.parameters = thresholdParameters()
        environment.fireResult = false
        _ = pipeline.process(deviceId: "01020304", temperature: 36, humidity: 50, timeSeconds: 1000, source: .ble)

        XCTAssertEqual(environment.fireCount, 1)
        XCTAssertFalse(environment.lastSavedState?.episodeAlarmed ?? true, "全部失败不消耗")
        XCTAssertEqual(environment.lastSavedState?.lastSideEffectAt, 0)

        // 下一次同 key 读取仍应尝试（未被抑制）。
        environment.fireResult = true
        environment.nowMs += 1000
        _ = pipeline.process(deviceId: "01020304", temperature: 36, humidity: 50, timeSeconds: 1001, source: .ble)
        XCTAssertEqual(environment.fireCount, 2, "未消耗的 episode 下次同 key 重试")
        XCTAssertTrue(environment.lastSavedState?.episodeAlarmed ?? false)
    }

    func testSameKeyDoesNotFireTwice() {
        environment.parameters = thresholdParameters()
        _ = pipeline.process(deviceId: "01020304", temperature: 36, humidity: 50, timeSeconds: 1000, source: .ble)
        environment.nowMs += 120_000
        _ = pipeline.process(deviceId: "01020304", temperature: 36, humidity: 50, timeSeconds: 1120, source: .ble)
        XCTAssertEqual(environment.fireCount, 1)
    }

    func testNormalReadingWritesNoAlarmEventAndClearsEpisode() {
        environment.parameters = thresholdParameters()
        environment.episodeStates["01020304"] = AlarmEpisodeTracker.State(
            episodeKey: "THRESHOLD|360|500",
            episodeAlarmed: true,
            lastSideEffectAt: 500,
            updatedAt: environment.nowMs
        )
        _ = pipeline.process(deviceId: "01020304", temperature: 30, humidity: 50, timeSeconds: 1000, source: .ble)

        XCTAssertEqual(environment.lastEvaluation?.outcome, AlarmOutcome.none)
        XCTAssertFalse(environment.calls.contains("alarmEvent"))
        XCTAssertEqual(environment.lastSavedState?.episodeKey, nil)
        XCTAssertEqual(environment.lastSavedState?.lastSideEffectAt, 500)
    }

    func testInvalidIdAndNonFiniteValuesAreDropped() {
        let invalid = pipeline.process(deviceId: "bad", temperature: 20, humidity: 50, timeSeconds: 1, source: .ble)
        let nan = pipeline.process(deviceId: "01020304", temperature: .nan, humidity: 50, timeSeconds: 1, source: .ble)
        XCTAssertNil(invalid)
        XCTAssertNil(nan)
        XCTAssertTrue(environment.calls.isEmpty)
    }

    func testConcurrentCallsAreSerialized() {
        environment.parameters = thresholdParameters()
        environment.holdMicroseconds = 2000
        let group = DispatchGroup()
        for index in 0..<20 {
            DispatchQueue.global().async(group: group) {
                _ = self.pipeline.process(
                    deviceId: "01020304",
                    temperature: 36,
                    humidity: 50,
                    timeSeconds: 1000 + Int64(index),
                    source: .ble
                )
            }
        }
        XCTAssertEqual(group.wait(timeout: .now() + 10), .success)
        XCTAssertEqual(environment.maxConcurrentInside, 1, "管线必须串行，不能双触发")
        XCTAssertLessThanOrEqual(environment.fireCount, 1, "同 key 只允许一次副作用")
    }
}

// MARK: - 测试替身

final class FakeAlarmEnvironment: AlarmPipelineEnvironment {
    var calls: [String] = []
    var parameters = AlarmParameters(
        temperatureDrop: 2,
        humidityDrop: 1,
        temperatureMax: 35,
        temperatureMin: 29,
        humidityMax: 75,
        humidityMin: 40,
        dropEnabled: true,
        thresholdEnabled: true,
        vibrationEnabled: true,
        ringEnabled: true
    )
    var history: [AlarmSample] = []
    var guardActive = true
    var nowMs: Int64 = 1_700_000_000_000
    var fireResult = true
    var holdMicroseconds: UInt32 = 0
    var episodeStates: [String: AlarmEpisodeTracker.State] = [:]

    private(set) var lastEvaluation: AlarmEvaluation?
    private(set) var lastAlarmType: String?
    private(set) var lastStoredGuardActive: Bool?
    private(set) var lastFireEmergency: Bool?
    private(set) var lastSavedState: AlarmEpisodeTracker.State?
    private(set) var fireCount = 0

    private let lock = NSLock()
    private var inside = 0
    private(set) var maxConcurrentInside = 0

    func alarmParameters(deviceId: String) -> AlarmParameters {
        return parameters
    }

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
        if holdMicroseconds > 0 {
            usleep(holdMicroseconds)
        }
        return fireResult
    }

    func nowMilliseconds() -> Int64 {
        return nowMs
    }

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

private func thresholdParameters(vibration: Bool = true, ring: Bool = true) -> AlarmParameters {
    return AlarmParameters(
        temperatureDrop: 2,
        humidityDrop: 1,
        temperatureMax: 35,
        temperatureMin: 29,
        humidityMax: 75,
        humidityMin: 40,
        dropEnabled: true,
        thresholdEnabled: true,
        vibrationEnabled: vibration,
        ringEnabled: ring
    )
}
