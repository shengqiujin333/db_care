import XCTest
@testable import AiShouHuCore

/// IOS-GRD-03：守护状态编码、剩余秒数与到期/非法/跨日处理。
final class GuardCountdownTests: XCTestCase {
    private let timeZone = TimeZone(secondsFromGMT: 8 * 3600)!

    private func date(_ text: String) -> Date {
        guard let value = GuardCountdown.formatter(timeZone: timeZone).date(from: text) else {
            fatalError("测试输入必须是合法时间：\(text)")
        }
        return value
    }

    func testMeasureStateEncodingKeepsAndroidNames() {
        XCTAssertEqual(GuardState.running.rawValue, "stopping")
        XCTAssertEqual(GuardState.stopped.rawValue, "starting")
        XCTAssertEqual(GuardState(stored: "stopping"), .running)
        XCTAssertEqual(GuardState(stored: "starting"), .stopped)
        XCTAssertEqual(GuardState(stored: "anything"), .stopped)
        XCTAssertEqual(GuardState(stored: nil), .stopped)
        XCTAssertEqual(GuardCountdown.measureStateKey, "measure_state")
        XCTAssertEqual(GuardCountdown.finishTimeKey, "finish_guard_time")
    }

    func testRemainingIsFinishMinusNowWithoutMultiplier() {
        let now = date("2026-12-02 22:00:00")
        let finish = date("2026-12-02 22:30:00")

        // P-09 回归守卫：30 分钟必须是 1800 秒；Android 恢复路径把分钟当小时会得到 108000 秒。
        XCTAssertEqual(GuardCountdown.remainingSeconds(finish: finish, now: now), 1_800)
        XCTAssertNotEqual(GuardCountdown.remainingSeconds(finish: finish, now: now), 1_800 * 60)
    }

    func testStatusRunningExpiredAndStopped() {
        let now = date("2026-12-02 22:00:00")

        let running = GuardCountdown.status(
            storedMeasureState: "stopping",
            storedFinishTime: "2026-12-02 23:00:00",
            now: now,
            timeZone: timeZone
        )
        XCTAssertEqual(running, .running(remainingSeconds: 3_600))

        let expired = GuardCountdown.status(
            storedMeasureState: "stopping",
            storedFinishTime: "2026-12-02 21:59:00",
            now: now,
            timeZone: timeZone
        )
        XCTAssertEqual(expired, .expired(overdueSeconds: 60))

        let stopped = GuardCountdown.status(
            storedMeasureState: "starting",
            storedFinishTime: "2026-12-02 23:00:00",
            now: now,
            timeZone: timeZone
        )
        XCTAssertEqual(stopped, .stopped)

        let missingState = GuardCountdown.status(
            storedMeasureState: nil,
            storedFinishTime: "2026-12-02 23:00:00",
            now: now,
            timeZone: timeZone
        )
        XCTAssertEqual(missingState, .stopped)
    }

    func testInvalidFinishStringsAreReportedNotTreatedAsRunning() {
        let now = date("2026-12-02 22:00:00")

        XCTAssertEqual(
            GuardCountdown.status(
                storedMeasureState: "stopping",
                storedFinishTime: "not-a-time",
                now: now,
                timeZone: timeZone
            ),
            .invalidFinishTime(raw: "not-a-time")
        )
        XCTAssertEqual(
            GuardCountdown.status(
                storedMeasureState: "stopping",
                storedFinishTime: "",
                now: now,
                timeZone: timeZone
            ),
            .invalidFinishTime(raw: "")
        )
        XCTAssertEqual(
            GuardCountdown.status(
                storedMeasureState: "stopping",
                storedFinishTime: nil,
                now: now,
                timeZone: timeZone
            ),
            .invalidFinishTime(raw: "")
        )
        XCTAssertNil(GuardCountdown.parse("2026/12/02 22:00:00", timeZone: timeZone), "分隔符不符必须拒绝")
        XCTAssertNil(GuardCountdown.parse("2026-12-02T22:00:00", timeZone: timeZone))
        XCTAssertNil(GuardCountdown.parse("2026-02-30 10:00:00", timeZone: timeZone), "不存在的日期不得被进位接受")
        XCTAssertNil(GuardCountdown.parse("2026-12-02 24:00:00", timeZone: timeZone), "24 点不得被接受")
    }

    func testCrossDayFinishKeepsDateAndRemaining() throws {
        let now = date("2026-12-02 23:30:00")
        let transition = try XCTUnwrap(GuardCountdown.startTransition(now: now, hours: 2, timeZone: timeZone))

        XCTAssertEqual(transition.state, .running)
        XCTAssertEqual(transition.finishTime, "2026-12-03 01:30:00", "跨日必须进位到次日，不能回绕")

        let status = GuardCountdown.status(
            storedMeasureState: transition.state.rawValue,
            storedFinishTime: transition.finishTime,
            now: now,
            timeZone: timeZone
        )
        XCTAssertEqual(status, .running(remainingSeconds: 7_200))
    }

    func testFractionalGuardHoursMatchAndroidHourPlusMinuteAddition() throws {
        let now = date("2026-12-02 20:00:00")

        let oneAndHalf = try XCTUnwrap(GuardCountdown.startTransition(now: now, hours: 1.5, timeZone: timeZone))
        XCTAssertEqual(oneAndHalf.finishTime, "2026-12-02 21:30:00")

        let oneDecimal = try XCTUnwrap(GuardCountdown.startTransition(now: now, hours: 0.1, timeZone: timeZone))
        XCTAssertEqual(oneDecimal.finishTime, "2026-12-02 20:06:00", "0.1 h = 6 min（分钟截断，与 Android 一致）")
    }

    func testInvalidGuardHoursProduceNoTransition() {
        let now = date("2026-12-02 20:00:00")
        XCTAssertNil(GuardCountdown.startTransition(now: now, hours: -1, timeZone: timeZone))
        XCTAssertNil(GuardCountdown.startTransition(now: now, hours: Double.nan, timeZone: timeZone))
        XCTAssertNil(GuardCountdown.startTransition(now: now, hours: Double.infinity, timeZone: timeZone))
    }

    func testStopTransitionWritesStoppedStateAndNow() {
        let now = date("2026-12-02 22:10:11")
        let transition = GuardCountdown.stopTransition(now: now, timeZone: timeZone)
        XCTAssertEqual(transition.state, .stopped)
        XCTAssertEqual(transition.finishTime, "2026-12-02 22:10:11")

        XCTAssertEqual(
            GuardCountdown.status(
                storedMeasureState: transition.state.rawValue,
                storedFinishTime: transition.finishTime,
                now: now,
                timeZone: timeZone
            ),
            .stopped
        )
    }

    func testFormatParseRoundTripUsesSecondResolution() {
        let now = date("2026-12-02 22:00:00")
        let text = GuardCountdown.format(date: now, timeZone: timeZone)
        XCTAssertEqual(text, "2026-12-02 22:00:00")
        XCTAssertEqual(GuardCountdown.parse(text, timeZone: timeZone), now)
        XCTAssertEqual(GuardCountdown.remainingSeconds(finish: now, now: now), 0)
    }

    func testDisplayTextIsBoundedAtZero() {
        XCTAssertEqual(GuardCountdown.displayText(remainingSeconds: 3_661), "01:01:01")
        XCTAssertEqual(GuardCountdown.displayText(remainingSeconds: 0), "00:00:00")
        XCTAssertEqual(GuardCountdown.displayText(remainingSeconds: -42), "00:00:00")
        XCTAssertEqual(GuardCountdown.displayText(remainingSeconds: 28_800), "08:00:00")
    }
}
