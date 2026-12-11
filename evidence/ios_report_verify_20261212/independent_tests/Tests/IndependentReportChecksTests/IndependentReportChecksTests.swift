import Foundation
import XCTest
import AiShouHuCore

/// Independent verification of the delivered report rules on the host.
/// Test tooling only: the product package is not modified.
final class IndependentReportChecksTests: XCTestCase {

    // MARK: - Helpers

    private func calendar(_ timeZone: String) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "en_US_POSIX")
        cal.timeZone = TimeZone(identifier: timeZone)!
        return cal
    }

    private func date(
        _ cal: Calendar,
        _ year: Int, _ month: Int, _ day: Int,
        _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0
    ) -> Date {
        var c = DateComponents()
        c.year = year; c.month = month; c.day = day
        c.hour = hour; c.minute = minute; c.second = second
        return cal.date(from: c)!
    }

    private func stats(
        _ id: String, _ count: Int,
        _ minT: Double, _ maxT: Double, _ avgT: Double,
        _ minH: Double, _ maxH: Double, _ avgH: Double
    ) -> DailyStats {
        DailyStats(
            deviceId: id, count: count,
            minTemperature: minT, maxTemperature: maxT, averageTemperature: avgT,
            minHumidity: minH, maxHumidity: maxH, averageHumidity: avgH
        )
    }

    // MARK: - Report text

    func testEmptyDevicesExactTextAndNoZeroValueFakeData() {
        let text = DailyReportGenerator.generate(dateText: "2026-12-11", devices: [])
        let expected = """
        爱守护 - 早起报告

        昨日(2026-12-11)共上报 0 条数据（按条件上报，条数非等间隔），触发 0 次报警。

        暂无设备数据。

        """
        XCTAssertEqual(text, expected)
        XCTAssertFalse(text.contains("0.0°C"))
        XCTAssertFalse(text.contains("昨日无上报"))
    }

    func testMultiDeviceMixedSamplesExactText() {
        let devices: [ReportDeviceInput] = [
            ReportDeviceInput(
                deviceId: "6A002C00",
                displayName: "床头",
                stats: stats("6A002C00", 48, 19.2, 21.0, 20.1, 35.5, 39.0, 37.5),
                alarmTypes: ["emergency", "drop", "drop", "drop",
                             "threshold", "threshold", "threshold", "threshold", "threshold"]
            ),
            ReportDeviceInput(
                deviceId: "01020302",
                displayName: "a2",
                stats: stats("01020302", 10, 20.0, 21.0, 20.5, 40.0, 44.0, 42.0),
                alarmTypes: []
            ),
            ReportDeviceInput(
                deviceId: "01020301",
                displayName: "a1",
                stats: nil,
                alarmTypes: []
            ),
        ]
        let text = DailyReportGenerator.generate(dateText: "2026-12-11", devices: devices)
        let expected = """
        爱守护 - 早起报告

        昨日(2026-12-11)共上报 58 条数据（按条件上报，条数非等间隔），触发 9 次报警。

        【a1】
          - 昨日无上报

        【a2】
          - 采样 10 条
          - 温度:最低 20.0°C,最高 21.0°C,平均 20.5°C
          - 湿度:最低 40.0%,最高 44.0%,平均 42.0%

        【床头】
          - 采样 48 条
          - 温度:最低 19.2°C,最高 21.0°C,平均 20.1°C
          - 湿度:最低 35.5%,最高 39.0%,平均 37.5%
          - 报警 9 次

        建议:
          - [a2] 昨日上报 10 条；按条件上报且非等间隔，条数偏少不一定异常
          - [床头] 检测到 1 次紧急报警(温度超 65°C),建议立即排查火源
          - [床头] 温湿度下降报警 3 次,建议检查卧室通风和门窗密封
          - [床头] 温湿度超限报警 5 次,建议检查是否需要调整报警阈值或环境

        """
        XCTAssertEqual(text, expected)
        // Sorted by deviceId, not by input order.
        let a1 = text.range(of: "【a1】")!
        let a2 = text.range(of: "【a2】")!
        let bed = text.range(of: "【床头】")!
        XCTAssertLessThan(a1.lowerBound, a2.lowerBound)
        XCTAssertLessThan(a2.lowerBound, bed.lowerBound)
    }

    func testSuggestionThresholdBoundaries() {
        let acceptableStats = stats("01020304", 24, 20, 21, 20.5, 40, 41, 40.5)

        func text(alarms: [String], count: Int = 24) -> String {
            var s = acceptableStats
            if count != 24 {
                s = stats("01020304", count, 20, 21, 20.5, 40, 41, 40.5)
            }
            return DailyReportGenerator.generate(
                dateText: "2026-12-11",
                devices: [ReportDeviceInput(deviceId: "01020304", displayName: "a4", stats: s, alarmTypes: alarms)]
            )
        }

        // Emergency: >= 1.
        XCTAssertFalse(text(alarms: []).contains("紧急报警"))
        XCTAssertTrue(text(alarms: ["emergency"]).contains("检测到 1 次紧急报警(温度超 65°C)"))
        XCTAssertFalse(text(alarms: ["emergency"]).contains("下降报警"))
        XCTAssertFalse(text(alarms: ["emergency"]).contains("超限报警"))

        // Drop: >= 3.
        XCTAssertFalse(text(alarms: ["drop", "drop"]).contains("下降报警"))
        XCTAssertTrue(text(alarms: ["drop", "drop", "drop"]).contains("温湿度下降报警 3 次"))

        // Threshold: >= 5.
        XCTAssertFalse(text(alarms: ["threshold", "threshold", "threshold", "threshold"]).contains("超限报警"))
        XCTAssertTrue(text(alarms: ["threshold", "threshold", "threshold", "threshold", "threshold"])
            .contains("温湿度超限报警 5 次"))

        // Low sample suggestion: count < 24 only.
        XCTAssertTrue(text(alarms: [], count: 23).contains("昨日上报 23 条"))
        XCTAssertFalse(text(alarms: [], count: 24).contains("条数偏少"))
        XCTAssertFalse(text(alarms: [], count: 48).contains("条数偏少"))
    }

    func testDevicesWithNoSamplesDoNotFabricateStats() {
        let devices = [
            ReportDeviceInput(deviceId: "01020309", displayName: "a9", stats: nil, alarmTypes: []),
            ReportDeviceInput(deviceId: "01020301", displayName: "a1", stats: nil, alarmTypes: []),
        ]
        let text = DailyReportGenerator.generate(dateText: "2026-12-11", devices: devices)
        XCTAssertTrue(text.contains("共上报 0 条数据"))
        XCTAssertTrue(text.contains("【a1】\n  - 昨日无上报"))
        XCTAssertTrue(text.contains("【a9】\n  - 昨日无上报"))
        XCTAssertFalse(text.contains("采样 0 条"))
        XCTAssertFalse(text.contains("0.0°C"))
    }

    // MARK: - Window / scheduling boundaries

    func testMonthEndWindowShanghai() {
        let cal = calendar("Asia/Shanghai")
        let now = date(cal, 2026, 3, 1, 0, 0, 30)
        let window = ReportScheduleRules.yesterdayWindow(now: now, calendar: cal)
        XCTAssertEqual(window.dateText, "2026-02-28")
        XCTAssertEqual(window.start, date(cal, 2026, 2, 28))
        XCTAssertEqual(window.end, date(cal, 2026, 3, 1))
        XCTAssertEqual(window.endUnixSeconds - window.startUnixSeconds, 24 * 3600)
    }

    func testSpringForwardWindowIs23Hours() {
        let cal = calendar("America/New_York")
        // US DST starts 2026-03-08 02:00.
        let now = date(cal, 2026, 3, 9, 12, 0, 0)
        let window = ReportScheduleRules.yesterdayWindow(now: now, calendar: cal)
        XCTAssertEqual(window.dateText, "2026-03-08")
        XCTAssertEqual(window.endUnixSeconds - window.startUnixSeconds, 23 * 3600)
    }

    func testFallBackWindowIs25Hours() {
        let cal = calendar("America/New_York")
        // US DST ends 2026-11-01 02:00.
        let now = date(cal, 2026, 11, 2, 12, 0, 0)
        let window = ReportScheduleRules.yesterdayWindow(now: now, calendar: cal)
        XCTAssertEqual(window.dateText, "2026-11-01")
        XCTAssertEqual(window.endUnixSeconds - window.startUnixSeconds, 25 * 3600)
    }

    func testLeapDayWindow() {
        let cal = calendar("Asia/Shanghai")
        let now = date(cal, 2028, 3, 1, 8, 0, 0)
        let window = ReportScheduleRules.yesterdayWindow(now: now, calendar: cal)
        XCTAssertEqual(window.dateText, "2028-02-29")
        XCTAssertEqual(window.start, date(cal, 2028, 2, 29))
        XCTAssertEqual(window.end, date(cal, 2028, 3, 1))
    }

    func testSameInstantUsesLocalDayKey() {
        let instant = date(calendar("UTC"), 2026, 12, 11, 20, 0, 0)
        let utc = calendar("UTC")
        let shanghai = calendar("Asia/Shanghai")
        XCTAssertEqual(ReportScheduleRules.dayKey(now: instant, calendar: utc), "2026-12-11")
        XCTAssertEqual(ReportScheduleRules.dayKey(now: instant, calendar: shanghai), "2026-12-12")
        XCTAssertEqual(ReportScheduleRules.yesterdayWindow(now: instant, calendar: utc).dateText, "2026-12-10")
        XCTAssertEqual(ReportScheduleRules.yesterdayWindow(now: instant, calendar: shanghai).dateText, "2026-12-11")
    }

    func testCatchUpRule() {
        let cal = calendar("Asia/Shanghai")
        let before = date(cal, 2026, 12, 12, 6, 59, 59)
        let at = date(cal, 2026, 12, 12, 7, 0, 0)
        let after = date(cal, 2026, 12, 12, 7, 0, 1)
        XCTAssertFalse(ReportScheduleRules.shouldCatchUp(
            now: before, reportTime: "07:00", lastGeneratedDay: nil, calendar: cal))
        XCTAssertTrue(ReportScheduleRules.shouldCatchUp(
            now: at, reportTime: "07:00", lastGeneratedDay: nil, calendar: cal))
        XCTAssertTrue(ReportScheduleRules.shouldCatchUp(
            now: after, reportTime: "07:00", lastGeneratedDay: "2026-12-11", calendar: cal))
        XCTAssertFalse(ReportScheduleRules.shouldCatchUp(
            now: after, reportTime: "07:00", lastGeneratedDay: "2026-12-12", calendar: cal))
        // Invalid/missing value falls back to 07:00.
        XCTAssertTrue(ReportScheduleRules.shouldCatchUp(
            now: at, reportTime: "25:99", lastGeneratedDay: nil, calendar: cal))
        XCTAssertFalse(ReportScheduleRules.shouldCatchUp(
            now: before, reportTime: nil, lastGeneratedDay: nil, calendar: cal))
    }

    func testNextReportDateCrossesDayAndMonth() {
        let cal = calendar("Asia/Shanghai")
        let before = date(cal, 2026, 1, 31, 6, 59, 0)
        XCTAssertEqual(
            ReportScheduleRules.nextReportDate(now: before, reportTime: "07:00", calendar: cal),
            date(cal, 2026, 1, 31, 7, 0, 0)
        )
        let at = date(cal, 2026, 1, 31, 7, 0, 0)
        XCTAssertEqual(
            ReportScheduleRules.nextReportDate(now: at, reportTime: "07:00", calendar: cal),
            date(cal, 2026, 2, 1, 7, 0, 0)
        )
        let late = date(cal, 2026, 12, 31, 23, 30, 0)
        XCTAssertEqual(
            ReportScheduleRules.nextReportDate(now: late, reportTime: "07:00", calendar: cal),
            date(cal, 2027, 1, 1, 7, 0, 0)
        )
    }

    func testReportTimeParserBoundaries() {
        XCTAssertEqual(ReportScheduleRules.parseReportTime("00:00")?.hour, 0)
        XCTAssertEqual(ReportScheduleRules.parseReportTime("23:59")?.minute, 59)
        XCTAssertNil(ReportScheduleRules.parseReportTime("24:00"))
        XCTAssertNil(ReportScheduleRules.parseReportTime("07:60"))
        XCTAssertNil(ReportScheduleRules.parseReportTime("-1:00"))
        XCTAssertNil(ReportScheduleRules.parseReportTime("7"))
        XCTAssertNil(ReportScheduleRules.parseReportTime(""))
        XCTAssertNil(ReportScheduleRules.parseReportTime(nil))
        XCTAssertEqual(ReportScheduleRules.parseReportTime(" 07:00 ")?.hour, 7)
    }
}
