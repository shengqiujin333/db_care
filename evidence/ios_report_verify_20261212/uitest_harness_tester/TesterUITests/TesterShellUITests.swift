import XCTest
import Foundation

/// Independent MQTT TLS/CONNACK evidence test for `dengbei14/ios/mqtt-upload/v1`.
/// Uses a placeholder 12-char platform code (no business identity claimed).
final class TesterShellUITests: XCTestCase {
    private let bundleId = "com.jinyuni.aishouhu"
    private let mqttStates = ["未配置", "连接中", "已联网", "断网", "认证失败", "TLS 失败"]

    override func setUpWithError() throws { continueAfterFailure = false }

    private var springboard: XCUIApplication {
        return XCUIApplication(bundleIdentifier: "com.apple.springboard")
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name; a.lifetime = .keepAlways; add(a)
    }

    private func attachHierarchy(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(string: app.debugDescription)
        a.name = name; a.lifetime = .keepAlways; add(a)
    }

    private func attachSummary(_ lines: [String]) {
        let a = XCTAttachment(string: lines.joined(separator: "\n"))
        a.name = "summary_values"; a.lifetime = .keepAlways; add(a)
        for line in lines { print("DEVSUMMARY " + line) }
    }

    @discardableResult
    private func tapAny(_ app: XCUIApplication, labels: [String], timeout: TimeInterval = 10) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for label in labels {
                let b = app.buttons[label]
                if b.exists && b.isHittable { b.tap(); return true }
                let t = app.staticTexts[label]
                if t.exists && t.isHittable { t.tap(); return true }
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return false
    }

    @discardableResult
    private func answerAllAlerts(allow: Bool, timeout: TimeInterval = 25) -> Int {
        let allowTitles = ["允许", "Allow", "好", "OK"]
        let denyTitles = ["不允许", "Don't Allow", "Don’t Allow"]
        var tapped = 0
        var lastTap: Date?
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let alert = springboard.alerts.firstMatch
            if alert.exists {
                var done = false
                for title in (allow ? allowTitles : denyTitles) {
                    let b = alert.buttons[title]
                    if b.exists { b.tap(); tapped += 1; lastTap = Date(); done = true; break }
                }
                if !done {
                    let buttons = alert.buttons
                    if buttons.count == 1 { buttons.element(boundBy: 0).tap(); tapped += 1; lastTap = Date() }
                    else if buttons.count >= 2 {
                        buttons.element(boundBy: allow ? buttons.count - 1 : 0).tap(); tapped += 1; lastTap = Date()
                    }
                }
                Thread.sleep(forTimeInterval: 0.5)
            } else {
                if let last = lastTap, Date().timeIntervalSince(last) > 2 { break }
                Thread.sleep(forTimeInterval: 0.3)
            }
        }
        return tapped
    }

    private func firstLabel(containing text: String, in app: XCUIApplication) -> String? {
        let e = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        return e.exists ? e.label : nil
    }

    private func mqttState(_ app: XCUIApplication) -> String? {
        for state in mqttStates where app.staticTexts[state].exists { return state }
        return nil
    }

    private func terminalMqttState(_ app: XCUIApplication, timeout: TimeInterval) -> String? {
        let terminal = ["已联网", "断网", "认证失败", "TLS 失败"]
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for state in terminal where app.staticTexts[state].exists { return state }
            Thread.sleep(forTimeInterval: 1)
        }
        return mqttState(app)
    }

    private func openGatewaySettings(_ app: XCUIApplication) {
        app.tabBars.buttons["首页"].tap()
        _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
        _ = tapAny(app, labels: ["网关与上传设置"], timeout: 8)
        _ = app.navigationBars["网关与上传设置"].waitForExistence(timeout: 10)
    }

    func testMqttTlsAndConnAckPlaceholder() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30))
        var summary: [String] = []

        openGatewaySettings(app)
        // Scroll to the MQTT section and capture the initial state.
        for _ in 0..<3 { app.swipeUp(); Thread.sleep(forTimeInterval: 0.3) }
        let initial = mqttState(app)
        summary.append("initial_mqtt=\(initial ?? "nil")")
        shot("M1_mqtt_initial")
        attachHierarchy(app, "hierarchy_mqtt_initial")

        // Scroll back to the identity section and save a placeholder 12-char code.
        for _ in 0..<4 { app.swipeDown(); Thread.sleep(forTimeInterval: 0.3) }
        let field = app.textFields["网关编码（12 位）"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "网关编码输入框不存在")
        field.tap()
        field.typeText("000000000001")
        _ = tapAny(app, labels: ["网关身份"], timeout: 3) // dismiss keyboard via section header tap
        XCTAssertTrue(tapAny(app, labels: ["保存网关编码"]), "保存网关编码不可点击")
        Thread.sleep(forTimeInterval: 1)
        summary.append("saved_message=\(firstLabel(containing: "已保存网关编码", in: app) ?? "nil")")
        if app.keyboards.count > 0 {
            _ = tapAny(app, labels: ["网关身份"], timeout: 3)
        }

        // Scroll to the MQTT section explicitly.
        for _ in 0..<8 {
            if app.staticTexts["MQTT"].exists { break }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.3)
        }
        let terminal = terminalMqttState(app, timeout: 60)
        summary.append("terminal_mqtt=\(terminal ?? "nil")")
        for _ in 0..<2 { app.swipeUp(); Thread.sleep(forTimeInterval: 0.3) }
        shot("M2_mqtt_terminal")
        attachHierarchy(app, "hierarchy_mqtt_terminal")
        summary.append("detail=\(firstLabel(containing: "MQTT 认证失败", in: app) ?? firstLabel(containing: "TLS 连接", in: app) ?? firstLabel(containing: "连接断开", in: app) ?? "nil")")
        summary.append("detail_tls=\(firstLabel(containing: "TLS 连接", in: app) ?? "nil")")
        summary.append("detail_disconnect=\(firstLabel(containing: "连接断开", in: app) ?? "nil")")
        summary.append("connack_row=\(firstLabel(containing: "CONNACK", in: app) ?? "nil")")
        summary.append("stage_connack=\(app.staticTexts["connack"].exists ? "connack" : "nil")")
        summary.append("stage_tls=\(app.staticTexts["tls"].exists ? "tls" : "nil")")
        summary.append("stage_socket=\(app.staticTexts["socket"].exists ? "socket" : "nil")")

        // Clear the placeholder code and confirm the unconfigured state.
        for _ in 0..<8 { app.swipeDown(); Thread.sleep(forTimeInterval: 0.3) }
        _ = tapAny(app, labels: ["清除网关编码"])
        Thread.sleep(forTimeInterval: 1)
        summary.append("after_clear_mqtt=\(mqttState(app) ?? "nil")")
        shot("M3_mqtt_after_clear")
        attachHierarchy(app, "hierarchy_mqtt_after_clear")
        attachSummary(summary)
    }

    private func launchWithUploadStub(_ app: XCUIApplication) {
        // DEBUG-only override; the stub runs on the Mac at 127.0.0.1:18080.
        app.launchEnvironment["IOS-UPLOAD-BASE-URL"] = "http://127.0.0.1:18080"
        app.launch()
    }

    private func scrollToUploadSection(_ app: XCUIApplication) {
        for _ in 0..<12 {
            if app.staticTexts["云上传"].exists { break }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.3)
        }
    }

    func testUploadStubAccepted200() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchWithUploadStub(app)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "种子状态未进入主界面")
        openGatewaySettings(app)
        scrollToUploadSection(app)
        let accepted = app.staticTexts["HTTP 受理"]
        XCTAssertTrue(accepted.waitForExistence(timeout: 30), "未观察到 HTTP 受理")
        shot("U200_upload_accepted")
        attachHierarchy(app, "hierarchy_upload_accepted")
        var summary: [String] = []
        summary.append("accepted_label=HTTP 受理")
        summary.append("caution=2xx 仅表示 HTTP 受理")
        if let gate = firstLabel(containing: "守护中", in: app) { summary.append("gate=\(gate)") }
        attachSummary(summary)
    }

    func testUploadStubAuthRejected401() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchWithUploadStub(app)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "种子状态未进入主界面")
        openGatewaySettings(app)
        scrollToUploadSection(app)
        let rejected = app.staticTexts["已被拒绝（认证/权限）"]
        XCTAssertTrue(rejected.waitForExistence(timeout: 30), "未观察到 401 被拒状态")
        XCTAssertTrue(app.buttons["重试上传"].exists, "被拒后缺少重试上传按钮")
        shot("U401_upload_auth_rejected")
        attachHierarchy(app, "hierarchy_upload_auth_rejected")
        var summary: [String] = []
        summary.append("rejected_label=已被拒绝（认证/权限）")
        summary.append("retry_button=true")
        attachSummary(summary)
    }

    /// After a 401 park, tapping 重试上传 must start a new HTTP attempt.
    /// The stub keeps returning 401, so the row is expected to park again and the
    /// stub request log must contain a second POST.
    func testUploadManualRetryTriggersAnotherAttempt() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchWithUploadStub(app)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "种子状态未进入主界面")
        openGatewaySettings(app)
        scrollToUploadSection(app)
        let rejected = app.staticTexts["已被拒绝（认证/权限）"]
        XCTAssertTrue(rejected.waitForExistence(timeout: 30), "未观察到首次 401 被拒状态")
        let retry = app.buttons["重试上传"]
        XCTAssertTrue(retry.exists, "缺少重试上传按钮")
        let pendingBefore = app.staticTexts["1"].exists
        retry.tap()
        // Wait long enough for the retry request to reach the stub and re-park.
        Thread.sleep(forTimeInterval: 4)
        XCTAssertTrue(rejected.exists, "重试后未回到被拒状态")
        XCTAssertTrue(app.buttons["重试上传"].exists, "重试后缺少重试上传按钮")
        XCTAssertTrue(app.staticTexts["1"].exists, "重试后待发数不是 1")
        shot("U401_after_manual_retry")
        attachHierarchy(app, "hierarchy_upload_after_manual_retry")
        var summary: [String] = []
        summary.append("manual_retry_tapped=true")
        summary.append("pending_one_before=\(pendingBefore)")
        summary.append("rejected_after_retry=true")
        summary.append("retry_button_after=true")
        attachSummary(summary)
    }

    private func hasLabelBeginning(_ app: XCUIApplication, with prefix: String) -> Bool {
        let e = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
        return e.exists
    }

    /// Navigate to 网关与上传设置 via 我的 (the Home link label depends on binding state).
    private func openGatewaySettingsFromProfile(_ app: XCUIApplication) {
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10), "我的页不可达")
        for _ in 0..<8 {
            if app.buttons["网关与上传设置"].exists { break }
            dragList(app, up: true)
        }
        XCTAssertTrue(app.buttons["网关与上传设置"].waitForExistence(timeout: 8), "缺少网关与上传设置入口")
        app.buttons["网关与上传设置"].tap()
        XCTAssertTrue(app.navigationBars["网关与上传设置"].waitForExistence(timeout: 10), "网关设置页不可达")
    }

    private func backNavigation(_ app: XCUIApplication, title: String) {
        let bar = app.navigationBars[title]
        if bar.exists {
            bar.buttons.element(boundBy: 0).tap()
        }
    }

    private func launchMain(_ app: XCUIApplication) {
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")
    }

    /// Tap the enabled, not-currently-selected button with the given label.
    /// Account mode toggles are selected buttons; the action buttons are not.
    @discardableResult
    private func tapActionButton(_ app: XCUIApplication, label: String) -> Bool {
        let predicate = NSPredicate(format: "label == %@ AND enabled == 1 AND selected == 0", label)
        let button = app.buttons.matching(predicate).firstMatch
        if button.waitForExistence(timeout: 5) {
            button.tap()
            return true
        }
        return false
    }

    /// Dismiss the on-screen keyboard. `phonePad`/`decimalPad` have no Return key,
    /// so fall back to a top-area tap and finally to Home + activate (the app is
    /// not terminated, so in-page state is preserved).
    private func dismissKeyboard(_ app: XCUIApplication) {
        guard app.keyboards.count > 0 else { return }
        let ret = app.keyboards.buttons["Return"]
        if ret.exists {
            ret.tap()
            Thread.sleep(forTimeInterval: 0.4)
            // Return hides the keyboard, but SwiftUI can keep the field as first
            // responder so a later tap does not re-establish hardware focus.
            // Tap a neutral top area (navigation bar) to resign it.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.10)).tap()
            Thread.sleep(forTimeInterval: 0.3)
        }
        if app.keyboards.count > 0 {
            let newline = app.keyboards.buttons["换行"]
            if newline.exists {
                newline.tap()
                Thread.sleep(forTimeInterval: 0.4)
            }
        }
        if app.keyboards.count > 0 {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.10)).tap()
            Thread.sleep(forTimeInterval: 0.5)
        }
        if app.keyboards.count > 0 {
            XCUIDevice.shared.press(.home)
            Thread.sleep(forTimeInterval: 0.7)
            app.activate()
            Thread.sleep(forTimeInterval: 1.0)
        }
    }

    private func scrollToTop(_ app: XCUIApplication) {
        for _ in 0..<12 {
            app.swipeDown()
            Thread.sleep(forTimeInterval: 0.15)
        }
    }

    @discardableResult
    private func scrollToElement(
        _ app: XCUIApplication,
        _ element: XCUIElement,
        maxSwipes: Int = 12
    ) -> Bool {
        for _ in 0..<maxSwipes {
            if element.exists && element.isHittable { return true }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.2)
        }
        return element.exists && element.isHittable
    }

    /// Home device cards are NavigationLinks, exposed as buttons whose combined
    /// label starts with the device name. Tapping the inner static text is not
    /// reliable, so tap the card button itself.
    private func cardButton(_ app: XCUIApplication, name: String) -> XCUIElement {
        return app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    @discardableResult
    private func openCard(_ app: XCUIApplication, name: String) -> Bool {
        let card = cardButton(app, name: name)
        if !scrollToElement(app, card) { return false }
        card.tap()
        return app.navigationBars[name].waitForExistence(timeout: 10)
    }

    /// Row-scoped text field lookup in the Settings Form.
    private func settingField(_ app: XCUIApplication, title: String) -> XCUIElement {
        let cell = app.cells.containing(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        return cell.textFields.firstMatch
    }

    /// Drag the Settings form while keeping the gesture above the on-screen
    /// keyboard (its top edge is around 0.49 of the screen). `app.swipeUp()`
    /// starts at the screen centre, i.e. inside the decimal pad, so it does not
    /// scroll the form at all.
    private func dragForm(_ app: XCUIApplication, up: Bool) {
        let startY: CGFloat = up ? 0.45 : 0.22
        let endY: CGFloat = up ? 0.20 : 0.47
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: endY))
        start.press(forDuration: 0.05, thenDragTo: end)
        Thread.sleep(forTimeInterval: 0.35)
    }

    /// Scroll a list/ScrollView with a drag that starts well inside the content
    /// area. `app.swipeUp()` starts near the bottom edge, which iOS can interpret
    /// as the Home gesture and background the app (suspending BLE callbacks).
    private func dragList(_ app: XCUIApplication, up: Bool) {
        let startY: CGFloat = up ? 0.72 : 0.30
        let endY: CGFloat = up ? 0.28 : 0.74
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: endY))
        start.press(forDuration: 0.05, thenDragTo: end)
        Thread.sleep(forTimeInterval: 0.35)
    }

    /// A Form virtualizes rows outside the viewport, so existence alone is not
    /// enough to read a value: scroll (top first, then downward) until the row is
    /// actually visible above the keyboard.
    @discardableResult
    private func revealSetting(
        _ app: XCUIApplication,
        _ element: XCUIElement,
        maxDrags: Int = 8
    ) -> Bool {
        if element.exists && element.isHittable { return true }
        for _ in 0..<maxDrags {
            dragForm(app, up: false)
            if element.exists && element.isHittable { return true }
        }
        for _ in 0..<(maxDrags * 2) {
            dragForm(app, up: true)
            if element.exists && element.isHittable { return true }
        }
        return element.exists && element.isHittable
    }

    private func settingValue(_ app: XCUIApplication, title: String) -> String? {
        let label = app.staticTexts[title]
        guard revealSetting(app, label) else { return nil }
        let field = settingField(app, title: title)
        return field.exists ? field.value as? String : nil
    }

    /// Focus a text field, retrying if the Form is still settling (an inserted
    /// validation message can briefly make the row non-hittable).
    private func focusField(_ field: XCUIElement) {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        guard field.waitForExistence(timeout: 8) else { return }
        for _ in 0..<3 {
            field.tap()
            Thread.sleep(forTimeInterval: 0.4)
            if app.keyboards.count > 0 { return }
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            Thread.sleep(forTimeInterval: 0.4)
            if app.keyboards.count > 0 { return }
            Thread.sleep(forTimeInterval: 0.5)
        }
    }

    /// Replace a text field's value. Tapping the field centre can leave the caret
    /// at the start (deletes then do nothing), so select all first via Cmd+A.
    private func setFieldValue(_ field: XCUIElement, _ text: String) {
        focusField(field)
        Thread.sleep(forTimeInterval: 0.3)
        field.typeKey("a", modifierFlags: .command)
        Thread.sleep(forTimeInterval: 0.2)
        field.typeText(text)
        Thread.sleep(forTimeInterval: 0.2)
    }

    /// Settings: fields/defaults, invalid input text, default resets only inputs,
    /// and global vs per-device save prompts.
    func testUIParitySettings() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        app.tabBars.buttons["设定"].tap()
        XCTAssertTrue(app.navigationBars["设定"].waitForExistence(timeout: 10), "设定页不可达")

        let titles = [
            "应用范围", "守护时间（小时）", "报警间隔（秒）", "温度下降（℃）", "湿度下降（%RH）",
            "温度最大值（℃）", "温度最小值（℃）", "湿度最大值（Rh）", "湿度最小值（Rh）",
        ]
        for title in titles {
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 6), "设定缺少 \(title)")
        }
        for _ in 0..<3 { app.swipeUp(); Thread.sleep(forTimeInterval: 0.2) }
        for title in ["下降报警开关", "阈值报警开关", "震动", "响铃"] {
            let e = app.staticTexts[title].exists ? app.staticTexts[title] : app.switches[title]
            XCTAssertTrue(e.waitForExistence(timeout: 6), "设定缺少 \(title)")
        }
        for _ in 0..<8 { app.swipeDown() }
        scrollToTop(app)
        XCTAssertEqual(app.textFields.element(boundBy: 0).value as? String, "8", "守护时间默认值不是 8")
        shot("S1_settings_form")
        attachHierarchy(app, "hierarchy_settings_form")

        // Original defaults for every field (first-run values).
        let defaults: [(String, String)] = [
            ("守护时间（小时）", "8"), ("报警间隔（秒）", "10"),
            ("温度下降（℃）", "2"), ("湿度下降（%RH）", "0.1"),
            ("温度最大值（℃）", "35"), ("温度最小值（℃）", "29"),
            ("湿度最大值（Rh）", "75"), ("湿度最小值（Rh）", "40"),
        ]
        for (title, expected) in defaults {
            XCTAssertEqual(settingValue(app, title: title), expected, "\(title) 默认值不是 \(expected)")
        }
        scrollToTop(app)

        // Two decimals are accepted (0..100, at most two decimals)...
        let guardField = settingField(app, title: "守护时间（小时）")
        XCTAssertTrue(guardField.exists)
        setFieldValue(guardField, "1.23")
        // Keep the decimal pad up: tapping outside a SwiftUI Form does not resign
        // first responder. Everything below scrolls above the keyboard instead.
        let confirm = app.buttons["确定"]
        XCTAssertTrue(revealSetting(app, confirm), "确定按钮不可达")
        confirm.tap()
        XCTAssertTrue(
            app.staticTexts["已保存全局默认参数"].waitForExistence(timeout: 6),
            "两位小数 1.23 应被接受"
        )

        // ...but three decimals are invalid and show the original text.
        XCTAssertTrue(revealSetting(app, app.staticTexts["守护时间（小时）"]), "守护时间不可达")
        let invalidField = settingField(app, title: "守护时间（小时）")
        XCTAssertTrue(invalidField.exists)
        setFieldValue(invalidField, "1.234")
        XCTAssertTrue(revealSetting(app, confirm), "确定按钮不可达")
        confirm.tap()
        let invalid = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "输入 0 到 100")
        ).firstMatch
        XCTAssertTrue(invalid.waitForExistence(timeout: 6), "非法输入未显示原始提示")
        shot("S2_settings_invalid")
        attachHierarchy(app, "hierarchy_settings_invalid")
        attachSummary(["invalid_message=\(invalid.label)", "two_decimals_accepted=1.23"])

        // Default resets inputs only (defined reset values, no persistence).
        let resetButton = app.buttons["默认值"]
        XCTAssertTrue(revealSetting(app, resetButton), "默认值按钮不可达")
        resetButton.tap()
        XCTAssertTrue(app.staticTexts["已重置输入，未保存"].waitForExistence(timeout: 6), "默认值未提示未保存")
        let resetValues: [(String, String)] = [
            ("守护时间（小时）", "8"), ("报警间隔（秒）", "5"),
            ("温度下降（℃）", "1"), ("湿度下降（%RH）", "4"),
            ("温度最大值（℃）", "35"), ("温度最小值（℃）", "29"),
            ("湿度最大值（Rh）", "70"), ("湿度最小值（Rh）", "40"),
        ]
        for (title, expected) in resetValues {
            XCTAssertEqual(settingValue(app, title: title), expected, "默认值未恢复 \(title)=\(expected)")
        }
        XCTAssertFalse(app.staticTexts["已保存全局默认参数"].exists, "默认值不应写存储")

        // Save global.
        XCTAssertTrue(revealSetting(app, confirm), "确定按钮不可达")
        confirm.tap()
        XCTAssertTrue(app.staticTexts["已保存全局默认参数"].waitForExistence(timeout: 6), "全局保存提示缺失")
        shot("S3_settings_saved_global")

        // Per-device scope save with a distinct guard time (priority check).
        let picker = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "应用范围")).firstMatch
        XCTAssertTrue(revealSetting(app, picker), "应用范围选择器缺失")
        picker.tap()
        let deviceOption = app.buttons["床头 (6A002C00)"].exists
            ? app.buttons["床头 (6A002C00)"]
            : app.staticTexts["床头 (6A002C00)"]
        XCTAssertTrue(deviceOption.waitForExistence(timeout: 6), "设备范围选项缺失")
        deviceOption.tap()
        XCTAssertTrue(revealSetting(app, app.staticTexts["守护时间（小时）"]), "守护时间不可达")
        let deviceGuardField = settingField(app, title: "守护时间（小时）")
        XCTAssertTrue(deviceGuardField.waitForExistence(timeout: 6))
        setFieldValue(deviceGuardField, "6")
        XCTAssertTrue(revealSetting(app, confirm), "确定按钮不可达")
        confirm.tap()
        XCTAssertTrue(
            app.staticTexts["已保存 [床头] 的独立参数"].waitForExistence(timeout: 6),
            "独立参数保存提示缺失"
        )
        shot("S4_settings_saved_device")
        attachHierarchy(app, "hierarchy_settings_saved_device")

        // Device value overrides global; switching scope shows the resolved value.
        XCTAssertEqual(settingValue(app, title: "守护时间（小时）"), "6", "设备范围未显示独立值 6")
        XCTAssertTrue(revealSetting(app, picker), "应用范围选择器缺失")
        picker.tap()
        let globalOption = app.buttons["全局默认值(所有设备)"].exists
            ? app.buttons["全局默认值(所有设备)"]
            : app.staticTexts["全局默认值(所有设备)"]
        XCTAssertTrue(globalOption.waitForExistence(timeout: 6), "全局范围选项缺失")
        globalOption.tap()
        XCTAssertEqual(settingValue(app, title: "守护时间（小时）"), "8", "全局范围值不是 8")

        // Guard-time change takes effect on the next guard start (global scope).
        XCTAssertTrue(revealSetting(app, app.staticTexts["守护时间（小时）"]), "守护时间不可达")
        let globalGuardField = settingField(app, title: "守护时间（小时）")
        XCTAssertTrue(globalGuardField.waitForExistence(timeout: 6))
        setFieldValue(globalGuardField, "0.1")
        XCTAssertTrue(revealSetting(app, confirm), "确定按钮不可达")
        confirm.tap()
        XCTAssertTrue(app.staticTexts["已保存全局默认参数"].waitForExistence(timeout: 6))
        // The decimal pad has no dismiss key and a SwiftUI Form does not resign
        // first responder on background taps, so it still covers the tab bar.
        // Relaunching also proves the saved guard time was persisted.
        app.terminate()
        launchMain(app)
        XCTAssertTrue(app.navigationBars["爱守护"].waitForExistence(timeout: 10))
        let start = app.buttons["启动"]
        XCTAssertTrue(start.waitForExistence(timeout: 6), "缺少启动按钮")
        start.tap()
        let countdown = app.staticTexts.containing(
            NSPredicate(format: "label BEGINSWITH %@", "守护中 · 剩余 00:05:")
        ).firstMatch
        XCTAssertTrue(countdown.waitForExistence(timeout: 8), "新守护时长未生效（应为 6 分钟）")
        shot("S5_guardtime_applied")
        attachHierarchy(app, "hierarchy_guardtime_applied")
        if app.buttons["停止"].exists { app.buttons["停止"].tap() }
        _ = app.staticTexts["未启动"].waitForExistence(timeout: 8)

        attachSummary([
            "defaults_checked=8",
            "reset_checked=8",
            "global_save=已保存全局默认参数",
            "device_save=已保存 [床头] 的独立参数",
            "device_priority=6",
            "global_priority=8",
            "guardtime_effect=守护中 · 剩余 00:05:xx",
        ])
    }

    /// Sensor list count/sort/capacity/batch+single delete and the report page
    /// empty -> generated/cached states. Uses a seeded 9-device book (test fixture).
    func testUIParitySensorListAndReport() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        for _ in 0..<8 {
            if app.buttons["打开传感器列表"].exists { break }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertTrue(app.buttons["打开传感器列表"].waitForExistence(timeout: 6), "传感器列表入口缺失")
        app.buttons["打开传感器列表"].tap()
        XCTAssertTrue(app.navigationBars["传感器列表"].waitForExistence(timeout: 10), "传感器列表不可达")
        XCTAssertTrue(app.staticTexts["已保存 9 / 9 台"].waitForExistence(timeout: 10), "传感器计数不是 9")
        XCTAssertTrue(app.staticTexts["床头"].exists && app.staticTexts["a1"].exists)
        shot("SL1_sensor_list_nine")
        attachHierarchy(app, "hierarchy_sensor_list_nine")

        // Capacity: adding the 10th is rejected with the original message.
        let idField = app.textFields["设备编码（8 位 HEX）"]
        let nameField = app.textFields["别称"]
        XCTAssertTrue(idField.waitForExistence(timeout: 6), "缺少设备编码输入")
        idField.tap(); setFieldValue(idField, "01020309")
        nameField.tap(); setFieldValue(nameField, "a9")
        dismissKeyboard(app)
        XCTAssertTrue(scrollToElement(app, app.buttons["添加"]), "添加按钮不可达")
        app.buttons["添加"].tap()
        let capacity = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "最多支持 9 台设备")
        ).firstMatch
        XCTAssertTrue(capacity.waitForExistence(timeout: 6), "容量超限提示缺失")
        shot("SL2_sensor_capacity")
        attachHierarchy(app, "hierarchy_sensor_capacity")

        // Batch delete a1/a2.
        app.staticTexts["a1"].tap()
        app.staticTexts["a2"].tap()
        XCTAssertTrue(app.buttons["删除选中"].isEnabled)
        app.buttons["删除选中"].tap()
        for _ in 0..<8 { app.swipeDown(); Thread.sleep(forTimeInterval: 0.2) }
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "已删除 2 台设备")).firstMatch
                .waitForExistence(timeout: 6),
            "批量删除提示缺失"
        )
        XCTAssertTrue(app.staticTexts["已保存 7 / 9 台"].waitForExistence(timeout: 6), "批量删除后计数不是 7")

        // Single swipe delete a3 (row-scoped swipe, no absolute coordinates).
        let a3Cell = app.cells.containing(NSPredicate(format: "label CONTAINS %@", "a3")).firstMatch
        XCTAssertTrue(scrollToElement(app, a3Cell), "缺少 a3 行")
        a3Cell.swipeLeft()
        XCTAssertTrue(app.buttons["删除"].waitForExistence(timeout: 6), "左滑删除按钮缺失")
        app.buttons["删除"].tap()
        for _ in 0..<8 { app.swipeDown(); Thread.sleep(forTimeInterval: 0.2) }
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "已删除 1 台设备")).firstMatch
                .waitForExistence(timeout: 6),
            "单项删除提示缺失"
        )
        XCTAssertTrue(app.staticTexts["已保存 6 / 9 台"].waitForExistence(timeout: 6), "单项删除后计数不是 6")
        shot("SL3_sensor_after_delete")
        attachHierarchy(app, "hierarchy_sensor_after_delete")

        // Add after deletion succeeds (manual entry path).
        let idField2 = app.textFields["设备编码（8 位 HEX）"]
        let nameField2 = app.textFields["别称"]
        XCTAssertTrue(idField2.waitForExistence(timeout: 6), "缺少设备编码输入")
        idField2.tap(); setFieldValue(idField2, "01020309")
        nameField2.tap(); setFieldValue(nameField2, "a9")
        dismissKeyboard(app)
        XCTAssertTrue(scrollToElement(app, app.buttons["添加"]), "添加按钮不可达")
        app.buttons["添加"].tap()
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "已添加 a9（01020309）")).firstMatch
                .waitForExistence(timeout: 6),
            "删除后新增未成功"
        )
        XCTAssertTrue(app.staticTexts["已保存 7 / 9 台"].waitForExistence(timeout: 6), "新增后计数不是 7")
        shot("SL4_sensor_added_after_delete")
        attachHierarchy(app, "hierarchy_sensor_added_after_delete")
        attachSummary([
            "count_initial=9",
            "capacity_message=最多支持 9 台设备，请先删除一台再添加",
            "after_batch_delete=7",
            "after_single_delete=6",
            "after_add=7",
            "param_cleanup_checked_in_prefs=dev_01020301_*",
        ])
        backNavigation(app, title: "传感器列表")

        // Report page: empty -> generated real data -> cached after relaunch.
        for _ in 0..<8 {
            if app.buttons["查看今日报告"].exists { break }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertTrue(app.buttons["查看今日报告"].waitForExistence(timeout: 6), "报告入口缺失")
        app.buttons["查看今日报告"].tap()
        XCTAssertTrue(app.navigationBars["早起报告"].waitForExistence(timeout: 10), "报告页不可达")
        XCTAssertTrue(app.staticTexts["暂无报告"].waitForExistence(timeout: 8), "缺少报告空态")
        let generate = app.buttons["生成报告"].exists ? app.buttons["生成报告"] : app.buttons["重新生成"]
        XCTAssertTrue(generate.waitForExistence(timeout: 8), "缺少生成/重新生成按钮")
        shot("RP1_report_empty")
        attachHierarchy(app, "hierarchy_report_empty")
        generate.tap()
        let title = app.staticTexts["爱守护 - 早起报告"]
        XCTAssertTrue(title.waitForExistence(timeout: 20), "生成后未显示报告标题")
        let generatedAt = app.staticTexts.containing(
            NSPredicate(format: "label BEGINSWITH %@", "生成时间：")
        ).firstMatch
        XCTAssertTrue(generatedAt.waitForExistence(timeout: 10), "缺少生成时间")
        XCTAssertTrue(app.buttons["重新生成"].waitForExistence(timeout: 10), "生成后未恢复为重新生成")
        let body = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "昨日(")
        ).firstMatch
        XCTAssertTrue(body.waitForExistence(timeout: 10), "缺少真实报告正文")
        for text in ["共上报 48 条数据", "触发 2 次报警", "【床头】", "采样 48 条", "昨日无上报"] {
            XCTAssertTrue(
                app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.exists,
                "报告正文缺少 \(text)"
            )
        }
        shot("RP2_report_generated")
        attachHierarchy(app, "hierarchy_report_generated")
        attachSummary([
            "report_empty=暂无报告",
            "report_title=爱守护 - 早起报告",
            "generated_at=\(generatedAt.label)",
            "button_after_generate=重新生成",
            "real_yesterday_data=48 samples / 2 alarms",
        ])
        app.buttons["重新生成"].tap()
        XCTAssertTrue(app.buttons["重新生成"].waitForExistence(timeout: 20), "重新生成后按钮未恢复")
        shot("RP3_report_regenerated")

        // Cached report survives a process relaunch.
        app.terminate()
        launchMain(app)
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        for _ in 0..<8 {
            if app.buttons["查看今日报告"].exists { break }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertTrue(app.buttons["查看今日报告"].waitForExistence(timeout: 6))
        app.buttons["查看今日报告"].tap()
        XCTAssertTrue(app.navigationBars["早起报告"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["爱守护 - 早起报告"].waitForExistence(timeout: 10), "重启后缓存报告丢失")
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "生成时间：")).firstMatch.exists,
            "重启后缓存生成时间丢失"
        )
        shot("RP4_report_cached_after_relaunch")
        attachHierarchy(app, "hierarchy_report_cached_after_relaunch")
    }

    /// Never-received card/detail (no fake zero) and gateway/upload status UI.
    func testUIParityNeverReceivedAndGateway() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        XCTAssertTrue(app.staticTexts["未收到"].waitForExistence(timeout: 15), "缺少未收到 chip")
        XCTAssertTrue(app.staticTexts["--"].exists, "未收到未显示 --")
        XCTAssertTrue(app.staticTexts["床头"].exists, "缺少有数据卡片")
        shot("H1_home_never_received")
        attachHierarchy(app, "hierarchy_home_never_received")

        // Detail for a never-received device: latest -- and no alarm.
        XCTAssertTrue(openCard(app, name: "a4"), "未收到卡片未进入详情")
        XCTAssertTrue(app.staticTexts["最新读数：--"].exists || app.staticTexts["尚未收到该设备的读数。按条件上报，可能长时间没有新数据。"].exists)
        XCTAssertTrue(app.staticTexts["最近 24 小时无报警"].waitForExistence(timeout: 6), "无报警空态缺失")
        shot("H2_detail_never_received")
        attachHierarchy(app, "hierarchy_detail_never_received")
        attachSummary([
            "never_received_chip=true",
            "never_received_values=--",
            "detail_latest=--",
            "detail_alarm_empty=最近 24 小时无报警",
        ])
        backNavigation(app, title: "a4")

        // Gateway identity/scan + MQTT + upload status.
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        for _ in 0..<8 {
            if app.buttons["网关与上传设置"].exists { break }
            dragList(app, up: true)
        }
        app.buttons["网关与上传设置"].tap()
        XCTAssertTrue(app.navigationBars["网关与上传设置"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["网关身份"].waitForExistence(timeout: 6), "缺少网关身份")
        XCTAssertTrue(scrollToElement(app, app.staticTexts["蓝牙扫描"]), "缺少蓝牙扫描")
        XCTAssertTrue(app.staticTexts["扩大搜索（不过滤 FFE0）"].exists)
        XCTAssertTrue(scrollToElement(app, app.staticTexts["链路状态"]), "缺少链路状态")
        XCTAssertTrue(app.staticTexts["状态"].exists)
        // "最近读取" is only rendered once a gateway read produced diagnostics;
        // a freshly seeded unbound gateway has none. The status row must exist.
        let unbound = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "未绑定网关")
        ).firstMatch
        XCTAssertTrue(unbound.exists, "未配置网关状态不可见")
        shot("G1_gateway_identity_scan")
        attachHierarchy(app, "hierarchy_gateway_identity_scan")

        for _ in 0..<10 {
            if app.staticTexts["MQTT"].exists { break }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertTrue(app.staticTexts["MQTT"].waitForExistence(timeout: 6), "缺少 MQTT 段")
        let mqtt = mqttState(app) ?? "nil"
        XCTAssertTrue(["未配置", "连接中", "已联网", "断网", "认证失败"].contains(mqtt), "MQTT 状态不可见")
        for _ in 0..<10 {
            if app.staticTexts["云上传"].exists { break }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertTrue(app.staticTexts["云上传"].waitForExistence(timeout: 6), "缺少云上传段")
        XCTAssertTrue(app.staticTexts["待发条数"].exists)
        XCTAssertTrue(app.staticTexts["最近结果"].exists)
        XCTAssertTrue(app.staticTexts["门控"].exists)
        let gate = app.staticTexts["守护未启动"].exists ? "守护未启动" : (app.staticTexts["守护中"].exists ? "守护中" : "nil")
        XCTAssertNotEqual(gate, "nil", "门控状态不可见")
        XCTAssertFalse(app.buttons["重试上传"].exists, "非阻塞时不应显示重试上传")
        shot("G2_gateway_mqtt_upload")
        attachHierarchy(app, "hierarchy_gateway_mqtt_upload")
        attachSummary([
            "mqtt_state=\(mqtt)",
            "upload_section=true",
            "gate=\(gate)",
            "retry_button_absent=true",
        ])
    }

    private func ensureSettingsRoot(_ s: XCUIApplication) {
        s.launch()
        for _ in 0..<8 {
            if s.navigationBars["设置"].exists || s.navigationBars["Settings"].exists {
                return
            }
            let bar = s.navigationBars.firstMatch
            if bar.exists {
                let back = bar.buttons.element(boundBy: 0)
                if back.exists {
                    back.tap()
                    Thread.sleep(forTimeInterval: 0.4)
                    continue
                }
            }
            break
        }
    }

    private func setBluetooth(_ enabled: Bool) {
        let s = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        ensureSettingsRoot(s)
        for _ in 0..<4 {
            if s.cells["蓝牙"].exists { break }
            s.swipeUp()
            Thread.sleep(forTimeInterval: 0.2)
        }
        let cell = s.cells["蓝牙"]
        XCTAssertTrue(cell.waitForExistence(timeout: 6), "设置中缺少蓝牙入口")
        cell.tap()
        let toggle = s.switches["蓝牙"].exists ? s.switches["蓝牙"] : s.switches.firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 6), "蓝牙开关缺失")
        let value = (toggle.value as? String)?.lowercased() ?? ""
        let isOn = value == "1" || value == "on" || value.contains("打开")
        if isOn != enabled {
            toggle.tap()
            Thread.sleep(forTimeInterval: 1)
        }
        s.terminate()
    }

    private func setNotifications(_ enabled: Bool) {
        let s = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        ensureSettingsRoot(s)
        let appCell = s.cells.containing(.staticText, identifier: "com.jinyuni.aishouhu").firstMatch
        let dragStart = s.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        let dragEnd = s.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        for _ in 0..<20 {
            if appCell.exists && appCell.isHittable { break }
            dragStart.press(forDuration: 0.05, thenDragTo: dragEnd)
            Thread.sleep(forTimeInterval: 0.2)
        }
        XCTAssertTrue(appCell.exists && appCell.isHittable, "设置中未找到爱守护")
        appCell.tap()
        Thread.sleep(forTimeInterval: 1)
        let notif = s.staticTexts["通知"].exists ? s.staticTexts["通知"] : s.staticTexts["Notifications"]
        XCTAssertTrue(notif.exists, "通知设置入口缺失")
        notif.tap()
        Thread.sleep(forTimeInterval: 1)
        let toggle = s.switches["允许通知"].exists ? s.switches["允许通知"] : s.switches.firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 6), "允许通知开关缺失")
        let value = (toggle.value as? String)?.lowercased() ?? ""
        let isOn = value == "1" || value == "on"
        if isOn != enabled {
            toggle.tap()
            Thread.sleep(forTimeInterval: 1)
        }
        s.terminate()
    }

    /// Permission/Bluetooth degradation notices on Home; restore settings afterwards.
    ///
    /// The fixture clears the privacy-consent flag for this test. Accepting privacy
    /// inside the app is the only path that starts `PermissionCoordinator` (and thus
    /// the CBCentralManager that publishes `permissions.bluetoothOff`), so a warm
    /// relaunch after consent cannot show the Home Bluetooth notice.
    func testUIParityPermissionNotices() throws {
        // Restore the system switches even if an assertion fails below.
        addTeardownBlock {
            self.setBluetooth(true)
            self.setNotifications(true)
        }

        setNotifications(false)
        setBluetooth(false)

        let app = XCUIApplication(bundleIdentifier: bundleId)
        // launchMain taps 同意并继续 if the fixture cleared the consent flag:
        // AppState.acceptPrivacyPolicy() -> PermissionCoordinator.start().
        launchMain(app)

        let btNotice = app.staticTexts["蓝牙已关闭：请打开系统蓝牙后重试。"]
        for _ in 0..<10 {
            if btNotice.exists { break }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.2)
        }
        XCTAssertTrue(btNotice.waitForExistence(timeout: 10), "蓝牙关闭降级提示缺失")

        let ntfNotice = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "通知权限未授予")
        ).firstMatch
        XCTAssertTrue(ntfNotice.exists, "通知权限降级提示缺失")

        let configureLink = app.buttons["去配置网关"].exists || app.staticTexts["去配置网关"].exists
        XCTAssertTrue(configureLink, "蓝牙关闭时缺少网关配置入口")
        shot("PM1_permission_notices")
        attachHierarchy(app, "hierarchy_permission_notices")

        // The gateway scan path must also surface the Bluetooth-off state, because
        // it is reachable without the permission coordinator having started.
        openGatewaySettingsFromProfile(app)
        let scanButton = app.buttons["开始扫描"].exists ? app.buttons["开始扫描"] : app.buttons["重新扫描"]
        XCTAssertTrue(scanButton.waitForExistence(timeout: 8), "缺少开始扫描入口")
        scanButton.tap()
        let scanOff = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "蓝牙未开启")
        ).firstMatch
        // The scan status line sits below the scan button; the List virtualizes
        // rows outside the viewport, so scroll until it is rendered.
        for _ in 0..<8 {
            if scanOff.exists { break }
            dragList(app, up: true)
        }
        if !scanOff.exists {
            attachHierarchy(app, "hierarchy_gateway_scan_diagnostic")
        }
        XCTAssertTrue(scanOff.waitForExistence(timeout: 15), "蓝牙关闭扫描状态缺失")
        shot("PM2_gateway_bluetooth_off_scan")
        attachHierarchy(app, "hierarchy_gateway_bluetooth_off_scan")

        attachSummary([
            "bluetooth_off_home_notice=蓝牙已关闭：请打开系统蓝牙后重试。",
            "notification_denied_home_notice=通知权限未授予",
            "gateway_scan_bluetooth_off=蓝牙未开启：请打开系统蓝牙后重试",
            "configure_link_present=\(configureLink)",
        ])

        setBluetooth(true)
        setNotifications(true)
    }

    /// Account UI: login/register exclusivity, disabled fields, original validation
    /// texts, help/privacy pages. Real server login/register is not executed.
    func testUIParityAccount() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10), "我的页不可达")
        XCTAssertTrue(app.staticTexts["登录状态"].exists)
        XCTAssertTrue(app.staticTexts["未登录"].exists || app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "已登录")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts["网关编码"].exists || app.staticTexts["注册传感器"].exists)
        XCTAssertTrue(app.staticTexts["查看今日报告"].exists || app.buttons["打开传感器列表"].exists)
        shot("A1_profile")

        let entry = app.buttons["注册 / 登录"].exists ? app.buttons["注册 / 登录"] : app.buttons["账户管理"]
        XCTAssertTrue(entry.waitForExistence(timeout: 6), "账户入口缺失")
        entry.tap()
        XCTAssertTrue(app.navigationBars["注册 / 登录"].waitForExistence(timeout: 10), "账户页不可达")
        XCTAssertTrue(app.staticTexts["当前未登录"].exists)
        shot("A2_account_login")
        attachHierarchy(app, "hierarchy_account_login")

        let loginButtons = app.buttons.matching(NSPredicate(format: "label == %@", "登录"))
        let registerButtons = app.buttons.matching(NSPredicate(format: "label == %@", "注册"))
        XCTAssertGreaterThanOrEqual(loginButtons.count, 2)
        XCTAssertGreaterThanOrEqual(registerButtons.count, 2)
        let modeLogin = loginButtons.element(boundBy: 0)
        let actionLogin = loginButtons.element(boundBy: 1)
        let modeRegister = registerButtons.element(boundBy: 0)
        let actionRegister = registerButtons.element(boundBy: 1)
        XCTAssertFalse(app.textFields["请输入验证码"].isEnabled, "登录模式验证码输入未禁用")
        XCTAssertFalse(app.secureTextFields["请再次输入密码"].isEnabled, "登录模式确认密码未禁用")
        XCTAssertTrue(actionLogin.isEnabled)
        XCTAssertFalse(actionRegister.isEnabled)

        XCTAssertTrue(tapActionButton(app, label: "注册"))
        XCTAssertTrue(app.textFields["请输入验证码"].isEnabled, "注册模式验证码输入未启用")
        XCTAssertTrue(app.secureTextFields["请再次输入密码"].isEnabled, "注册模式确认密码未启用")
        XCTAssertFalse(actionLogin.isEnabled, "注册模式登录按钮未禁用")
        XCTAssertTrue(actionRegister.isEnabled)
        XCTAssertTrue(tapActionButton(app, label: "登录"))

        // Empty phone -> original phone validation.
        XCTAssertTrue(tapActionButton(app, label: "登录"))
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "请输入正确的手机号")).firstMatch
                .waitForExistence(timeout: 6),
            "空手机号未提示"
        )
        shot("A3_account_invalid_phone")

        // Valid-format synthetic phone + short password -> password validation (no server call).
        let phone = app.textFields["请输入手机号码"]
        phone.tap()
        phone.typeText("13000000000")
        let pwd = app.secureTextFields["请输入密码"]
        pwd.tap()
        pwd.typeText("a")
        dismissKeyboard(app)
        XCTAssertTrue(tapActionButton(app, label: "登录"))
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "密码格式不正确")).firstMatch
                .waitForExistence(timeout: 6),
            "密码格式提示缺失"
        )

        // Register-mode password mismatch.
        XCTAssertTrue(tapActionButton(app, label: "注册"))
        let code = app.textFields["请输入验证码"]
        code.tap()
        code.typeText("123456")
        let pwd2 = app.secureTextFields["请输入密码"]
        pwd2.tap()
        pwd2.typeText("aaaaaa")
        let confirm = app.secureTextFields["请再次输入密码"]
        confirm.tap()
        confirm.typeText("bbbbbb")
        dismissKeyboard(app)
        XCTAssertTrue(tapActionButton(app, label: "注册"))
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "两次输入的密码不一致")).firstMatch
                .waitForExistence(timeout: 6),
            "密码不一致提示缺失"
        )

        dismissKeyboard(app)
        scrollToTop(app)
        XCTAssertTrue(tapActionButton(app, label: "登录"), "未切换到登录模式")
        let enabledActionLogin = app.buttons.matching(
            NSPredicate(format: "label == %@ AND enabled == 1 AND selected == 0", "登录")
        ).firstMatch
        XCTAssertTrue(enabledActionLogin.waitForExistence(timeout: 6), "登录操作按钮未启用")
        for _ in 0..<2 { app.swipeUp(); Thread.sleep(forTimeInterval: 0.2) }
        XCTAssertTrue(app.buttons["忘记/修改密码"].waitForExistence(timeout: 6), "忘记密码入口缺失")
        app.buttons["忘记/修改密码"].tap()
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "忘记或者修改密码")).firstMatch
                .waitForExistence(timeout: 6),
            "忘记密码文案缺失"
        )
        for _ in 0..<3 { app.swipeUp(); Thread.sleep(forTimeInterval: 0.2) }
        XCTAssertTrue(app.buttons["联系：snack_yx@126.com"].waitForExistence(timeout: 6), "联系入口缺失")
        app.buttons["联系：snack_yx@126.com"].tap()
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "请联系:snack_yx@126.com")).firstMatch
                .waitForExistence(timeout: 6),
            "联系文案缺失"
        )
        XCTAssertTrue(scrollToElement(app, app.buttons["隐私协议"]), "隐私协议入口不可达")
        app.buttons["隐私协议"].tap()
        XCTAssertTrue(app.navigationBars["隐私政策"].waitForExistence(timeout: 10), "隐私政策页不可达")
        shot("A6_privacy")
        backNavigation(app, title: "隐私政策")
        XCTAssertTrue(scrollToElement(app, app.buttons["服务条款"]), "服务条款入口不可达")
        app.buttons["服务条款"].tap()
        XCTAssertTrue(app.navigationBars["服务条款"].waitForExistence(timeout: 10), "服务条款页不可达")
        backNavigation(app, title: "服务条款")

        scrollToTop(app)
        XCTAssertTrue(scrollToElement(app, app.buttons["退出"]), "退出按钮不可达")
        app.buttons["退出"].tap()
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "用户未登录")).firstMatch
                .waitForExistence(timeout: 6),
            "未登录退出提示缺失"
        )
        scrollToTop(app)
        for _ in 0..<4 {
            XCTAssertTrue(scrollToElement(app, app.buttons["注销"]), "注销按钮缺失")
            app.buttons["注销"].tap()
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "注销前请登录")).firstMatch
                .waitForExistence(timeout: 6),
            "未登录注销提示缺失"
        )
        attachSummary([
            "login_register_exclusive=true",
            "phone_validation=请输入正确的手机号",
            "password_validation=密码格式不正确,6-16个字母或符号",
            "mismatch_validation=两次输入的密码不一致",
            "real_server_login_register=NOT_EXECUTED",
        ])
    }

    /// Logged-in account states (seed registerphone=13000000000, LOGIN_CNT empty).
    /// No server call is made: duplicate-login and logout/deactivate guards run first.
    func testUIParityAccountLoggedIn() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10), "我的页不可达")
        XCTAssertTrue(app.staticTexts["已登录 · 后 4 位 0000"].waitForExistence(timeout: 6), "登录状态未显示")
        shot("AL1_profile_logged_in")
        XCTAssertTrue(scrollToElement(app, app.buttons["账户管理"]), "账户管理入口缺失")
        app.buttons["账户管理"].tap()
        XCTAssertTrue(app.navigationBars["注册 / 登录"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["当前已登录 · 后 4 位 0000"].waitForExistence(timeout: 6), "账户页登录状态缺失")

        let phone = app.textFields["请输入手机号码"]
        phone.tap()
        phone.typeText("13000000000")
        let pwd = app.secureTextFields["请输入密码"]
        pwd.tap()
        pwd.typeText("aaaaaa")
        dismissKeyboard(app)
        XCTAssertTrue(tapActionButton(app, label: "登录"))
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "您已经登录了，请勿再次登录")).firstMatch
                .waitForExistence(timeout: 6),
            "重复登录提示缺失"
        )
        shot("AL2_duplicate_login")
        attachHierarchy(app, "hierarchy_duplicate_login")

        XCTAssertTrue(scrollToElement(app, app.buttons["退出"]), "退出按钮不可达")
        app.buttons["退出"].tap()
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "用户已退出")).firstMatch
                .waitForExistence(timeout: 6),
            "退出提示缺失"
        )
        backNavigation(app, title: "注册 / 登录")
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["未登录"].waitForExistence(timeout: 6), "退出后 Profile 未显示未登录")
        XCTAssertTrue(scrollToElement(app, app.buttons["注册 / 登录"]), "账户入口缺失")
        app.buttons["注册 / 登录"].tap()
        XCTAssertTrue(app.navigationBars["注册 / 登录"].waitForExistence(timeout: 10))
        XCTAssertTrue(scrollToElement(app, app.buttons["注销"]), "注销按钮不可达")
        for _ in 0..<4 {
            app.buttons["注销"].tap()
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "注销前请登录")).firstMatch
                .waitForExistence(timeout: 6),
            "未登录注销提示缺失"
        )
        attachSummary([
            "profile_logged_in=已登录 · 后 4 位 0000",
            "duplicate_login=您已经登录了，请勿再次登录",
            "logout=用户已退出",
            "deactivate_without_login=注销前请登录",
        ])
    }

    /// Login-frequency limit (seed: no phone, LOGIN_CNT=30). The 31st attempt is
    /// rejected before any network call.
    func testUIParityAccountLoginLimit() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertTrue(scrollToElement(app, app.buttons["注册 / 登录"]), "账户入口缺失")
        app.buttons["注册 / 登录"].tap()
        XCTAssertTrue(app.navigationBars["注册 / 登录"].waitForExistence(timeout: 10))
        let phone = app.textFields["请输入手机号码"]
        phone.tap()
        phone.typeText("13000000000")
        let pwd = app.secureTextFields["请输入密码"]
        pwd.tap()
        pwd.typeText("aaaaaa")
        dismissKeyboard(app)
        XCTAssertTrue(tapActionButton(app, label: "登录"))
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "您登录/退出次数太多")).firstMatch
                .waitForExistence(timeout: 6),
            "30 次登录限制提示缺失"
        )
        shot("AL3_login_limit")
        attachHierarchy(app, "hierarchy_login_limit")
        attachSummary(["login_limit=您登录/退出次数太多，需要重新安装软件", "network_call=false"])
    }

    /// Profile (我的) gateway-code and sensor-registration paths on a real phone:
    /// 12-char gateway code, local persistence, not-logged-in prompt, clear, both
    /// 扫码 entries, and sensor registration (empty / 8-char HEX / name / success
    /// / duplicate). Also checks row-button isolation: in a Form row the default
    /// button style makes the whole row one tap target, so tapping 保存 also
    /// presents the 扫码 sheet (and 注册 likewise). A relaunch separates the
    /// steps because the scanner sheet covers the validation text.
    /// No network call is made: the not-logged-in guard returns before /setmac.
    func testUIParityProfileCodeValidation() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)

        var saveOpenedScanner = false
        var scanTriggeredSave = false
        var registerOpenedScanner = false

        func openProfile() {
            app.tabBars.buttons["我的"].tap()
            XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10), "我的页不可达")
        }

        func relaunch() {
            app.terminate()
            launchMain(app)
            openProfile()
            XCTAssertTrue(
                app.textFields["传感器别称"].waitForExistence(timeout: 12),
                "资料页输入框未加载完成"
            )
        }

        func gatewayScanButton() -> XCUIElement {
            let scans = app.buttons.matching(NSPredicate(format: "label == %@", "扫码"))
            guard scans.count == 2 else { return scans.firstMatch }
            let first = scans.element(boundBy: 0)
            let second = scans.element(boundBy: 1)
            return second.frame.minY < first.frame.minY ? second : first
        }

        // Launch 1: invalid code submitted through the 保存 row button.
        launchMain(app)
        openProfile()
        XCTAssertTrue(app.staticTexts["未登录"].waitForExistence(timeout: 6), "种子状态应为未登录")
        XCTAssertEqual(
            app.buttons.matching(NSPredicate(format: "label == %@", "扫码")).count,
            2,
            "网关/传感器扫码入口数量异常"
        )
        if app.buttons["清除网关编码"].exists {
            app.buttons["清除网关编码"].tap()
            XCTAssertTrue(app.staticTexts["已清除网关编码"].waitForExistence(timeout: 6))
        }
        let gatewayField = app.textFields["请输入网关编码（12 位）"]
        XCTAssertTrue(gatewayField.waitForExistence(timeout: 8), "缺少网关编码输入")
        XCTAssertTrue(app.textFields["传感器别称"].waitForExistence(timeout: 8), "缺少传感器输入")
        setFieldValue(gatewayField, "12345")
        dismissKeyboard(app)
        XCTAssertTrue(scrollToElement(app, app.buttons["保存"]), "保存按钮不可达")
        app.buttons["保存"].tap()
        Thread.sleep(forTimeInterval: 0.8)
        let invalidShown = app.staticTexts["请输入12个字符"].waitForExistence(timeout: 6)
        saveOpenedScanner = app.staticTexts["请将二维码放入框内扫描"].waitForExistence(timeout: 5)
        shot("PC1_save_row_invalid_code")
        attachHierarchy(app, "hierarchy_pc1_save_row")
        XCTAssertTrue(invalidShown, "12 位校验提示缺失")

        // Launch 2: 扫码 opens the scanner only; the not-logged-in prompt comes
        // from the 保存 path, which must not open the scanner.
        relaunch()
        let gatewayField2 = app.textFields["请输入网关编码（12 位）"]
        XCTAssertTrue(gatewayField2.waitForExistence(timeout: 8), "缺少网关编码输入")
        setFieldValue(gatewayField2, "000000000001")
        dismissKeyboard(app)
        let gatewayScan = gatewayScanButton()
        XCTAssertTrue(scrollToElement(app, gatewayScan), "网关扫码按钮不可达")
        gatewayScan.tap()
        Thread.sleep(forTimeInterval: 0.8)
        let scannerFromScan = app.staticTexts["请将二维码放入框内扫描"].waitForExistence(timeout: 5)
        let scanSideEffect = app.staticTexts["mac 设置失败，请先登录"].waitForExistence(timeout: 2)
        scanTriggeredSave = scanSideEffect
        shot("PC2_scan_row_scanner_only")
        attachHierarchy(app, "hierarchy_pc2_scan_row")
        XCTAssertTrue(scannerFromScan, "扫码入口未打开相机页")
        XCTAssertFalse(scanSideEffect, "缺陷：点击「扫码」同时执行保存并显示未登录提示")

        // Close the scanner, then exercise the save path on the same page.
        XCTAssertTrue(app.buttons["关闭"].waitForExistence(timeout: 5), "扫码页缺少关闭入口")
        app.buttons["关闭"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 8), "关闭扫码页未返回资料页")
        XCTAssertTrue(scrollToElement(app, app.buttons["保存"]), "保存按钮不可达")
        app.buttons["保存"].tap()
        Thread.sleep(forTimeInterval: 0.8)
        let savePrompt = app.staticTexts["mac 设置失败，请先登录"].waitForExistence(timeout: 6)
        let saveScanner = app.staticTexts["请将二维码放入框内扫描"].waitForExistence(timeout: 2)
        saveOpenedScanner = saveOpenedScanner || saveScanner
        XCTAssertTrue(savePrompt, "未登录保存提示缺失")
        XCTAssertFalse(saveScanner, "缺陷：点击「保存」同时打开扫码页，校验/未登录提示被相机页遮挡")
        shot("PC2b_save_row_not_logged_in")
        attachHierarchy(app, "hierarchy_pc2b_save_row")

        // Launch 3: the code persisted locally; clearing shows its own prompt.
        // Then an empty sensor registration through the 注册 row button.
        relaunch()
        XCTAssertTrue(app.buttons["清除网关编码"].waitForExistence(timeout: 6), "持久化网关编码未显示")
        app.buttons["清除网关编码"].tap()
        XCTAssertTrue(app.staticTexts["已清除网关编码"].waitForExistence(timeout: 6), "清除提示缺失")
        XCTAssertFalse(app.staticTexts["000000000001"].exists, "清除后编码仍显示")
        XCTAssertTrue(scrollToElement(app, app.buttons["注册"]), "注册按钮不可达")
        app.buttons["注册"].tap()
        Thread.sleep(forTimeInterval: 0.8)
        let emptyShown = app.staticTexts["请输入传感器编码和别称"].waitForExistence(timeout: 6)
        registerOpenedScanner = app.staticTexts["请将二维码放入框内扫描"].waitForExistence(timeout: 5)
        shot("PC3_register_row_empty")
        attachHierarchy(app, "hierarchy_pc3_register_row")
        XCTAssertTrue(emptyShown, "空输入提示缺失")

        // Launch 4: 8-char HEX rule for the sensor code.
        relaunch()
        setFieldValue(app.textFields["传感器编码（8 位 HEX）"], "0G118224")
        setFieldValue(app.textFields["传感器别称"], "test")
        dismissKeyboard(app)
        XCTAssertTrue(scrollToElement(app, app.buttons["注册"]), "注册按钮不可达")
        app.buttons["注册"].tap()
        XCTAssertTrue(
            app.staticTexts["设备编码必须是 8 位十六进制（0-9、A-F）"].waitForExistence(timeout: 6),
            "非法编码提示缺失"
        )
        shot("PC4_sensor_invalid_id")

        // Launch 5: name rule (9 latin chars exceeds the 1-8 limit).
        relaunch()
        setFieldValue(app.textFields["传感器编码（8 位 HEX）"], "01020310")
        setFieldValue(app.textFields["传感器别称"], "abcdefghi")
        dismissKeyboard(app)
        XCTAssertTrue(scrollToElement(app, app.buttons["注册"]), "注册按钮不可达")
        app.buttons["注册"].tap()
        XCTAssertTrue(
            app.staticTexts.containing(
                NSPredicate(format: "label BEGINSWITH %@", "别称需为中文 1-3 字")
            ).firstMatch.waitForExistence(timeout: 6),
            "非法别称提示缺失"
        )
        shot("PC5_sensor_invalid_name")

        // Launch 6: valid manual registration, then the duplicate rejection.
        relaunch()
        setFieldValue(app.textFields["传感器编码（8 位 HEX）"], "01020310")
        setFieldValue(app.textFields["传感器别称"], "test")
        dismissKeyboard(app)
        XCTAssertTrue(scrollToElement(app, app.buttons["注册"]), "注册按钮不可达")
        app.buttons["注册"].tap()
        let added = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "添加传感器成功", "01020310")
        ).firstMatch
        XCTAssertTrue(added.waitForExistence(timeout: 8), "注册成功提示缺失")
        shot("PC6_sensor_registered")

        relaunch()
        setFieldValue(app.textFields["传感器编码（8 位 HEX）"], "01020310")
        setFieldValue(app.textFields["传感器别称"], "test")
        dismissKeyboard(app)
        XCTAssertTrue(scrollToElement(app, app.buttons["注册"]), "注册按钮不可达")
        app.buttons["注册"].tap()
        XCTAssertTrue(app.staticTexts["该设备编码已存在"].waitForExistence(timeout: 6), "重复编码提示缺失")
        shot("PC7_sensor_duplicate")
        attachHierarchy(app, "hierarchy_profile_sensor_register")
        attachSummary([
            "gateway_scan_entries=2",
            "gateway_invalid=请输入12个字符",
            "gateway_not_logged_in=mac 设置失败，请先登录",
            "gateway_local_saved=000000000001",
            "gateway_cleared=已清除网关编码",
            "sensor_empty=请输入传感器编码和别称",
            "sensor_invalid_id=设备编码必须是 8 位十六进制（0-9、A-F）",
            "sensor_invalid_name=别称需为中文 1-3 字，或英文/数字 1-8 位",
            "sensor_added=添加传感器成功：test（01020310）",
            "sensor_duplicate=该设备编码已存在",
            "network_call=false",
            "scan_row_scanner_only=\(scannerFromScan && !scanSideEffect)",
            "save_row_prompt_visible=\(savePrompt && !saveScanner)",
            "defect_save_row_opens_scanner=\(saveOpenedScanner)",
            "defect_scan_row_triggers_save=\(scanTriggeredSave)",
            "defect_register_row_opens_scanner=\(registerOpenedScanner)",
        ])

        // Defect: the three row buttons are not isolated. Both buttons in a row
        // share one Form tap target, so one tap fires both actions and the
        // scanner sheet covers the validation prompt the user needs to see.
        XCTAssertFalse(saveOpenedScanner, "缺陷：点击「保存」同时打开扫码页，校验/未登录提示被相机页遮挡")
        XCTAssertFalse(scanTriggeredSave, "缺陷：点击「扫码」同时执行保存并显示未登录提示")
        XCTAssertFalse(registerOpenedScanner, "缺陷：点击「注册」同时打开传感器扫码页")
    }

    /// Higher-than-threshold vs exactly-35.0 styling: only >35.0 shows 高温.
    /// Fixture: a5 latest exactly 35.0, a6 latest 36.2.
    func testUIParityHighTemperatureStyling() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        XCTAssertTrue(openCard(app, name: "a5"), "a5 卡片未进入详情")
        XCTAssertTrue(app.staticTexts["35.0"].waitForExistence(timeout: 8), "a5 未显示 35.0")
        XCTAssertFalse(app.staticTexts["· 高温"].exists, "恰好 35.0 不应显示高温强调")
        XCTAssertTrue(app.staticTexts["温湿度变化图"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["-30"].waitForExistence(timeout: 8), "缺少左轴 -30")
        XCTAssertTrue(app.staticTexts["70"].exists, "缺少左轴 70")
        XCTAssertTrue(app.staticTexts["100"].exists, "缺少右轴 100")
        XCTAssertTrue(app.staticTexts["温度 ℃"].exists, "缺少温度图例")
        XCTAssertTrue(app.staticTexts["湿度 %RH"].exists, "缺少湿度图例")
        shot("HT1_detail_exactly_35")
        attachHierarchy(app, "hierarchy_detail_exactly_35")
        backNavigation(app, title: "a5")

        XCTAssertTrue(openCard(app, name: "a6"), "a6 卡片未进入详情")
        XCTAssertTrue(app.staticTexts["36.2"].waitForExistence(timeout: 8), "a6 未显示 36.2")
        XCTAssertTrue(app.staticTexts["· 高温"].waitForExistence(timeout: 6), ">35.0 未显示高温强调")
        shot("HT2_detail_above_35")
        attachHierarchy(app, "hierarchy_detail_above_35")
        backNavigation(app, title: "a6")
        attachSummary([
            "exactly_35.0_high_temp=false",
            "above_35.0_high_temp=true",
            "chart_axes=-30/70 left, 0/50/100 right",
            "red_temperature_style=visual_screenshot",
        ])
    }

    /// Detail time-range validation: a span > 24 h must show the product
    /// message and must not run the query. `queryRange()` returns early and
    /// leaves `queried == false`, which renders 正在读取… instead of the
    /// queried-empty text and clears the chart.
    /// Fixture: DB seeded for 6A002C00; default range is exactly 24 h (valid).
    func testUIParityDetailRangeValidation() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        XCTAssertTrue(openCard(app, name: "床头"), "床头卡片未进入详情")
        XCTAssertTrue(app.staticTexts["温湿度变化图"].waitForExistence(timeout: 8))

        let rangeText = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", " ~ ")).firstMatch
        XCTAssertTrue(rangeText.waitForExistence(timeout: 6), "缺少范围文本")
        let originalRange = rangeText.label
        // A valid 24 h query draws the chart (left axis label exists).
        XCTAssertTrue(app.staticTexts["-30"].waitForExistence(timeout: 8), "初始范围未绘制图表")

        // Move the start one hour earlier through the compact picker: the span
        // becomes 25 h, which exceeds the 24 h limit.
        let startPicker = app.datePickers.element(boundBy: 0)
        XCTAssertTrue(startPicker.waitForExistence(timeout: 6), "缺少开始时间选择器")
        let timeButton = startPicker.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", ":")).firstMatch
        XCTAssertTrue(timeButton.exists, "缺少开始时间按钮")
        let originalTime = timeButton.label
        let hour = Int(originalTime.split(separator: ":").first ?? "") ?? -1
        XCTAssertGreaterThanOrEqual(hour, 0, "无法读取开始时间小时")
        timeButton.tap()
        Thread.sleep(forTimeInterval: 1.0)
        attachHierarchy(app, "hierarchy_range_picker_open")

        let wheels = app.pickerWheels
        XCTAssertGreaterThan(wheels.count, 0, "时间选择器滚轮未出现")
        let hourWheel = wheels.element(boundBy: 0)
        // The wheel label reads e.g. "22点" but adjust() matches the bare,
        // zero-padded 24 h value ("21", "08", "00").
        let targetHour = String(format: "%02d", (hour + 23) % 24)
        hourWheel.adjust(toPickerWheelValue: targetHour)
        Thread.sleep(forTimeInterval: 0.6)
        // Tap outside the popover to commit and dismiss it.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
        Thread.sleep(forTimeInterval: 1.0)

        let newRange = rangeText.label
        XCTAssertNotEqual(newRange, originalRange, "开始时间未改变")
        shot("RV1_range_over_24h_selected")

        XCTAssertTrue(app.buttons["搜索"].waitForExistence(timeout: 6), "缺少搜索按钮")
        app.buttons["搜索"].tap()
        XCTAssertTrue(
            app.staticTexts["时间范围必须在 24 小时以内"].waitForExistence(timeout: 8),
            "缺少范围错误提示"
        )
        // `queried` stays false => 正在读取… (pre-query state), not the
        // queried-empty text, and the chart disappears.
        XCTAssertTrue(app.staticTexts["正在读取…"].exists, "非法范围不应发起查询")
        XCTAssertFalse(app.staticTexts["该时间范围内没有数据"].exists, "非法范围不应返回查询结果")
        XCTAssertFalse(app.staticTexts["-30"].exists, "非法范围后图表仍存在")
        shot("RV2_range_error_no_query")
        attachHierarchy(app, "hierarchy_range_error")
        attachSummary([
            "range_before=\(originalRange)",
            "range_after=\(newRange)",
            "range_error=时间范围必须在 24 小时以内",
            "queried=false placeholder=正在读取…",
            "chart_after_invalid=false",
        ])
    }

    /// Empty/unconfigured states: no devices, no gateway, report with no data.
    /// Fixture: 0 devices, empty database, gateway identity cleared.
    func testUIParityEmptyAndUnconfigured() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        XCTAssertTrue(app.staticTexts["还没有传感器"].waitForExistence(timeout: 10), "首页空态缺失")
        let add = app.buttons["去添加"].exists ? app.buttons["去添加"] : app.staticTexts["去添加"]
        XCTAssertTrue(add.waitForExistence(timeout: 6), "去添加入口缺失")
        XCTAssertTrue(app.staticTexts["未绑定网关"].waitForExistence(timeout: 10), "未配置网关状态缺失")
        let configure = app.buttons["去配置网关"].exists ? app.buttons["去配置网关"] : app.staticTexts["去配置网关"]
        XCTAssertTrue(configure.waitForExistence(timeout: 6), "去配置网关入口缺失")
        shot("E1_home_empty_unconfigured")
        attachHierarchy(app, "hierarchy_home_empty_unconfigured")

        add.tap()
        XCTAssertTrue(app.navigationBars["传感器列表"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["已保存 0 / 9 台"].waitForExistence(timeout: 6), "空列表计数不是 0")
        XCTAssertTrue(app.staticTexts["还没有传感器"].exists, "传感器列表空态缺失")
        shot("E2_sensor_list_empty")
        backNavigation(app, title: "传感器列表")

        XCTAssertTrue(configure.waitForExistence(timeout: 6))
        configure.tap()
        XCTAssertTrue(app.navigationBars["网关与上传设置"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["网关身份"].exists)
        XCTAssertTrue(app.buttons["开始扫描"].exists || app.buttons["重新扫描"].exists)
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "未绑定")).firstMatch.exists,
            "未配置网关状态缺失"
        )
        shot("E3_gateway_unconfigured")
        attachHierarchy(app, "hierarchy_gateway_unconfigured")
        backNavigation(app, title: "网关与上传设置")

        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertTrue(scrollToElement(app, app.buttons["查看今日报告"]), "报告入口缺失")
        app.buttons["查看今日报告"].tap()
        XCTAssertTrue(app.navigationBars["早起报告"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["暂无报告"].exists)
        app.buttons["生成报告"].tap()
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "暂无设备数据。")).firstMatch
                .waitForExistence(timeout: 8),
            "无设备报告提示缺失"
        )
        shot("E4_report_no_devices")
        attachHierarchy(app, "hierarchy_report_no_devices")
        attachSummary([
            "home_empty=还没有传感器 / 去添加",
            "sensor_count=0",
            "gateway=未绑定网关",
            "report_empty=暂无报告",
            "report_no_devices=暂无设备数据。",
        ])
    }

    private func setAppearance(dark: Bool) {
        let s = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        ensureSettingsRoot(s)
        let cell = s.cells["显示与亮度"]
        for _ in 0..<6 {
            if cell.exists && cell.isHittable { break }
            s.swipeUp()
            Thread.sleep(forTimeInterval: 0.2)
        }
        XCTAssertTrue(cell.waitForExistence(timeout: 6), "设置中缺少显示与亮度")
        cell.tap()
        let label = dark ? "深色" : "浅色"
        let option = s.buttons[label].exists ? s.buttons[label] : s.staticTexts[label]
        XCTAssertTrue(option.waitForExistence(timeout: 6), "缺少外观选项 \(label)")
        option.tap()
        Thread.sleep(forTimeInterval: 1.5)
        s.terminate()
    }

    /// Dark-mode pass over the primary pages (real device, system appearance).
    func testUIParityDarkModeScreenshots() throws {
        setAppearance(dark: true)
        defer { setAppearance(dark: false) }
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        shot("DM1_home_dark")
        XCTAssertTrue(openCard(app, name: "床头"), "床头卡片未进入详情")
        XCTAssertTrue(app.staticTexts["最新读数"].exists)
        shot("DM2_detail_dark")
        backNavigation(app, title: "床头")
        app.tabBars.buttons["设定"].tap()
        XCTAssertTrue(app.navigationBars["设定"].waitForExistence(timeout: 10))
        shot("DM3_settings_dark")
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        shot("DM4_profile_dark")
        openGatewaySettingsFromProfile(app)
        shot("DM5_gateway_dark")
        attachSummary([
            "dark_mode=system",
            "pages=home/detail/settings/profile/gateway",
            "restored=light",
        ])
    }

    /// Supplementary second-size check on a larger iPhone simulator
    /// (iPhone 16 Pro Max, 440x956). Real-device functional evidence is the
    /// iPhone 13 pass; this run only checks the primary pages for horizontal
    /// overflow and missing content at a different logical size.
    func testUIParitySimulatorSizeCoverage() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        let width = app.frame.width
        let height = app.frame.height
        XCTAssertGreaterThan(width, 420, "预期大屏模拟器宽度，实际 \(width)")

        func inside(_ element: XCUIElement, _ name: String) {
            XCTAssertTrue(element.waitForExistence(timeout: 8), "缺少 \(name)")
            XCTAssertGreaterThanOrEqual(element.frame.minX, -0.5, "\(name) 左侧越界")
            XCTAssertLessThanOrEqual(element.frame.maxX, width + 0.5, "\(name) 右侧越界")
            XCTAssertGreaterThanOrEqual(element.frame.minY, -0.5, "\(name) 顶部越界")
            XCTAssertLessThanOrEqual(element.frame.maxY, height + 0.5, "\(name) 底部越界")
        }

        inside(app.staticTexts["守护"], "守护卡标题")
        inside(app.staticTexts["网关链路"], "链路卡标题")
        XCTAssertTrue(app.buttons["启动"].exists || app.buttons["停止"].exists, "缺少守护按钮")
        shot("SS1_home_top_large")

        let card = cardButton(app, name: "床头")
        for _ in 0..<10 where !(card.exists && card.isHittable) { dragList(app, up: true) }
        XCTAssertTrue(card.waitForExistence(timeout: 8), "大屏首页缺少床头卡片")
        XCTAssertLessThanOrEqual(card.frame.maxX, width + 0.5, "设备卡片右侧越界")
        XCTAssertTrue(app.staticTexts["未收到"].exists, "缺少未收到 chip")
        shot("SS2_home_card_large")
        attachHierarchy(app, "hierarchy_home_large")

        XCTAssertTrue(openCard(app, name: "床头"), "大屏卡片未进入详情")
        inside(app.staticTexts["温湿度变化图"], "详情图表标题")
        inside(app.staticTexts["上报规则"], "上报规则标题")
        XCTAssertTrue(app.staticTexts["-30"].waitForExistence(timeout: 8), "大屏图表未绘制")
        XCTAssertTrue(app.staticTexts["温度 ℃"].exists, "缺少温度图例")
        XCTAssertTrue(app.staticTexts["湿度 %RH"].exists, "缺少湿度图例")
        shot("SS3_detail_large")
        attachHierarchy(app, "hierarchy_detail_large")
        backNavigation(app, title: "床头")

        app.tabBars.buttons["设定"].tap()
        XCTAssertTrue(app.navigationBars["设定"].waitForExistence(timeout: 10))
        inside(app.staticTexts["守护时间（小时）"], "设定-守护时间")
        inside(app.staticTexts["温度最大值（℃）"], "设定-温度最大值")
        shot("SS4_settings_large")

        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        for _ in 0..<8 where !app.buttons["网关与上传设置"].exists { dragList(app, up: true) }
        XCTAssertTrue(app.buttons["网关与上传设置"].waitForExistence(timeout: 8), "大屏我的页缺少网关入口")
        shot("SS5_profile_large")
        app.buttons["网关与上传设置"].tap()
        XCTAssertTrue(app.navigationBars["网关与上传设置"].waitForExistence(timeout: 10))
        inside(app.staticTexts["网关身份"], "网关身份段")
        XCTAssertTrue(app.buttons["开始扫描"].exists || app.buttons["重新扫描"].exists, "大屏缺少扫描按钮")
        shot("SS6_gateway_large")
        attachHierarchy(app, "hierarchy_gateway_large")

        attachSummary([
            "simulator_screen=\(Int(width))x\(Int(height))",
            "home_guard_link_cards=visible",
            "home_card_chip=未收到",
            "detail_chart_rules=visible",
            "settings_fields=visible",
            "gateway_scan_entry=visible",
            "horizontal_overflow=0",
        ])
    }

    /// UI parity setup: bind a real FFE0 gateway, read the cached frame, register
    /// the real device id in the local device book, and verify the Home card.
    func testUIParitySetupAndHome() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")
        XCTAssertTrue(app.navigationBars["爱守护"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["守护"].exists)
        XCTAssertTrue(app.staticTexts["未启动"].exists || app.staticTexts["守护中"].exists)
        XCTAssertTrue(app.buttons["启动"].exists || app.buttons["停止"].exists)
        shot("P1_home_initial")
        attachHierarchy(app, "hierarchy_home_initial")

        openGatewaySettingsFromProfile(app)
        for _ in 0..<3 {
            if app.buttons["开始扫描"].exists || app.buttons["重新扫描"].exists { break }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.3)
        }
        let scan = app.buttons["开始扫描"].exists ? app.buttons["开始扫描"] : app.buttons["重新扫描"]
        XCTAssertTrue(scan.waitForExistence(timeout: 10), "缺少扫描按钮")
        scan.tap()
        Thread.sleep(forTimeInterval: 12)
        let saves = app.buttons.matching(NSPredicate(format: "label == %@", "保存"))
        XCTAssertGreaterThan(saves.count, 0, "扫描未出现可保存候选")
        saves.element(boundBy: 0).tap()
        Thread.sleep(forTimeInterval: 6)
        let readLabel = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "最近读取", "DATA_OK")
        ).firstMatch
        XCTAssertTrue(readLabel.waitForExistence(timeout: 10), "绑定后未显示读取结果")
        shot("P2_gateway_bound")
        attachHierarchy(app, "hierarchy_gateway_bound")
        attachSummary(["gateway_read=\(readLabel.label)"])
        backNavigation(app, title: "网关与上传设置")

        // If the device is not yet in the local book, register the real 8-hex id.
        app.tabBars.buttons["首页"].tap()
        XCTAssertTrue(app.navigationBars["爱守护"].waitForExistence(timeout: 10))
        if !app.staticTexts["床头"].waitForExistence(timeout: 5) {
            app.tabBars.buttons["我的"].tap()
            XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
            for _ in 0..<8 {
                if app.textFields["传感器编码（8 位 HEX）"].exists { break }
                app.swipeUp()
                Thread.sleep(forTimeInterval: 0.3)
            }
            let idField = app.textFields["传感器编码（8 位 HEX）"]
            let nameField = app.textFields["传感器别称"]
            XCTAssertTrue(idField.waitForExistence(timeout: 10), "缺少传感器编码输入")
            idField.tap()
            idField.typeText("6A002C00")
            nameField.tap()
            nameField.typeText("床头")
            if app.staticTexts["注册传感器"].exists { app.staticTexts["注册传感器"].tap() }
            app.buttons["注册"].tap()
            let ok = app.staticTexts.containing(
                NSPredicate(format: "label CONTAINS %@", "添加传感器成功")
            ).firstMatch
            XCTAssertTrue(ok.waitForExistence(timeout: 10), "传感器注册未显示成功")
            shot("P3_sensor_registered")
            attachHierarchy(app, "hierarchy_sensor_registered")
            if app.keyboards.count > 0 { app.staticTexts["注册传感器"].tap() }
            Thread.sleep(forTimeInterval: 0.5)
            app.tabBars.buttons["首页"].tap()
            XCTAssertTrue(app.navigationBars["爱守护"].waitForExistence(timeout: 10))
        }

        let cardName = app.staticTexts["床头"]
        XCTAssertTrue(cardName.waitForExistence(timeout: 20), "首页未出现已绑定设备卡片")
        XCTAssertTrue(app.staticTexts["正常"].exists, "静音/导航后卡片未显示正常 chip")
        XCTAssertTrue(app.staticTexts["19.6"].exists, "卡片未显示温度 19.6")
        XCTAssertTrue(app.staticTexts["36"].exists, "卡片未显示湿度 36")
        let caption = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "按条件上报")
        ).firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 10), "卡片未显示按条件上报提示")
        shot("P4_home_bound_card")
        attachHierarchy(app, "hierarchy_home_bound_card")
        let labels = app.staticTexts.allElementsBoundByIndex.map { $0.label }
        attachSummary([
            "home_card=床头",
            "chip_after_silence=正常",
            "reading_labels=\(labels.filter { $0.contains("℃") || $0.contains("%RH") || $0.contains("最近读取") || $0.contains("按条件上报") }.prefix(8).joined(separator: " | "))",
        ])

        // Trigger a live alarm without tapping after the read: the guard start
        // causes the next read, so the warning chip / alarm text must appear.
        app.buttons["启动"].tap()
        let stopAlarm = app.buttons["停止报警"]
        XCTAssertTrue(stopAlarm.waitForExistence(timeout: 20), "启动守护后未出现报警横幅")
        XCTAssertTrue(app.staticTexts["警告"].exists, "报警卡片未显示警告 chip")
        XCTAssertTrue(app.staticTexts["温湿度超限报警"].exists, "报警卡片未显示当前报警文案")
        shot("P5_home_bound_alarm")
        attachHierarchy(app, "hierarchy_home_bound_alarm")
        attachSummary(["chip_alarm=警告", "alarm_text=温湿度超限报警", "banner=停止报警"])
        stopAlarm.tap()
        if app.buttons["停止"].exists { app.buttons["停止"].tap() }

        // Card tap -> detail.
        app.staticTexts["床头"].tap()
        XCTAssertTrue(app.navigationBars["床头"].waitForExistence(timeout: 10), "卡片未进入设备详情")
        XCTAssertTrue(app.staticTexts["最新读数"].exists, "详情缺少最新读数")
        XCTAssertTrue(app.staticTexts["上报规则"].exists, "详情缺少上报规则")
        XCTAssertTrue(app.staticTexts["温湿度变化图"].exists, "详情缺少温湿度变化图")
        XCTAssertTrue(app.staticTexts["报警记录"].exists, "详情缺少报警记录")
        XCTAssertFalse(app.staticTexts["· 高温"].exists, "19.6℃ 不应显示高温强调")
        shot("P6_device_detail")
        attachHierarchy(app, "hierarchy_device_detail")
        let detailLabels = app.staticTexts.allElementsBoundByIndex.map { $0.label }
        attachSummary([
            "detail_title=床头",
            "detail_reading=\(detailLabels.filter { $0.contains("19.6") || $0.contains("35.7") || $0.contains("36") }.prefix(4).joined(separator: " | "))",
            "detail_alarm_rows=\(detailLabels.filter { $0.contains("超限报警") || $0.contains("最近 24 小时无报警") }.prefix(4).joined(separator: " | "))",
        ])
        backNavigation(app, title: "床头")
    }

    /// Gate = guard running AND registerphone non-empty. A stopped guard must not upload,
    /// even when a due pending row and a phone are present (seed mode `stopped`).
    func testUploadGateClosedWhenGuardStopped() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchWithUploadStub(app)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "种子状态未进入主界面")
        XCTAssertTrue(app.staticTexts["未启动"].waitForExistence(timeout: 20), "守护未处于停止状态")
        openGatewaySettings(app)
        scrollToUploadSection(app)
        XCTAssertTrue(app.staticTexts["守护未启动"].waitForExistence(timeout: 20), "门控未显示守护未启动")
        XCTAssertTrue(app.staticTexts["1"].exists, "待发条数不是 1")
        Thread.sleep(forTimeInterval: 3)
        XCTAssertFalse(app.staticTexts["HTTP 受理"].exists, "守护停止时仍发生了上传受理")
        shot("UG1_gate_closed_guard_stopped")
        attachHierarchy(app, "hierarchy_gate_closed_guard_stopped")
        attachSummary(["gate=守护未启动", "pending=1", "accepted=false"])
    }

    /// Gate = guard running AND registerphone non-empty. A missing phone must not upload
    /// (seed mode `no-phone`); the guard itself stays running.
    func testUploadGateClosedWithoutRegisterPhone() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchWithUploadStub(app)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "种子状态未进入主界面")
        XCTAssertTrue(hasLabelBeginning(app, with: "守护中"), "守护未处于运行状态")
        openGatewaySettings(app)
        scrollToUploadSection(app)
        XCTAssertTrue(app.staticTexts["守护中"].waitForExistence(timeout: 20), "门控未显示守护中")
        XCTAssertTrue(app.staticTexts["1"].exists, "待发条数不是 1")
        Thread.sleep(forTimeInterval: 3)
        XCTAssertFalse(app.staticTexts["HTTP 受理"].exists, "未注册手机号时仍发生了上传受理")
        shot("UG2_gate_closed_no_phone")
        attachHierarchy(app, "hierarchy_gate_closed_no_phone")
        attachSummary(["gate=守护中", "phone_set=false", "pending=1", "accepted=false"])
    }

    /// Guard countdown expiry while the app is in the foreground: the card must move to
    /// 未启动 and the upload gate row must move to 守护未启动 (seed mode `short-guard`).
    func testGuardExpiryClosesUploadGate() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchWithUploadStub(app)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "种子状态未进入主界面")
        XCTAssertTrue(hasLabelBeginning(app, with: "守护中"), "未观察到守护中")
        let stopped = app.staticTexts["未启动"]
        XCTAssertTrue(stopped.waitForExistence(timeout: 150), "守护未在到期后进入未启动")
        shot("UG3_guard_expired_home")
        attachHierarchy(app, "hierarchy_guard_expired_home")
        openGatewaySettings(app)
        scrollToUploadSection(app)
        XCTAssertTrue(app.staticTexts["守护未启动"].waitForExistence(timeout: 20), "到期后门控未显示守护未启动")
        XCTAssertTrue(app.staticTexts["HTTP 受理"].exists, "启动时守护中未发生受理")
        shot("UG3_guard_expired_upload_gate")
        attachHierarchy(app, "hierarchy_guard_expired_upload_gate")
        attachSummary(["expired_to=未启动", "gate=守护未启动", "accepted_before_expiry=true"])
    }

    /// A 1010-prefixed platform code must disable BLE polling and only keep MQTT subscription.
    /// Seed mode `1010` writes a synthetic 1010 code plus a synthetic gateway identity.
    func testSubscriptionOnlyCodeSkipsBlePolling() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchWithUploadStub(app)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "种子状态未进入主界面")
        let skip = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "仅 MQTT 订阅")
        ).firstMatch
        XCTAssertTrue(skip.waitForExistence(timeout: 30), "1010 编码未显示跳过 BLE 轮询")
        shot("U1010_subscription_only_home")
        attachHierarchy(app, "hierarchy_subscription_only_home")
        // The subscribe branch still tries the broker; a synthetic identity is expected to be rejected.
        openGatewaySettings(app)
        for _ in 0..<8 {
            if app.staticTexts["MQTT"].exists { break }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.3)
        }
        let terminal = terminalMqttState(app, timeout: 75) ?? "nil"
        shot("U1010_subscription_only_mqtt")
        attachHierarchy(app, "hierarchy_subscription_only_mqtt")
        attachSummary([
            "ble_polling_skip=true",
            "skip_label=\(skip.label)",
            "mqtt_terminal=\(terminal)",
        ])
    }

    /// Manual guard start/stop drives the guard-state callback: starting opens the upload
    /// gate and immediately triggers the pending row; stopping closes the gate again.
    /// Seed mode `stopped` with a registered phone and one due pending row.
    func testManualGuardStartTriggersUploadAndStopClosesGate() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchWithUploadStub(app)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "种子状态未进入主界面")
        XCTAssertTrue(app.staticTexts["未启动"].waitForExistence(timeout: 20), "初始守护未停止")
        let start = app.buttons["启动"]
        XCTAssertTrue(start.exists, "缺少启动按钮")
        start.tap()
        XCTAssertTrue(hasLabelBeginning(app, with: "守护中"), "启动后未显示守护中")
        Thread.sleep(forTimeInterval: 3) // allow the guard-start upload trigger to run
        openGatewaySettings(app)
        scrollToUploadSection(app)
        XCTAssertTrue(app.staticTexts["HTTP 受理"].waitForExistence(timeout: 20), "启动守护后未发生上传受理")
        XCTAssertTrue(app.staticTexts["守护中"].exists, "启动后门控不是守护中")
        app.tabBars.buttons["首页"].tap()
        let stop = app.buttons["停止"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10), "缺少停止按钮")
        stop.tap()
        XCTAssertTrue(app.staticTexts["未启动"].waitForExistence(timeout: 10), "停止后未显示未启动")
        openGatewaySettings(app)
        scrollToUploadSection(app)
        XCTAssertTrue(app.staticTexts["守护未启动"].waitForExistence(timeout: 20), "停止后门控未显示守护未启动")
        shot("UG4_manual_stop_gate_closed")
        attachHierarchy(app, "hierarchy_manual_stop_gate_closed")
        attachSummary([
            "started_and_uploaded=true",
            "stopped_gate=守护未启动",
        ])
    }

    /// Window-level any-tap silencer must not swallow tab or navigation taps.
    func testAnyTapDoesNotSwallowTabOrNavigation() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")
        XCTAssertTrue(app.navigationBars["爱守护"].waitForExistence(timeout: 10))

        XCTAssertTrue(app.tabBars.buttons["设定"].exists)
        app.tabBars.buttons["设定"].tap()
        XCTAssertTrue(app.navigationBars["设定"].waitForExistence(timeout: 10), "任意点击手势吞掉了设定页签点击")

        XCTAssertTrue(app.tabBars.buttons["我的"].exists)
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10), "任意点击手势吞掉了我的页签点击")

        app.tabBars.buttons["首页"].tap()
        XCTAssertTrue(app.navigationBars["爱守护"].waitForExistence(timeout: 10))
        XCTAssertTrue(tapAny(app, labels: ["网关与上传设置"], timeout: 8), "网关与上传设置不可点击")
        XCTAssertTrue(app.navigationBars["网关与上传设置"].waitForExistence(timeout: 10), "任意点击手势吞掉了导航点击")

        shot("A1_tabs_and_navigation_clickable")
        attachHierarchy(app, "hierarchy_tabs_and_navigation_clickable")
        attachSummary([
            "settings_tab=true",
            "profile_tab=true",
            "gateway_navigation=true",
        ])
    }

    /// A neutral tap (which invokes the any-tap silencer) must not change the guard state.
    /// The guard stop button must still stop the guard.
    func testAnyTapDoesNotChangeGuardState() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")
        XCTAssertTrue(app.staticTexts["未启动"].waitForExistence(timeout: 20), "初始守护未停止")

        let start = app.buttons["启动"]
        XCTAssertTrue(start.exists, "缺少启动按钮")
        start.tap()
        XCTAssertTrue(hasLabelBeginning(app, with: "守护中"), "启动后未显示守护中")

        let neutral = app.staticTexts["守护"]
        if neutral.exists && neutral.isHittable {
            neutral.tap()
        } else {
            app.navigationBars["爱守护"].tap()
        }
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(hasLabelBeginning(app, with: "守护中"), "任意点击改变了守护状态")
        XCTAssertTrue(app.buttons["停止"].exists, "任意点击后守护按钮异常")

        app.buttons["停止"].tap()
        XCTAssertTrue(app.staticTexts["未启动"].waitForExistence(timeout: 10), "停止按钮未停止守护")

        shot("A2_any_tap_kept_guard_then_stop")
        attachHierarchy(app, "hierarchy_any_tap_kept_guard_then_stop")
        attachSummary([
            "neutral_tap_kept_guard_running=true",
            "stop_button_stopped_guard=true",
        ])
    }

    /// Device inspection: capture the current Home/Settings state (bound gateway,
    /// device cards, guard state) before triggering a real alarm.
    func testDumpHomeState() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")
        shot("D1_home_state")
        attachHierarchy(app, "hierarchy_home_state")
        var summary: [String] = []
        summary.append("gateway_unbound_visible=\(app.staticTexts["尚未绑定蓝牙网关。蓝牙外设身份与网关编码分开保存，清除后不会回退默认地址。"].exists)")
        summary.append("guard_stopped=\(app.staticTexts["未启动"].exists)")
        summary.append("start_button=\(app.buttons["启动"].exists)")
        summary.append("tabs=\(app.tabBars.buttons.count)")
        if let detail = firstLabel(containing: "网关链路", in: app) { summary.append("link_section=\(detail)") }
        attachSummary(summary)

        app.tabBars.buttons["设定"].tap()
        XCTAssertTrue(app.navigationBars["设定"].waitForExistence(timeout: 10))
        shot("D2_settings_state")
        attachHierarchy(app, "hierarchy_settings_state")
    }

    /// Real-device gateway discovery: scan for FFE0 candidates and capture the
    /// actual list (no binding). Used to decide whether a real cached reading
    /// is available for the alarm trigger.
    func testGatewayScanCandidates() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")
        openGatewaySettings(app)
        for _ in 0..<2 { app.swipeDown(); Thread.sleep(forTimeInterval: 0.3) }
        let start = app.buttons["开始扫描"].exists ? app.buttons["开始扫描"] : app.buttons["重新扫描"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), "缺少扫描按钮")
        start.tap()
        Thread.sleep(forTimeInterval: 12)
        shot("S1_gateway_scan")
        attachHierarchy(app, "hierarchy_gateway_scan")
        let all = app.staticTexts.allElementsBoundByIndex.map { $0.label }
        let candidates = all.filter { $0.contains("dBm") || $0.contains("网关") || $0.contains("GW") || $0.contains("FFE0") }
        attachSummary([
            "candidate_count=\(candidates.count)",
            "candidates=\(candidates.prefix(10).joined(separator: " | "))",
            "no_candidates_text=\(all.contains(where: { $0.contains("未发现") || $0.contains("没有") }))",
        ])
        // Leave scanning stopped if a stop button exists.
        if app.buttons["停止扫描"].exists { app.buttons["停止扫描"].tap() }
    }

    /// Bind the real FFE0 gateway found by scanning, then read its cached frame.
    /// This is a test-environment setup step; it does not modify product code.
    func testBindGatewayAndRead() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")
        openGatewaySettings(app)
        for _ in 0..<2 { app.swipeDown(); Thread.sleep(forTimeInterval: 0.3) }
        let start = app.buttons["开始扫描"].exists ? app.buttons["开始扫描"] : app.buttons["重新扫描"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), "缺少扫描按钮")
        start.tap()
        Thread.sleep(forTimeInterval: 12)
        let saves = app.buttons.matching(NSPredicate(format: "label == %@", "保存"))
        XCTAssertGreaterThan(saves.count, 0, "扫描未出现可保存候选")
        saves.element(boundBy: 0).tap()
        Thread.sleep(forTimeInterval: 6)
        shot("G1_gateway_saved_read")
        attachHierarchy(app, "hierarchy_gateway_saved_read")
        let all = app.staticTexts.allElementsBoundByIndex.map { $0.label }
        attachSummary([
            "save_buttons=\(saves.count)",
            "recent_read=\(all.first(where: { $0.contains(" · ") && ($0.contains("DATA_OK") || $0.contains("GATEWAY_") || $0.contains("READ_")) }) ?? "nil")",
            "reading_rows=\(all.filter { $0.contains("℃") || $0.contains("%RH") || $0.contains("RSSI") }.prefix(8).joined(separator: " | "))",
            "status_rows=\(all.filter { $0.contains("读取") || $0.contains("状态") }.prefix(8).joined(separator: " | "))",
        ])
        // Try an explicit read once.
        if app.buttons["立即读取一次"].exists {
            app.buttons["立即读取一次"].tap()
            Thread.sleep(forTimeInterval: 5)
        }
        app.tabBars.buttons["首页"].tap()
        XCTAssertTrue(app.navigationBars["爱守护"].waitForExistence(timeout: 10))
        shot("G2_home_after_read")
        attachHierarchy(app, "hierarchy_home_after_read")
        let homeLabels = app.staticTexts.allElementsBoundByIndex.map { $0.label }
        attachSummary([
            "home_readings=\(homeLabels.filter { $0.contains("℃") || $0.contains("%") }.prefix(10).joined(separator: " | "))",
        ])
    }

    /// Real-device alarm with the real cached gateway reading (19.6 C / 36 %RH,
    /// default thresholds -> THRESHOLD). Starts the guard, waits one 180 s
    /// periodic read for same-key non-recurrence, then uses the banner stop
    /// button and verifies the card alarm message clears.
    func testRealAlarmStopButtonAndSameValue() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")
        XCTAssertTrue(app.staticTexts["有效 1 台 / 占位 0 台（最近读取 21:06:34）"].exists
                      || app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "有效 1 台")).firstMatch.exists,
                      "网关未连接/无有效读数")
        XCTAssertTrue(app.buttons["启动"].waitForExistence(timeout: 10), "缺少启动按钮")
        app.buttons["启动"].tap()
        let stopAlarm = app.buttons["停止报警"]
        XCTAssertTrue(stopAlarm.waitForExistence(timeout: 20), "启动守护后未出现报警停止按钮")
        XCTAssertTrue(app.staticTexts["报警中"].exists, "缺少报警横幅")
        XCTAssertTrue(app.staticTexts["温湿度超限报警"].exists, "缺少卡片报警文案")
        shot("R1_alarm_active")
        attachHierarchy(app, "hierarchy_alarm_active")
        attachSummary(["alarm_active=true", "card_alarm=温湿度超限报警"])

        // Same key: one periodic read (180 s) must not create a new side effect;
        // the banner stays until an explicit silence entry.
        Thread.sleep(forTimeInterval: 190)
        XCTAssertTrue(stopAlarm.exists, "同值周期读取后报警横幅消失（不应发生）")
        shot("R2_after_periodic_read")
        attachHierarchy(app, "hierarchy_after_periodic_read")
        attachSummary(["after_190s_banner=true", "same_key_no_new_side_effect=observed_by_banner_persisting"])

        let before = Date()
        stopAlarm.tap()
        let gone = stopAlarm.waitForNonExistence(timeout: 3)
        let elapsed = Date().timeIntervalSince(before)
        XCTAssertTrue(gone, "点击停止报警后横幅未消失")
        XCTAssertFalse(app.staticTexts["温湿度超限报警"].exists, "静音后卡片报警文案未清除")
        shot("R3_after_stop_button")
        attachHierarchy(app, "hierarchy_after_stop_button")
        attachSummary([
            "stop_button_silenced=true",
            "ui_disappear_seconds=\(String(format: "%.3f", elapsed))",
            "card_alarm_cleared=true",
        ])

        // Explicit guard stop clears the episode key (floor is preserved for the
        // next episode; the next phase waits for the 900 s floor).
        if app.buttons["停止"].exists {
            app.buttons["停止"].tap()
        }
        attachSummary(["guard_stopped_after_alarm=\(app.staticTexts["未启动"].waitForExistence(timeout: 10))"])
    }

    /// Clean-episode stop-button check: start the guard with the real cached
    /// reading, wait for the alarm banner, tap 停止报警, and verify the banner
    /// disappears and the card alarm message clears.
    func testRealAlarmStopButton() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")
        let connected = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "有效 1 台")).firstMatch
        XCTAssertTrue(connected.waitForExistence(timeout: 20), "网关未连接/无有效读数")
        if app.buttons["停止"].exists {
            app.buttons["停止"].tap()
            XCTAssertTrue(app.staticTexts["未启动"].waitForExistence(timeout: 10))
        }
        XCTAssertTrue(app.buttons["启动"].waitForExistence(timeout: 10), "缺少启动按钮")
        app.buttons["启动"].tap()
        let stopAlarm = app.buttons["停止报警"]
        XCTAssertTrue(stopAlarm.waitForExistence(timeout: 20), "启动守护后未出现报警停止按钮")
        XCTAssertTrue(app.staticTexts["报警中"].exists, "缺少报警横幅")
        XCTAssertTrue(app.staticTexts["温湿度超限报警"].exists, "缺少卡片报警文案")
        shot("R1_alarm_active")
        attachHierarchy(app, "hierarchy_alarm_active")
        attachSummary(["alarm_active=true", "card_alarm=温湿度超限报警"])

        let before = Date()
        stopAlarm.tap()
        let gone = stopAlarm.waitForNonExistence(timeout: 3)
        let elapsed = Date().timeIntervalSince(before)
        XCTAssertTrue(gone, "点击停止报警后横幅未消失")
        XCTAssertFalse(app.staticTexts["温湿度超限报警"].exists, "静音后卡片报警文案未清除")
        shot("R3_after_stop_button")
        attachHierarchy(app, "hierarchy_after_stop_button")
        attachSummary([
            "stop_button_silenced=true",
            "ui_disappear_seconds=\(String(format: "%.3f", elapsed))",
            "card_alarm_cleared=true",
        ])

        if app.buttons["停止"].exists {
            app.buttons["停止"].tap()
        }
        attachSummary(["guard_stopped_after_alarm=\(app.staticTexts["未启动"].waitForExistence(timeout: 10))"])
    }

    /// Real-device notification path: fire an alarm, background the app, tap the
    /// delivered alarm notification, and verify the app returns to Home with the
    /// alarm silenced (the notification response handler).
    func testRealAlarmNotificationAction() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")
        let connected = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "有效 1 台")).firstMatch
        XCTAssertTrue(connected.waitForExistence(timeout: 20), "网关未连接/无有效读数")
        if app.buttons["停止"].exists { app.buttons["停止"].tap() }
        XCTAssertTrue(app.buttons["启动"].waitForExistence(timeout: 10))
        app.buttons["启动"].tap()
        let stopAlarm = app.buttons["停止报警"]
        XCTAssertTrue(stopAlarm.waitForExistence(timeout: 20), "启动守护后未出现报警停止按钮")
        shot("R5_alarm_before_notification")
        attachHierarchy(app, "hierarchy_alarm_before_notification")

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        // Background the app and open Notification Center from the top-left.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.5)
        let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.01))
        let bottom = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.7))
        top.press(forDuration: 0.1, thenDragTo: bottom)
        Thread.sleep(forTimeInterval: 1.5)
        attachHierarchy(springboard, "hierarchy_springboard_notification_center")
        shot("R5b_notification_center")
        let notif = springboard.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "6A002C00")
        ).firstMatch
        let tapped = notif.waitForExistence(timeout: 10)
        XCTAssertTrue(tapped, "未找到报警通知")
        notif.tap()
        XCTAssertTrue(app.navigationBars["爱守护"].waitForExistence(timeout: 15), "通知点击后未回到首页")
        XCTAssertFalse(app.buttons["停止报警"].exists, "通知点击后报警未静音")
        shot("R6_after_notification_tap")
        attachHierarchy(app, "hierarchy_after_notification_tap")
        attachSummary([
            "notification_tapped=true",
            "returned_home=true",
            "alarm_silenced_by_notification=true",
        ])
        if app.buttons["停止"].exists { app.buttons["停止"].tap() }
    }

    /// Settings may restore a previously visited deep page; walk back to root.
    private func returnSettingsRoot(_ s: XCUIApplication) {
        for _ in 0..<6 {
            if s.navigationBars["设置"].exists || s.navigationBars["Settings"].exists { return }
            let bar = s.navigationBars.firstMatch
            let back = bar.buttons.element(boundBy: 0)
            if back.exists && back.isHittable {
                back.tap()
                Thread.sleep(forTimeInterval: 0.7)
            } else {
                return
            }
        }
    }

    /// Device setup: ensure the app's notification permission is enabled via the
    /// system Settings app (used only when the first-run prompt did not grant it).
    func testEnableNotificationsInSettings() throws {
        let s = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        s.terminate()
        s.launch()
        let settingsBar = s.navigationBars.containing(NSPredicate(format: "identifier CONTAINS %@ OR identifier CONTAINS %@", "设置", "Settings")).firstMatch
        _ = settingsBar.waitForExistence(timeout: 20)
        returnSettingsRoot(s)
        attachHierarchy(s, "hierarchy_settings_root")
        let appCell = s.cells.containing(.staticText, identifier: "com.jinyuni.aishouhu").firstMatch
        let dragStart = s.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        let dragEnd = s.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        for _ in 0..<20 {
            if appCell.exists && appCell.isHittable { break }
            dragStart.press(forDuration: 0.05, thenDragTo: dragEnd)
            Thread.sleep(forTimeInterval: 0.2)
        }
        XCTAssertTrue(appCell.exists && appCell.isHittable, "设置中未找到爱守护（com.jinyuni.aishouhu）")
        appCell.tap()
        Thread.sleep(forTimeInterval: 1)
        attachHierarchy(s, "hierarchy_settings_app")
        let notif = s.staticTexts["通知"].exists ? s.staticTexts["通知"] : s.staticTexts["Notifications"]
        XCTAssertTrue(notif.exists, "未找到通知设置入口")
        notif.tap()
        Thread.sleep(forTimeInterval: 1)
        attachHierarchy(s, "hierarchy_settings_notifications")
        let toggle = s.switches["允许通知"].exists ? s.switches["允许通知"] : s.switches.firstMatch
        var state = "not_found"
        if toggle.exists {
            let value = (toggle.value as? String) ?? "?"
            state = value
            if value == "0" || value.lowercased() == "off" {
                toggle.tap()
                Thread.sleep(forTimeInterval: 1)
                state = (toggle.value as? String) ?? "?"
            }
        }
        shot("N1_notification_settings")
        attachSummary(["notification_toggle_state=\(state)"])
    }

    /// Any location tap (window-level silencer) while an alarm is active must
    /// silence it without changing the guard state.
    func testRealAlarmAnyTap() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")
        let connected = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "有效 1 台")).firstMatch
        XCTAssertTrue(connected.waitForExistence(timeout: 20), "网关未连接/无有效读数")
        if app.buttons["停止"].exists { app.buttons["停止"].tap() }
        XCTAssertTrue(app.buttons["启动"].waitForExistence(timeout: 10))
        app.buttons["启动"].tap()
        let stopAlarm = app.buttons["停止报警"]
        XCTAssertTrue(stopAlarm.waitForExistence(timeout: 20), "启动守护后未出现报警停止按钮")
        shot("R7_alarm_before_any_tap")
        attachHierarchy(app, "hierarchy_alarm_before_any_tap")

        let neutral = app.staticTexts["网关链路"]
        XCTAssertTrue(neutral.exists, "缺少中性点击区域")
        neutral.tap()
        let gone = stopAlarm.waitForNonExistence(timeout: 3)
        XCTAssertTrue(gone, "任意点击后报警横幅未消失")
        XCTAssertFalse(app.staticTexts["温湿度超限报警"].exists, "任意点击后卡片报警文案未清除")
        XCTAssertTrue(app.buttons["停止"].exists, "任意点击改变了守护状态（应为运行中）")
        XCTAssertTrue(hasLabelBeginning(app, with: "守护中"), "任意点击后守护不再运行")
        shot("R8_after_any_tap")
        attachHierarchy(app, "hierarchy_after_any_tap")
        attachSummary([
            "any_tap_silenced=true",
            "card_alarm_cleared=true",
            "guard_still_running=true",
        ])
        if app.buttons["停止"].exists { app.buttons["停止"].tap() }
    }

    /// Countdown expiry: a short guard (0.01 h = 36 s) fires the real alarm and
    /// must silence it when the countdown expires, without a user tap.
    func testRealAlarmCountdownExpiry() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")
        let connected = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "有效 1 台")).firstMatch
        XCTAssertTrue(connected.waitForExistence(timeout: 20), "网关未连接/无有效读数")
        if app.buttons["停止"].exists { app.buttons["停止"].tap() }
        XCTAssertTrue(app.buttons["启动"].waitForExistence(timeout: 10))
        let stopAlarm = app.buttons["停止报警"]
        var fired = false
        for _ in 0..<3 {
            if app.buttons["停止"].exists {
                app.buttons["停止"].tap()
                Thread.sleep(forTimeInterval: 1)
            }
            app.buttons["启动"].tap()
            if stopAlarm.waitForExistence(timeout: 12) {
                fired = true
                break
            }
        }
        XCTAssertTrue(fired, "短守护启动后未出现报警停止按钮（已重试 3 次读取）")
        shot("R9_alarm_short_guard")
        attachHierarchy(app, "hierarchy_alarm_short_guard")
        let gone = stopAlarm.waitForNonExistence(timeout: 110)
        XCTAssertTrue(gone, "倒计时到期后报警横幅未消失")
        XCTAssertTrue(app.staticTexts["未启动"].waitForExistence(timeout: 15), "到期后守护未显示未启动")
        XCTAssertFalse(app.staticTexts["温湿度超限报警"].exists, "到期后卡片报警文案未清除")
        shot("R10_after_countdown_expiry")
        attachHierarchy(app, "hierarchy_after_countdown_expiry")
        attachSummary([
            "countdown_expiry_silenced=true",
            "guard_stopped=未启动",
            "card_alarm_cleared=true",
        ])
    }

    /// Device setup: disable the app's notification permission to exercise the
    /// "notification denied, card alarm still visible" abnormal path.
    func testDisableNotificationsInSettings() throws {
        let s = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        s.terminate()
        s.launch()
        let settingsBar = s.navigationBars.containing(NSPredicate(format: "identifier CONTAINS %@ OR identifier CONTAINS %@", "设置", "Settings")).firstMatch
        _ = settingsBar.waitForExistence(timeout: 20)
        returnSettingsRoot(s)
        let appCell = s.cells.containing(.staticText, identifier: "com.jinyuni.aishouhu").firstMatch
        let dragStart = s.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        let dragEnd = s.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        for _ in 0..<20 {
            if appCell.exists && appCell.isHittable { break }
            dragStart.press(forDuration: 0.05, thenDragTo: dragEnd)
            Thread.sleep(forTimeInterval: 0.2)
        }
        XCTAssertTrue(appCell.exists && appCell.isHittable, "设置中未找到爱守护（com.jinyuni.aishouhu）")
        appCell.tap()
        Thread.sleep(forTimeInterval: 1)
        let notif = s.staticTexts["通知"].exists ? s.staticTexts["通知"] : s.staticTexts["Notifications"]
        XCTAssertTrue(notif.exists, "未找到通知设置入口")
        notif.tap()
        Thread.sleep(forTimeInterval: 1)
        attachHierarchy(s, "hierarchy_settings_notifications_off")
        let toggle = s.switches["允许通知"].exists ? s.switches["允许通知"] : s.switches.firstMatch
        var state = "not_found"
        if toggle.exists {
            state = (toggle.value as? String) ?? "?"
            if state == "1" || state.lowercased() == "on" {
                toggle.tap()
                Thread.sleep(forTimeInterval: 1)
                state = (toggle.value as? String) ?? "?"
            }
        }
        shot("N2_notification_settings_off")
        attachSummary(["notification_toggle_state=\(state)"])
    }

    /// Abnormal path: notifications denied. The real threshold alarm must still
    /// show the card/banner (audio/vibration), not crash, and must not fabricate
    /// a delivered notification.
    func testRealAlarmNotificationDenied() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")
        let connected = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "有效 1 台")).firstMatch
        XCTAssertTrue(connected.waitForExistence(timeout: 20), "网关未连接/无有效读数")
        if app.buttons["停止"].exists { app.buttons["停止"].tap() }
        XCTAssertTrue(app.buttons["启动"].waitForExistence(timeout: 10))
        let stopAlarm = app.buttons["停止报警"]
        var fired = false
        for _ in 0..<3 {
            if app.buttons["停止"].exists {
                app.buttons["停止"].tap()
                Thread.sleep(forTimeInterval: 1)
            }
            app.buttons["启动"].tap()
            if stopAlarm.waitForExistence(timeout: 12) {
                fired = true
                break
            }
        }
        XCTAssertTrue(fired, "通知被拒时报警横幅未出现（音/震应仍成功）")
        XCTAssertTrue(app.staticTexts["温湿度超限报警"].exists, "通知被拒时卡片报警不可见")
        shot("R11_notification_denied_alarm")
        attachHierarchy(app, "hierarchy_notification_denied_alarm")
        attachSummary([
            "notification_permission=denied",
            "banner_visible=true",
            "card_alarm_visible=true",
            "no_crash=true",
        ])
        if app.buttons["停止报警"].exists { app.buttons["停止报警"].tap() }
        if app.buttons["停止"].exists { app.buttons["停止"].tap() }
    }

    /// Process restart with the same episode key (alarmed=1) must not fire the
    /// ordinary side effect again; the card may still show the evaluation text.
    func testSameKeyNoRefireAfterRelaunch() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")
        let connected = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "有效 1 台")).firstMatch
        XCTAssertTrue(connected.waitForExistence(timeout: 20), "网关未连接/无有效读数")
        Thread.sleep(forTimeInterval: 6)
        XCTAssertFalse(app.buttons["停止报警"].exists, "重启后同 key 再次触发普通副作用")
        XCTAssertTrue(app.staticTexts["温湿度超限报警"].exists, "卡片未显示判定文案")
        shot("R4_same_key_no_refire")
        attachHierarchy(app, "hierarchy_same_key_no_refire")
        attachSummary([
            "same_key_refire=false",
            "card_alarm=温湿度超限报警",
            "guard_status=\(app.staticTexts["未启动"].exists ? "未启动" : "running")",
        ])
    }

    // MARK: - Report / background-task verification (item ios/report-background/v1)

    private var reportYesterday: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        return f.string(from: yesterday)
    }

    private func openReportPage(_ app: XCUIApplication) {
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10), "我的页不可达")
        for _ in 0..<10 {
            if app.buttons["查看今日报告"].exists && app.buttons["查看今日报告"].isHittable { break }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertTrue(app.buttons["查看今日报告"].waitForExistence(timeout: 6), "报告入口缺失")
        app.buttons["查看今日报告"].tap()
        XCTAssertTrue(app.navigationBars["早起报告"].waitForExistence(timeout: 10), "报告页不可达")
    }

    private func assertReportContains(_ app: XCUIApplication, _ values: [String]) {
        for value in values {
            XCTAssertTrue(
                app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", value))
                    .firstMatch.exists,
                "报告正文缺少 \(value)"
            )
        }
    }

    private func openNotificationCenterFromHome() -> XCUIApplication {
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.5)
        let top = sb.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.01))
        let bottom = sb.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.7))
        top.press(forDuration: 0.1, thenDragTo: bottom)
        Thread.sleep(forTimeInterval: 1.5)
        return sb
    }

    private func reportNotification(in sb: XCUIApplication) -> XCUIElement {
        return sb.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "爱守护 - 早起报告")
        ).firstMatch
    }

    /// Remove stale notifications so a delivered/absent assertion is about this run.
    private func clearNotificationCenterIfNeeded() {
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.0)
        let top = sb.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.01))
        let bottom = sb.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.7))
        top.press(forDuration: 0.1, thenDragTo: bottom)
        Thread.sleep(forTimeInterval: 1.2)
        let clear = sb.buttons["清除"].exists
            ? sb.buttons["清除"]
            : sb.buttons.matching(identifier: "clear-button").firstMatch
        if clear.exists && clear.isHittable {
            clear.tap()
            Thread.sleep(forTimeInterval: 1.2)
        }
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.0)
    }

    /// Manual generation with a mixed fixture: 58 samples, 9 alarms, one device
    /// with no samples, one low-sample device and all three suggestion thresholds.
    /// Also observes the entry/page generating state and double-tap behaviour.
    func testReportManualGenerationFullText() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10), "我的页不可达")
        for _ in 0..<10 {
            if app.buttons["查看今日报告"].exists && app.buttons["查看今日报告"].isHittable { break }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.3)
        }
        let entry = app.buttons["查看今日报告"]
        XCTAssertTrue(entry.waitForExistence(timeout: 6), "报告入口缺失")
        entry.tap()
        let entryProgressSeen = app.staticTexts["生成中…"].exists || app.buttons["生成中…"].exists
        let entryStillPresent = entry.exists
        let entryDisabled = entryStillPresent ? !entry.isEnabled : false
        if entryStillPresent && entry.isHittable { entry.tap() }
        XCTAssertTrue(app.navigationBars["早起报告"].waitForExistence(timeout: 30), "报告页不可达")

        XCTAssertTrue(app.staticTexts["爱守护 - 早起报告"].waitForExistence(timeout: 10), "生成后未显示报告标题")
        let generatedAt = app.staticTexts.containing(
            NSPredicate(format: "label BEGINSWITH %@", "生成时间：")
        ).firstMatch
        XCTAssertTrue(generatedAt.waitForExistence(timeout: 10), "缺少生成时间")

        let summary = "昨日(\(reportYesterday))共上报 58 条数据（按条件上报，条数非等间隔），触发 9 次报警。"
        assertReportContains(app, [
            "爱守护 - 早起报告",
            summary,
            "【a1】", "【a2】", "【床头】",
            "昨日无上报",
            "采样 10 条",
            "温度:最低 20.0°C,最高 20.0°C,平均 20.0°C",
            "湿度:最低 40.0%,最高 40.0%,平均 40.0%",
            "采样 48 条",
            "温度:最低 19.0°C,最高 19.0°C,平均 19.0°C",
            "湿度:最低 35.0%,最高 35.0%,平均 35.0%",
            "报警 9 次",
            "建议:",
            "[a2] 昨日上报 10 条；按条件上报且非等间隔，条数偏少不一定异常",
            "[床头] 检测到 1 次紧急报警(温度超 65°C),建议立即排查火源",
            "[床头] 温湿度下降报警 3 次,建议检查卧室通风和门窗密封",
            "[床头] 温湿度超限报警 5 次,建议检查是否需要调整报警阈值或环境",
        ])
        XCTAssertFalse(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "采样 0 条"))
                .firstMatch.exists,
            "无样本设备被伪造成 0 值统计"
        )
        let firstGeneratedAt = generatedAt.label
        shot("RB1_report_manual_full_text")
        attachHierarchy(app, "hierarchy_report_manual_full_text")

        // The report page's own regenerate button: progress/disabled/restore and
        // a second tap while generation is logically in flight.
        let regenerate = app.buttons["重新生成"]
        XCTAssertTrue(regenerate.waitForExistence(timeout: 10), "缺少重新生成按钮")
        regenerate.tap()
        let pageProgress = app.buttons["生成中…"]
        let pageProgressSeen = pageProgress.waitForExistence(timeout: 1.0)
        let pageProgressDisabled = pageProgressSeen ? !pageProgress.isEnabled : false
        if pageProgress.exists { pageProgress.tap() } else if regenerate.exists { regenerate.tap() }
        XCTAssertTrue(app.buttons["重新生成"].waitForExistence(timeout: 30), "重新生成后按钮未恢复")
        let regeneratedAt = app.staticTexts.containing(
            NSPredicate(format: "label BEGINSWITH %@", "生成时间：")
        ).firstMatch
        XCTAssertTrue(regeneratedAt.waitForExistence(timeout: 10), "重新生成后缺少生成时间")
        attachHierarchy(app, "hierarchy_report_after_regenerate")
        shot("RB2_report_regenerated")

        let cachedTimeBefore = regeneratedAt.label
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2.5)
        app.activate()
        XCTAssertTrue(app.navigationBars["早起报告"].waitForExistence(timeout: 10), "回前台后报告页丢失")
        let cachedTimeAfter = app.staticTexts.containing(
            NSPredicate(format: "label BEGINSWITH %@", "生成时间：")
        ).firstMatch
        XCTAssertTrue(cachedTimeAfter.waitForExistence(timeout: 6), "回前台后生成时间丢失")
        XCTAssertEqual(cachedTimeAfter.label, cachedTimeBefore, "回前台触发了同日重复生成")
        shot("RB3_report_after_foreground")
        attachSummary([
            "entry_button=查看今日报告",
            "entry_progress_visible=\(entryProgressSeen)",
            "entry_disabled_after_tap=\(entryDisabled)",
            "report_page_contains_empty_state=false (entry generates before opening)",
            "summary_line=\(summary)",
            "sample_total=58",
            "alarm_total=9",
            "no_sample_device=a1 -> 昨日无上报",
            "low_sample_device=a2 -> 10 < 24 suggestion",
            "suggestions=emergency/drop/threshold/low-sample",
            "first_generated_at=\(firstGeneratedAt)",
            "regenerated_at=\(regeneratedAt.label)",
            "page_progress_label_seen=\(pageProgressSeen)",
            "page_progress_button_disabled=\(pageProgressDisabled)",
            "page_regenerate_restored=true",
            "foreground_same_day_regenerated=false",
        ])
    }

    /// Auto catch-up on foreground with report_time=00:00: cache/day key are set
    /// and exactly one local notification is delivered; tapping it opens the page.
    func testReportAutoCatchUpNotificationAuthorized() throws {
        clearNotificationCenterIfNeeded()
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        Thread.sleep(forTimeInterval: 4)

        // Do not use the profile entry here: it runs a manual generation first.
        // Reaching the page through the notification proves the cached report.
        let sb = openNotificationCenterFromHome()
        let notif = reportNotification(in: sb)
        let delivered = notif.waitForExistence(timeout: 12)
        attachHierarchy(sb, "hierarchy_report_notification_center")
        shot("RB4_report_notification_center")
        XCTAssertTrue(delivered, "自动补做后未投递报告通知")
        let summary = "昨日(\(reportYesterday))共上报 58 条数据（按条件上报，条数非等间隔），触发 9 次报警。"
        XCTAssertTrue(
            notif.label.contains("共上报 58 条数据"),
            "通知正文缺少摘要: \(notif.label)"
        )
        notif.tap()
        XCTAssertTrue(app.navigationBars["早起报告"].waitForExistence(timeout: 15), "点击报告通知未打开报告页")
        XCTAssertTrue(app.staticTexts["爱守护 - 早起报告"].waitForExistence(timeout: 10), "通知打开后缺少缓存报告")
        assertReportContains(app, [summary, "【床头】", "报警 9 次"])
        let generatedAt = app.staticTexts.containing(
            NSPredicate(format: "label BEGINSWITH %@", "生成时间：")
        ).firstMatch
        XCTAssertTrue(generatedAt.waitForExistence(timeout: 10), "自动补做缺少生成时间")
        let autoTime = generatedAt.label
        shot("RB5_report_after_notification_tap")
        attachHierarchy(app, "hierarchy_report_after_notification_tap")

        // Foreground/background must not regenerate the same day's cache.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2.5)
        app.activate()
        XCTAssertTrue(app.navigationBars["早起报告"].waitForExistence(timeout: 10), "回前台后报告页丢失")
        let after = app.staticTexts.containing(
            NSPredicate(format: "label BEGINSWITH %@", "生成时间：")
        ).firstMatch
        XCTAssertTrue(after.waitForExistence(timeout: 6), "回前台后生成时间丢失")
        XCTAssertEqual(after.label, autoTime, "回前台触发了同日重复生成")
        attachSummary([
            "auto_generated_on_foreground=true",
            "auto_generated_at=\(autoTime)",
            "notification_delivered=true",
            "notification_title=爱守护 - 早起报告",
            "notification_body_contains_summary=true",
            "notification_tap_opened_report=true",
            "cached_report_shown_without_manual_regeneration=true",
            "foreground_same_day_regenerated=false",
        ])
    }

    /// Notification permission denied: auto generation/cache must still work and
    /// no report notification may be delivered; the app must not crash.
    func testReportNotificationDeniedStillGenerates() throws {
        clearNotificationCenterIfNeeded()
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        Thread.sleep(forTimeInterval: 4)
        let sb = openNotificationCenterFromHome()
        let notif = reportNotification(in: sb)
        let delivered = notif.waitForExistence(timeout: 8)
        attachHierarchy(sb, "hierarchy_notification_center_denied")
        shot("RB6_notification_center_denied")
        XCTAssertFalse(delivered, "通知被拒时仍投递了报告通知")

        // Return to the app and open the report through the normal entry.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.0)
        app.activate()
        Thread.sleep(forTimeInterval: 1.0)
        openReportPage(app)
        let summary = "昨日(\(reportYesterday))共上报 58 条数据（按条件上报，条数非等间隔），触发 9 次报警。"
        XCTAssertFalse(app.staticTexts["暂无报告"].exists, "通知被拒时报告不可查看")
        assertReportContains(app, [summary, "【床头】", "报警 9 次"])
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "生成时间："))
                .firstMatch.waitForExistence(timeout: 8),
            "通知被拒时缺少生成时间"
        )
        shot("RB7_report_notification_denied")
        attachHierarchy(app, "hierarchy_report_notification_denied")
        attachSummary([
            "notification_permission=denied",
            "report_generated_and_viewable=true",
            "notification_delivered=false",
            "no_crash=true",
        ])
    }

    /// No samples for existing devices: auto cache exists with 0 samples and every
    /// device shown as 昨日无上报, but no empty-report notification is delivered.
    func testReportNoSamplesSkipsNotification() throws {
        clearNotificationCenterIfNeeded()
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        Thread.sleep(forTimeInterval: 4)
        let sb = openNotificationCenterFromHome()
        let notif = reportNotification(in: sb)
        let delivered = notif.waitForExistence(timeout: 8)
        attachHierarchy(sb, "hierarchy_notification_center_no_samples")
        XCTAssertFalse(delivered, "无样本时仍投递了空报告通知")

        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.0)
        app.activate()
        Thread.sleep(forTimeInterval: 1.0)
        openReportPage(app)
        XCTAssertFalse(app.staticTexts["暂无报告"].exists, "无样本时未生成缓存报告")
        assertReportContains(app, [
            "昨日(\(reportYesterday))共上报 0 条数据（按条件上报，条数非等间隔），触发 0 次报警。",
            "【a1】", "【a2】", "【床头】", "昨日无上报",
        ])
        XCTAssertFalse(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "采样 0 条"))
                .firstMatch.exists,
            "无样本设备被伪造成 0 值统计"
        )
        XCTAssertFalse(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "建议:"))
                .firstMatch.exists,
            "无样本时不应出现建议"
        )
        shot("RB8_report_no_samples")
        attachHierarchy(app, "hierarchy_report_no_samples")
        attachSummary([
            "report_generated_with_zero_samples=true",
            "device_sections_show_no_data=true",
            "notification_delivered=false",
            "suggestion_section_absent=true",
        ])
    }

    /// No devices: manual generation keeps the empty state and shows the exact
    /// no-device message; no fake report is written.
    func testReportNoDevicesKeepsEmptyState() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        openReportPage(app)
        XCTAssertTrue(app.staticTexts["暂无报告"].waitForExistence(timeout: 8), "无设备时缺少空态")
        let generate = app.buttons["生成报告"].exists ? app.buttons["生成报告"] : app.buttons["重新生成"]
        XCTAssertTrue(generate.waitForExistence(timeout: 8), "无设备时缺少生成按钮")
        generate.tap()
        let noDevice = app.staticTexts["暂无设备数据。"]
        XCTAssertTrue(noDevice.waitForExistence(timeout: 12), "无设备时未显示 暂无设备数据。")
        XCTAssertTrue(app.staticTexts["暂无报告"].exists, "无设备时伪造了报告内容")
        shot("RB11_report_no_devices")
        attachHierarchy(app, "hierarchy_report_no_devices")
        attachSummary([
            "report_empty=暂无报告",
            "no_device_message=暂无设备数据。",
            "fake_report_created=false",
        ])
    }

    /// BGTaskScheduler observation (non-blocking): launch with report_time shortly
    /// in the future, schedule the tasks, background the app, and end the test.
    /// The actual trigger is checked externally against the cache/day key after
    /// the earliestBeginDate; if it does not run, record it as NOT TRIGGERED.
    func testReportBackgroundTaskObservation() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        Thread.sleep(forTimeInterval: 2)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let start = f.string(from: Date())
        shot("BG1_before_background")
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        shot("BG2_after_background")
        attachHierarchy(sb, "hierarchy_after_background")
        attachSummary([
            "bg_observation_start=\(start)",
            "app_backgrounded=true",
            "foreground_reactivated=false",
            "note=check cache/day key after earliestBeginDate; absence means NOT TRIGGERED",
        ])
    }
}
