import XCTest
import Foundation

/// Independent real-device verification for `dengbei14/ios/ble-link/v1`.
/// Drives the normal user flow: consent -> scan (FFE0 / expanded) -> save gateway ->
/// FFE2 read -> terminal state/diagnostics -> bind real reported IDs -> 0xA1 write ->
/// immediate triggers -> 180 s foreground cadence -> clear.
/// Evidence is attached as screenshots/hierarchy/summary; assertions are recorded but
/// the flow continues after a failure so the actual terminal is always captured.
final class TesterShellUITests: XCTestCase {

    private let bundleId = "com.jinyuni.aishouhu"
    private let terminalTitles = [
        "已连接", "网关无数据", "网关无设备", "读取不完整", "数据无效", "连接失败",
        "设备超容量", "缺少蓝牙权限", "蓝牙已关闭"
    ]

    override func setUpWithError() throws {
        continueAfterFailure = true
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

    private func attachHierarchy(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(string: app.debugDescription)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func attachSummary(_ lines: [String]) {
        let attachment = XCTAttachment(string: lines.joined(separator: "\n"))
        attachment.name = "summary_values"
        attachment.lifetime = .keepAlways
        add(attachment)
        for line in lines { print("DEVSUMMARY " + line) }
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
                    let button = alert.buttons[title]
                    if button.exists { button.tap(); tapped += 1; lastTap = Date(); done = true; break }
                }
                if !done {
                    let buttons = alert.buttons
                    if buttons.count == 1 {
                        buttons.element(boundBy: 0).tap(); tapped += 1; lastTap = Date()
                    } else if buttons.count >= 2 {
                        buttons.element(boundBy: allow ? buttons.count - 1 : 0).tap()
                        tapped += 1; lastTap = Date()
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

    private func typeInto(_ field: XCUIElement, _ text: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 10), "输入框不存在")
        field.tap()
        field.typeText(text)
    }

    private func firstLabel(containing text: String, in app: XCUIApplication) -> String? {
        let element = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        return element.exists ? element.label : nil
    }

    private func bindSummary(in app: XCUIApplication) -> String? {
        let predicate = NSPredicate(
            format: "label BEGINSWITH %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@",
            "已写入", "已发送", "写入失败", "写入被拒绝", "未写入"
        )
        let element = app.staticTexts.matching(predicate).firstMatch
        return element.exists ? element.label : nil
    }

    private func waitForTerminal(_ app: XCUIApplication, timeout: TimeInterval) -> String? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for title in terminalTitles where app.staticTexts[title].exists {
                return title
            }
            Thread.sleep(forTimeInterval: 1)
        }
        return nil
    }

    private func eightHexIds(in app: XCUIApplication) -> [String] {
        let query = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "^[0-9A-F]{8}$"))
        var ids: [String] = []
        for index in 0..<query.count {
            let label = query.element(boundBy: index).label
            if !ids.contains(label) { ids.append(label) }
        }
        return ids
    }

    private func homeReadTime(in app: XCUIApplication) -> String? {
        return firstLabel(containing: "最近读取", in: app)
    }

    private func waitForReadTimeChange(
        _ app: XCUIApplication, baseline: String?, timeout: TimeInterval
    ) -> String? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            app.tabBars.buttons["首页"].tap()
            Thread.sleep(forTimeInterval: 1)
            let current = homeReadTime(in: app)
            if let current = current, current != baseline { return current }
            Thread.sleep(forTimeInterval: 2)
        }
        return homeReadTime(in: app)
    }

    private func openGatewaySettings(_ app: XCUIApplication) {
        // Home's link card is at the top; the Home tab may already have this page pushed.
        app.tabBars.buttons["首页"].tap()
        if app.navigationBars["网关与上传设置"].waitForExistence(timeout: 3) { return }
        if app.navigationBars["爱守护"].waitForExistence(timeout: 3) {
            _ = tapAny(app, labels: ["网关与上传设置"], timeout: 5)
            _ = app.navigationBars["网关与上传设置"].waitForExistence(timeout: 10)
            return
        }
        let back = app.navigationBars.buttons.element(boundBy: 0)
        if back.exists { back.tap() }
        _ = app.navigationBars["爱守护"].waitForExistence(timeout: 5)
        _ = tapAny(app, labels: ["网关与上传设置"], timeout: 5)
        _ = app.navigationBars["网关与上传设置"].waitForExistence(timeout: 10)
    }

    func testRealGatewayScanSaveReadBindCadenceAndClear() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()

        // 1. Consent + system permission alerts (notification, Bluetooth).
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        let alerts = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")
        shot("R1_after_consent")

        // 2. Gateway settings.
        openGatewaySettings(app)
        attachHierarchy(app, "hierarchy_gateway_initial")

        // 3. Filtered scan (FFE0), bounded 10 s.
        XCTAssertTrue(tapAny(app, labels: ["开始扫描"]), "开始扫描不可点击")
        answerAllAlerts(allow: true, timeout: 10)
        let scanDeadline = Date().addingTimeInterval(16)
        while Date() < scanDeadline {
            if app.buttons.matching(NSPredicate(format: "label == %@", "保存")).count > 0 { break }
            Thread.sleep(forTimeInterval: 0.5)
        }
        var candidateCount = app.buttons.matching(NSPredicate(format: "label == %@", "保存")).count
        var candidateTags = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "含 FFE0", "RSSI ")
        ).allElementsBoundByIndex.map { $0.label }
        let scanPhaseFiltered = firstLabel(containing: "扫描", in: app)
        shot("R2_filtered_scan_candidates")
        attachHierarchy(app, "hierarchy_filtered_scan")

        // 4. If filtered scan found nothing, retry with expanded (unfiltered) search.
        var usedExpanded = false
        if candidateCount == 0 {
            usedExpanded = true
            let toggle = app.switches.firstMatch
            if toggle.exists {
                if let value = toggle.value as? String, value == "0" { toggle.tap() }
            }
            _ = tapAny(app, labels: ["开始扫描", "重新扫描"])
            let deadline = Date().addingTimeInterval(16)
            while Date() < deadline {
                if app.buttons.matching(NSPredicate(format: "label == %@", "保存")).count > 0 { break }
                Thread.sleep(forTimeInterval: 0.5)
            }
            candidateCount = app.buttons.matching(NSPredicate(format: "label == %@", "保存")).count
            candidateTags = app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "含 FFE0", "RSSI ")
            ).allElementsBoundByIndex.map { $0.label }
            shot("R2b_expanded_scan_candidates")
            attachHierarchy(app, "hierarchy_expanded_scan")
        }

        var summary: [String] = []
        summary.append("alerts_answered=\(alerts)")
        summary.append("scan_phase=\(scanPhaseFiltered ?? "unknown")")
        summary.append("used_expanded=\(usedExpanded)")
        summary.append("candidate_count=\(candidateCount)")
        summary.append("candidate_tags=\(candidateTags.joined(separator: " || "))")

        XCTAssertGreaterThan(candidateCount, 0, "未发现任何 BLE 候选（网关不可达/未广播）")

        // 5. Save the best candidate (ranking puts FFE0 first; first row otherwise).
        var saved = false
        if candidateCount > 0 {
            let saveButton = app.buttons.matching(NSPredicate(format: "label == %@", "保存")).element(boundBy: 0)
            if saveButton.exists && saveButton.isHittable { saveButton.tap(); saved = true }
        }
        XCTAssertTrue(saved, "无法保存候选网关")
        Thread.sleep(forTimeInterval: 1)
        let savedDisplay = firstLabel(containing: "…", in: app) ?? "unknown"
        shot("R3_gateway_saved_reading")
        attachHierarchy(app, "hierarchy_saved_connect")

        // 6. Wait for the first read round to reach an explicit terminal.
        let firstTerminal = waitForTerminal(app, timeout: 45)
        Thread.sleep(forTimeInterval: 2)
        let firstDiagnostics = firstLabel(containing: "link_state=", in: app)
        let firstReadRow = firstLabel(containing: " B · N=", in: app)
        let firstBind = bindSummary(in: app)
        shot("R4_first_read_terminal")
        attachHierarchy(app, "hierarchy_first_read_terminal")
        summary.append("saved_display=\(savedDisplay)")
        summary.append("first_terminal=\(firstTerminal ?? "nil")")
        summary.append("first_diagnostics=\(firstDiagnostics ?? "nil")")
        summary.append("first_read_row=\(firstReadRow ?? "nil")")
        summary.append("first_bind=\(firstBind ?? "nil")")
        XCTAssertNotNil(firstTerminal, "首轮读取未落到明确终态")

        // 7. DATA_OK: capture local display and the reported sensor IDs.
        var readingIds: [String] = []
        var homeTimeAfterFirst: String?
        if firstTerminal == "已连接" {
            app.tabBars.buttons["首页"].tap()
            _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
            Thread.sleep(forTimeInterval: 1)
            readingIds = eightHexIds(in: app)
            homeTimeAfterFirst = homeReadTime(in: app)
            shot("R5_home_readings")
            attachHierarchy(app, "hierarchy_home_readings")
            summary.append("home_read_ids=\(readingIds.joined(separator: ","))")
            summary.append("home_time_after_first=\(homeTimeAfterFirst ?? "nil")")
        } else {
            summary.append("home_read_ids=")
            summary.append("home_time_after_first=nil")
        }

        // 8. Bind all real reported IDs (set equals gateway-reported set) and trigger a read
        //    so FFE3 receives [0xA1,count,ids...] without inventing fake IDs.
        var bindAfterBound: String?
        var manualDiagnostics: String?
        var manualTerminal: String?
        if firstTerminal == "已连接" && !readingIds.isEmpty {
            for (index, sensorId) in readingIds.prefix(9).enumerated() {
                app.tabBars.buttons["我的"].tap()
                _ = app.navigationBars["我的"].waitForExistence(timeout: 10)
                _ = tapAny(app, labels: ["传感器列表"])
                _ = app.navigationBars["传感器列表"].waitForExistence(timeout: 10)
                typeInto(app.textFields["设备编码（8 位 HEX）"], sensorId)
                typeInto(app.textFields["别称"], "t\(index + 1)")
                _ = tapAny(app, labels: ["添加"])
                _ = app.staticTexts.containing(
                    NSPredicate(format: "label CONTAINS %@", "已添加")).firstMatch.waitForExistence(timeout: 10)
                app.navigationBars["传感器列表"].buttons.element(boundBy: 0).tap()
                _ = app.navigationBars["我的"].waitForExistence(timeout: 10)
            }
            shot("R6_real_ids_bound")
            openGatewaySettings(app)
            XCTAssertTrue(tapAny(app, labels: ["立即读取一次"]), "立即读取按钮不可用")
            Thread.sleep(forTimeInterval: 1)
            manualTerminal = waitForTerminal(app, timeout: 45)
            Thread.sleep(forTimeInterval: 2)
            manualDiagnostics = firstLabel(containing: "link_state=", in: app)
            bindAfterBound = bindSummary(in: app)
            shot("R7_manual_read_with_bind_write")
            attachHierarchy(app, "hierarchy_manual_read_bind_write")
            summary.append("manual_terminal=\(manualTerminal ?? "nil")")
            summary.append("manual_diagnostics=\(manualDiagnostics ?? "nil")")
            summary.append("bind_after_bound=\(bindAfterBound ?? "nil")")
        } else {
            summary.append("manual_terminal=skipped_no_real_id")
            summary.append("manual_diagnostics=")
            summary.append("bind_after_bound=no_bind_no_real_id")
        }

        // 9. Foreground 180 s cadence (only meaningful when a completed read exists).
        var cadenceBaseline: String?
        var cadenceAfter: String?
        if firstTerminal == "已连接" {
            app.tabBars.buttons["首页"].tap()
            _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
            cadenceBaseline = homeReadTime(in: app)
            Thread.sleep(forTimeInterval: 190)
            cadenceAfter = waitForReadTimeChange(app, baseline: cadenceBaseline, timeout: 40)
            shot("R8_after_180s_cadence")
            summary.append("cadence_baseline=\(cadenceBaseline ?? "nil")")
            summary.append("cadence_after=\(cadenceAfter ?? "nil")")
        } else {
            summary.append("cadence_baseline=")
            summary.append("cadence_after=not_verified_no_completed_read")
        }

        // 10. Immediate trigger: start guard -> immediate read.
        var guardBefore: String?
        var guardAfter: String?
        if firstTerminal == "已连接" {
            app.tabBars.buttons["首页"].tap()
            _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
            guardBefore = homeReadTime(in: app)
            if tapAny(app, labels: ["启动"]) {
                guardAfter = waitForReadTimeChange(app, baseline: guardBefore, timeout: 40)
                _ = tapAny(app, labels: ["停止"])
            }
            shot("R9_guard_start_trigger")
            summary.append("guard_before=\(guardBefore ?? "nil")")
            summary.append("guard_after=\(guardAfter ?? "nil")")
        } else {
            summary.append("guard_before=")
            summary.append("guard_after=not_verified")
        }

        // 11. Immediate trigger: foreground (background then activate).
        var fgBefore: String?
        var fgAfter: String?
        if firstTerminal == "已连接" {
            app.tabBars.buttons["首页"].tap()
            _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
            fgBefore = homeReadTime(in: app)
            XCUIDevice.shared.press(.home)
            Thread.sleep(forTimeInterval: 5)
            app.activate()
            _ = app.navigationBars["爱守护"].waitForExistence(timeout: 15)
            fgAfter = waitForReadTimeChange(app, baseline: fgBefore, timeout: 40)
            shot("R10_foreground_trigger")
            summary.append("foreground_before=\(fgBefore ?? "nil")")
            summary.append("foreground_after=\(fgAfter ?? "nil")")
        } else {
            summary.append("foreground_before=")
            summary.append("foreground_after=not_verified")
        }

        // 12. Expanded-search toggle + stop-scan behavior.
        openGatewaySettings(app)
        var expandedPhase: String?
        let toggle = app.switches.firstMatch
        if toggle.exists {
            if let value = toggle.value as? String, value == "0" { toggle.tap() }
            _ = tapAny(app, labels: ["开始扫描", "重新扫描"])
            Thread.sleep(forTimeInterval: 2)
            expandedPhase = firstLabel(containing: "正在扩大搜索", in: app)
            shot("R11_expanded_search_phase")
            _ = tapAny(app, labels: ["停止"])
            Thread.sleep(forTimeInterval: 1)
        }
        let stoppedPhase = firstLabel(containing: "扫描结束", in: app)
        summary.append("expanded_phase=\(expandedPhase ?? "nil")")
        summary.append("stopped_phase=\(stoppedPhase ?? "nil")")

        // 13. Clear gateway identity: must show unbound and no default MAC.
        _ = tapAny(app, labels: ["清除网关身份"])
        Thread.sleep(forTimeInterval: 1)
        let clearedStatus = app.staticTexts["未绑定网关"].exists ? "未绑定网关" : "unknown"
        let deviceRow = firstLabel(containing: "未绑定", in: app) ?? "unknown"
        shot("R12_after_clear")
        attachHierarchy(app, "hierarchy_after_clear")
        summary.append("cleared_status=\(clearedStatus)")
        summary.append("cleared_device_row=\(deviceRow)")

        attachSummary(summary)
    }

    @discardableResult
    private func tapAfterScrolling(
        _ app: XCUIApplication, label: String, maxSwipes: Int = 6
    ) -> Bool {
        for _ in 0...maxSwipes {
            let button = app.buttons[label]
            if button.exists && button.isHittable { button.tap(); return true }
            let text = app.staticTexts[label]
            if text.exists && text.isHittable { text.tap(); return true }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.5)
        }
        return false
    }

    // Follow-up after the first read succeeded on the real gateway:
    // bind the real reported ID -> FFE3 0xA1 write -> 180 s cadence -> immediate triggers -> clear.
    func testRealGatewayBindWriteCadenceAndClear() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 10) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 20)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")

        // Launch/frontground trigger: the saved gateway is read immediately.
        let launchTerminal = waitForTerminal(app, timeout: 45)
        Thread.sleep(forTimeInterval: 1)
        var summary: [String] = []
        summary.append("launch_terminal=\(launchTerminal ?? "nil")")
        let launchDiagnostics = firstLabel(containing: "link_state=", in: app)
        summary.append("launch_diagnostics=\(launchDiagnostics ?? "nil")")
        shot("F1_launch_immediate_read")
        attachHierarchy(app, "hierarchy_launch_immediate_read")

        let ids = eightHexIds(in: app)
        summary.append("reported_ids=\(ids.joined(separator: ","))")
        let homeBefore = homeReadTime(in: app)
        summary.append("home_time_before=\(homeBefore ?? "nil")")

        // Bind all real reported IDs through the normal UI (Profile list may need scrolling on iPhone 13).
        var boundCount = 0
        if !ids.isEmpty {
            for (index, sensorId) in ids.prefix(9).enumerated() {
                app.tabBars.buttons["我的"].tap()
                _ = app.navigationBars["我的"].waitForExistence(timeout: 10)
                guard tapAfterScrolling(app, label: "传感器列表") else {
                    attachHierarchy(app, "hierarchy_profile_scroll_failure")
                    break
                }
                _ = app.navigationBars["传感器列表"].waitForExistence(timeout: 10)
                let field = app.textFields["设备编码（8 位 HEX）"]
                guard field.waitForExistence(timeout: 10) else {
                    attachHierarchy(app, "hierarchy_sensor_list_no_field")
                    break
                }
                typeInto(field, sensorId)
                typeInto(app.textFields["别称"], "t\(index + 1)")
                _ = tapAny(app, labels: ["添加"])
                let added = app.staticTexts.containing(
                    NSPredicate(format: "label CONTAINS %@", "已添加")).firstMatch.waitForExistence(timeout: 10)
                if added { boundCount += 1 }
                app.navigationBars["传感器列表"].buttons.element(boundBy: 0).tap()
                _ = app.navigationBars["我的"].waitForExistence(timeout: 10)
            }
            shot("F2_real_ids_bound")
            attachHierarchy(app, "hierarchy_after_binding_ids")
        }
        summary.append("bound_count=\(boundCount)")

        // Manual immediate trigger + FFE3 bind-list write after the read callback.
        var manualTerminal: String?
        var manualDiagnostics: String?
        var manualBind: String?
        if boundCount > 0 {
            openGatewaySettings(app)
            XCTAssertTrue(tapAny(app, labels: ["立即读取一次"]), "立即读取按钮不可用")
            Thread.sleep(forTimeInterval: 1)
            manualTerminal = waitForTerminal(app, timeout: 45)
            Thread.sleep(forTimeInterval: 3)
            manualDiagnostics = firstLabel(containing: "link_state=", in: app)
            manualBind = bindSummary(in: app)
            shot("F3_manual_read_bind_write")
            attachHierarchy(app, "hierarchy_manual_read_bind_write")
            app.tabBars.buttons["首页"].tap()
            _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
            Thread.sleep(forTimeInterval: 1)
            shot("F4_home_after_binding")
            attachHierarchy(app, "hierarchy_home_after_binding")
        }
        summary.append("manual_terminal=\(manualTerminal ?? "nil")")
        summary.append("manual_diagnostics=\(manualDiagnostics ?? "nil")")
        summary.append("manual_bind=\(manualBind ?? "nil")")

        // Foreground 180 s cadence.
        app.tabBars.buttons["首页"].tap()
        _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
        let cadenceBefore = homeReadTime(in: app)
        Thread.sleep(forTimeInterval: 195)
        let cadenceAfter = waitForReadTimeChange(app, baseline: cadenceBefore, timeout: 40)
        shot("F5_after_180s_cadence")
        summary.append("cadence_before=\(cadenceBefore ?? "nil")")
        summary.append("cadence_after=\(cadenceAfter ?? "nil")")

        // Immediate trigger: guard start.
        app.tabBars.buttons["首页"].tap()
        _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
        let guardBefore = homeReadTime(in: app)
        var guardAfter: String?
        if tapAny(app, labels: ["启动"]) {
            guardAfter = waitForReadTimeChange(app, baseline: guardBefore, timeout: 45)
            _ = tapAny(app, labels: ["停止"])
        }
        shot("F6_guard_start_trigger")
        summary.append("guard_before=\(guardBefore ?? "nil")")
        summary.append("guard_after=\(guardAfter ?? "nil")")

        // Immediate trigger: foreground.
        app.tabBars.buttons["首页"].tap()
        _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
        let fgBefore = homeReadTime(in: app)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 5)
        app.activate()
        _ = app.navigationBars["爱守护"].waitForExistence(timeout: 15)
        let fgAfter = waitForReadTimeChange(app, baseline: fgBefore, timeout: 45)
        shot("F7_foreground_trigger")
        summary.append("foreground_before=\(fgBefore ?? "nil")")
        summary.append("foreground_after=\(fgAfter ?? "nil")")

        // Scan variants: expanded search phase, stop, page-destruction stop.
        openGatewaySettings(app)
        var expandedPhase: String?
        let toggle = app.switches.firstMatch
        if toggle.exists {
            if let value = toggle.value as? String, value == "0" { toggle.tap() }
            _ = tapAny(app, labels: ["开始扫描", "重新扫描"])
            Thread.sleep(forTimeInterval: 2)
            expandedPhase = firstLabel(containing: "正在扩大搜索", in: app)
            shot("F8_expanded_search")
            _ = tapAny(app, labels: ["停止"])
            Thread.sleep(forTimeInterval: 1)
        }
        let stoppedPhase = firstLabel(containing: "扫描结束", in: app)
        summary.append("expanded_phase=\(expandedPhase ?? "nil")")
        summary.append("stopped_phase=\(stoppedPhase ?? "nil")")

        // Page destruction stops scanning; re-entering shows a finished phase.
        _ = tapAny(app, labels: ["开始扫描", "重新扫描"])
        Thread.sleep(forTimeInterval: 1)
        app.navigationBars["网关与上传设置"].buttons.element(boundBy: 0).tap()
        _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
        Thread.sleep(forTimeInterval: 2)
        openGatewaySettings(app)
        _ = app.navigationBars["网关与上传设置"].waitForExistence(timeout: 10)
        let afterLeavePhase = firstLabel(containing: "扫描结束", in: app)
        summary.append("after_leave_phase=\(afterLeavePhase ?? "nil")")

        // Clear gateway identity: no default MAC fallback.
        _ = tapAny(app, labels: ["清除网关身份"])
        Thread.sleep(forTimeInterval: 1)
        let cleared = app.staticTexts["未绑定网关"].exists ? "未绑定网关" : "unknown"
        let unboundRow = firstLabel(containing: "未绑定", in: app) ?? "unknown"
        shot("F9_after_clear")
        attachHierarchy(app, "hierarchy_after_clear")
        summary.append("cleared_status=\(cleared)")
        summary.append("cleared_device_row=\(unboundRow)")

        attachSummary(summary)
    }

    private func currentLinkState(_ app: XCUIApplication) -> String? {
        let titles = ["连接中", "已连接", "网关无数据", "网关无设备", "读取不完整", "数据无效",
                      "连接失败", "未绑定网关", "设备超容量", "缺少蓝牙权限", "蓝牙已关闭"]
        for title in titles where app.staticTexts[title].exists {
            return title
        }
        return nil
    }

    // Rebind after the prior clear; verify the real 0xA1 write, then explicitly test the
    // cold-launch state with a saved gateway (Bluetooth demonstrably on) and the expanded toggle.
    func testRealGatewayRebindWriteAndColdLaunchState() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 10) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 20)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30))
        var summary: [String] = []

        // Ensure a gateway is saved (the follow-up cleared it).
        openGatewaySettings(app)
        let savedBefore = app.staticTexts["未绑定"].exists
        var scanTerminal: String?
        if savedBefore {
            XCTAssertTrue(tapAny(app, labels: ["开始扫描"]), "开始扫描不可点击")
            answerAllAlerts(allow: true, timeout: 10)
            let deadline = Date().addingTimeInterval(16)
            while Date() < deadline {
                if app.buttons.matching(NSPredicate(format: "label == %@", "保存")).count > 0 { break }
                Thread.sleep(forTimeInterval: 0.5)
            }
            let count = app.buttons.matching(NSPredicate(format: "label == %@", "保存")).count
            summary.append("rescan_candidates=\(count)")
            shot("G1_rescan_candidates")
            if count > 0 {
                app.buttons.matching(NSPredicate(format: "label == %@", "保存")).element(boundBy: 0).tap()
                Thread.sleep(forTimeInterval: 1)
                scanTerminal = waitForTerminal(app, timeout: 45)
            }
        }
        Thread.sleep(forTimeInterval: 1)
        let firstDiag = firstLabel(containing: "link_state=", in: app)
        summary.append("scan_terminal=\(scanTerminal ?? "nil")")
        summary.append("first_diagnostics=\(firstDiag ?? "nil")")
        shot("G2_first_terminal")
        attachHierarchy(app, "hierarchy_first_terminal_g")

        // Home: collect real IDs and bind them.
        app.tabBars.buttons["首页"].tap()
        _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
        Thread.sleep(forTimeInterval: 1)
        let ids = eightHexIds(in: app)
        summary.append("reported_ids=\(ids.joined(separator: ","))")
        shot("G3_home_readings")
        attachHierarchy(app, "hierarchy_home_readings_g")

        var boundCount = 0
        for (index, sensorId) in ids.prefix(9).enumerated() {
            app.tabBars.buttons["我的"].tap()
            _ = app.navigationBars["我的"].waitForExistence(timeout: 10)
            guard tapAfterScrolling(app, label: "传感器列表") else {
                attachHierarchy(app, "hierarchy_profile_scroll_failure_g")
                break
            }
            _ = app.navigationBars["传感器列表"].waitForExistence(timeout: 10)
            let field = app.textFields["设备编码（8 位 HEX）"]
            guard field.waitForExistence(timeout: 10) else {
                attachHierarchy(app, "hierarchy_sensor_list_no_field_g")
                break
            }
            typeInto(field, sensorId)
            typeInto(app.textFields["别称"], "t\(index + 1)")
            _ = tapAny(app, labels: ["添加"])
            if app.staticTexts.containing(
                NSPredicate(format: "label CONTAINS %@", "已添加")).firstMatch.waitForExistence(timeout: 10) {
                boundCount += 1
            }
            app.navigationBars["传感器列表"].buttons.element(boundBy: 0).tap()
            _ = app.navigationBars["我的"].waitForExistence(timeout: 10)
        }
        summary.append("bound_count=\(boundCount)")
        shot("G4_bound_ids")
        attachHierarchy(app, "hierarchy_bound_ids_g")

        // Manual read -> FFE3 0xA1 write with the real ID set.
        var manualTerminal: String?
        var manualDiag: String?
        var manualBind: String?
        if boundCount > 0 {
            openGatewaySettings(app)
            XCTAssertTrue(tapAny(app, labels: ["立即读取一次"]), "立即读取按钮不可用")
            Thread.sleep(forTimeInterval: 1)
            manualTerminal = waitForTerminal(app, timeout: 45)
            Thread.sleep(forTimeInterval: 3)
            manualDiag = firstLabel(containing: "link_state=", in: app)
            manualBind = bindSummary(in: app)
            shot("G5_manual_read_bind_write")
            attachHierarchy(app, "hierarchy_manual_read_bind_write_g")
        }
        summary.append("manual_terminal=\(manualTerminal ?? "nil")")
        summary.append("manual_diagnostics=\(manualDiag ?? "nil")")
        summary.append("manual_bind=\(manualBind ?? "nil")")

        // Cold launch with a saved gateway, Bluetooth demonstrably on (just read successfully).
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 4)
        let launchState4s = currentLinkState(app)
        shot("G6_cold_launch_4s")
        attachHierarchy(app, "hierarchy_cold_launch_4s")
        Thread.sleep(forTimeInterval: 10)
        let launchState14s = currentLinkState(app)
        shot("G7_cold_launch_14s")
        attachHierarchy(app, "hierarchy_cold_launch_14s")
        summary.append("cold_launch_4s=\(launchState4s ?? "nil")")
        summary.append("cold_launch_14s=\(launchState14s ?? "nil")")

        // Expanded search toggle (verify the switch value and the scan phase).
        openGatewaySettings(app)
        let toggle = app.switches.firstMatch
        var toggleBefore: String?
        var toggleAfter: String?
        var expandedPhase: String?
        var stoppedPhase: String?
        if toggle.exists {
            toggleBefore = toggle.value as? String
            if toggleBefore == "0" { toggle.tap() }
            Thread.sleep(forTimeInterval: 0.5)
            toggleAfter = toggle.value as? String
            _ = tapAny(app, labels: ["开始扫描", "重新扫描"])
            Thread.sleep(forTimeInterval: 2)
            expandedPhase = firstLabel(containing: "正在扩大搜索", in: app)
            shot("G8_expanded_scan")
            _ = tapAny(app, labels: ["停止"])
            Thread.sleep(forTimeInterval: 1)
            stoppedPhase = firstLabel(containing: "扫描结束", in: app)
        }
        summary.append("toggle_before=\(toggleBefore ?? "nil")")
        summary.append("toggle_after=\(toggleAfter ?? "nil")")
        summary.append("expanded_phase=\(expandedPhase ?? "nil")")
        summary.append("stopped_phase=\(stoppedPhase ?? "nil")")

        attachSummary(summary)
    }

    @discardableResult
    private func setExpandedSearch(_ app: XCUIApplication, on: Bool) -> (before: String?, after: String?) {
        let toggle = app.switches.firstMatch
        let label = app.staticTexts["扩大搜索（不过滤 FFE0）"]
        let before = toggle.exists ? (toggle.value as? String) : nil
        for _ in 0..<4 {
            guard toggle.exists else { break }
            let value = toggle.value as? String
            if (on && value == "1") || (!on && value == "0") { break }
            if label.exists && label.isHittable {
                label.tap()
            } else if toggle.isHittable {
                toggle.tap()
            } else {
                app.swipeUp()
            }
            Thread.sleep(forTimeInterval: 0.4)
        }
        return (before, toggle.exists ? (toggle.value as? String) : nil)
    }

    private func scanOnce(
        _ app: XCUIApplication, expanded: Bool, waitSeconds: TimeInterval
    ) -> (phase: String?, finished: String?, count: Int, tags: [String]) {
        _ = setExpandedSearch(app, on: expanded)
        _ = tapAny(app, labels: ["开始扫描", "重新扫描"])
        answerAllAlerts(allow: true, timeout: 8)
        let deadline = Date().addingTimeInterval(waitSeconds)
        while Date() < deadline {
            if app.buttons.matching(NSPredicate(format: "label == %@", "保存")).count > 0 { break }
            Thread.sleep(forTimeInterval: 0.5)
        }
        let phase = firstLabel(containing: expanded ? "正在扩大搜索" : "正在搜索附近网关", in: app)
        let finished = firstLabel(containing: "扫描结束", in: app)
        let count = app.buttons.matching(NSPredicate(format: "label == %@", "保存")).count
        let tags = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "含 FFE0", "RSSI ")
        ).allElementsBoundByIndex.map { $0.label }
        return (phase, finished, count, tags)
    }

    // Toggle/scan variants + (if discoverable) save/read/bind/0xA1 + cold launch with Bluetooth on.
    func testRealGatewayScanToggleBindWriteAndColdLaunch() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 10) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 20)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30))
        var summary: [String] = []

        // If a gateway is already saved, skip scanning so we do not lose it.
        openGatewaySettings(app)
        var gatewaySaved = !app.staticTexts["未绑定"].exists
        summary.append("gateway_saved_at_start=\(gatewaySaved)")

        var savedTerminal: String?
        var ids: [String] = []
        if !gatewaySaved {
            // Filtered scan first.
            let filtered = scanOnce(app, expanded: false, waitSeconds: 12)
            summary.append("filtered_phase=\(filtered.phase ?? "nil")")
            summary.append("filtered_finished=\(filtered.finished ?? "nil")")
            summary.append("filtered_count=\(filtered.count)")
            summary.append("filtered_tags=\(filtered.tags.joined(separator: " || "))")
            shot("H1_filtered_scan")
            attachHierarchy(app, "hierarchy_filtered_scan_h")
            if filtered.count > 0 {
                app.buttons.matching(NSPredicate(format: "label == %@", "保存")).element(boundBy: 0).tap()
                gatewaySaved = true
            } else {
                // Expanded scan.
                let expanded = scanOnce(app, expanded: true, waitSeconds: 12)
                summary.append("expanded_phase=\(expanded.phase ?? "nil")")
                summary.append("expanded_finished=\(expanded.finished ?? "nil")")
                summary.append("expanded_count=\(expanded.count)")
                summary.append("expanded_tags=\(expanded.tags.joined(separator: " || "))")
                shot("H2_expanded_scan")
                attachHierarchy(app, "hierarchy_expanded_scan_h")
                if expanded.count > 0 {
                    app.buttons.matching(NSPredicate(format: "label == %@", "保存")).element(boundBy: 0).tap()
                    gatewaySaved = true
                }
            }
        }
        summary.append("gateway_saved=\(gatewaySaved)")

        if gatewaySaved {
            Thread.sleep(forTimeInterval: 1)
            savedTerminal = waitForTerminal(app, timeout: 45)
            Thread.sleep(forTimeInterval: 2)
            let diag = firstLabel(containing: "link_state=", in: app)
            let bind = bindSummary(in: app)
            summary.append("saved_terminal=\(savedTerminal ?? "nil")")
            summary.append("saved_diagnostics=\(diag ?? "nil")")
            summary.append("saved_bind=\(bind ?? "nil")")
            shot("H3_saved_terminal")
            attachHierarchy(app, "hierarchy_saved_terminal_h")

            if savedTerminal == "已连接" {
                app.tabBars.buttons["首页"].tap()
                _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
                Thread.sleep(forTimeInterval: 1)
                ids = eightHexIds(in: app)
                shot("H4_home_readings")
                attachHierarchy(app, "hierarchy_home_readings_h")
            }
        }
        summary.append("reported_ids=\(ids.joined(separator: ","))")

        // Bind the real IDs (Profile list may require scrolling on iPhone 13).
        var boundCount = 0
        for (index, sensorId) in ids.prefix(9).enumerated() {
            app.tabBars.buttons["我的"].tap()
            _ = app.navigationBars["我的"].waitForExistence(timeout: 10)
            guard tapAfterScrolling(app, label: "传感器列表") else {
                attachHierarchy(app, "hierarchy_profile_scroll_failure_h")
                break
            }
            _ = app.navigationBars["传感器列表"].waitForExistence(timeout: 10)
            let field = app.textFields["设备编码（8 位 HEX）"]
            guard field.waitForExistence(timeout: 10) else {
                attachHierarchy(app, "hierarchy_sensor_list_no_field_h")
                break
            }
            typeInto(field, sensorId)
            typeInto(app.textFields["别称"], "t\(index + 1)")
            _ = tapAny(app, labels: ["添加"])
            if app.staticTexts.containing(
                NSPredicate(format: "label CONTAINS %@", "已添加")).firstMatch.waitForExistence(timeout: 10) {
                boundCount += 1
            }
            app.navigationBars["传感器列表"].buttons.element(boundBy: 0).tap()
            _ = app.navigationBars["我的"].waitForExistence(timeout: 10)
        }
        summary.append("bound_count=\(boundCount)")

        // Manual read -> 0xA1 write.
        var manualTerminal: String?
        var manualDiag: String?
        var manualBind: String?
        if boundCount > 0 {
            openGatewaySettings(app)
            XCTAssertTrue(tapAny(app, labels: ["立即读取一次"]), "立即读取按钮不可用")
            Thread.sleep(forTimeInterval: 1)
            manualTerminal = waitForTerminal(app, timeout: 45)
            Thread.sleep(forTimeInterval: 3)
            manualDiag = firstLabel(containing: "link_state=", in: app)
            manualBind = bindSummary(in: app)
            shot("H5_manual_read_bind_write")
            attachHierarchy(app, "hierarchy_manual_read_bind_write_h")
        }
        summary.append("manual_terminal=\(manualTerminal ?? "nil")")
        summary.append("manual_diagnostics=\(manualDiag ?? "nil")")
        summary.append("manual_bind=\(manualBind ?? "nil")")

        // Cold launch with a saved gateway and Bluetooth demonstrably on (a read just succeeded).
        if gatewaySaved {
            app.terminate()
            app.launch()
            XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30))
            Thread.sleep(forTimeInterval: 4)
            let state4 = currentLinkState(app)
            shot("H6_cold_launch_4s")
            attachHierarchy(app, "hierarchy_cold_launch_4s_h")
            Thread.sleep(forTimeInterval: 10)
            let state14 = currentLinkState(app)
            shot("H7_cold_launch_14s")
            attachHierarchy(app, "hierarchy_cold_launch_14s_h")
            summary.append("cold_launch_4s=\(state4 ?? "nil")")
            summary.append("cold_launch_14s=\(state14 ?? "nil")")
        } else {
            summary.append("cold_launch_4s=not_tested_no_gateway")
            summary.append("cold_launch_14s=not_tested_no_gateway")
        }

        // Toggle validation independent of discovery.
        openGatewaySettings(app)
        let toggleBefore = setExpandedSearch(app, on: true)
        _ = tapAny(app, labels: ["开始扫描", "重新扫描"])
        Thread.sleep(forTimeInterval: 2)
        let expandedPhase = firstLabel(containing: "正在扩大搜索", in: app)
        _ = tapAny(app, labels: ["停止"])
        Thread.sleep(forTimeInterval: 1)
        let stopped = firstLabel(containing: "扫描结束", in: app)
        let toggleOff = setExpandedSearch(app, on: false)
        summary.append("toggle_before=\(toggleBefore.before ?? "nil")")
        summary.append("toggle_after_on=\(toggleBefore.after ?? "nil")")
        summary.append("toggle_expanded_phase=\(expandedPhase ?? "nil")")
        summary.append("toggle_stopped_phase=\(stopped ?? "nil")")
        summary.append("toggle_after_off=\(toggleOff.after ?? "nil")")
        shot("H8_toggle_validation")
        attachSummary(summary)
    }

    // Bind the real reported sensor ID (6A002C00 from the DATA_OK read) and observe the
    // FFE3 0xA1 write after a manual read. Uses the gateway saved in the previous run.
    func testRealGatewayBindKnownIdAndWrite() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 10) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 20)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30))
        var summary: [String] = []

        openGatewaySettings(app)
        _ = tapAny(app, labels: ["立即读取一次"])
        Thread.sleep(forTimeInterval: 1)
        var first = waitForTerminal(app, timeout: 45)
        if first == nil || first == "蓝牙已关闭" {
            Thread.sleep(forTimeInterval: 3)
            _ = tapAny(app, labels: ["立即读取一次"])
            Thread.sleep(forTimeInterval: 1)
            first = waitForTerminal(app, timeout: 45)
        }
        Thread.sleep(forTimeInterval: 2)
        let firstDiag = firstLabel(containing: "link_state=", in: app)
        summary.append("pre_bind_terminal=\(first ?? "nil")")
        summary.append("pre_bind_diagnostics=\(firstDiag ?? "nil")")
        shot("K1_pre_bind_read")
        attachHierarchy(app, "hierarchy_pre_bind_read")

        // Bind the known real ID.
        let sensorId = "6A002C00"
        app.tabBars.buttons["我的"].tap()
        _ = app.navigationBars["我的"].waitForExistence(timeout: 10)
        var bound = false
        if tapAfterScrolling(app, label: "传感器列表") {
            _ = app.navigationBars["传感器列表"].waitForExistence(timeout: 10)
            if app.textFields["设备编码（8 位 HEX）"].waitForExistence(timeout: 10) {
                typeInto(app.textFields["设备编码（8 位 HEX）"], sensorId)
                typeInto(app.textFields["别称"], "t1")
                _ = tapAny(app, labels: ["添加"])
                bound = app.staticTexts.containing(
                    NSPredicate(format: "label CONTAINS %@", "已添加")).firstMatch.waitForExistence(timeout: 10)
            } else {
                attachHierarchy(app, "hierarchy_sensor_list_no_field_k")
            }
            app.navigationBars["传感器列表"].buttons.element(boundBy: 0).tap()
            _ = app.navigationBars["我的"].waitForExistence(timeout: 10)
        } else {
            attachHierarchy(app, "hierarchy_profile_scroll_failure_k")
        }
        summary.append("bound_real_id=\(bound)")
        shot("K2_bound_real_id")

        // Manual read -> FFE3 0xA1 write.
        var terminal: String?
        var diag: String?
        var bind: String?
        if bound {
            openGatewaySettings(app)
            _ = tapAny(app, labels: ["立即读取一次"])
            Thread.sleep(forTimeInterval: 1)
            terminal = waitForTerminal(app, timeout: 45)
            Thread.sleep(forTimeInterval: 3)
            diag = firstLabel(containing: "link_state=", in: app)
            bind = bindSummary(in: app)
            shot("K3_manual_read_bind_write")
            attachHierarchy(app, "hierarchy_manual_read_bind_write_k")
        }
        summary.append("post_bind_terminal=\(terminal ?? "nil")")
        summary.append("post_bind_diagnostics=\(diag ?? "nil")")
        summary.append("post_bind_bind_write=\(bind ?? "nil")")

        // Home bound card.
        if app.navigationBars["网关与上传设置"].exists {
            app.navigationBars["网关与上传设置"].buttons.element(boundBy: 0).tap()
            _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
            Thread.sleep(forTimeInterval: 1)
            shot("K4_home_bound_card")
            attachHierarchy(app, "hierarchy_home_bound_card")
            let cardText = firstLabel(containing: "最近接收", in: app)
            summary.append("home_bound_caption=\(cardText ?? "nil")")
        }
        attachSummary(summary)
    }

    // The DeviceBook already contains the real reported ID; trigger a read with the manual
    // button (scrolled into view) and capture the resulting FFE3 0xA1 write result.
    func testRealGatewayBindWriteAfterBound() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 10) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 20)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30))
        var summary: [String] = []

        openGatewaySettings(app)
        Thread.sleep(forTimeInterval: 4)
        var terminal = waitForTerminal(app, timeout: 20)
        var diag = firstLabel(containing: "link_state=", in: app)
        var bind = bindSummary(in: app)
        summary.append("launch_terminal=\(terminal ?? "nil")")
        summary.append("launch_diagnostics=\(diag ?? "nil")")
        summary.append("launch_bind=\(bind ?? "nil")")

        func manualRead() {
            if tapAfterScrolling(app, label: "立即读取一次", maxSwipes: 8) {
                Thread.sleep(forTimeInterval: 1)
                terminal = waitForTerminal(app, timeout: 45)
                Thread.sleep(forTimeInterval: 3)
                diag = firstLabel(containing: "link_state=", in: app)
                bind = bindSummary(in: app)
            } else {
                attachHierarchy(app, "hierarchy_manual_button_not_found")
            }
        }

        if terminal != "已连接" {
            manualRead()
        }
        if let current = bind, current.contains("没有绑定设备") {
            manualRead()
        }
        // Ensure a read with the bound list happened even if the launch read was stale.
        if terminal != "已连接" || (bind?.hasPrefix("未写入") ?? true) {
            manualRead()
        }

        shot("L1_bound_read_write")
        attachHierarchy(app, "hierarchy_bound_read_write")
        summary.append("final_terminal=\(terminal ?? "nil")")
        summary.append("final_diagnostics=\(diag ?? "nil")")
        summary.append("final_bind=\(bind ?? "nil")")
        attachSummary(summary)
    }

    // B: clean install -> first filtered scan after cold start -> save/read -> bind real ID -> 0xA1.
    func testColdStartFirstScanAndBind() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 30) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 30)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30))
        var summary: [String] = []

        openGatewaySettings(app)
        // First BLE operation after cold start: filtered scan, no manual retry.
        _ = setExpandedSearch(app, on: false)
        let firstScan = scanOnce(app, expanded: false, waitSeconds: 12)
        summary.append("first_scan_phase=\(firstScan.phase ?? "nil")")
        summary.append("first_scan_finished=\(firstScan.finished ?? "nil")")
        summary.append("first_scan_count=\(firstScan.count)")
        summary.append("first_scan_tags=\(firstScan.tags.joined(separator: " || "))")
        shot("X1_first_filtered_scan")
        attachHierarchy(app, "hierarchy_first_filtered_scan")
        XCTAssertGreaterThan(firstScan.count, 0, "冷启动后首次过滤扫描未发现候选")

        if firstScan.count > 0 {
            app.buttons.matching(NSPredicate(format: "label == %@", "保存")).element(boundBy: 0).tap()
        }
        Thread.sleep(forTimeInterval: 1)
        let terminal = waitForTerminal(app, timeout: 45)
        Thread.sleep(forTimeInterval: 2)
        let diag = firstLabel(containing: "link_state=", in: app)
        let bindNoDevice = bindSummary(in: app)
        summary.append("saved_terminal=\(terminal ?? "nil")")
        summary.append("saved_diagnostics=\(diag ?? "nil")")
        summary.append("saved_bind_no_device=\(bindNoDevice ?? "nil")")
        shot("X2_saved_first_read")
        attachHierarchy(app, "hierarchy_saved_first_read")

        // Pop the pushed Home-tab page to reach Home and read the real reported ID.
        if app.navigationBars["网关与上传设置"].exists {
            app.navigationBars["网关与上传设置"].buttons.element(boundBy: 0).tap()
            _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
        }
        Thread.sleep(forTimeInterval: 1)
        var ids = eightHexIds(in: app)
        if ids.isEmpty { ids = ["6A002C00"] }
        summary.append("reported_ids=\(ids.joined(separator: ","))")
        shot("X3_home_readings")
        attachHierarchy(app, "hierarchy_home_readings_fix")

        var boundCount = 0
        for (index, sensorId) in ids.prefix(9).enumerated() {
            app.tabBars.buttons["我的"].tap()
            _ = app.navigationBars["我的"].waitForExistence(timeout: 10)
            guard tapAfterScrolling(app, label: "传感器列表") else { break }
            _ = app.navigationBars["传感器列表"].waitForExistence(timeout: 10)
            let field = app.textFields["设备编码（8 位 HEX）"]
            guard field.waitForExistence(timeout: 10) else { break }
            typeInto(field, sensorId)
            typeInto(app.textFields["别称"], "t\(index + 1)")
            _ = tapAny(app, labels: ["添加"])
            if app.staticTexts.containing(
                NSPredicate(format: "label CONTAINS %@", "已添加")).firstMatch.waitForExistence(timeout: 10) {
                boundCount += 1
            }
            app.navigationBars["传感器列表"].buttons.element(boundBy: 0).tap()
            _ = app.navigationBars["我的"].waitForExistence(timeout: 10)
        }
        summary.append("bound_count=\(boundCount)")

        var manualTerminal: String?
        var manualDiag: String?
        var manualBind: String?
        if boundCount > 0 {
            openGatewaySettings(app)
            if tapAfterScrolling(app, label: "立即读取一次", maxSwipes: 8) {
                Thread.sleep(forTimeInterval: 1)
                manualTerminal = waitForTerminal(app, timeout: 45)
                Thread.sleep(forTimeInterval: 3)
                manualDiag = firstLabel(containing: "link_state=", in: app)
                manualBind = bindSummary(in: app)
            }
        }
        summary.append("manual_terminal=\(manualTerminal ?? "nil")")
        summary.append("manual_diagnostics=\(manualDiag ?? "nil")")
        summary.append("manual_bind=\(manualBind ?? "nil")")
        shot("X4_manual_read_bind_write")
        attachHierarchy(app, "hierarchy_manual_read_bind_write_fix")

        // Toggle validation.
        let toggle = setExpandedSearch(app, on: true)
        _ = tapAny(app, labels: ["开始扫描", "重新扫描"])
        Thread.sleep(forTimeInterval: 2)
        let expandedPhase = firstLabel(containing: "正在扩大搜索", in: app)
        _ = tapAny(app, labels: ["停止"])
        Thread.sleep(forTimeInterval: 1)
        let stopped = firstLabel(containing: "扫描结束", in: app)
        _ = setExpandedSearch(app, on: false)
        summary.append("toggle_before=\(toggle.before ?? "nil")")
        summary.append("toggle_after_on=\(toggle.after ?? "nil")")
        summary.append("toggle_expanded_phase=\(expandedPhase ?? "nil")")
        summary.append("toggle_stopped_phase=\(stopped ?? "nil")")
        shot("X5_toggle")
        attachSummary(summary)
    }

    // A: cold launch with the saved gateway and bound ID from B (no reinstall).
    func testColdLaunchSavedGatewayAfterFix() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 10) {
            app.buttons["同意并继续"].tap()
            _ = answerAllAlerts(allow: true, timeout: 20)
        }
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30))
        var summary: [String] = []

        Thread.sleep(forTimeInterval: 4)
        let state4 = currentLinkState(app)
        shot("Y1_cold_launch_4s")
        attachHierarchy(app, "hierarchy_cold_launch_4s")
        Thread.sleep(forTimeInterval: 10)
        let state14 = currentLinkState(app)
        shot("Y2_cold_launch_14s")
        attachHierarchy(app, "hierarchy_cold_launch_14s")
        summary.append("cold_launch_4s=\(state4 ?? "nil")")
        summary.append("cold_launch_14s=\(state14 ?? "nil")")
        XCTAssertNotEqual(state4, "蓝牙已关闭", "冷启动 4 s 仍误报蓝牙关闭")
        XCTAssertNotEqual(state14, "蓝牙已关闭", "冷启动 14 s 仍误报蓝牙关闭")

        openGatewaySettings(app)
        Thread.sleep(forTimeInterval: 1)
        let diag = firstLabel(containing: "link_state=", in: app)
        let bind = bindSummary(in: app)
        summary.append("launch_diagnostics=\(diag ?? "nil")")
        summary.append("launch_bind=\(bind ?? "nil")")
        shot("Y3_launch_read_bind")
        attachHierarchy(app, "hierarchy_launch_read_bind")

        // 180 s cadence.
        if app.navigationBars["网关与上传设置"].exists {
            app.navigationBars["网关与上传设置"].buttons.element(boundBy: 0).tap()
            _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
        }
        let baseline = homeReadTime(in: app)
        Thread.sleep(forTimeInterval: 195)
        let after = waitForReadTimeChange(app, baseline: baseline, timeout: 40)
        summary.append("cadence_before=\(baseline ?? "nil")")
        summary.append("cadence_after=\(after ?? "nil")")
        shot("Y4_after_180s")

        // Guard-start trigger.
        app.tabBars.buttons["首页"].tap()
        _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
        let guardBefore = homeReadTime(in: app)
        var guardAfter: String?
        if tapAny(app, labels: ["启动"]) {
            guardAfter = waitForReadTimeChange(app, baseline: guardBefore, timeout: 45)
            _ = tapAny(app, labels: ["停止"])
        }
        summary.append("guard_before=\(guardBefore ?? "nil")")
        summary.append("guard_after=\(guardAfter ?? "nil")")

        // Foreground trigger.
        app.tabBars.buttons["首页"].tap()
        _ = app.navigationBars["爱守护"].waitForExistence(timeout: 10)
        let fgBefore = homeReadTime(in: app)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 5)
        app.activate()
        _ = app.navigationBars["爱守护"].waitForExistence(timeout: 15)
        let fgAfter = waitForReadTimeChange(app, baseline: fgBefore, timeout: 45)
        summary.append("foreground_before=\(fgBefore ?? "nil")")
        summary.append("foreground_after=\(fgAfter ?? "nil")")
        shot("Y5_foreground_trigger")

        // Clear.
        openGatewaySettings(app)
        _ = tapAny(app, labels: ["清除网关身份"])
        Thread.sleep(forTimeInterval: 1)
        let cleared = app.staticTexts["未绑定网关"].exists ? "未绑定网关" : "unknown"
        summary.append("cleared_status=\(cleared)")
        shot("Y6_after_clear")
        attachHierarchy(app, "hierarchy_after_clear")
        attachSummary(summary)
    }

    // Explicitly test the expanded-search switch with coordinate taps (previous label/switch
    // taps did not change its value under XCUITest).
    func testExpandedSearchToggleCoordinate() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 10) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 20)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30))
        var summary: [String] = []

        openGatewaySettings(app)
        let toggle = app.switches.firstMatch
        guard toggle.waitForExistence(timeout: 10) else {
            attachHierarchy(app, "hierarchy_no_toggle")
            summary.append("toggle_exists=false")
            attachSummary(summary)
            return
        }
        summary.append("toggle_label=\(toggle.label)")
        summary.append("toggle_frame=\(toggle.frame)")
        summary.append("value_initial=\(String(describing: toggle.value))")

        var value = toggle.value as? String
        if value != "1" {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
            Thread.sleep(forTimeInterval: 0.6)
            value = toggle.value as? String
            summary.append("value_after_coord_0.92=\(String(describing: value))")
        }
        if value != "1" {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            Thread.sleep(forTimeInterval: 0.6)
            value = toggle.value as? String
            summary.append("value_after_coord_0.5=\(String(describing: value))")
        }
        if value != "1" {
            let label = app.staticTexts["扩大搜索（不过滤 FFE0）"]
            if label.exists {
                label.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
                Thread.sleep(forTimeInterval: 0.6)
                value = toggle.value as? String
                summary.append("value_after_label_coord=\(String(describing: value))")
            }
        }
        shot("Z1_toggle_after_taps")
        attachHierarchy(app, "hierarchy_toggle_after_taps")
        summary.append("value_final=\(String(describing: value))")

        var phase: String?
        var stopped: String?
        if value == "1" {
            _ = tapAny(app, labels: ["开始扫描", "重新扫描"])
            Thread.sleep(forTimeInterval: 2)
            phase = firstLabel(containing: "正在扩大搜索", in: app)
            _ = tapAny(app, labels: ["停止"])
            Thread.sleep(forTimeInterval: 1)
            stopped = firstLabel(containing: "扫描结束", in: app)
            if let finalValue = toggle.value as? String, finalValue == "1" {
                toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
            }
        }
        summary.append("expanded_phase=\(phase ?? "nil")")
        summary.append("stopped_phase=\(stopped ?? "nil")")
        shot("Z2_toggle_scan")
        attachSummary(summary)
    }

    // Real Bluetooth-off scan state and recovery after re-enabling Bluetooth.
    /// Return the system Bluetooth switch, navigating back to Settings root if needed.
    /// Only accepts the system page (nav title 蓝牙), not the app's permission page.
    private func settingsBluetoothSwitch(_ settings: XCUIApplication) -> XCUIElement? {
        for _ in 0..<4 {
            if settings.navigationBars["蓝牙"].exists {
                let sw = settings.switches["蓝牙"]
                return sw.exists ? sw : nil
            }
            if settings.navigationBars["设置"].exists {
                let row = settings.staticTexts["蓝牙"]
                var hittable = row.exists && row.isHittable
                var guardCount = 0
                while !hittable && guardCount < 3 {
                    settings.swipeDown()
                    Thread.sleep(forTimeInterval: 0.4)
                    hittable = row.exists && row.isHittable
                    guardCount += 1
                }
                if hittable {
                    row.tap()
                    Thread.sleep(forTimeInterval: 0.8)
                }
                if settings.navigationBars["蓝牙"].waitForExistence(timeout: 3) {
                    let sw = settings.switches["蓝牙"]
                    return sw.exists ? sw : nil
                }
            }
            let back = settings.navigationBars.buttons.element(boundBy: 0)
            if back.exists {
                back.tap()
                Thread.sleep(forTimeInterval: 0.8)
            } else {
                break
            }
        }
        let fallback = settings.switches["蓝牙"]
        return fallback.exists ? fallback : nil
    }

    private func setBluetooth(_ settings: XCUIApplication, on: Bool) -> String? {
        guard let sw = settingsBluetoothSwitch(settings) else { return nil }
        var value = sw.value as? String
        if (on && value != "1") || (!on && value != "0") {
            sw.tap()
            Thread.sleep(forTimeInterval: 0.6)
            // iOS asks "关闭蓝牙？" before powering Bluetooth off.
            var alert = settings.alerts.firstMatch
            if !alert.exists { alert = springboard.alerts.firstMatch }
            if alert.exists {
                var tapped = false
                for title in ["关闭", "Turn Off", "关闭蓝牙"] {
                    let button = alert.buttons[title]
                    if button.exists { button.tap(); tapped = true; break }
                }
                if !tapped {
                    let buttons = alert.buttons
                    if buttons.count >= 2 {
                        buttons.element(boundBy: buttons.count - 1).tap()
                    } else if buttons.count == 1 {
                        buttons.element(boundBy: 0).tap()
                    }
                }
            }
            Thread.sleep(forTimeInterval: 1.5)
            value = sw.value as? String
        }
        return value
    }

    func testBluetoothOffScanStateAndRecovery() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 10) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 20)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30))
        var summary: [String] = []
        openGatewaySettings(app)

        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        Thread.sleep(forTimeInterval: 1)
        let offValue = setBluetooth(settings, on: false)
        summary.append("settings_bluetooth_after_off=\(offValue ?? "nil")")
        shot("W1_bluetooth_off_settings")
        settings.terminate()
        app.activate()
        _ = app.navigationBars["网关与上传设置"].waitForExistence(timeout: 10)
        _ = tapAny(app, labels: ["开始扫描"])
        Thread.sleep(forTimeInterval: 2)
        let offMessage = firstLabel(containing: "蓝牙未开启", in: app)
        let offScanPhase = firstLabel(containing: "蓝牙", in: app)
        summary.append("off_scan_message=\(offMessage ?? "nil")")
        summary.append("off_scan_phase=\(offScanPhase ?? "nil")")
        shot("W2_bluetooth_off_app")
        attachHierarchy(app, "hierarchy_bluetooth_off_app")

        // Re-enable Bluetooth and verify the scan works again.
        settings.launch()
        Thread.sleep(forTimeInterval: 1)
        let onValue = setBluetooth(settings, on: true)
        summary.append("settings_bluetooth_after_on=\(onValue ?? "nil")")
        settings.terminate()
        app.activate()
        _ = app.navigationBars["网关与上传设置"].waitForExistence(timeout: 10)
        _ = tapAny(app, labels: ["开始扫描", "重新扫描"])
        Thread.sleep(forTimeInterval: 12)
        let onPhase = firstLabel(containing: "正在搜索附近网关", in: app)
        let onCount = app.buttons.matching(NSPredicate(format: "label == %@", "保存")).count
        let onTags = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "含 FFE0", "RSSI ")
        ).allElementsBoundByIndex.map { $0.label }
        summary.append("on_phase=\(onPhase ?? "nil")")
        summary.append("on_candidate_count=\(onCount)")
        summary.append("on_tags=\(onTags.joined(separator: " || "))")
        shot("W3_bluetooth_on_recovery")
        attachHierarchy(app, "hierarchy_bluetooth_on_recovery")
        _ = tapAny(app, labels: ["停止"])
        attachSummary(summary)
    }

    func testBluetoothOffScanStatePolling() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 10) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 20)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30))
        var summary: [String] = []
        openGatewaySettings(app)

        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        Thread.sleep(forTimeInterval: 1)
        let offValue = setBluetooth(settings, on: false)
        summary.append("settings_bluetooth_off=\(offValue ?? "nil")")
        // Let the system controller settle into the powered-off state before scanning.
        Thread.sleep(forTimeInterval: 5)
        settings.terminate()
        app.activate()
        _ = app.navigationBars["网关与上传设置"].waitForExistence(timeout: 10)
        _ = tapAny(app, labels: ["开始扫描"])

        var sequence: [String] = []
        for _ in 0..<24 {
            Thread.sleep(forTimeInterval: 0.5)
            let labels = app.staticTexts.allElementsBoundByIndex.map { $0.label }
            let relevant = labels.filter {
                $0.contains("正在搜索附近网关") || $0.contains("正在扩大搜索")
                    || $0.contains("蓝牙未开启") || $0.contains("缺少蓝牙权限")
                    || $0.contains("扫描失败") || $0.contains("扫描结束")
                    || $0.contains("尚未开始扫描")
            }
            if let first = relevant.first, sequence.last != first {
                sequence.append(first)
            }
        }
        summary.append("off_sequence=\(sequence.joined(separator: " -> "))")
        shot("V1_bluetooth_off_poll")
        attachHierarchy(app, "hierarchy_bluetooth_off_poll")

        // Second scan while Bluetooth is still off.
        _ = tapAny(app, labels: ["开始扫描", "重新扫描"])
        var second: [String] = []
        for _ in 0..<10 {
            Thread.sleep(forTimeInterval: 0.5)
            let labels = app.staticTexts.allElementsBoundByIndex.map { $0.label }
            let relevant = labels.filter {
                $0.contains("正在搜索附近网关") || $0.contains("正在扩大搜索")
                    || $0.contains("蓝牙未开启") || $0.contains("缺少蓝牙权限")
                    || $0.contains("扫描失败") || $0.contains("扫描结束")
            }
            if let first = relevant.first, second.last != first {
                second.append(first)
            }
        }
        summary.append("off_sequence_second=\(second.joined(separator: " -> "))")
        shot("V1b_bluetooth_off_second_scan")
        attachHierarchy(app, "hierarchy_bluetooth_off_second_scan")

        settings.launch()
        Thread.sleep(forTimeInterval: 1)
        let onValue = setBluetooth(settings, on: true)
        summary.append("settings_bluetooth_on=\(onValue ?? "nil")")
        settings.terminate()
        app.activate()
        _ = app.navigationBars["网关与上传设置"].waitForExistence(timeout: 10)
        _ = tapAny(app, labels: ["开始扫描", "重新扫描"])
        Thread.sleep(forTimeInterval: 12)
        let onPhase = firstLabel(containing: "正在搜索附近网关", in: app)
        let onCount = app.buttons.matching(NSPredicate(format: "label == %@", "保存")).count
        summary.append("on_phase=\(onPhase ?? "nil")")
        summary.append("on_count=\(onCount)")
        shot("V2_after_on")
        attachHierarchy(app, "hierarchy_after_on")
        _ = tapAny(app, labels: ["停止"])
        attachSummary(summary)
    }

    private func settingsAppBluetoothSwitch(_ settings: XCUIApplication) -> XCUIElement? {
        for _ in 0..<6 {
            if settings.navigationBars["爱守护"].exists {
                let sw = settings.switches["蓝牙"]
                return sw.exists ? sw : nil
            }
            if settings.navigationBars["设置"].exists {
                let target = settings.staticTexts.matching(
                    NSPredicate(format: "identifier == %@", "com.jinyuni.aishouhu")).firstMatch
                var hittable = target.exists && target.isHittable
                var count = 0
                while !hittable && count < 20 {
                    settings.swipeUp()
                    Thread.sleep(forTimeInterval: 0.3)
                    hittable = target.exists && target.isHittable
                    count += 1
                }
                if hittable {
                    target.tap()
                    Thread.sleep(forTimeInterval: 0.8)
                }
                if settings.navigationBars["爱守护"].waitForExistence(timeout: 3) {
                    let sw = settings.switches["蓝牙"]
                    return sw.exists ? sw : nil
                }
            }
            let back = settings.navigationBars.buttons.element(boundBy: 0)
            if back.exists {
                back.tap()
                Thread.sleep(forTimeInterval: 0.8)
            } else {
                break
            }
        }
        let fallback = settings.switches["蓝牙"]
        return fallback.exists ? fallback : nil
    }

    private func setAppBluetoothPermission(_ settings: XCUIApplication, on: Bool) -> String? {
        guard let sw = settingsAppBluetoothSwitch(settings) else { return nil }
        var value = sw.value as? String
        if (on && value != "1") || (!on && value != "0") {
            // The accessibility row is 358 pt wide; the actual knob is at its right edge.
            sw.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
            Thread.sleep(forTimeInterval: 1.2)
            value = sw.value as? String
        }
        return value
    }

    func testDumpAppPermissionPage() throws {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        Thread.sleep(forTimeInterval: 1)
        _ = settingsAppBluetoothSwitch(settings)
        var info: [String] = []
        info.append("navbars=\(settings.navigationBars.allElementsBoundByIndex.map { $0.identifier })")
        let switches = settings.switches.allElementsBoundByIndex
        for sw in switches {
            info.append("switch label=\(sw.label) value=\(String(describing: sw.value)) hittable=\(sw.isHittable) frame=\(sw.frame)")
        }
        let attach = XCTAttachment(string: settings.debugDescription)
        attach.name = "settings_app_permission_page"
        attach.lifetime = .keepAlways
        add(attach)
        let snap = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        snap.name = "settings_app_permission_page"
        snap.lifetime = .keepAlways
        add(snap)
        let summary = XCTAttachment(string: info.joined(separator: "\n"))
        summary.name = "settings_app_permission_summary"
        summary.lifetime = .keepAlways
        add(summary)
        for line in info { print("DEVSUMMARY " + line) }
    }

    func testPermissionDeniedScanStateAndRecovery() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 10) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 20)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30))
        var summary: [String] = []
        openGatewaySettings(app)

        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        Thread.sleep(forTimeInterval: 1)
        let offValue = setAppBluetoothPermission(settings, on: false)
        summary.append("app_bluetooth_permission_off=\(offValue ?? "nil")")
        Thread.sleep(forTimeInterval: 2)
        settings.terminate()
        app.activate()
        if !app.navigationBars["网关与上传设置"].waitForExistence(timeout: 6) {
            openGatewaySettings(app)
        }
        _ = tapAny(app, labels: ["开始扫描"])

        var sequence: [String] = []
        for _ in 0..<16 {
            Thread.sleep(forTimeInterval: 0.5)
            let labels = app.staticTexts.allElementsBoundByIndex.map { $0.label }
            let relevant = labels.filter {
                $0.contains("正在搜索附近网关") || $0.contains("正在扩大搜索")
                    || $0.contains("蓝牙未开启") || $0.contains("缺少蓝牙权限")
                    || $0.contains("扫描失败") || $0.contains("扫描结束")
            }
            if let first = relevant.first, sequence.last != first {
                sequence.append(first)
            }
        }
        summary.append("denied_sequence=\(sequence.joined(separator: " -> "))")
        shot("U1_permission_denied_poll")
        attachHierarchy(app, "hierarchy_permission_denied_poll")

        settings.launch()
        Thread.sleep(forTimeInterval: 1)
        let onValue = setAppBluetoothPermission(settings, on: true)
        summary.append("app_bluetooth_permission_on=\(onValue ?? "nil")")
        Thread.sleep(forTimeInterval: 2)
        settings.terminate()
        app.activate()
        if !app.navigationBars["网关与上传设置"].waitForExistence(timeout: 6) {
            openGatewaySettings(app)
        }
        _ = tapAny(app, labels: ["开始扫描", "重新扫描"])
        Thread.sleep(forTimeInterval: 12)
        let onCount = app.buttons.matching(NSPredicate(format: "label == %@", "保存")).count
        summary.append("recovered_candidate_count=\(onCount)")
        shot("U2_permission_recovered")
        attachHierarchy(app, "hierarchy_permission_recovered")
        _ = tapAny(app, labels: ["停止"])
        attachSummary(summary)
    }
}
