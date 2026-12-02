import XCTest

/// 基线壳的模拟器 UI 自测（独立测试工程，不进入产品 App）。
/// 覆盖：首次启动隐私同意页、同意后才请求通知、三页签/空态/无伪造读数、
/// 拒绝通知后的可见降级且不重复弹窗、不同意不请求权限并退出。
final class ShellUITests: XCTestCase {

    private let bundleId = "com.jinyuni.aishouhu"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func snapshot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private var springboard: XCUIApplication {
        return XCUIApplication(bundleIdentifier: "com.apple.springboard")
    }

    @discardableResult
    private func tapAlertButton(titles: [String], fallbackIndex: Int, timeout: TimeInterval = 8) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for title in titles {
                let button = springboard.buttons[title]
                if button.exists && button.isHittable {
                    button.tap()
                    return true
                }
            }
            let alert = springboard.alerts.firstMatch
            if alert.exists {
                let buttons = alert.buttons
                if buttons.count > fallbackIndex {
                    buttons.element(boundBy: fallbackIndex).tap()
                    return true
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        return false
    }

    /// A：首次启动同意页 → 同意 → 通知授权 → 三页签 / 空态 / 无伪造读数。
    func testAcceptConsentAndShell() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()

        let accept = app.buttons["同意并继续"]
        XCTAssertTrue(accept.waitForExistence(timeout: 15), "首次启动必须出现隐私同意页")
        XCTAssertTrue(app.buttons["不同意"].exists, "同意页必须有不同意的出口")
        XCTAssertTrue(app.buttons["《隐私政策》"].exists || app.staticTexts["《隐私政策》"].exists,
                      "同意页必须可打开隐私政策")
        XCTAssertTrue(app.buttons["《服务条款》"].exists || app.staticTexts["《服务条款》"].exists,
                      "同意页必须可打开服务条款")
        XCTAssertFalse(springboard.alerts.firstMatch.exists, "同意前不应出现任何系统权限弹窗")
        snapshot("01_first_launch_consent")

        accept.tap()

        let authorized = tapAlertButton(titles: ["允许", "Allow"], fallbackIndex: 1, timeout: 12)
        XCTAssertTrue(authorized, "同意后应请求通知权限（系统弹窗）")
        snapshot("02_notification_prompt_after_consent")

        let homeTab = app.tabBars.buttons["首页"]
        XCTAssertTrue(homeTab.waitForExistence(timeout: 15), "同意后应进入三页签主界面")
        XCTAssertTrue(app.tabBars.buttons["设定"].exists, "缺少 设定 页签")
        XCTAssertTrue(app.tabBars.buttons["我的"].exists, "缺少 我的 页签")
        XCTAssertTrue(app.staticTexts["还没有传感器"].waitForExistence(timeout: 10), "空态文案未出现")
        let celsius = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "℃")).count
        let humidity = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "%RH")).count
        XCTAssertEqual(celsius, 0, "空态不得出现任何温度读数（含伪造 0℃）")
        XCTAssertEqual(humidity, 0, "空态不得出现任何湿度读数（含伪造 0 %RH）")
        snapshot("03_home_three_tabs")

        app.tabBars.buttons["设定"].tap()
        XCTAssertTrue(app.navigationBars["设定"].waitForExistence(timeout: 8), "设定页不可达")
        snapshot("04_settings_tab")

        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 8), "我的页不可达")
        snapshot("05_profile_tab")

        app.tabBars.buttons["首页"].tap()
        XCTAssertTrue(app.staticTexts["还没有传感器"].waitForExistence(timeout: 8))
        snapshot("06_home_back")
    }

    /// B：拒绝通知 → 可见降级 → 重启后不重复弹窗。
    func testNotificationDeniedShowsDegradedAndDoesNotRepeat() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()

        let accept = app.buttons["同意并继续"]
        XCTAssertTrue(accept.waitForExistence(timeout: 15))
        accept.tap()

        let denied = tapAlertButton(titles: ["不允许", "Don't Allow"], fallbackIndex: 0, timeout: 12)
        XCTAssertTrue(denied, "同意后应请求通知权限（系统弹窗）")

        let degraded = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "通知权限未授予")
        ).firstMatch
        XCTAssertTrue(degraded.waitForExistence(timeout: 12), "拒绝通知后应有可见降级提示")
        // 模拟器没有蓝牙硬件，CBCentralManager 状态为 unsupported，走 bluetoothOff 降级分支；
        // 这条只证明降级提示可渲染，不等于真机“蓝牙关闭/拒绝”验收。
        let bluetoothDegraded = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "蓝牙")
        ).firstMatch
        XCTAssertTrue(bluetoothDegraded.waitForExistence(timeout: 8), "蓝牙不可用时应有可见降级提示")
        snapshot("07_notification_denied_degraded")

        app.terminate()
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 15), "重启后应直接进入主界面")
        let noRepeatPrompt = !springboard.buttons["允许"].waitForExistence(timeout: 5)
            && !springboard.buttons["不允许"].exists
        XCTAssertTrue(noRepeatPrompt, "已拒绝后不得反复弹系统弹窗")
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "通知权限未授予")
        ).firstMatch.waitForExistence(timeout: 8), "重启后仍应显示降级提示")
        snapshot("08_relaunch_no_repeat_prompt")
    }

    /// C：不同意 → 不请求权限、不写同意状态、进程退出。
    func testDeclineExitsWithoutRequestingPermissions() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()

        let decline = app.buttons["不同意"]
        XCTAssertTrue(decline.waitForExistence(timeout: 15))
        decline.tap()

        // 应用按设计在 1.2 s 后 exit(0)，此处不做元素查询（会因进程退出而断连）；
        // 由截图记录可见提示，并以进程终止作为断言。
        snapshot("09_decline_notice")
        XCTAssertEqual(springboard.alerts.count, 0, "不同意时不得请求任何系统权限")
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 12), "不同意后应退出进程")
    }

    /// D：预置设备簿（测试夹具）后，设备卡片必须显示 -- 占位而不是伪造读数。
    func testSeededDeviceCardShowsPlaceholderDashes() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()

        XCTAssertTrue(app.staticTexts["测试传感器"].waitForExistence(timeout: 15), "夹具设备卡片未出现")
        let dashCount = app.staticTexts.matching(NSPredicate(format: "label == %@", "--")).count
        XCTAssertGreaterThanOrEqual(dashCount, 2, "未收到读数应显示 -- 占位")
        XCTAssertFalse(app.staticTexts["0℃"].exists, "不得显示伪造 0℃")
        XCTAssertFalse(app.staticTexts["0 %RH"].exists, "不得显示伪造 0 %RH")
        XCTAssertTrue(app.staticTexts["尚未收到读数 · 按条件上报，可能长时间无数据"].exists,
                      "缺少未收到读数的说明")
        XCTAssertTrue(app.tabBars.buttons["首页"].exists)
        snapshot("10_device_card_placeholder")
    }

    /// E：随包法律文本（D01 涉及视图）在运行时可打开，不落到“无法打开”错误态。
    func testLegalDocumentsOpenFromConsent() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()

        XCTAssertTrue(app.buttons["同意并继续"].waitForExistence(timeout: 15))

        app.buttons["《隐私政策》"].tap()
        XCTAssertTrue(app.navigationBars["隐私政策"].waitForExistence(timeout: 10), "隐私政策页未打开")
        XCTAssertFalse(app.staticTexts["无法打开隐私政策"].exists, "隐私政策落入加载失败态")
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "我们如何收集和使用您的个人信息")
        ).firstMatch.waitForExistence(timeout: 15), "隐私政策正文未渲染")
        snapshot("11_privacy_policy_webview")

        app.navigationBars["隐私政策"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["同意并继续"].waitForExistence(timeout: 10))

        app.buttons["《服务条款》"].tap()
        XCTAssertTrue(app.navigationBars["服务条款"].waitForExistence(timeout: 10), "服务条款页未打开")
        XCTAssertFalse(app.staticTexts["无法打开服务条款"].exists, "服务条款落入加载失败态")
        snapshot("12_terms_webview")
    }
}
