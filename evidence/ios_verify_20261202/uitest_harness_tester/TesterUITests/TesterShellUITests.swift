import XCTest

/// Independent UI verification for the AiShouHu scaffold baseline.
/// Written by the software-verification role; not the implementation's harness.
/// Each test is run against a freshly installed build of the current source tree.
final class TesterShellUITests: XCTestCase {

    private let bundleId = "com.jinyuni.aishouhu"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private var springboard: XCUIApplication {
        return XCUIApplication(bundleIdentifier: "com.apple.springboard")
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    /// Tap the first matching element from a list of candidates across buttons/static texts.
    @discardableResult
    private func tapAny(_ app: XCUIApplication, labels: [String], timeout: TimeInterval = 10) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for label in labels {
                let b = app.buttons[label]
                if b.exists && b.isHittable {
                    b.tap()
                    return true
                }
                let t = app.staticTexts[label]
                if t.exists && t.isHittable {
                    t.tap()
                    return true
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return false
    }

    /// Answer the system permission alert (SpringBoard) without assuming locale.
    @discardableResult
    private func answerSystemAlert(allow: Bool, timeout: TimeInterval = 15) -> Bool {
        let allowTitles = ["允许", "Allow", "好", "OK"]
        let denyTitles = ["不允许", "Don't Allow", "Don’t Allow", "不允许"]
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let alert = springboard.alerts.firstMatch
            if alert.exists {
                for title in (allow ? allowTitles : denyTitles) {
                    let b = alert.buttons[title]
                    if b.exists {
                        b.tap()
                        return true
                    }
                }
                let buttons = alert.buttons
                if buttons.count == 1 {
                    buttons.element(boundBy: 0).tap()
                    return true
                }
                if buttons.count >= 2 {
                    buttons.element(boundBy: allow ? buttons.count - 1 : 0).tap()
                    return true
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return false
    }

    private func assertNoReadingPlaceholders(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let celsius = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "℃")).count
        let humidity = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "%RH")).count
        XCTAssertEqual(celsius, 0, "空态不得出现任何温度读数（含伪造 0℃）", file: file, line: line)
        XCTAssertEqual(humidity, 0, "空态不得出现任何湿度读数（含伪造 0 %RH）", file: file, line: line)
        XCTAssertFalse(app.staticTexts["0℃"].exists, "不得显示伪造 0℃", file: file, line: line)
        XCTAssertFalse(app.staticTexts["0 %RH"].exists, "不得显示伪造 0 %RH", file: file, line: line)
    }

    // A: first launch consent -> consent requests notification -> three tabs, empty state, no fake readings, navigation.
    func testA_FirstLaunchConsentThenShell() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()

        XCTAssertTrue(app.buttons["同意并继续"].waitForExistence(timeout: 20), "首次启动必须出现隐私同意页")
        XCTAssertTrue(app.buttons["不同意"].exists, "同意页必须有不同意出口")
        XCTAssertTrue(app.buttons["《隐私政策》"].exists || app.staticTexts["《隐私政策》"].exists,
                      "同意页必须可打开隐私政策")
        XCTAssertTrue(app.buttons["《服务条款》"].exists || app.staticTexts["《服务条款》"].exists,
                      "同意页必须可打开服务条款")
        XCTAssertEqual(springboard.alerts.count, 0, "同意前不得出现任何系统权限弹窗")
        shot("A1_consent_before_any_permission_prompt")

        app.buttons["同意并继续"].tap()

        XCTAssertTrue(answerSystemAlert(allow: true, timeout: 20),
                      "同意后应出现通知权限系统弹窗（通知权限只在同意后请求）")
        shot("A2_notification_prompt_answered_after_consent")

        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 20), "同意后应进入三页签主界面")
        XCTAssertTrue(app.tabBars.buttons["设定"].exists, "缺少 设定 页签")
        XCTAssertTrue(app.tabBars.buttons["我的"].exists, "缺少 我的 页签")
        XCTAssertTrue(app.staticTexts["还没有传感器"].waitForExistence(timeout: 10), "首页空态文案未出现")
        assertNoReadingPlaceholders(app)
        shot("A3_home_empty_state_no_fake_reading")

        app.tabBars.buttons["设定"].tap()
        XCTAssertTrue(app.navigationBars["设定"].waitForExistence(timeout: 10), "设定页不可达")
        shot("A4_settings_tab")

        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10), "我的页不可达")
        shot("A5_profile_tab")

        app.tabBars.buttons["首页"].tap()
        XCTAssertTrue(app.staticTexts["还没有传感器"].waitForExistence(timeout: 10))
        XCTAssertTrue(tapAny(app, labels: ["去添加"]), "空态应有可导航的添加入口")
        XCTAssertTrue(app.navigationBars["传感器列表"].waitForExistence(timeout: 10), "空态无法导航到传感器列表")
        shot("A6_empty_state_navigates_to_sensor_list")
    }

    // B: consent -> deny notification -> visible degradation -> relaunch does not re-prompt.
    func testB_DeniedNotificationDegradesAndDoesNotRepeat() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()

        XCTAssertTrue(app.buttons["同意并继续"].waitForExistence(timeout: 20))
        app.buttons["同意并继续"].tap()

        XCTAssertTrue(answerSystemAlert(allow: false, timeout: 20), "同意后应出现通知权限系统弹窗")
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 20))

        let notice = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "通知权限未授予")).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 15), "拒绝通知权限后必须有可见降级提示")
        let bluetoothNotice = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "蓝牙")).firstMatch
        XCTAssertTrue(bluetoothNotice.waitForExistence(timeout: 10),
                      "蓝牙不可用（模拟器无蓝牙硬件）时必须有可见降级提示")
        shot("B1_notification_denied_visible_degradation")

        app.terminate()
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 20), "已同意后重启应直接进入主界面")
        let repeated = springboard.alerts.firstMatch.waitForExistence(timeout: 6)
        XCTAssertFalse(repeated, "已拒绝通知权限后不得反复弹系统弹窗")
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "通知权限未授予")).firstMatch.waitForExistence(timeout: 10),
                      "重启后仍应显示已拒绝的降级提示")
        shot("B2_relaunch_no_repeat_prompt")
    }

    // C: decline -> no permission request -> process exits.
    func testC_DeclineExitsWithoutRequestingPermissions() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()

        let decline = app.buttons["不同意"]
        XCTAssertTrue(decline.waitForExistence(timeout: 20))
        decline.tap()
        shot("C1_decline_notice")

        XCTAssertEqual(springboard.alerts.count, 0, "不同意时不得请求任何系统权限")
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15), "不同意后应退出进程")
    }

    // D: seeded device book (test fixture) -> card shows -- placeholders, never fake 0 readings.
    func testD_SeededDeviceShowsPlaceholderDashes() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()

        XCTAssertTrue(app.staticTexts["测试传感器"].waitForExistence(timeout: 20), "夹具设备卡片未出现")
        let dashes = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "--")).count
        XCTAssertGreaterThanOrEqual(dashes, 2, "未收到读数时温度和湿度都应显示 -- 占位")
        XCTAssertFalse(app.staticTexts["0℃"].exists, "不得显示伪造 0℃")
        XCTAssertFalse(app.staticTexts["0 %RH"].exists, "不得显示伪造 0 %RH")
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "尚未收到读数")).firstMatch.exists,
                      "缺少未收到读数的说明")
        shot("D1_seeded_device_placeholder_dashes")
    }

    // E: bundled legal documents open at runtime and do not fall into the load-failed state.
    func testE_LegalDocumentsOpen() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()

        XCTAssertTrue(app.buttons["同意并继续"].waitForExistence(timeout: 20))
        XCTAssertTrue(tapAny(app, labels: ["《隐私政策》"]), "隐私政策入口不可点击")
        XCTAssertTrue(app.navigationBars["隐私政策"].waitForExistence(timeout: 10), "隐私政策页未打开")
        XCTAssertFalse(app.staticTexts["无法打开隐私政策"].exists, "隐私政策落入资源加载失败态")
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 15), "隐私政策 WebView 未渲染")
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "我们如何收集和使用您的个人信息")
        ).firstMatch.waitForExistence(timeout: 15), "隐私政策正文未渲染")
        shot("E1_privacy_policy_rendered")

        // back to consent
        app.navigationBars["隐私政策"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["同意并继续"].waitForExistence(timeout: 10))

        XCTAssertTrue(tapAny(app, labels: ["《服务条款》"]), "服务条款入口不可点击")
        XCTAssertTrue(app.navigationBars["服务条款"].waitForExistence(timeout: 10), "服务条款页未打开")
        XCTAssertFalse(app.staticTexts["无法打开服务条款"].exists, "服务条款落入资源加载失败态")
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 15), "服务条款 WebView 未渲染")
        shot("E2_terms_rendered")
    }
}
