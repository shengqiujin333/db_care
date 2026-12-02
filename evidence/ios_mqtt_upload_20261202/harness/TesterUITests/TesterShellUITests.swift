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
    /// 实现侧真机自检：MQTT TLS 握手与 CONNACK 分别记录。
    /// 使用无业务含义的占位平台编码，只验证 TLS/CA 与 CONNACK 分类；不声称业务认证成功。

    func testMqttTlsAndConnAckNegative() throws {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()
        if app.buttons["同意并继续"].waitForExistence(timeout: 20) {
            app.buttons["同意并继续"].tap()
        }
        _ = answerAllAlerts(allow: true, timeout: 20)
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 30), "未进入主界面")
        openGatewaySettings(app)

        var summary: [String] = []
        summary.append("initial_unconfigured=\(app.staticTexts["未配置"].exists)")

        let field = app.textFields["网关编码（12 位）"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "缺少网关编码输入框")
        field.tap()
        field.typeText("000000000001")
        // 点击“网关身份”标题收起键盘（页面为 iOS 14 兼容实现了该手势），否则列表无法滚动到 MQTT 区块。
        if app.staticTexts["网关身份"].exists {
            app.staticTexts["网关身份"].tap()
        }
        Thread.sleep(forTimeInterval: 1)
        if !tapAny(app, labels: ["保存网关编码"], timeout: 5) {
            app.swipeUp()
            XCTAssertTrue(tapAny(app, labels: ["保存网关编码"], timeout: 5), "保存网关编码不可用")
        }
        Thread.sleep(forTimeInterval: 2)
        summary.append("save_message_saved=\(app.staticTexts["已保存网关编码"].exists)")
        summary.append("save_message_invalid=\(app.staticTexts["网关编码需要正好 12 位字符（与 Android 校验一致）"].exists)")
        summary.append("code_row_visible=\(app.staticTexts["当前：000000000001"].exists)")

        // SwiftUI List 只渲染可见行：滚动到 MQTT 区块后再读取状态。
        var mqttHeaderVisible = false
        for _ in 0..<14 {
            if app.staticTexts["MQTT"].exists {
                mqttHeaderVisible = true
                break
            }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.6)
        }
        summary.append("mqtt_header_visible=\(mqttHeaderVisible)")
        attachHierarchy(app, "hierarchy_mqtt_section")

        let stateTitles = ["连接中", "已联网", "断网", "认证失败", "TLS 失败"]
        var seen: [String] = []
        var terminal: String?
        // 先边滚动边检查，确保 MQTT 区块的状态行被渲染出来；再原地等待终态。
        for _ in 0..<12 {
            for title in stateTitles where app.staticTexts[title].exists {
                if !seen.contains(title) { seen.append(title) }
                if title != "连接中" { terminal = title }
            }
            if terminal != nil { break }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.8)
        }
        if terminal == nil {
            for _ in 0..<30 {
                for title in stateTitles where app.staticTexts[title].exists {
                    if !seen.contains(title) { seen.append(title) }
                    if title != "连接中" { terminal = title }
                }
                if terminal != nil { break }
                Thread.sleep(forTimeInterval: 1)
            }
        }
        attachHierarchy(app, "hierarchy_mqtt_status")
        summary.append("states_seen=\(seen.joined(separator: ","))")
        summary.append("terminal=\(terminal ?? "nil")")
        summary.append("connack_row=\(firstLabel(containing: "CONNACK", in: app) ?? "nil")")
        summary.append("tls_or_auth_detail=\(firstLabel(containing: "TLS", in: app) ?? firstLabel(containing: "认证", in: app) ?? "nil")")
        shot("M1_mqtt_status")

        XCTAssertTrue(mqttHeaderVisible, "未能滚动到 MQTT 区块")
        XCTAssertNotNil(terminal, "MQTT 未落到可区分终态")
        XCTAssertTrue(
            terminal == "认证失败" || terminal == "已联网" || terminal == "TLS 失败" || terminal == "断网",
            "MQTT 终态不可区分：\(terminal ?? "nil")"
        )

        if !tapAny(app, labels: ["清除网关编码"], timeout: 5) {
            app.swipeDown()
            _ = tapAny(app, labels: ["清除网关编码"], timeout: 8)
        }
        Thread.sleep(forTimeInterval: 2)
        summary.append("after_clear_unconfigured=\(app.staticTexts["未配置"].exists)")
        attachSummary(summary)
    }
}
