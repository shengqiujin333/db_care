from pathlib import Path

# ---------- evidence note: append repair section ----------
p = Path('evidence/ios_alarm_silence_20261203/verification_note.md')
t = p.read_text(encoding='utf-8')
t += """

## 9. 独立复验 D1–D5 修复（2026-12-07）

复验报告：`evidence/ios_alarm_verify_20261204/test_report.md`（TEST_FAIL / MEASURED_DEFECT）。
保留既有告警实现，仅按反馈做最小修复；Core 判定/episode/管线语义、文案、阈值、900 s floor、守护门控未改。

| # | 缺陷 | 修复 | 验证 |
| --- | --- | --- | --- |
| D1 | 通知端口无条件返回 true，权限拒绝时仍消费 episode | `SystemAlarmSideEffectPort.postNotification` 先读取 `getNotificationSettings().authorizationStatus`：仅 `authorized/provisional/ephemeral` 继续；`denied/notDetermined/未知/超时` 返回 false。`add` 只在 completion 无错误时返回 true；有界等待（主线程用 RunLoop，避免死等），失败写日志。 | Core 既有“全失败不消费”用例 228/0；通知权限分支需真机设置窗口，**运行时 NOT EXECUTED** |
| D2 | `alarm.wav` 缺失无降级 | 资源缺失时调用系统提示音 1005 并每 1.2 s 重放，记录 `alarm.wav unavailable; degraded to system sound 1005`；`stopAudio` 取消重放；返回 true 供副作用判定。 | 源级实现；资源删除场景未在真机执行（NOT EXECUTED） |
| D3 | 通知点击只静音，不切回首页/卡片墙 | `AlarmController.onNotificationOpened` → `AppState.selectedTab = 0`；`MainTabView` 改为 `TabView(selection: $appState.selectedTab)` 并给三页签 tag 0/1/2；默认点击与“停止报警”动作均先静音再路由。 | 模拟器 UI 回归：页签/网关导航仍可达（`mac_uitest/uitest_scan_state.log` `TEST SUCCEEDED`）；通知点击运行时 **NOT EXECUTED** |
| D4 | 停止按钮先关守护后静音 | `HomeView.toggleGuard()` 在运行中先 `appState.alarms.silence(.stopButton)`，再 `localData.stopGuard(now:)`；静音失败只记录，不阻断守护切换；到期/状态变化路径仍由 `guardStateChanged(false)` 静音。 | 模拟器 UI 回归通过；静音顺序为源级核对 |
| D5 | ×10 半值舍入与 Kotlin `roundToInt` 不同 | `AlarmEpisodeTracker.quantizeX10` 改为 `floor(scaled + 0.5)`（半值向 +∞），新增 `-0.15→-1`、`0.15→2` 断言；一位小数路径结果不变。 | Mac `swift test` 228/0 |

复跑结果：

- Mac 产品 `swift test`：**228 / 0**（含 clean；`mac/swift_test_mac*.log`）。
- 测试者独立包（路径依赖当前 Core）：**26 / 0**（`independent_alarm_tests_after_d1_d5.log`）。
- Debug 构建 + `clean build`：`** BUILD SUCCEEDED **`；产物含 `alarm.wav` 与报警符号（`built_app_inspection.log`）。
- 模拟器 UI 回归：`TEST SUCCEEDED`（页签/导航可达）。
- 真机：签名构建、安装、启动成功（`evidence/ios_ble_device_20261202/`）。

仍为 **NOT EXECUTED**（不改写为通过）：真机受控报警触发、通知权限拒绝/投递失败实际分支、通知点击路由、
音频/震动 ≤2 s 停止、后台/锁屏/勿扰矩阵；依赖 `integration-fixture/v1` 的 I-TEST 受控输入。
`IOS-MQTT-01`/`IOS-UPL-01` 继续为人工批准的 `APPROVED_DEFERRED`。
"""
p.write_text(t, encoding='utf-8', newline='\n')

# ---------- implementation artifact: append section ----------
p = Path('artifacts/ios_implementation.md')
t = p.read_text(encoding='utf-8')
if not t.endswith('\n'):
    t += '\n'
t += """
## 30. 报警独立复验修复（D1–D5，2026-12-07）

复验报告 `evidence/ios_alarm_verify_20261204/test_report.md` 判定 TEST_FAIL，已按最小边界修复，保留既有判定/episode/管线语义：

- **D1**：`AlarmController.SystemAlarmSideEffectPort.postNotification` 不再无条件返回 true；先检查通知授权
  （仅 authorized/provisional/ephemeral），再等待 `add` 完成且无错误才返回 true；拒绝/未决定/超时/失败均返回 false，
  避免通知被拒时仍消费普通 episode。
- **D2**：`alarm.wav` 缺失时降级系统提示音 1005（每 1.2 s 重放，静音取消），并记录降级日志；正常随包资源路径不变。
- **D3**：`MainTabView` 使用 `selection` 绑定 `AppState.selectedTab`；通知点击/“停止报警”动作静音后切回首页/卡片墙。
- **D4**：`HomeView` 守护“停止”按钮先静音（`.stopButton`）再关守护；静音失败不阻断守护切换。
- **D5**：`AlarmEpisodeTracker.quantizeX10` 改为与 Kotlin `roundToInt` 一致的半值向 +∞（`floor(x+0.5)`），一位小数路径不变。

复跑：Mac `swift test` **228/0**（含 clean）；测试者独立包 **26/0**；Debug/clean build 成功；模拟器 UI 回归
`TEST SUCCEEDED`；真机签名/安装/启动成功。证据：`evidence/ios_alarm_silence_20261203/verification_note.md` §9、
`independent_alarm_tests_after_d1_d5.log`。真机受控报警/通知权限分支仍 **NOT EXECUTED**（无 I-TEST 受控输入）；
`IOS-MQTT-01`/`IOS-UPL-01` 保持 APPROVED_DEFERRED。
"""
p.write_text(t, encoding='utf-8', newline='\n')

# ---------- README: refresh alarm section ----------
p = Path('ios/README.md')
t = p.read_text(encoding='utf-8')
old = """| 真机报警/静音受控检查 | **NOT EXECUTED**（无受控读数入口） |
| `IOS-MQTT-01` / `IOS-UPL-01` | **NOT EXECUTED (APPROVED_DEFERRED)** |
"""
new = """| 真机报警/静音受控检查 | **NOT EXECUTED**（无受控读数入口） |
| `IOS-MQTT-01` / `IOS-UPL-01` | **NOT EXECUTED (APPROVED_DEFERRED)** |
| 独立复验 D1–D5 修复 | 通知失败不再谎报成功、音频缺失降级、通知点击回首页、先静音再关守护、×10 半值舍入对齐 |
"""
assert old in t
t = t.replace(old, new, 1)
old = """证据：`evidence/ios_alarm_silence_20261203/verification_note.md`。
"""
new = """证据：`evidence/ios_alarm_silence_20261203/verification_note.md`（§9 独立复验 D1–D5 修复）。
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

print('docs updated')
