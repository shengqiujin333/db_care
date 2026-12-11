from pathlib import Path
p = Path('evidence/ios_ui_parity_20261207/uitest_harness_ui/TesterUITests/TesterShellUITests.swift')
t = p.read_text(encoding='utf-8')
old = """        let entry = app.buttons["查看今日报告"]
        entry.tap()
        let entryProgress = app.buttons["生成中…"].waitForExistence(timeout: 1.0)
        let entryProgressText = app.staticTexts["生成中…"].exists
        let entryDisabled = !entry.isEnabled
        XCTAssertTrue(entryProgress || entryProgressText, "入口未显示生成中")
        XCTAssertTrue(entryDisabled, "入口生成时未禁用")
"""
new = """        let entry = app.buttons["查看今日报告"]
        entry.tap()
        let entryProgressButton = app.buttons["生成中…"]
        let entryProgress = entryProgressButton.waitForExistence(timeout: 1.0)
        let entryProgressText = app.staticTexts["生成中…"].exists
        let entryDisabled = entryProgress ? !entryProgressButton.isEnabled : false
        XCTAssertTrue(entryProgress || entryProgressText, "入口未显示生成中")
        XCTAssertTrue(entryDisabled, "入口生成时未禁用")
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')
print('test fixed')
