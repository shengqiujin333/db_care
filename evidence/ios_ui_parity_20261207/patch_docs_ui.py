from pathlib import Path

p = Path('artifacts/ios_implementation.md')
t = p.read_text(encoding='utf-8')
if not t.endswith('\n'):
    t += '\n'
t += """
## 31. 界面与交互对等（`dengbei14/ios/ui-parity/v1`，2026-12-07）

- **首页**：卡片墙/空态、四态 chip、最新温湿度、30 点温度 sparkline、相对读取时间、当前报警文案、
  未绑定网关入口；启动时从 SQLite 恢复最新读数仅用于展示。
- **详情**：`DeviceDetailView` 最新读数（>35.0 ℃ 红色“· 高温”）、规则原文、自绘双轴图（-30..70 ℃/0..100 %RH、
  35 ℃ 虚线、HH:mm、末点数值）、≤24 h 范围校验、最近 24 h 报警列表/空态。
- **设定**：全局/每设备选择、8 个数值 + 4 开关、默认值只重置输入、0..100 两位小数校验、全局/独立保存提示。
- **我的/账户**：登录状态、12 位网关编码保存/扫码/未登录提示、传感器 8 位编码+别称注册/扫码/≤9、
  账户注册/登录/退出/注销/验证码倒计时/LOGIN_CNT/忘记密码/联系；`AccountService` 复用既有 HTTP 路径。
- **传感器列表**：计数、单项/多选批量删除、参数清理、空态。
- **报告**：Core `DailyReportGenerator` 使用真实 `dailyStats`/`alarm_events` 生成昨日报告并缓存；手动生成/重新生成、
  空态、生成中禁用；无设备不覆盖缓存。
- **扫码**：AVFoundation 二维码/条码，相机权限拒绝可见降级；深色模式 assets 已提供。
- **验证**：Core `swift test` **234/0**；86 个 Swift 文件结构检查 0 失败；Debug/clean build 成功；
  模拟器浅色/深色与真机 iPhone 13 的导航/空态 UI 用例均 `TEST SUCCEEDED`，截图见
  `evidence/ios_ui_parity_20261207/screenshots/`。
- **NOT EXECUTED**：真机有数据态/图表/报警列表、真机设定输入保存、真实账户/验证码、真机扫码、真机深色/多尺寸、
  真实昨日报告数据；无受控输入/账号/实物条件，未用占位数据替代。`IOS-MQTT-01`/`IOS-UPL-01` 仍为 APPROVED_DEFERRED。
"""
p.write_text(t, encoding='utf-8', newline='\n')

p = Path('ios/README.md')
t = p.read_text(encoding='utf-8')
old = """## 9. 敏感信息约束
"""
new = """### 7.5 界面与交互对等增量（`ui-parity/v1`，2026-12-07）

| 项目 | 结果 |
| --- | --- |
| Core `swift test` | **234 / 0**（新增 UI 规则/报告生成 6 项） |
| Debug 构建 / `clean build` | `** BUILD SUCCEEDED **` |
| 结构检查 | 86 个 Swift 文件，0 失败 |
| 模拟器 UI（浅色/深色） | 导航/空态用例 `TEST SUCCEEDED` |
| 真机 iPhone 13 UI | 导航/空态用例 `TEST SUCCEEDED`（截图见证据目录） |
| 有数据态/表单提交/真实账户/扫码/真机深色 | **NOT EXECUTED**（无网关数据/测试账号/实物条件） |

证据：`evidence/ios_ui_parity_20261207/verification_note.md`、`screenshots/`。

## 9. 敏感信息约束
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')
print('docs updated')
