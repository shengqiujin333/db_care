from pathlib import Path

p = Path('evidence/ios_report_background_20261213/verification_note.md')
t = p.read_text(encoding='utf-8')
t += """

## 9. 独立复验 F1–F3 修复（2026-12-12）

复验报告：`evidence/ios_report_verify_20261212/test_report.md`（TEST_FAIL：F1 宿主覆盖、F2 手动进度/禁用、F3 标题重复/入口空态）。

- **F1 宿主覆盖**：`UIParityRulesTests` 新增 3 项：
  - 多设备（a1 无样本 / a2 10 条 / 床头 48 条）排序、总数 35/9、逐设备无样本、
    紧急≥1、下降≥3、超限≥5、样本<24 全部建议；
  - 超限阈值边界 4（不建议）与 5（建议），样本 24 不触发样本<24；
  - 多设备无样本时两段“昨日无上报”、0 条上报、无“采样 0 条”。
  交付宿主套件 **244 tests / 0 failures**。
- **F2 进度/禁用**：入口与报告页生成前先让 SwiftUI 渲染“生成中…/禁用”，再执行同步 SQLite 统计；
  报告页生成完成后保留 0.8 s 可见完成前进度再恢复。新增
  `testReportProgressAndDisable`，模拟器 **TEST SUCCEEDED**（`simulator_report_progress.log`）：
  观察到“生成中…”且按钮禁用，随后恢复。真机本轮 UI 自动化初始化超时
  （`Timed out while enabling automation mode`，非产品断言），记为 **NOT EXECUTED**
  （`device_report_progress_attempt.log`）。
- **F3 标题重复**：报告页正文卡移除重复的标题行；缓存文本仍包含标题，页面标题只出现一次。
  入口保持“立即生成再打开报告页”（任务要求），未改为仅打开缓存；此低优先级差异保留并在复验报告说明。
- 其余 AC（窗口/文本/缓存/通知允许/拒绝/无样本/无设备/前台补做/后台未触发）沿用本轮与复验报告证据；
  后台实际触发仍为 **NOT TRIGGERED（观察窗口内未运行）**，不写成通过。
"""
p.write_text(t, encoding='utf-8', newline='\n')

p = Path('artifacts/ios_implementation.md')
t = p.read_text(encoding='utf-8')
idx = t.find('## 33.')
assert idx > 0
t = t[:idx] + """## 33. 早起报告与后台任务（`dengbei14/ios/report-background/v1`，2026-12-13）

- **Core**：`Report/ReportWindow.swift`（昨日本地窗口、日期键、HH:mm 解析、下次 07:00、补做条件）；
  `DailyReportGenerator` 文本/建议规则；统计窗口改用 `startOfDay`/日历加减，覆盖 DST/月末/闰日。
- **App**：`Platform/Report/ReportCoordinator.swift`（BGTaskScheduler refresh/processing 注册/取消/提交、
  启动/回前台补做、同日去重、缓存、通知、通知点击路由）；`Platform/Background/AppDelegate.swift` 启动期注册；
  `AppState`/`ReportView` 接线；入口与页面生成显示进度/禁用。
- **验证**：Mac `swift test` **244/0**（新增 ReportWindow 7 项、报告多设备/阈值边界/多设备无样本 3 项）；
  Debug/clean build 成功；模拟器手动生成与进度/禁用用例 `TEST SUCCEEDED`；真机手动生成此前通过，
  本轮进度用例因 UI 自动化初始化超时 **NOT EXECUTED**。
- **后台实际触发**：**NOT TRIGGERED**（真机 04:40 退后台、04:45 排队，至 04:59 未运行；不伪造通过）。
- **NOT EXECUTED**：真机 BGTask 触发、自动通知投递/点击、通知拒绝自动生成、锁屏/勿扰矩阵；沿用复验报告。
  `IOS-MQTT-01`/`IOS-UPL-01` 仍为 APPROVED_DEFERRED。
""" 
p.write_text(t, encoding='utf-8', newline='\n')

p = Path('ios/README.md')
t = p.read_text(encoding='utf-8')
start = t.find('### 7.6')
end = t.find('## 9. 敏感信息约束')
assert start > 0 and end > start
section = """### 7.6 早起报告与后台任务增量（`report-background/v1`，2026-12-13）

| 项目 | 结果 |
| --- | --- |
| Core `swift test` | **244 / 0**（ReportWindow 7 + 报告多设备/阈值/无样本 3） |
| Debug 构建 / `clean build` | `** BUILD SUCCEEDED **` |
| 模拟器手动生成/进度禁用 | `TEST SUCCEEDED` |
| 真机手动生成（复验） | 已由独立验证执行；本轮进度用例 UI 自动化超时 **NOT EXECUTED** |
| BGTask 真机实际触发 | **NOT TRIGGERED**（观察窗口内未运行） |
| `IOS-MQTT-01` / `IOS-UPL-01` | **NOT EXECUTED (APPROVED_DEFERRED)** |

证据：`evidence/ios_report_background_20261213/verification_note.md`。

"""
t = t[:start] + section + t[end:]
p.write_text(t, encoding='utf-8', newline='\n')
print('docs F1-F3 updated')
