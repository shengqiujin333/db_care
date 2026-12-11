from pathlib import Path

p = Path('evidence/ios_ui_parity_20261207/verification_note.md')
t = p.read_text(encoding='utf-8')
t += """

## 8. 独立复验 F-UI-01 修复（2026-12-12）

复验报告：`evidence/ios_ui_verify_20261210/test_report.md`（TEST_FAIL / F-UI-01）。

- **根因**：`ProfileView` 同一 Form 行的「保存/扫码」「注册/扫码」使用默认按钮样式，
  Form 行级点击会同时触发同行两个 action；一次点击既执行校验/保存又打开全屏扫码页，提示被遮挡。
- **修复**：四处按钮加 `.buttonStyle(BorderlessButtonStyle())` 隔离点击区域；
  `GatewaySettingsView` 的「开始扫描/停止」同样处理；扫码页补充导航栏「关闭」，避免相机正常时无法退出。
- **验证**：
  - 新增真机/模拟器用例 `testUIParityProfileRowButtonsIsolated`（测试工程副本）：
    非法编码点「保存」只显示“请输入12个字符”，不打开扫码页；点网关「扫码」只打开扫码页，
    不显示“mac 设置失败，请先登录”；空输入点「注册」只显示“请输入传感器编码和别称”，不打开扫码页。
  - iPhone 13 真机：**TEST SUCCEEDED**（`device_uitest_isolation.log`）。
  - 模拟器：**TEST SUCCEEDED**（`simulator_uitest_isolation.log`）。
  - Mac `swift test` 234/0、Debug/clean build 成功（修复后重跑）。
- 未执行项与既有延期不变（真实 MQTT/上传、真实账号等）；F-UI-01 修复不改变协议/数据/告警规则。
"""
p.write_text(t, encoding='utf-8', newline='\n')

p = Path('artifacts/ios_implementation.md')
t = p.read_text(encoding='utf-8')
if not t.endswith('\n'):
    t += '\n'
t += """
## 32. 独立复验 F-UI-01 修复（2026-12-12）

- **缺陷**：`ProfileView` 同一 Form 行的「保存/扫码」「注册/扫码」共享行级点击，一次点击同时触发保存/校验与扫码，
  全屏相机页遮挡用户提示。
- **修复**：相关按钮改用 `BorderlessButtonStyle()` 隔离点击区域；`GatewaySettingsView` 扫描/停止同样处理；
  扫码页增加「关闭」入口。
- **验证**：新增 `testUIParityProfileRowButtonsIsolated`，真机 iPhone 13 与模拟器均 `TEST SUCCEEDED`；
  Mac `swift test` 234/0、Debug/clean build 成功。截图/日志见 `evidence/ios_ui_parity_20261207/`。
- **未执行**：真实 MQTT/上传（APPROVED_DEFERRED）、真实账号/验证码等，仍按原证据标注。
"""
p.write_text(t, encoding='utf-8', newline='\n')

p = Path('ios/README.md')
t = p.read_text(encoding='utf-8')
old = """| 有数据态/表单提交/真实账户/扫码/真机深色 | **NOT EXECUTED**（无网关数据/测试账号/实物条件） |
"""
new = """| 有数据态/真实账户/扫码/真机深色 | **NOT EXECUTED**（无网关数据/测试账号/实物条件） |
| F-UI-01 同行按钮串扰 | 已修复（BorderlessButtonStyle + 扫码页关闭）；真机/模拟器隔离用例通过 |
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')
print('docs updated')
