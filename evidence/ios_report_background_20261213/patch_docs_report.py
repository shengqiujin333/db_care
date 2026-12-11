from pathlib import Path

p = Path('artifacts/ios_implementation.md')
t = p.read_text(encoding='utf-8')
idx = t.find('## 33.')
assert idx > 0
section = """## 33. 早起报告与后台任务（`dengbei14/ios/report-background/v1`，2026-12-13）

- **Core**：`Report/ReportWindow.swift`（昨日本地窗口、日期键、HH:mm 解析、下次 07:00、补做条件）；
  `DailyReportGenerator` 既有文本/建议规则保持不变；统计窗口改用 `startOfDay`/日历加减，覆盖 DST/月末/闰日。
- **App**：`Platform/Report/ReportCoordinator.swift`（BGTaskScheduler refresh/processing 注册/取消/提交、
  启动/回前台补做、同日去重、缓存、通知、通知点击路由）；`Platform/Background/AppDelegate.swift` 启动期注册；
  `AppState` 接线；`ReportView` 走协调器手动生成。
- **验证**：Mac `swift test` **241/0**（新增 ReportWindow 7 项）；Debug/clean build 成功；
  模拟器与真机 iPhone 13 的手动报告生成 UI 用例均 `TEST SUCCEEDED`。
- **NOT EXECUTED**：真机 BGTask 实际触发、自动通知投递/点击、通知拒绝自动生成、锁屏/勿扰矩阵、真实昨日数据；
  未用调试器伪造 07:00 触发。`IOS-MQTT-01`/`IOS-UPL-01` 仍为 APPROVED_DEFERRED。
"""
t = t[:idx] + section
p.write_text(t, encoding='utf-8', newline='\n')

p = Path('ios/README.md')
t = p.read_text(encoding='utf-8')
start = t.find('### 7.6')
end = t.find('## 9. 敏感信息约束')
assert start > 0 and end > start
section = """### 7.6 早起报告与后台任务增量（`report-background/v1`，2026-12-13）

| 项目 | 结果 |
| --- | --- |
| Core `swift test` | **241 / 0**（新增 ReportWindow 7 项） |
| Debug 构建 / `clean build` | `** BUILD SUCCEEDED **` |
| 模拟器/真机手动报告生成 | `TEST SUCCEEDED` |
| BGTask 真机实际触发/自动通知 | **NOT EXECUTED**（系统调度窗口未到；未伪造触发） |
| 通知拒绝自动生成/锁屏矩阵 | **NOT EXECUTED** |
| `IOS-MQTT-01` / `IOS-UPL-01` | **NOT EXECUTED (APPROVED_DEFERRED)** |

证据：`evidence/ios_report_background_20261213/verification_note.md`。

"""
t = t[:start] + section + t[end:]
p.write_text(t, encoding='utf-8', newline='\n')
print('docs repaired')
