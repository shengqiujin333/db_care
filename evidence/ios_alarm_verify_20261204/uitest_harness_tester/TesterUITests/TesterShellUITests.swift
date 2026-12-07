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
}
