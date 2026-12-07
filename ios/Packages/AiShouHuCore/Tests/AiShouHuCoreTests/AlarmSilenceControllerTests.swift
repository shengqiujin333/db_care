import XCTest
@testable import AiShouHuCore

/// 副作用状态机与统一静音（停止按钮/守护停止/到期/点击/通知动作共用同一入口）。
final class AlarmSilenceControllerTests: XCTestCase {
    private var port: FakeAlarmSideEffectPort!
    private var controller: AlarmSilenceController!
    private var now: Int64 = 1_700_000_000_000

    override func setUp() {
        super.setUp()
        port = FakeAlarmSideEffectPort()
        controller = AlarmSilenceController(port: port, clock: { self.now })
    }

    private func evaluation(_ outcome: AlarmOutcome) -> AlarmEvaluation {
        return AlarmEvaluation(outcome: outcome, message: outcome.message, severity: outcome.severity)
    }

    private func fire(
        deviceId: String = "01020304",
        outcome: AlarmOutcome = .threshold,
        ring: Bool = true,
        vibration: Bool = true,
        emergency: Bool = false
    ) -> Bool {
        return controller.fire(
            deviceId: deviceId,
            deviceName: "客厅",
            evaluation: evaluation(outcome),
            ringEnabled: ring,
            vibrationEnabled: vibration,
            emergency: emergency
        )
    }

    func testFireStartsNotificationAudioAndVibration() {
        XCTAssertTrue(fire())
        XCTAssertEqual(port.posted.count, 1)
        XCTAssertEqual(port.posted.first?.title, "[客厅] 报警")
        XCTAssertEqual(port.audioStarts, 1)
        XCTAssertEqual(port.vibrationStarts, 1)
        XCTAssertTrue(controller.isRinging)
        XCTAssertEqual(controller.activeAlarms["01020304"]?.message, "温湿度超限报警")
        XCTAssertEqual(controller.activeAlarms["01020304"]?.severity, .warning)
        XCTAssertEqual(controller.activeAlarms["01020304"]?.startedAtMilliseconds, now)
    }

    func testOrdinaryAlarmHonorsSwitches() {
        XCTAssertTrue(fire(ring: false, vibration: true))
        XCTAssertEqual(port.audioStarts, 0)
        XCTAssertEqual(port.vibrationStarts, 1)
        XCTAssertEqual(port.posted.count, 1)

        XCTAssertTrue(fire(deviceId: "0A0B0C0D", ring: true, vibration: false))
        XCTAssertEqual(port.audioStarts, 1)
        XCTAssertEqual(port.vibrationStarts, 1)
    }

    func testEmergencyIgnoresSwitches() {
        XCTAssertTrue(fire(outcome: .emergency, ring: false, vibration: false, emergency: true))
        XCTAssertEqual(port.audioStarts, 1)
        XCTAssertEqual(port.vibrationStarts, 1)
        XCTAssertTrue(controller.activeAlarms["01020304"]?.isEmergency ?? false)
    }

    func testSilenceStopsOnceAndIsIdempotent() {
        _ = fire()
        XCTAssertTrue(controller.silence(reason: .stopButton))
        XCTAssertEqual(port.audioStops, 1)
        XCTAssertEqual(port.vibrationStops, 1)
        XCTAssertFalse(controller.isRinging)
        XCTAssertTrue(controller.activeAlarms.isEmpty)
        XCTAssertEqual(controller.silenceCount, 1)
        XCTAssertEqual(controller.lastSilenceReason, .stopButton)

        XCTAssertFalse(controller.silence(reason: .userTap), "重复静音为无操作")
        XCTAssertEqual(port.audioStops, 1)
        XCTAssertEqual(controller.silenceCount, 1)
        XCTAssertEqual(controller.lastSilenceReason, .stopButton, "无操作不覆盖原因")
    }

    func testSilenceWithoutAlarmIsNoOp() {
        XCTAssertFalse(controller.silence(reason: .guardStopped))
        XCTAssertEqual(port.audioStops, 0)
        XCTAssertEqual(port.vibrationStops, 0)
    }

    func testAllSideEffectsFailingDoesNotMarkRinging() {
        port.notificationSucceeds = false
        port.audioSucceeds = false
        port.vibrationSucceeds = false
        XCTAssertFalse(fire())
        XCTAssertFalse(controller.isRinging)
        XCTAssertTrue(controller.activeAlarms.isEmpty)
        XCTAssertEqual(controller.fireFailureCount, 1)
        XCTAssertFalse(controller.silence(reason: .userTap))
    }

    func testNotificationOnlyStillCountsAsSuccess() {
        port.audioSucceeds = false
        port.vibrationSucceeds = false
        XCTAssertTrue(fire())
        XCTAssertEqual(port.posted.count, 1)
        XCTAssertFalse(controller.isRinging, "没有音频/震动时不应显示停止报警横幅")
        XCTAssertEqual(controller.activeAlarms.count, 1)
        XCTAssertTrue(controller.silence(reason: .userTap))
    }

    func testEverySilenceSourceUsesSameEntry() {
        for reason in [AlarmSilenceReason.stopButton, .guardStopped, .countdownExpiry, .notificationAction] {
            _ = fire(deviceId: "0102030\(reason.rawValue.count)")
            XCTAssertTrue(controller.silence(reason: reason))
            XCTAssertEqual(controller.lastSilenceReason, reason)
        }
        XCTAssertEqual(port.audioStops, 4)
        XCTAssertEqual(port.vibrationStops, 4)
    }

    func testDiscardStopsWhenLastDeviceRemoved() {
        _ = fire(deviceId: "01020304")
        controller.discard(deviceId: "01020304")
        XCTAssertFalse(controller.isRinging)
        XCTAssertEqual(port.audioStops, 1)
        XCTAssertEqual(controller.silenceCount, 0, "删除设备不是用户静音")
    }

    func testConcurrentSilenceIsSafe() {
        _ = fire()
        let group = DispatchGroup()
        for index in 0..<20 {
            DispatchQueue.global().async(group: group) {
                _ = self.controller.silence(reason: index % 2 == 0 ? .userTap : .guardStopped)
            }
        }
        XCTAssertEqual(group.wait(timeout: .now() + 5), .success)
        XCTAssertEqual(port.audioStops, 1)
        XCTAssertEqual(controller.silenceCount, 1)
    }
}

final class FakeAlarmSideEffectPort: AlarmSideEffectPort {
    var posted: [AlarmNotificationContent] = []
    var audioStarts = 0
    var audioStops = 0
    var vibrationStarts = 0
    var vibrationStops = 0
    var notificationSucceeds = true
    var audioSucceeds = true
    var vibrationSucceeds = true

    func startAudio() -> Bool {
        audioStarts += 1
        return audioSucceeds
    }

    func startVibration() -> Bool {
        vibrationStarts += 1
        return vibrationSucceeds
    }

    func stopAudio() {
        audioStops += 1
    }

    func stopVibration() {
        vibrationStops += 1
    }

    func postNotification(_ content: AlarmNotificationContent) -> Bool {
        posted.append(content)
        return notificationSucceeds
    }
}
