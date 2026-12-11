import XCTest
@testable import AiShouHuCore

final class UIParityRulesTests: XCTestCase {
    func testSettingsNumbers() {
        for text in ["0", "100", "0.1", "99.99", "35.00"] {
            XCTAssertTrue(UIParityRules.isValidSettingsNumber(text), text)
        }
        for text in ["", "-1", "100.01", "1.234", "abc", "1.", ".5", "  ", "1e2"] {
            XCTAssertFalse(UIParityRules.isValidSettingsNumber(text), text)
        }
        XCTAssertEqual(UIParityRules.settingsInvalidMessage, "输入 0 到 100的整数或者一位小数.")
    }

    func testDetailRange() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertNil(UIParityRules.detailRangeError(start: start, end: start.addingTimeInterval(24 * 3600)))
        XCTAssertNil(UIParityRules.detailRangeError(start: start, end: start.addingTimeInterval(3600)))
        XCTAssertEqual(
            UIParityRules.detailRangeError(start: start, end: start.addingTimeInterval(24 * 3600 + 1)),
            "时间范围必须在 24 小时以内"
        )
        XCTAssertEqual(
            UIParityRules.detailRangeError(start: start, end: start),
            "时间范围必须在 24 小时以内"
        )
    }

    func testAccountRules() {
        XCTAssertTrue(UIParityRules.isValidPhone("13800138000"))
        XCTAssertFalse(UIParityRules.isValidPhone("12800138000"))
        XCTAssertFalse(UIParityRules.isValidPhone("1380013800"))
        XCTAssertTrue(UIParityRules.isValidVerificationCode("123456"))
        XCTAssertFalse(UIParityRules.isValidVerificationCode("12345"))
        XCTAssertTrue(UIParityRules.isValidPassword("abc123!@"))
        XCTAssertFalse(UIParityRules.isValidPassword("12345"))
        XCTAssertFalse(UIParityRules.isValidPassword("密码123456"))
        XCTAssertEqual(UIParityRules.supportEmail, "snack_yx@126.com")
    }

    func testReportNoDevices() {
        let text = DailyReportGenerator.generate(dateText: "2026-12-07", devices: [])
        XCTAssertTrue(text.contains("爱守护 - 早起报告"))
        XCTAssertTrue(text.contains("昨日(2026-12-07)共上报 0 条数据"))
        XCTAssertTrue(text.contains("暂无设备数据。"))
        XCTAssertFalse(text.contains("0.0°C"))
    }

    func testReportSectionsAndSuggestions() {
        let stats = DailyStats(
            deviceId: "01020304",
            count: 10,
            minTemperature: 20.04,
            maxTemperature: 30.06,
            averageTemperature: 25.0,
            minHumidity: 40,
            maxHumidity: 60,
            averageHumidity: 50
        )
        let text = DailyReportGenerator.generate(
            dateText: "2026-12-07",
            devices: [
                ReportDeviceInput(
                    deviceId: "01020304",
                    displayName: "客厅",
                    stats: stats,
                    alarmTypes: ["emergency", "drop", "drop", "drop", "threshold"]
                )
            ]
        )
        XCTAssertTrue(text.contains("【客厅】"))
        XCTAssertTrue(text.contains("采样 10 条"))
        XCTAssertTrue(text.contains("温度:最低 20.0°C,最高 30.1°C,平均 25.0°C"))
        XCTAssertTrue(text.contains("湿度:最低 40.0%,最高 60.0%,平均 50.0%"))
        XCTAssertTrue(text.contains("报警 5 次"))
        XCTAssertTrue(text.contains("检测到 1 次紧急报警"))
        XCTAssertTrue(text.contains("温湿度下降报警 3 次"))
        XCTAssertTrue(text.contains("温湿度超限报警 1 次") == false)
        XCTAssertTrue(text.contains("昨日上报 10 条；按条件上报且非等间隔"))
    }

    func testReportNoSamplesUsesNoDataText() {
        let text = DailyReportGenerator.generate(
            dateText: "2026-12-07",
            devices: [ReportDeviceInput(deviceId: "01020304", displayName: "01020304", stats: nil, alarmTypes: [])]
        )
        XCTAssertTrue(text.contains("【01020304】"))
        XCTAssertTrue(text.contains("昨日无上报"))
        XCTAssertFalse(text.contains("采样 0 条"))
    }

    func testReportMultiDeviceOrderingAndAllSuggestionThresholds() {
        let low = DailyStats(
            deviceId: "01020302",
            count: 10,
            minTemperature: 20,
            maxTemperature: 20,
            averageTemperature: 20,
            minHumidity: 40,
            maxHumidity: 40,
            averageHumidity: 40
        )
        let normal = DailyStats(
            deviceId: "01020303",
            count: 25,
            minTemperature: 19,
            maxTemperature: 19,
            averageTemperature: 19,
            minHumidity: 35,
            maxHumidity: 35,
            averageHumidity: 35
        )
        let text = DailyReportGenerator.generate(
            dateText: "2026-12-11",
            devices: [
                ReportDeviceInput(
                    deviceId: "01020303",
                    displayName: "床头",
                    stats: normal,
                    alarmTypes: ["emergency", "drop", "drop", "drop", "threshold", "threshold", "threshold", "threshold", "threshold"]
                ),
                ReportDeviceInput(
                    deviceId: "01020301",
                    displayName: "a1",
                    stats: nil,
                    alarmTypes: []
                ),
                ReportDeviceInput(
                    deviceId: "01020302",
                    displayName: "a2",
                    stats: low,
                    alarmTypes: []
                )
            ]
        )
        XCTAssertTrue(text.contains("昨日(2026-12-11)共上报 35 条数据"), text)
        XCTAssertTrue(text.contains("触发 9 次报警"), text)
        // 设备按 deviceId 排序，即使输入顺序是 03/01/02。
        let a1 = text.range(of: "【a1】")
        let a2 = text.range(of: "【a2】")
        let bed = text.range(of: "【床头】")
        XCTAssertNotNil(a1)
        XCTAssertNotNil(a2)
        XCTAssertNotNil(bed)
        XCTAssertTrue(a1!.lowerBound < a2!.lowerBound)
        XCTAssertTrue(a2!.lowerBound < bed!.lowerBound)
        XCTAssertTrue(text.contains("昨日无上报"), text)
        XCTAssertFalse(text.contains("采样 0 条"), text)
        XCTAssertTrue(text.contains("[a2] 昨日上报 10 条；按条件上报且非等间隔，条数偏少不一定异常"), text)
        XCTAssertTrue(text.contains("[床头] 检测到 1 次紧急报警(温度超 65°C),建议立即排查火源"), text)
        XCTAssertTrue(text.contains("[床头] 温湿度下降报警 3 次,建议检查卧室通风和门窗密封"), text)
        XCTAssertTrue(text.contains("[床头] 温湿度超限报警 5 次,建议检查是否需要调整报警阈值或环境"), text)
        XCTAssertFalse(text.contains("[a2] 温湿度超限报警"), text)
    }

    func testReportThresholdSuggestionBoundaryFourAndFive() {
        let stats = DailyStats(
            deviceId: "01020304",
            count: 24,
            minTemperature: 20,
            maxTemperature: 20,
            averageTemperature: 20,
            minHumidity: 40,
            maxHumidity: 40,
            averageHumidity: 40
        )
        let four = DailyReportGenerator.generate(
            dateText: "2026-12-11",
            devices: [
                ReportDeviceInput(
                    deviceId: "01020304",
                    displayName: "客厅",
                    stats: stats,
                    alarmTypes: Array(repeating: "threshold", count: 4)
                )
            ]
        )
        XCTAssertFalse(four.contains("温湿度超限报警 4 次"), four)

        let five = DailyReportGenerator.generate(
            dateText: "2026-12-11",
            devices: [
                ReportDeviceInput(
                    deviceId: "01020304",
                    displayName: "客厅",
                    stats: stats,
                    alarmTypes: Array(repeating: "threshold", count: 5)
                )
            ]
        )
        XCTAssertTrue(five.contains("[客厅] 温湿度超限报警 5 次,建议检查是否需要调整报警阈值或环境"), five)
        XCTAssertFalse(five.contains("条数偏少不一定异常"), "24 条不触发样本<24 建议")
    }

    func testReportNoSamplesAcrossMultipleDevices() {
        let text = DailyReportGenerator.generate(
            dateText: "2026-12-11",
            devices: [
                ReportDeviceInput(deviceId: "01020301", displayName: "a1", stats: nil, alarmTypes: []),
                ReportDeviceInput(deviceId: "01020302", displayName: "a2", stats: nil, alarmTypes: [])
            ]
        )
        XCTAssertEqual(text.components(separatedBy: "昨日无上报").count - 1, 2, text)
        XCTAssertTrue(text.contains("共上报 0 条数据"), text)
        XCTAssertFalse(text.contains("采样 0 条"), text)
    }
}
