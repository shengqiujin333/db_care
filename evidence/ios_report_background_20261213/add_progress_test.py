from pathlib import Path
p = Path('evidence/ios_ui_parity_20261207/uitest_harness_ui/TesterUITests/TesterShellUITests.swift')
t = p.read_text(encoding='utf-8')
marker = t.rfind('}')
assert marker > 0
method = '''
    func testReportProgressAndDisable() {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        launchMain(app)
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertTrue(scrollToElement(app, app.buttons["查看今日报告"]), "报告入口不可达")
        let entry = app.buttons["查看今日报告"]
        entry.tap()
        let entryProgress = app.buttons["生成中…"].waitForExistence(timeout: 1.0)
        let entryProgressText = app.staticTexts["生成中…"].exists
        let entryDisabled = !entry.isEnabled
        XCTAssertTrue(entryProgress || entryProgressText, "入口未显示生成中")
        XCTAssertTrue(entryDisabled, "入口生成时未禁用")
        shot("RB4_entry_progress_disabled")

        XCTAssertTrue(app.navigationBars["早起报告"].waitForExistence(timeout: 30), "报告页不可达")
        let pageButton = app.buttons["重新生成"].exists ? app.buttons["重新生成"] : app.buttons["生成报告"]
        XCTAssertTrue(pageButton.waitForExistence(timeout: 10), "报告页生成按钮缺失")
        pageButton.tap()
        let pageProgress = app.buttons["生成中…"]
        let seen = pageProgress.waitForExistence(timeout: 1.0)
        let disabled = seen ? !pageProgress.isEnabled : false
        XCTAssertTrue(seen, "报告页未显示生成中")
        XCTAssertTrue(disabled, "报告页生成时按钮未禁用")
        shot("RB5_page_progress_disabled")
        XCTAssertTrue(
            app.buttons["重新生成"].waitForExistence(timeout: 30) || app.buttons["生成报告"].waitForExistence(timeout: 30),
            "生成后按钮未恢复"
        )
    }
'''
t = t[:marker] + method + t[marker:]
p.write_text(t, encoding='utf-8', newline='\n')
print('progress test added')
