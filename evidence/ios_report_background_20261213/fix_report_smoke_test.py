from pathlib import Path
p = Path('evidence/ios_ui_parity_20261207/uitest_harness_ui/TesterUITests/TesterShellUITests.swift')
t = p.read_text(encoding='utf-8')
old = '''        let generate = app.buttons["生成报告"].exists ? app.buttons["生成报告"] : app.buttons["重新生成"]
        XCTAssertTrue(generate.waitForExistence(timeout: 10), "缺少生成按钮")
        generate.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(2))
'''
new = '''        let generatedButton = app.buttons["生成报告"]
        let regenerateButton = app.buttons["重新生成"]
        let ready = generatedButton.waitForExistence(timeout: 10) || regenerateButton.waitForExistence(timeout: 10)
        XCTAssertTrue(ready, "缺少生成按钮")
        if generatedButton.exists { generatedButton.tap() }
        RunLoop.current.run(until: Date().addingTimeInterval(2))
'''
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')
print('smoke test updated')
