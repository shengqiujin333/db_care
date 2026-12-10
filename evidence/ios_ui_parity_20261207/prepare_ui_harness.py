import shutil
from pathlib import Path

src = Path('evidence/ios_ble_verify_20261202/uitest_harness_tester')
dst = Path('evidence/ios_ui_parity_20261207/uitest_harness_ui')
if dst.exists():
    shutil.rmtree(dst)
shutil.copytree(src, dst)

test_file = dst / 'TesterUITests' / 'TesterShellUITests.swift'
t = test_file.read_text(encoding='utf-8')
marker = t.rfind('}')
assert marker > 0

method = '''
    func testUIParityNavigationAndEmptyStates() {
        let app = XCUIApplication(bundleIdentifier: bundleId)
        app.launch()

        if app.buttons["同意并继续"].waitForExistence(timeout: 20) {
            app.buttons["同意并继续"].tap()
            _ = answerSystemAlert(allow: true, timeout: 20)
        }
        XCTAssertTrue(app.tabBars.buttons["首页"].waitForExistence(timeout: 20))
        shot("U1_home")

        app.tabBars.buttons["设定"].tap()
        XCTAssertTrue(app.navigationBars["设定"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["守护时间（小时）"].waitForExistence(timeout: 10))
        shot("U2_settings")

        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        shot("U3_profile")

        XCTAssertTrue(tapAny(app, labels: ["注册 / 登录", "账户管理"]), "账户入口不可达")
        XCTAssertTrue(app.navigationBars["注册 / 登录"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["手机号与验证码"].waitForExistence(timeout: 10))
        shot("U4_account")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        XCTAssertTrue(tapAny(app, labels: ["打开传感器列表"]), "传感器列表入口不可达")
        XCTAssertTrue(app.navigationBars["传感器列表"].waitForExistence(timeout: 10))
        shot("U5_sensor_list_empty")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        XCTAssertTrue(tapAny(app, labels: ["查看今日报告"]), "报告入口不可达")
        XCTAssertTrue(app.navigationBars["早起报告"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["生成报告"].waitForExistence(timeout: 10))
        app.buttons["生成报告"].tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        shot("U6_report_empty")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        XCTAssertTrue(tapAny(app, labels: ["网关与上传设置"]), "网关设置入口不可达")
        XCTAssertTrue(app.navigationBars["网关与上传设置"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["网关身份"].waitForExistence(timeout: 10))
        shot("U7_gateway_settings")
    }
'''
t = t[:marker] + method + t[marker:]
test_file.write_text(t, encoding='utf-8', newline='\n')
print('harness prepared', dst)
