import XCTest
@testable import AiShouHuCore

final class ReportWindowTests: XCTestCase {
    private func calendar(_ timeZone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(identifier: timeZone)!
        return calendar
    }

    private func date(_ text: String, timeZone: String, format: String = "yyyy-MM-dd HH:mm:ss") -> Date {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: timeZone)
        formatter.dateFormat = format
        return formatter.date(from: text)!
    }

    func testYesterdayWindowShanghaiMonthBoundary() {
        let cal = calendar("Asia/Shanghai")
        let now = date("2026-03-01 07:00:00", timeZone: "Asia/Shanghai")
        let window = ReportScheduleRules.yesterdayWindow(now: now, calendar: cal)
        XCTAssertEqual(window.dateText, "2026-02-28")
        XCTAssertEqual(window.endUnixSeconds - window.startUnixSeconds, 24 * 3600)
        XCTAssertEqual(window.startUnixSeconds, 1_772_208_000) // 2026-02-28 00:00 +08:00
    }

    func testYesterdayWindowLeapDayAndYearBoundary() {
        let cal = calendar("Asia/Shanghai")
        let leap = ReportScheduleRules.yesterdayWindow(
            now: date("2024-03-01 00:00:01", timeZone: "Asia/Shanghai"),
            calendar: cal
        )
        XCTAssertEqual(leap.dateText, "2024-02-29")
        let year = ReportScheduleRules.yesterdayWindow(
            now: date("2026-01-01 08:00:00", timeZone: "Asia/Shanghai"),
            calendar: cal
        )
        XCTAssertEqual(year.dateText, "2025-12-31")
    }

    func testYesterdayWindowUsesCalendarNotFixed24HoursAroundDST() {
        // 美国 DST 春季前进：2026-03-08 本地日只有 23 小时；窗口应仍是“昨日整日”而非 now-24h。
        let cal = calendar("America/New_York")
        let now = date("2026-03-09 07:00:00", timeZone: "America/New_York")
        let window = ReportScheduleRules.yesterdayWindow(now: now, calendar: cal)
        XCTAssertEqual(window.dateText, "2026-03-08")
        XCTAssertEqual(window.endUnixSeconds - window.startUnixSeconds, 23 * 3600)
    }

    func testUTCDayKeyDiffersFromShanghai() {
        let instant = date("2026-12-07 16:30:00", timeZone: "UTC")
        XCTAssertEqual(ReportScheduleRules.dayKey(now: instant, calendar: calendar("UTC")), "2026-12-07")
        XCTAssertEqual(ReportScheduleRules.dayKey(now: instant, calendar: calendar("Asia/Shanghai")), "2026-12-08")
    }

    func testReportTimeParsingAndDefault() {
        XCTAssertEqual(ReportScheduleRules.parseReportTime("07:00")?.hour, 7)
        XCTAssertEqual(ReportScheduleRules.parseReportTime("7:05")?.minute, 5)
        XCTAssertNil(ReportScheduleRules.parseReportTime("24:00"))
        XCTAssertNil(ReportScheduleRules.parseReportTime("07:60"))
        XCTAssertNil(ReportScheduleRules.parseReportTime(""))
        XCTAssertNil(ReportScheduleRules.parseReportTime(nil))
    }

    func testNextReportDateTodayOrTomorrow() {
        let cal = calendar("Asia/Shanghai")
        let before = date("2026-12-07 06:30:00", timeZone: "Asia/Shanghai")
        let beforeNext = ReportScheduleRules.nextReportDate(now: before, reportTime: "07:00", calendar: cal)
        XCTAssertEqual(
            ReportScheduleRules.dayKey(now: beforeNext, calendar: cal),
            "2026-12-07"
        )

        let after = date("2026-12-07 07:01:00", timeZone: "Asia/Shanghai")
        let afterNext = ReportScheduleRules.nextReportDate(now: after, reportTime: "07:00", calendar: cal)
        XCTAssertEqual(
            ReportScheduleRules.dayKey(now: afterNext, calendar: cal),
            "2026-12-08"
        )

        let invalid = ReportScheduleRules.nextReportDate(now: before, reportTime: "bad", calendar: cal)
        XCTAssertEqual(ReportScheduleRules.parseReportTime("07:00")?.hour, 7)
        XCTAssertTrue(invalid > before)
    }

    func testCatchUpOnlyAfterReportTimeAndOncePerDay() {
        let cal = calendar("Asia/Shanghai")
        let early = date("2026-12-07 06:59:59", timeZone: "Asia/Shanghai")
        XCTAssertFalse(
            ReportScheduleRules.shouldCatchUp(
                now: early, reportTime: "07:00", lastGeneratedDay: nil, calendar: cal
            )
        )
        let due = date("2026-12-07 07:00:00", timeZone: "Asia/Shanghai")
        XCTAssertTrue(
            ReportScheduleRules.shouldCatchUp(
                now: due, reportTime: "07:00", lastGeneratedDay: "2026-12-06", calendar: cal
            )
        )
        XCTAssertFalse(
            ReportScheduleRules.shouldCatchUp(
                now: due, reportTime: "07:00", lastGeneratedDay: "2026-12-07", calendar: cal
            )
        )
    }
}
