from pathlib import Path

# 1) artifacts/ios_implementation.md 追加 §29
p = Path('artifacts/ios_implementation.md')
t = p.read_text(encoding='utf-8')
if not t.endswith('\n'):
    t += '\n'
t += '''
## 29. 报警与静音（`dengbei14/ios/alarm-silence/v1`，2026-12-04）

- **Core 新增**：`Alarm/AlarmEvaluator.swift`、`Alarm/AlarmEpisodeTracker.swift`、`Alarm/AlarmEpisodeStore.swift`、
  `Alarm/AlarmNotification.swift`、`Alarm/AlarmSilenceController.swift`、`Reading/ReadingProcessingPipeline.swift`。
  判定、episode 去重、持久化与管线顺序均为纯逻辑，可在宿主复现。
- **App 新增/改动**：`Platform/Alarm/AlarmController.swift`（循环音频 + 1.7 s 震动 + `alarm` 通知类别/“停止报警”动作）、
  `Platform/Alarm/WindowTapSilencer.swift`（窗口级单击静音，不吞按钮/导航/页签）、`Resources/alarm.wav`（自生成 44 144 B）；
  `ReadingPipeline` 改为实现 `AlarmPipelineEnvironment`，把 Core 管线接到 SQLite/参数簿/报警控制器；
  `LocalDataStore` 增加参数解析、基准查询、`alarm_events` 写入、episode 存取与守护边界清理、24 h 报警记录；
  `HomeView` 增加报警横幅/停止按钮、卡片严重级别与真实报警记录；`AppState` 接线并在守护停止/到期静音。
- **顺序**：基准 → 判定 → 卡片报警 → `alarm_events` → 守护门控入库 → 上传入队 → 卡片读数 → 普通副作用；
  紧急每次提醒，普通 episode 仅在至少一项副作用成功后消费（与 Android 的“先 `fired=true` 再尝试”有意不同）。
- **测试**：Mac `swift test` **228/0**（含 clean）；Debug 与 `clean build` 均 `BUILD SUCCEEDED`；
  69 个 Swift 文件 tree-sitter 检查 0 失败；模拟器 UI 用例复跑通过。
- **自检修复**：SwiftUI 根容器 `simultaneousGesture` 会破坏页签/导航点击 → 改为窗口级
  `UITapGestureRecognizer`（`cancelsTouchesInView=false`，允许同时识别）。
- **证据**：`evidence/ios_alarm_silence_20261203/verification_note.md`。
- **NOT EXECUTED**：真机受控报警/音频/震动/通知动作与锁屏矩阵（本增量无受控读数入口，待
  `integration-fixture/v1` 后复测）；`IOS-MQTT-01`/`IOS-UPL-01` 仍为人工批准的延期项，不写成通过。
'''
p.write_text(t, encoding='utf-8', newline='\n')

# 2) ios/README.md：目录、验证、限制
p = Path('ios/README.md')
t = p.read_text(encoding='utf-8')

old = '''### 1.3 MQTT 与云上传（`mqtt-upload/v1`）
'''
new = '''### 1.3 MQTT 与云上传（`mqtt-upload/v1`）
'''
# 1.3 之后追加 1.4：找到 1.3 小节末尾（下一个 ##）
i = t.find(old)
j = t.find('\n## 2.', i)
assert i != -1 and j != -1
addition = '''
### 1.4 报警与静音（`alarm-silence/v1`，2026-12-04）

- `Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/`：判定、episode 去重/持久化、通知文案、副作用状态机；
- `Packages/AiShouHuCore/Sources/AiShouHuCore/Reading/ReadingProcessingPipeline.swift`：固定顺序的读数管线；
- `AiShouHu/Platform/Alarm/AlarmController.swift`：循环音频/周期震动/通知类别与“停止报警”动作；
- `AiShouHu/Platform/Alarm/WindowTapSilencer.swift`：窗口级单击静音（不影响按钮/导航/页签）；
- `AiShouHu/Resources/alarm.wav`：自生成报警音，随包。
'''
t = t[:j] + addition + t[j:]

old = '''- 解码后的读数尚未入库/展示（读数管线属后续增量）；
- 基线界面不显示任何读数（未收到显示 `--`），不显示“离线”、光照值或上报原因；
'''
new = '''- 读数已按守护门控入库/展示并接入报警；未收到仍显示 `--`，不显示“离线”、光照值或上报原因；
- 后台/锁屏/勿扰不保证循环音与震动；无 critical alert entitlement；已投递通知不可撤回；
- 真机受控报警/音频/震动/通知动作尚未执行（本增量无受控读数入口，待 fixture 增量后复测）；
'''
assert old in t
t = t.replace(old, new, 1)

old = '''- 基线中的守护按钮、账号、扫描、参数编辑、报告生成等入口为可见但未接线的明确说明，
  不提供假的成功路径，也不写入伪造状态。
'''
new = '''- 账号、参数编辑、报告生成等入口仍为后续增量；可见但未接线处均有明确说明，
  不提供假的成功路径，也不写入伪造状态。
- 模拟器 UI 自检曾发现 SwiftUI 根手势导致页签/导航不可点，已改为窗口级手势并复跑通过。
'''
assert old in t
t = t.replace(old, new, 1)

old = '''## 9. 敏感信息约束
'''
new = '''### 7.4 报警与静音增量（`alarm-silence/v1`，2026-12-04）

| 项目 | 结果 |
| --- | --- |
| Mac `swift test` | **228 / 0**（clean 重跑同；新增 53 个报警用例） |
| Debug 构建 / `clean build` | `** BUILD SUCCEEDED **` |
| 产物 | `alarm.wav` 44 144 B 已随包；Alarm 符号存在；CA 仍 1 512 B |
| 模拟器 UI 自检 | `testGatewayScanUnavailableStateIsVisible` → `TEST SUCCEEDED` |
| 真机签名/安装/启动 | 成功（加入报警模块后启动无崩溃） |
| 真机报警/静音受控检查 | **NOT EXECUTED**（无受控读数入口） |
| `IOS-MQTT-01` / `IOS-UPL-01` | **NOT EXECUTED (APPROVED_DEFERRED)** |

证据：`evidence/ios_alarm_silence_20261203/verification_note.md`。

## 9. 敏感信息约束
'''
assert old in t
t = t.replace(old, new, 1)

p.write_text(t, encoding='utf-8', newline='\n')
print('docs updated')
