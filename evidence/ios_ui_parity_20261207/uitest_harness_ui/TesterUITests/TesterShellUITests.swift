import XCTest

/// Independent simulator verification for `dengbei14/ios/ble-link/v1`.
/// The simulator has no Bluetooth hardware, so this exercises the "Bluetooth
/// unavailable" discovery branch and whether the UI reflects coordinator state.
/// Real gateway read/0xA1 write require an iPhone and are out of scope here.
final class TesterShellUITests: XCTestCase {

    private let bundleId = "com.jinyuni.aishouhu"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private var springboard: XCUIApplication {
        return XCUIApplication(bundleIdentifier: "com.apple.springboard")
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func attachHierarchy(_ name: String) {
        let attachment = XCTAttachment(string: XCUIApplication(bundleIdentifier: bundleId).debugDescription)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @discardableResult
    private func tapAny(_ app: XCUIApplication, labels: [String], timeout: TimeInterval = 10) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for label in labels {
                let button = app.buttons[label]
                if button.exists && button.isHittable { button.tap(); return true }
                let text = app.staticTexts[label]
                if text.exists && text.isHittable { text.tap(); return true }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return false
    }

    @discardableResult
    private func answerSystemAlert(allow: Bool, timeout: TimeInterval = 15) -> Bool {
        let allowTitles = ["允许", "Allow", "好", "OK"]
        let denyTitles = ["不允许", "Don't Allow", "Don’t Allow"]
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let alert = springboard.alerts.firstMatch
            if alert.exists {
                for title in (allow ? allowTitles : denyTitles) {
                    let button = alert.buttons[title]
                    if button.exists { button.tap(); return true }
                }
                let buttons = alert.buttons
                if buttons.count == 1 { buttons.element(boundBy: 0).tap(); return true }
                if buttons.count >= 2 {
                    buttons.element(boundBy: allow ? buttons.count - 1 : 0).tap()
                    return true
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return false
    }

    func testGatewayScanUnavailableStateIsVisible() {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()

        XCTAssertTrue(app.buttons["同意并继续"].waitForExistence(timeout: 20))
        app.buttons["同意并继续"].tap()
        _ = answerSystemAlert(allow: true, timeout: 20)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 20))

        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertTrue(tapAny(app, labels: ["网关与上传设置"]), "网关设置入口不可达")
        XCTAssertTrue(app.navigationBars["网关与上传设置"].waitForExistence(timeout: 10))

        XCTAssertTrue(app.staticTexts["尚未开始扫描"].waitForExistence(timeout: 10),
                      "扫描前状态文案缺失")
        shot("B1_gateway_settings_before_scan")

        XCTAssertTrue(tapAny(app, labels: ["开始扫描"]), "开始扫描按钮不可点击")
        RunLoop.current.run(until: Date().addingTimeInterval(3))

        // Depending on the simulator's CoreBluetooth state, the coordinator must land in
        // one of these distinguishable scan states. The page must leave the idle message.
        let stateMessages = [
            "正在搜索附近网关（按 FFE0 过滤，最多 10 秒）…",
            "正在扩大搜索（不过滤，最多 10 秒）…",
            "蓝牙未开启：请打开系统蓝牙后重试",
            "缺少蓝牙权限：请在系统设置中允许蓝牙后重试",
            "扫描失败：请稍后重试",
            "扫描结束（未自动连接）"
        ]
        let stillIdle = app.staticTexts["尚未开始扫描"].exists
        var shownState: String?
        for message in stateMessages where app.staticTexts[message].exists {
            shownState = message
            break
        }
        if stillIdle || shownState == nil {
            attachHierarchy("hierarchy_after_scan_tap")
            shot("B2_scan_state_not_reflected")
        }
        XCTAssertFalse(stillIdle, "开始扫描后界面仍停留在“尚未开始扫描”（未观察到 GatewayCoordinator 状态变化）")
        XCTAssertNotNil(shownState, "开始扫描后界面未显示任何可区分的扫描状态")
        shot("B2_scan_state_reflected")
    }

    func testUIParityNavigationAndEmptyStates() {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()

        if app.buttons["同意并继续"].waitForExistence(timeout: 20) {
            app.buttons["同意并继续"].tap()
            _ = answerSystemAlert(allow: true, timeout: 20)
        }
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 20))
        shot("U1_home")

        app.tabBars.buttons["设定"].tap()
        XCTAssertTrue(app.navigationBars["设定"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["守护时间（小时）"].waitForExistence(timeout: 10))
        shot("U2_settings")

        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        shot("U3_profile")

        XCTAssertTrue(tapAny(app, labels: ["注册 / 登录", "账户管理"]), "账户入口不可达")
        XCTAssertTrue(app.navigationBars["注册 / 登录"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["手机号与验证码"].waitForExistence(timeout: 10))
        shot("U4_account")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        XCTAssertTrue(tapAny(app, labels: ["打开传感器列表"]), "传感器列表入口不可达")
        XCTAssertTrue(app.navigationBars["传感器列表"].waitForExistence(timeout: 10))
        shot("U5_sensor_list_empty")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.swipeUp()
        app.swipeUp()

        XCTAssertTrue(tapAny(app, labels: ["查看今日报告"]), "报告入口不可达")
        XCTAssertTrue(app.navigationBars["早起报告"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["生成报告"].waitForExistence(timeout: 10))
        app.buttons["生成报告"].tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        shot("U6_report_empty")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.swipeUp()
        app.swipeUp()

        XCTAssertTrue(tapAny(app, labels: ["网关与上传设置"]), "网关设置入口不可达")
        XCTAssertTrue(app.navigationBars["网关与上传设置"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["网关身份"].waitForExistence(timeout: 10))
        shot("U7_gateway_settings")
    }
}
