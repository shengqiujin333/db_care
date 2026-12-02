#!/usr/bin/env python3
"""重写 MQTT 真机用例：滚动到 MQTT 区块、记录所有可区分状态与层级。"""
from pathlib import Path

path = Path("evidence/ios_mqtt_upload_20261202/harness/TesterUITests/TesterShellUITests.swift")
text = path.read_text(encoding="utf-8")
marker = "    func testMqttTlsAndConnAckNegative() throws {"
index = text.find(marker)
assert index > 0, "test not found"
prefix = text[:index].rstrip()
new_method = r'''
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
        if app.staticTexts["网关身份"].exists { app.staticTexts["网关身份"].tap() }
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
        for _ in 0..<40 {
            for title in stateTitles where app.staticTexts[title].exists {
                if !seen.contains(title) { seen.append(title) }
                if title != "连接中" { terminal = title }
            }
            if terminal != nil { break }
            Thread.sleep(forTimeInterval: 1)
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
            terminal == "认证失败" || terminal == "已联网" || terminal == "TLS 失败",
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
'''
path.write_text(prefix + "\n" + new_method, encoding="utf-8")
print("rewrote test")
