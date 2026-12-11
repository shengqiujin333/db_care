from pathlib import Path
p = Path('evidence/ios_ui_parity_20261207/uitest_harness_ui/TesterUITests/TesterShellUITests.swift')
t = p.read_text(encoding='utf-8')
marker = t.rfind('}')
assert marker > 0
method = '''
    func testUIParityProfileRowButtonsIsolated() {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))

        let gatewayField = app.textFields["请输入网关编码（12 位）"]
        XCTAssertTrue(gatewayField.waitForExistence(timeout: 8), "缺少网关编码输入")
        setFieldValue(gatewayField, "12345")
        dismissKeyboard(app)
        XCTAssertTrue(scrollToElement(app, app.buttons["保存"]), "保存按钮不可达")
        app.buttons["保存"].tap()
        XCTAssertTrue(app.staticTexts["请输入12个字符"].waitForExistence(timeout: 6), "校验提示缺失")
        XCTAssertFalse(app.staticTexts["请将二维码放入框内扫描"].exists, "点击保存不应打开扫码页")
        shot("B1_save_does_not_open_scanner")

        setFieldValue(gatewayField, "000000000001")
        dismissKeyboard(app)
        let scans = app.buttons.matching(NSPredicate(format: "label == %@", "扫码"))
        XCTAssertEqual(scans.count, 2, "网关/传感器扫码入口数量异常")
        let first = scans.element(boundBy: 0)
        let second = scans.element(boundBy: 1)
        let gatewayScan = second.frame.minY < first.frame.minY ? second : first
        XCTAssertTrue(scrollToElement(app, gatewayScan), "网关扫码不可达")
        gatewayScan.tap()
        XCTAssertTrue(app.staticTexts["请将二维码放入框内扫描"].waitForExistence(timeout: 8), "扫码页未打开")
        XCTAssertFalse(app.staticTexts["mac 设置失败，请先登录"].exists, "点击扫码不应触发保存")
        shot("B2_scan_does_not_save")
        if app.buttons["关闭"].exists {
            app.buttons["关闭"].tap()
        } else {
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }

        XCTAssertTrue(scrollToElement(app, app.buttons["注册"]), "注册按钮不可达")
        app.buttons["注册"].tap()
        XCTAssertTrue(app.staticTexts["请输入传感器编码和别称"].waitForExistence(timeout: 6), "空输入提示缺失")
        XCTAssertFalse(app.staticTexts["请将二维码放入框内扫描"].exists, "点击注册不应打开扫码页")
        shot("B3_register_does_not_open_scanner")
    }
'''
t = t[:marker] + method + t[marker:]
p.write_text(t, encoding='utf-8', newline='\n')
print('isolation test added')
