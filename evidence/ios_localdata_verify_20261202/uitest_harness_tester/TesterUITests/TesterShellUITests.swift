import XCTest

/// Independent simulator verification for the local-data app wiring
/// (`dengbei14/ios/local-data/v1`). Separate from the product test suite.
/// Scope: first-run defaults visible, add device, guard start, persistence across
/// app relaunch, and immediate card removal on delete. Not a real-device test.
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

    private func typeInto(_ field: XCUIElement, _ text: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 10), "输入框不存在")
        field.tap()
        field.typeText(text)
    }

    func testLocalDataDefaultsAddGuardPersistenceAndDelete() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()

        // Fresh install: consent first, then system notification prompt.
        XCTAssertTrue(app.buttons["同意并继续"].waitForExistence(timeout: 20))
        app.buttons["同意并继续"].tap()
        XCTAssertTrue(answerSystemAlert(allow: true, timeout: 20))
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 20))

        // 1) First-run defaults visible in 设定.
        app.tabBars.buttons["设定"].tap()
        XCTAssertTrue(app.navigationBars["设定"].waitForExistence(timeout: 10))
        for value in ["8 小时", "10 秒", "2 ℃", "0.1 %RH", "29 – 35 ℃", "40 – 75 %RH"] {
            XCTAssertTrue(app.staticTexts[value].waitForExistence(timeout: 10),
                          "设定页未显示首装默认值: \(value)")
        }
        shot("L1_settings_first_run_defaults")

        // 2) Add device through 我的 -> 传感器列表.
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertTrue(tapAny(app, labels: ["传感器列表"]), "无法进入传感器列表")
        XCTAssertTrue(app.navigationBars["传感器列表"].waitForExistence(timeout: 10))

        typeInto(app.textFields["设备编码（8 位 HEX）"], "a1b2c3d4")
        typeInto(app.textFields["别称"], "test")
        XCTAssertTrue(tapAny(app, labels: ["添加"]), "添加按钮不可点击")
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "已添加")).firstMatch.waitForExistence(timeout: 10),
                      "添加成功提示未出现")
        XCTAssertTrue(app.staticTexts["A1B2C3D4"].waitForExistence(timeout: 10),
                      "设备 ID 未按大写存储并展示")
        shot("L2_device_added_uppercased_id")

        // Leave the list via the navigation back button (the keyboard still covers the tab bar),
        // then switch to 首页. Assert the Home navigation bar so a list row cannot alias it.
        XCTAssertTrue(app.navigationBars["传感器列表"].buttons.element(boundBy: 0).exists,
                      "列表返回按钮不存在")
        app.navigationBars["传感器列表"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        app.tabBars.buttons["首页"].tap()
        XCTAssertTrue(app.navigationBars["爱守护"].waitForExistence(timeout: 10), "未进入首页")

        // 3) Home card appears and guard can start from defaults (8 h).
        XCTAssertTrue(app.staticTexts["test"].waitForExistence(timeout: 10), "首页未出现设备卡片")
        XCTAssertGreaterThanOrEqual(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "--")).count, 2,
            "未收到读数必须显示 -- 占位")
        XCTAssertTrue(tapAny(app, labels: ["启动"]), "守护启动按钮不可点击")
        XCTAssertTrue(app.buttons["停止"].waitForExistence(timeout: 10), "启动后按钮未变为停止")
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "守护中")).firstMatch.waitForExistence(timeout: 10),
                      "守护倒计时文本未出现")
        shot("L3_guard_running")

        // 4) Relaunch: device + running guard must survive.
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["test"].waitForExistence(timeout: 10), "重启后设备消失")
        XCTAssertTrue(app.buttons["停止"].waitForExistence(timeout: 10), "重启后守护状态丢失")
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "守护中")).firstMatch.exists)
        shot("L4_relaunch_device_and_guard_persisted")

        // 5) Delete from the list: row and home card must disappear immediately.
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertTrue(tapAny(app, labels: ["传感器列表"]))
        XCTAssertTrue(app.navigationBars["传感器列表"].waitForExistence(timeout: 10))
        let rowText = app.staticTexts["test"].firstMatch
        XCTAssertTrue(rowText.waitForExistence(timeout: 10), "列表中找不到设备行")
        rowText.swipeLeft()
        if app.buttons["删除"].waitForExistence(timeout: 5) {
            app.buttons["删除"].tap()
        } else if app.buttons["Delete"].waitForExistence(timeout: 5) {
            app.buttons["Delete"].tap()
        } else {
            let firstSwipeButton = app.cells.buttons.firstMatch
            XCTAssertTrue(firstSwipeButton.exists, "左滑后未出现删除按钮")
            firstSwipeButton.tap()
        }
        XCTAssertTrue(app.staticTexts["还没有传感器"].waitForExistence(timeout: 10),
                      "删除后列表未回到空态")
        shot("L5_deleted_from_list")

        app.tabBars.buttons["首页"].tap()
        XCTAssertTrue(app.staticTexts["还没有传感器"].waitForExistence(timeout: 10),
                      "删除后首页仍显示设备卡片")
        XCTAssertFalse(app.staticTexts["test"].exists, "删除后卡片必须立即移除")
        shot("L6_card_removed_immediately")
    }

    // Focused diagnostic: guard state restored on launch must be visible, and toggling
    // it on the visible Home screen must update the card without a relaunch.
    func testHomeGuardReflectsToggleWithoutRelaunch() {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        XCTAssertTrue(app.navigationBars["爱守护"].waitForExistence(timeout: 20), "未进入首页")

        let stop = app.buttons["停止"]
        XCTAssertTrue(stop.waitForExistence(timeout: 20),
                      "启动时未能显示已持久化的运行中守护（存储 measure_state=stopping）")
        shot("G1_guard_running_after_launch")
        stop.tap()

        if !app.buttons["启动"].waitForExistence(timeout: 5) {
            let dump = XCTAttachment(string: app.debugDescription)
            dump.name = "hierarchy_after_stop_tap"
            dump.lifetime = .keepAlways
            add(dump)
            shot("G2_guard_stop_not_reflected")
        }
        XCTAssertTrue(app.buttons["启动"].exists,
                      "点击停止后界面未回到未启动状态（存储已写 starting，但视图未刷新）")
        shot("G2_guard_stopped")
    }

    // Focused diagnostic: deleting a row must immediately remove the home card.
    func testDeletedDeviceCardRemovesImmediately() {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        XCTAssertTrue(app.navigationBars["爱守护"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["test"].waitForExistence(timeout: 10), "前置设备卡片不存在")

        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertTrue(tapAny(app, labels: ["传感器列表"]))
        XCTAssertTrue(app.navigationBars["传感器列表"].waitForExistence(timeout: 10))
        let rowText = app.staticTexts["test"].firstMatch
        XCTAssertTrue(rowText.waitForExistence(timeout: 10))
        rowText.swipeLeft()
        if app.buttons["删除"].waitForExistence(timeout: 5) {
            app.buttons["删除"].tap()
        } else if app.buttons["Delete"].waitForExistence(timeout: 5) {
            app.buttons["Delete"].tap()
        } else {
            app.cells.buttons.firstMatch.tap()
        }
        XCTAssertTrue(app.staticTexts["还没有传感器"].waitForExistence(timeout: 10))

        app.tabBars.buttons["首页"].tap()
        XCTAssertTrue(app.navigationBars["爱守护"].waitForExistence(timeout: 10))
        if app.staticTexts["test"].exists {
            let dump = XCTAttachment(string: app.debugDescription)
            dump.name = "hierarchy_after_return_home_post_delete"
            dump.lifetime = .keepAlways
            add(dump)
            shot("D2_card_still_present_after_delete")
        }
        XCTAssertFalse(app.staticTexts["test"].exists, "删除后首页卡片未立即移除")
        shot("D2_card_removed_after_delete")
    }

    // Re-run of the delete path using the actual list cell as swipe target.
    func testDeletedDeviceCardRemovesImmediatelyV2() {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        XCTAssertTrue(app.navigationBars["爱守护"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["test"].waitForExistence(timeout: 10), "前置设备卡片不存在")

        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertTrue(tapAny(app, labels: ["传感器列表"]))
        XCTAssertTrue(app.navigationBars["传感器列表"].waitForExistence(timeout: 10))

        let cell = app.cells.containing(.staticText, identifier: "test").firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 10), "找不到包含 test 的列表行")
        cell.swipeLeft()
        RunLoop.current.run(until: Date().addingTimeInterval(2))

        let swipeDump = XCTAttachment(string: app.debugDescription)
        swipeDump.name = "hierarchy_after_row_swipe"
        swipeDump.lifetime = .keepAlways
        add(swipeDump)

        let deleteButton = cell.buttons.matching(
            NSPredicate(format: "label IN %@", ["删除", "Delete", "移除", "Remove"])
        ).firstMatch
        if deleteButton.exists {
            deleteButton.tap()
        } else if app.buttons["删除"].waitForExistence(timeout: 5) {
            app.buttons["删除"].tap()
        } else if app.buttons["Delete"].waitForExistence(timeout: 5) {
            app.buttons["Delete"].tap()
        } else {
            XCTAssertTrue(false, "左滑后没有可点击的删除按钮")
        }

        XCTAssertTrue(app.staticTexts["还没有传感器"].waitForExistence(timeout: 10), "删除后列表未清空")

        app.tabBars.buttons["首页"].tap()
        XCTAssertTrue(app.navigationBars["爱守护"].waitForExistence(timeout: 10))
        if app.staticTexts["test"].exists {
            let dump = XCTAttachment(string: app.debugDescription)
            dump.name = "hierarchy_home_after_delete"
            dump.lifetime = .keepAlways
            add(dump)
            shot("D2_card_still_present_after_delete_v2")
        }
        XCTAssertFalse(app.staticTexts["test"].exists, "删除后首页卡片未立即移除")
        shot("D2_card_removed_after_delete_v2")
    }
}
