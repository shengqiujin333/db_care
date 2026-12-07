import XCTest
@testable import AiShouHuCore

/// 报警通知文案与标识（与 Android `sendAlarmNotification` 对等）。
final class AlarmNotificationTests: XCTestCase {

    func testTitleAndBodyUseDeviceName() {
        let content = AlarmNotificationContent(
            deviceId: "01020304",
            deviceName: "客厅",
            message: "温湿度超限报警"
        )
        XCTAssertEqual(content.identifier, "01020304", "同设备重复报警更新同一条")
        XCTAssertEqual(content.title, "[客厅] 报警")
        XCTAssertEqual(content.body, "温湿度超限报警\n设备: 客厅")
        XCTAssertEqual(content.categoryIdentifier, "alarm")
    }

    func testFallsBackToDeviceIdWhenNameMissing() {
        let content = AlarmNotificationContent(
            deviceId: "01020304",
            deviceName: "   ",
            message: "紧急报警，温度超过65度，谨防火灾"
        )
        XCTAssertEqual(content.title, "[01020304] 报警")
        XCTAssertEqual(content.body, "紧急报警，温度超过65度，谨防火灾\n设备: 01020304")
    }

    func testCategoryAndStopActionIdentifiersAreStable() {
        XCTAssertEqual(AlarmNotificationContent.categoryIdentifier, "alarm")
        XCTAssertEqual(AlarmNotificationContent.stopActionIdentifier, "stop_alarm")
    }
}
