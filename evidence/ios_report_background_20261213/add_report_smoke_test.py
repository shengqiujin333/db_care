from pathlib import Path
p = Path('evidence/ios_ui_parity_20261207/uitest_harness_ui/TesterUITests/TesterShellUITests.swift')
t = p.read_text(encoding='utf-8')
marker = t.rfind('}')
assert marker > 0
method = '''
    func testReportManualGenerationSmoke() {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertTrue(scrollToElement(app, app.buttons["查看今日报告"]), "报告入口不可达")
        app.buttons["查看今日报告"].tap()
        XCTAssertTrue(app.navigationBars["早起报告"].waitForExistence(timeout: 10))
        let generate = app.buttons["生成报告"].exists ? app.buttons["生成报告"] : app.buttons["重新生成"]
        XCTAssertTrue(generate.waitForExistence(timeout: 10), "缺少生成按钮")
        generate.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        XCTAssertTrue(app.navigationBars["早起报告"].exists, "生成后页面异常退出")
        let generated = app.staticTexts["报告已生成"].exists
            || app.staticTexts["暂无设备数据。"].exists
            || app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "报告生成失败")).firstMatch.exists
        XCTAssertTrue(generated, "缺少生成结果提示")
        XCTAssertTrue(app.buttons["重新生成"].exists || app.buttons["生成报告"].exists, "按钮未恢复")
        shot("RB1_report_manual_generation")
    }
'''
t = t[:marker] + method + t[marker:]
p.write_text(t, encoding='utf-8', newline='\n')
print('report test added')
