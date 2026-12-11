from pathlib import Path

p = Path('evidence/ios_report_background_20261213/verification_note.md')
t = p.read_text(encoding='utf-8')
t += """

## 10. 最终复验修复状态（F1/F2/F3，2026-12-12）

- **F1（宿主覆盖）**：新增多设备排序/总数、无样本设备、紧急/下降/超限/样本<24 建议、
  超限 4 vs 5 边界、多设备无样本共 3 项；交付宿主 **244/0**。
- **F2（进度/禁用）**：报告页在生成前先渲染“生成中…/禁用”，完成后保留 0.8 s 再恢复；
  模拟器 `testReportProgressAndDisable` **TEST SUCCEEDED**，观察到按钮禁用且随后恢复
  （`simulator_report_progress.log`）。真机同用例两次因 XCTest
  `Timed out while enabling automation mode` / “Test runner never began executing tests” 无法开始
  （`device_report_progress_attempt.log`），记为 **NOT EXECUTED**，不写成通过。
- **F3（入口/标题）**：`查看今日报告` 先打开报告页（显示缓存/空态）；仅当无缓存时页面自动生成，
  生成时显示进度；正文卡移除重复标题，标题只出现一次。该流程避免“入口静默生成”使空态不可见。
- 其他 AC 与未执行项沿用前文；真机 BGTask 实际触发仍为 **NOT TRIGGERED**。
"""
p.write_text(t, encoding='utf-8', newline='\n')

p = Path('artifacts/ios_implementation.md')
t = p.read_text(encoding='utf-8')
idx = t.find('## 33.')
assert idx > 0
t = t[:idx] + """## 33. 早起报告与后台任务（`dengbei14/ios/report-background/v1`，2026-12-13）

- **Core**：`Report/ReportWindow.swift`（昨日本地窗口、日期键、HH:mm 解析、下次 07:00、补做条件）；
  `DailyReportGenerator` 文本/建议规则；统计窗口使用 `startOfDay`/日历加减，覆盖 DST/月末/闰日。
- **App**：`ReportCoordinator`（BGTaskScheduler refresh/processing 注册/取消/提交、启动/回前台补做、
  同日去重、缓存、通知、点击路由）；`AppDelegate` 启动期注册；`ReportView` 缓存/空态/生成进度/禁用。
  入口先打开报告页，无缓存时页面自动生成；正文不再重复标题。
- **验证**：Mac `swift test` **244/0**（ReportWindow 7 + 报告多设备/阈值/无样本 3）；Debug/clean build 成功；
  模拟器报告手动生成与进度/禁用用例 `TEST SUCCEEDED`；真机进度用例因 XCTest 自动化初始化超时
  **NOT EXECUTED**（已有真机手动生成/通知证据来自上轮独立验证）。
- **后台实际触发**：**NOT TRIGGERED**（真机 04:40 退后台、04:45 排队，至 04:59 未运行）。
- **NOT EXECUTED**：真机 BGTask 触发、自动通知投递/点击、通知拒绝自动生成、锁屏/勿扰矩阵；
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
| 真机进度用例 | **NOT EXECUTED**（XCTest 自动化初始化超时，非产品断言） |
| 真机 BGTask 实际触发 | **NOT TRIGGERED**（观察窗口内未运行） |
| `IOS-MQTT-01` / `IOS-UPL-01` | **NOT EXECUTED (APPROVED_DEFERRED)** |

证据：`evidence/ios_report_background_20261213/verification_note.md`。

"""
t = t[:start] + section + t[end:]
p.write_text(t, encoding='utf-8', newline='\n')
print('docs final status updated')
