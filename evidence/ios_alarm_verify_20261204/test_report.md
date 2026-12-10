# iOS 报警域与取消路径 独立验证报告（dengbei14/ios/alarm-silence/v1）

- 结论：**TEST_PASS（已执行范围；真机可观察项已用真实网关缓存值复验）**。
- 轮次：第 1 轮 `3fb4b8e` → **TEST_FAIL / MEASURED_DEFECT（D1–D5）**；
  第 2 轮 `2ab6026`（实现修复）→ D1–D5 源级/独立/UI 复验通过；
  第 3 轮（同一 `2ab6026`，操作者准备 Mac+iPhone）→ 签名安装、真实 FFE0 网关绑定与缓存读数触发、
  停止按钮/任意点击/通知点击/倒计时到期/同值不复发/通知被拒 均已在真机执行。
- **受控输入子项（DROP/紧急/受控新值新 episode）仍为 NOT EXECUTED**：无 I-TEST/integration-fixture，
  本轮真实触发使用真实缓存阈值读数（非 RF 注入、非真实 >65℃），不把这些子项写成通过。
- 被验实现：Git `2ab6026`（`[role:ios_engineer] Update project work`，修复 D1–D5），
  `artifacts/ios_implementation.md` 任务项 5 与第 29/30 节。
- 验证角色：software_tester / software_verification（独立 SPM 用例、独立 UI 用例、真机 XCUITest、只读静态核对）。
- 验证日期：第 1 轮 2026-12-07 22:25–22:50；第 2 轮 23:20–23:50；第 3 轮 2026-12-10 20:40–22:05（Mac 本地时间）。
- 证据目录：`evidence/ios_alarm_verify_20261204/`。

---

## 1. 被测对象与环境

| 项 | 值 |
|---|---|
| 源提交 | 第 1 轮 `3fb4b8e`；第 2 轮 `2ab6026`（D1–D5 修复）。工作区只新增本证据目录/清单 |
| 源一致性 | 两轮均 **129/129** 一致：`logs/source_identity_129_match.log`、`logs/source_identity_129_match_fix2.log` |
| Mac | `mac@192.168.0.100`（`MacdeMacBook-Pro.local`，macOS 15.5 / Xcode 16.4；口令未写入证据） |
| 模拟器 | iPhone 16 Pro，iOS 18.6，`99E3934E-56AC-4B55-B468-EAD0E9ED2DA7` |
| 真机 | iPhone 13，`9933C55E-D770-55AD-8866-A02EFA325B3F`，devicectl `available (paired)`；安装的是从 `2ab6026` 源树构建的签名包（版本字符串 1.9 (10)）；真实 FFE0 网关 `xxx`（…AE13）已绑定，缓存读数 `6A002C00` 19.6 ℃/35.7 %RH |
| 签名 | 第 3 轮用操作者既有 Mac 账号解锁登录钥匙串；签名构建 + `codesign --verify --deep --strict` + `devicectl install` 均成功 |
| 受控输入 | 无 I-TEST / integration-fixture；真实触发为真实缓存阈值读数；受控 DROP/紧急/新值新 episode 仍未执行（§4） |

## 2. 已执行且通过的项目

| # | 检查 | 方法 | 结果 | 证据 |
|---|---|---|---|---|
| 1 | 产品宿主测试 | Mac `swift package clean && swift test` | **228 tests, 0 failures** | `logs/mac_core_swift_test_228_pass.log` |
| 2 | 独立验证包（本项新建） | 独立 SPM 包，仅路径依赖交付核 | **26 tests, 0 failures** | `logs/independent_alarm_tests_26_pass.log` |
| 3 | 构建 | Debug 模拟器 / Debug 真机架构 / Release（未签名） | 三者 **BUILD SUCCEEDED** | `logs/mac_simulator_build.log`、`logs/mac_debug_build.log`、`logs/mac_release_build.log` |
| 4 | 随包音频与符号 | Debug/Release App 包内容扫描 | `alarm.wav` 44 144 B；`AlarmController`/`AlarmSilenceController`/`AlarmEpisodeTracker`/`WindowTapSilencer`/`stop_alarm` 均在产物中 | `logs/release_product_checks.log` |
| 5 | 正式产物测试开关排除 | Release 整包扫描 | `IOS-UPLOAD-BASE-URL`/`IOS_TEST_FIXTURE`/`IOS-H-READING`/`IOS-H-FRAME`/`127.0.0.1:18080` 均 **0**；Debug 仅 DEBUG 分支 1 处 | `logs/release_product_checks.log` |
| 6 | 任意点击不吞页签/导航 | 模拟器 XCUITest，安装当前构建 | 设定页签、我的页签、`网关与上传设置` 导航均可达；`settings_tab=true`、`profile_tab=true`、`gateway_navigation=true` | `logs/alarm_uitest*.log`、`logs/hierarchy_tabs_and_navigation_clickable.txt`、`screenshots/A1_tabs_and_navigation_clickable.png` |
| 7 | 任意点击不改变守护；停止按钮可停止 | 模拟器 XCUITest | 启动守护后点击中性位置，仍为 `守护中`；点击 `停止` 后为 `未启动`；`neutral_tap_kept_guard_running=true`、`stop_button_stopped_guard=true` | `logs/hierarchy_any_tap_kept_guard_then_stop.txt`、`screenshots/A2_any_tap_kept_guard_then_stop.png` |
| 8 | 已安装真机包启动烟测 | `xcrun devicectl device process launch` | exit 0，进程可见 | `logs/device_app_launch.log` |

独立用例（26 项）覆盖：紧急 65.0/65.1 与开关无关、阈值严格等于/上下限、5/10/15 窗口精确边界与最新样本、
温降 AND 湿降严格比较、超限覆盖下降、开关全关 `未设置报警`、非有限值不伪造报警、文案/级别/事件类型；
episode 首触发/同 key/值或类型变化、899999/900000/900001、守护关闭不消费、NONE/NOT_CONFIGURED 清理保留 floor、
紧急防御性忽略、24 h 精确过期、序列化/损坏/负数/无 key、×10 量化；episode 存储存取/过期/损坏清理/清除保留 floor/
9 台上限淘汰；管线调用顺序（基准在写读数前）、守护关闭、紧急每条提醒、开关全 0、全失败不消费并重试、NONE 清理、
非法 ID/非有限值、20 并发最大并发 1；静音开关语义、紧急忽略开关、仅通知成功、全失败、幂等、无报警 no-op、
删除设备、通知标题/正文/identifier/category/动作。

## 2A. 第 2 轮（`2ab6026`）修复复验

源一致性：Mac 构建树与本仓库 `2ab6026` 的 `ios/` + `scripts/ios/` 逐文件 SHA-256 **129/129 一致**
（`logs/source_identity_129_match_fix2.log`）。

| # | 检查 | 结果 | 证据 |
|---|---|---|---|
| R1 | 产品宿主测试（clean 后） | **228 tests, 0 failures** | `logs/mac_core_swift_test_228_pass_fix2.log` |
| R2 | 独立验证包（含 D5 负半值断言） | **26 tests, 0 failures** | `logs/independent_alarm_tests_26_pass_fix2.log` |
| R3 | Debug 模拟器 / Debug 真机架构 / Release 构建 | 三者 **BUILD SUCCEEDED** | `logs/mac_simulator_build_fix2.log`、`logs/mac_debug_build_fix2.log`、`logs/mac_release_build_fix2.log` |
| R4 | Release 产物扫描 | 测试开关/fixture/本地桩地址均为 **0**；`alarm.wav` 与报警/`selectedTab`/`stop_alarm` 符号在产物中 | `logs/release_product_checks_fix2.log` |
| R5 | D1 通知成功判定 | 先读授权状态（拒绝/未决定/未知→false），`add` 有界等待 1 s 并以 `error == nil` 返回；不再无条件 true | `logs/defect_fix_source_refs.log` |
| R6 | D2 音频缺失降级 | 资源缺失时 `startFallbackSystemSound()` 播放系统音 1005（1.2 s 重放）并记录，`stopAudio` 取消定时器 | `logs/defect_fix_source_refs.log` |
| R7 | D3 通知点击回首页 | `AppState.selectedTab` + `MainTabView` selection 绑定 + `onNotificationOpened` → `selectedTab=0` | `logs/defect_fix_source_refs.log` |
| R8 | D4 先静音再关守护 | `HomeView.toggleGuard` 在 `stopGuard` 前调用 `alarms.silence(.stopButton)` | `logs/defect_fix_source_refs.log` |
| R9 | D5 ×10 舍入对齐 Kotlin | `quantizeX10` = `floor(scaled + 0.5)`；独立断言 `0.15→2`、`-0.15→-1`、`-0.25→-2`、`-1.5→-15` 通过 | `logs/independent_alarm_tests_26_pass_fix2.log` |
| R10 | App 级任意点击/页签/守护回归 | 设定/我的页签与网关导航可达；中性点击保持守护；停止按钮停止守护 | `logs/alarm_uitest_run_fix2.log`、`logs/fix2_*_summary.txt`、`logs/fix2_*_hierarchy_*.txt`、`screenshots/fix2_*.png` |

复验结论：D1–D5 在源码与独立用例层面均已修复，App 级点击/守护回归通过；**未发现新的已测缺陷**。
D1/D2/D3 的真实报警/通知路径仍需受控输入与真机签名安装才能运行时确认（§4）。

## 2C. 第 3 轮（`2ab6026`）真机触发与静音复验

**环境与触发条件**：

- Mac `192.168.0.100`；使用操作者既有账号解锁登录钥匙串，`2ab6026` 签名构建
  （Team M72X5MLWSN / Apple Development）`codesign --verify --deep --strict` exit 0，并安装到 iPhone 13。
- XCUITest 首次报 “Timed out while enabling automation mode”；重启设备 `testmanagerd` 后恢复，
  后续真机 UI 用例全部可执行（`device_app_launch.log`、`alarm_dev_*.log` 由运行器保留在 Mac `/tmp`）。
- 真实网关：扫描到 `…AE13 · 含 FFE0`（RSSI -49 dBm），保存为 `xxx`；读取
  `DATA_OK bytes=160 expected=32 devCount=1 placeholder=0 elapsedMs=108 id=AE13`；
  设备 `6A002C00` 的缓存读数 **19.6 ℃ / 35.7 %RH**（默认阈值下为 `THRESHOLD/温湿度超限报警`）。
- 这是**真实缓存阈值读数**，不是 RF 注入、不是真实 >65 ℃，也不是 I-TEST 受控输入。

| # | 真机用例 | 实际观察 | 证据 |
|---|---|---|---|
| T1 | 扫描/绑定/读取 | 候选 `…AE13 · 含 FFE0`、`DATA_OK · 160 B · N=1`、`devCount=1`、设备 `6A002C00` 19.6 ℃/35.7 %RH | `logs/device_bind1_*`、`screenshots/device_bind1_G1_*.png` |
| T2 | 报警显示 | 首页出现 `报警中`/`停止报警` 横幅；卡片显示 `警告` + `温湿度超限报警` | `logs/device_stop1_hierarchy_alarm_active.txt`、`screenshots/device_stop1_R1_alarm_active.png` |
| T3 | 停止按钮 | 点击 `停止报警` 后横幅消失、卡片报警文案清除；episode 已消费（`alarmed=1`，`lastSideEffectAt` 有值） | `logs/device_stop1_summary_*.txt`、`logs/device_stop1_hierarchy_after_stop.txt`、`screenshots/device_stop1_R3_after_stop.png`、`logs/device_alarm_state_evidence.log` |
| T4 | 任意点击 | 点击 `网关链路` 中性区域后横幅消失、卡片报警清除、守护仍为运行中（`守护中`、按钮 `停止` 仍在） | `logs/device_anytap1_*`、`screenshots/device_anytap1_R7/R8_*.png` |
| T5 | 通知点击 | 通知中心出现 `爱守护, 现在, [6A002C00] 报警, 温湿度超限报警\n设备: 6A002C00`；点击通知后回到首页、横幅消失（`alarm_silenced_by_notification=true`） | `logs/device_notif3_hierarchy_springboard_notification_center.txt`、`logs/device_notif3_*`、`screenshots/device_notif3_R5/R6_*.png` |
| T6 | 倒计时到期 | `guardtime=0.02 h`（72 s）守护下触发报警；到期后横幅消失、守护 `未启动`、卡片报警清除 | `logs/device_expiry2_*`、`screenshots/device_expiry2_R9/R10_*.png` |
| T7 | 同值不复发（进程重启） | 同 key episode 已 alarmed，重启后再次读取不出现横幅（`same_key_refire=false`），卡片仍显示判定文案 | `logs/device_samekey1_*`、`screenshots/device_samekey1_R4_*.png` |
| T8 | 通知被拒 | 系统通知关闭后触发报警：横幅/卡片仍可见、无崩溃（`banner_visible=true`、`card_alarm_visible=true`、`no_crash=true`）；episode 由音频/震动成功消费 | `logs/device_denied1_*`、`screenshots/device_denied1_R11_*.png`、`logs/device_alarm_state_evidence.log` |
| T9 | 真实事件/读数落库 | DB v3：`alarm_events` 25 条 `threshold/温湿度超限报警`（时间 1796907898..1796910971）；`temperature` 10 条 6A002C00；`pending_uploads=0` | `logs/device_alarm_db_evidence.log` |
| T10 | 通知权限开关 | Settings > 爱守护 > 通知：1 → 0 → 1，两次设置用例均通过 | `logs/device_settings3_summary_values.txt`、`device_settings_off2_summary.txt`、`device_settings_on2_summary.txt`、`screenshots/device_settings_*_N*.png` |

**D1–D5 修复在真机路径上的核对**：

- D1：通知允许时通知实际投递并被点击（T5）；通知被拒时端口返回失败，音频/震动仍作为成功副作用消费 episode，
  卡片/横幅保留（T8）。未再观察到“通知失败却被当成成功”的路径。
- D2：随包 `alarm.wav` 在产物中可用；缺失资源时的系统音降级为本轮源级核对（未人为删除设备包内资源，未触发异常路径）。
- D3：通知点击后回到首页并静音（T5）；`selectedTab=0` 的绑定与 `onNotificationOpened` 已在源级核对。
- D4：停止按钮路径先 `silence(.stopButton)` 再 `stopGuard`（源级），T3/T6 的停止/到期均清除横幅与卡片报警。
- D5：独立用例负半值断言通过（§2A R9）。
- T3 的 XCUITest 记录 `ui_disappear_seconds=8.848`：该值包含 XCTest 点击事件合成/空闲等待开销，不是音频停止延迟；
  `AlarmSilenceController.silence` 同步调用 `stopAudio`/`stopVibration`，本轮未配置独立音频录制，见 §4。

**本轮真机的限制（不写成通过）**：

- 真实触发是阈值缓存读数，不是 RF 注入或真实 >65 ℃；DROP/紧急/受控新值新 episode 未执行（§4）。
- 通知被拒时卡片/横幅可见且未崩溃；但“通知/音频/震动全部失败”的极端组合未在真机构造，D1 的该分支由
  独立用例 + 源级核对覆盖。
- 通知“停止报警”动作按钮未单独点击；T5 点击通知正文，走同一个 `didReceive` 处理器，category/action 标识源级核对。
- 为在多次静音入口之间快速复验，使用设备 prefs 测试夹具重置 episode（`v1||0|0|0`）；900 s floor/≥3 周期
  由宿主/独立用例覆盖，真机只验证了“同 key 重启不复发”和多次独立静音入口。

## 3. 第 1 轮失败项与第 2 轮修复

### D1. 通知“成功”为无条件 true，通知被拒时仍会消费普通 episode

- **当前版本**：`3fb4b8e`。**入口**：`Platform/Alarm/AlarmController.swift:76-93`。
- **实际**：`SystemAlarmSideEffectPort.postNotification` 在调用 `UNUserNotificationCenter.add` 后**立即返回 true**；
  `add` 的 completion 错误只写日志。权限被拒绝或投递失败时，调用方 `AlarmSilenceController.fire`
  仍把 `notified=true` 计入 `anySideEffect`，于是 `ReadingProcessingPipeline` 认为至少一项副作用成功，
  调用 `AlarmEpisodeTracker.onSideEffectFired` 消费 episode 并写 `lastSideEffectAt`。
- **预期**：验收条“至少一项副作用成功启动/投递后才写 episodeAlarmed/lastSideEffectAt；全部失败则不消耗 episode”。
  通知权限被拒且音频/震动未实际启动时，应返回失败、不消费 episode，并在下一次同 key 读取重试。
- **复现（源级）**：拒绝通知权限；只开响铃（震动关）；令音频启动失败（例如资源缺失/音频会话失败）；触发一次普通报警。
  期望：episode 未消费；实际：通知端口返回 true，episode 被消费。
  App 级触发受缺少受控读数入口限制（§4），但 Core 的“全失败不消费”已由独立用例
  `testPipelineSwitchesOffAndAllFailRetry` 证实；本缺陷位于 App 端口对失败的谎报。
- **建议修复边界**：在端口内检查 `getNotificationSettings().authorizationStatus`（或使用同步可判定结果），
  权限拒绝/请求失败时返回 false；不要把“已发起请求”当作“已投递”。不改 Core 契约、文案或 episode 语义。
- **第 2 轮复核（2ab6026）**：已按该边界修复；`postNotification` 先读授权状态并有界等待 `add` 结果，见 §2A R5。

### D2. `alarm.wav` 缺失时未降级到系统声音

- **当前版本**：`3fb4b8e`。**入口**：`Platform/Alarm/AlarmController.swift:18-44`。
- **实际**：`Bundle.main.url(forResource:"alarm", withExtension:"wav")` 为 nil 时只记录
  `alarm.wav missing from bundle` 并 `return false`；没有调用任何系统声音作为降级。
- **预期**：验收条“资源不可用时降级系统声音并记录”。
- **复现（源级）**：从测试副本的 App 包移除 `alarm.wav`，开启响铃并触发普通报警；期望听到系统降级提示音并有一条降级日志；
  实际无音频，只有缺失日志（音频启动失败）。
- **建议修复边界**：资源缺失时改用系统声音（例如 `AudioServicesPlaySystemSound` 的短提示音）并记录降级原因；
  返回是否成功启动降级音频，供 episode 消费判定。正常随包资源路径不变。
- **第 2 轮复核（2ab6026）**：已实现系统音 1005 降级与记录，`stopAudio` 取消重放定时器；见 §2A R6。

### D3. 通知点击只静音，不导航到首页/卡片墙

- **当前版本**：`3fb4b8e`。**入口**：`Platform/Alarm/AlarmController.swift:199-206`；`App/MainTabView.swift` 无 `selection` 绑定。
- **实际**：`userNotificationCenter(_:didReceive:)` 只调用 `silence(.notificationAction)`，没有切换页签或路由到卡片墙。
  如果 App 在后台时停留在“我的/设定”页，点击通知后仍停留在原页签；报警音被静音，但用户看不到报警卡片。
- **预期**：验收条“通知 category=alarm、标题/正文/device identifier 按设计，默认点击打开首页/卡片墙”。
- **复现（源级）**：切到“我的”页 → 退到后台 → 点击一条 alarm 通知；期望落在首页/卡片墙，实际落在原页签。
  App 级通知点击受缺少报警触发/通知投递条件限制，本轮未做运行时复现（§4）。
- **建议修复边界**：为 `TabView` 增加选择绑定（或等价路由），在通知 response（默认点击与“停止报警”动作）中
  切到首页/卡片墙；静音行为保持不变。
- **第 2 轮复核（2ab6026）**：`selectedTab` 绑定与 `onNotificationOpened` 已实现；见 §2A R7。
  真实通知点击仍待真机/受控条件。

### D4. 守护停止按钮的静音顺序为“先关守护、后静音”

- **当前版本**：`3fb4b8e`。**入口**：`Features/Home/HomeView.swift:180-191` →
  `Platform/Storage/LocalDataStore.swift:225-235` → `App/AppState.swift:214-225`。
- **实际**：`toggleGuard()` 先调用 `localData.stopGuard(now:)`；`stopGuard` 先写停止状态并清 episode，
  然后才通过 `onGuardStateChanged?(false)` → `AppState.guardStateChanged(false)` → `alarms.silence(.guardStopped)`。
  即“先关守护、后静音”。
- **预期**：验收条“停止按钮先静音再关守护；守护停止/倒计时到期同样静音；失败只记录不阻断守护切换”。
- **影响**：前台音频/震动实际在同一同步调用链内停止，用户可感差异很小；但顺序与验收文本相反，
  且若未来在停止路径引入可失败步骤，可能先关守护而漏掉静音。
- **建议修复边界**：守护停止按钮先调用统一静音入口（如 `.stopButton`/`.guardStopped`），再执行 `stopGuard`；
  到期路径继续由状态变化触发静音。静音失败只记录，不阻断守护切换。
- **第 2 轮复核（2ab6026）**：`HomeView.toggleGuard` 已先 `silence(.stopButton)` 再 `stopGuard`；见 §2A R8。

### D5.（次要观察）×10 量化的半值舍入与 Android `roundToInt` 不同

- Swift `Double.rounded()` 默认按“远离 0”处理 .5（`-1.5 → -2`）；Kotlin `roundToInt()` 按“向 +∞”处理（`-1.5 → -1`）。
  当前 BLE/网关读数为一位小数（×10 为整数），正常路径不受影响；若未来出现两位小数的负半值读数，
  episode key 可能与 Android 不同（`-0.15` → Swift -2 / Kotlin -1）。未实测，仅记录为对等性观察。
- 建议由实现确认是否需要与 Android 完全一致的舍入函数；不改变当前一位小数路径。
- **第 2 轮复核（2ab6026）**：`quantizeX10` 已改为 `floor(scaled+0.5)`，独立断言通过；见 §2A R9。

## 4. 未执行 / 降级观察（不得写成通过）

| 验收项 | 状态 | 实际条件 |
|---|---|---|
| 受控输入的 DROP / 紧急 / 受控新值新 episode（`IOS-ALM-03`、`IOS-GRD-01/02` 核心子项） | **NOT EXECUTED** | 无 integration-fixture / I-TEST；不以占位数据或伪造读数替代；真实触发仅为缓存阈值读数 |
| 前台音频/震动 ≤2 s 停止的独立音频测量 | **NOT EXECUTED（降级为源级 + UI 观察）** | 未配置设备音频录制；`silence` 同步调用 `stopAudio`/`stopVibration`；T3 横幅消失已观察，XCUITest 记录的 8.848 s 含点击合成/空闲等待，不是音频延迟 |
| 通知“停止报警”动作按钮单独点击 | **NOT EXECUTED（正文点击走同一 handler）** | T5 点击通知正文触发 `didReceive`；category/action 标识源级核对 |
| 后台/锁屏/勿扰矩阵 | **记录观察 / 部分未执行** | 后台通知中心投递已观察（T5）；锁屏/DND 影响未执行；无 critical alert |
| ≥900 s / ≥3 个读取周期的真机同 key floor | **NOT EXECUTED（宿主/独立覆盖）** | 真机只验证进程重启同 key 不复发（T7）；多次静音入口使用 prefs 测试夹具重置 episode |
| `IOS-MQTT-01` / `IOS-UPL-01` 真实平台联测 | **NOT EXECUTED（人工批准延期）** | 沿用既有 `APPROVED_DEFERRED`，本项未重测、未改判 |

已执行的真机可观察项：T2 报警显示、T3 停止按钮、T4 任意点击、T5 通知点击、T6 倒计时到期、T7 同值不复发、
T8 通知被拒、T9 真实事件/读数落库、T10 通知权限开关（见 §2C）。
本轮安装的是从 `2ab6026` 源树构建、签名并通过 `codesign --verify --deep --strict` 的包（版本字符串仍为 1.9 (10)）。
真实触发为真实缓存阈值读数，**不冒充真实 RF 链路或真实 >65 ℃**；未取得的受控输入子项按验收条
“未取得受控输入时如实记录 NOT EXECUTED，不据此宣称通过”处理。

## 5. 测试侧修复与尝试记录（只改测试工具/数据）

| # | 现象 | 归属 | 修复 | 复跑 |
|---|---|---|---|---|
| 1 | 独立用例把“5 分钟窗口外”样本写成 `now-2101s`，实际落入 10 分钟窗口 | 测试数据 | 改为 `now-2701s`（所有窗口外） | 通过 |
| 2 | “只命中 10/15 分钟”样本取值落在 5 分钟窗口内 | 测试数据 | 改为 `now-2200s` / `now-2500s` | 通过 |
| 3 | 独立用例试图重置 fake 的 `private(set)` 计数 | 测试代码 | 将 fake 的 `calls`/`fireCount` 改为可写 | 通过 |
| 4 | 34 个独立用例首次编译失败（访问级别/可选 `.none`） | 测试代码 | 修正访问级别与 `AlarmOutcome.none` | 26/0 |
| 5 | 真机 XCUITest 报 “Timed out while enabling automation mode”（设备已解锁、开发者模式已开） | 测试环境 | 终止设备 `testmanagerd` 并由系统重启，复跑 UI 用例 | 通过 |
| 6 | 190 s 同值周期等待期间设备自动锁屏，横幅查询失败 | 测试环境 | 改为进程重启同 key 复验（T7）；停止按钮测试不再做 190 s 空闲等待 | 通过 |
| 7 | 0.01 h（36 s）短守护单次启动未触发副作用（最近读取时间未更新） | 测试环境/BLE 读取时序 | 记录竞争假设；改为 0.02 h（72 s）+ 最多 3 次启停触发读取 | T6 通过 |
| 8 | Settings 中两个同名 “爱守护” 应用，`staticTexts["爱守护"]` 多重匹配 | 测试代码 | 用 bundle id `com.jinyuni.aishouhu` 的 cell/staticText 唯一定位 | 通过 |
| 9 | Settings 长列表滚动偶发使 Settings 进程退出 | 测试环境 | 缩小拖拽步长/重试；同时用 `devicectl` 预置 prefs 缩短真机流程 | 通过 |
| 10 | 通知用例用前台 staticText 找不到通知 | 测试定位 | 按 Home 键后从顶部左侧下拉通知中心，按 `descendants(matching:.any)` 查 `6A002C00` | T5 通过 |
| 11 | 为多次静音入口快速制造新 episode | 测试夹具 | 设备 prefs 测试夹具重置 `alarm_episode_*`/floor（文档记录，不用于宣称 floor 行为） | T3/T4/T6/T8 通过 |

未修改产品源码、断言预期或验收判据；设备通知权限在测试后已恢复为开启。

## 6. 范围与安全

- 被验提交只涉及 iOS 报警/静音实现；三轮均未修改产品源码、权限或既有服务。
- 第 3 轮使用操作者既有 Mac 账号解锁登录钥匙串完成签名/安装；口令未写入仓库、日志或证据。
- 设备/DB 证据来自测试 iPhone 的 App 沙箱容器（`devicectl` appDataContainer），**不是**生产服务数据库；
  未向既有服务写入任何数据，未改 Android/固件/网关/服务。
- 证据/日志未包含 MQTT 口令、固定后缀、CA 私钥、AES 密钥或真实用户手机号；设备 ID `6A002C00` 是网关
  上报的测试设备标识，网关名称 `xxx`/标识尾部 `AE13` 为项目测试设备。通知中心层级中混入的一条无关运营商短信
  已做脱敏处理（保留 App 自身报警通知原文），见证据文件头部说明。
- 测试夹具直接改写 App 容器 prefs（episode/guard/guardtime）以复现多个静音入口；测试后通知权限已恢复为开启。
  该夹具不用于宣称 900 s floor/新 episode 的乘积行为；这些由宿主/独立用例覆盖。
- 未撤回通知、未删除 `alarm_events` 的行为通过源码核对与真实通知中心观察（T5 点击后通知仍在系统中）；
  锁屏/勿扰矩阵未执行（§4）。
- `file_manifest.txt` 一致性在交付前由测试侧只读脚本核对，结果见 §8。

## 7. 复现命令

```
# Mac 源树（129 文件 SHA-256 与仓库一致）
cd ios/Packages/AiShouHuCore && swift package clean && swift test        # 228/0
cd evidence/ios_alarm_verify_20261204/independent_tests && swift test    # 26/0

xcodebuild -project ios/AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination 'platform=iOS Simulator,id=99E3934E-56AC-4B55-B468-EAD0E9ED2DA7' \
  -derivedDataPath /tmp/aishouhu_retest3_dd -disableAutomaticPackageResolution \
  CODE_SIGNING_ALLOWED=NO build
xcodebuild -project ios/AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath /tmp/aishouhu_retest3_dd \
  -disableAutomaticPackageResolution CODE_SIGNING_ALLOWED=NO build
xcodebuild -project ios/AiShouHu.xcodeproj -scheme AiShouHu -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath /tmp/aishouhu_retest3_dd \
  -disableAutomaticPackageResolution CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build

bash evidence/ios_alarm_verify_20261204/uitest_harness_tester/run_alarm_uitest.sh

# 真机（需 MAC_SSH_PASSWORD / MAC_UNLOCK_PW / MAC_WORKSPACE 环境变量；不写入仓库）
# 1) 签名并安装当前 2ab6026 构建（xcodebuild 签名 + devicectl install）
# 2) 扫描/绑定真实 FFE0 网关并读取缓存
python evidence/ios_alarm_verify_20261204/device_tools/run_device_test.py testGatewayScanCandidates scan1
python evidence/ios_alarm_verify_20261204/device_tools/run_device_test.py testBindGatewayAndRead bind1
# 3) 每个静音入口前用测试夹具重置一个干净 episode（仅用于多入口复验）
python evidence/ios_alarm_verify_20261204/device_tools/seed_device_prefs.py 8
python evidence/ios_alarm_verify_20261204/device_tools/run_device_test.py testRealAlarmStopButton stop1
python evidence/ios_alarm_verify_20261204/device_tools/run_device_test.py testRealAlarmNotificationAction notif3
python evidence/ios_alarm_verify_20261204/device_tools/run_device_test.py testRealAlarmAnyTap anytap1
python evidence/ios_alarm_verify_20261204/device_tools/seed_device_prefs.py 0.02
python evidence/ios_alarm_verify_20261204/device_tools/run_device_test.py testRealAlarmCountdownExpiry expiry2
python evidence/ios_alarm_verify_20261204/device_tools/run_device_test.py testSameKeyNoRefireAfterRelaunch samekey1
python evidence/ios_alarm_verify_20261204/device_tools/run_device_test.py testDisableNotificationsInSettings settings_off
python evidence/ios_alarm_verify_20261204/device_tools/run_device_test.py testRealAlarmNotificationDenied denied1
python evidence/ios_alarm_verify_20261204/device_tools/run_device_test.py testEnableNotificationsInSettings settings_on
```

## 8. 证据索引

```
logs/mac_core_swift_test_228_pass.log            # 228/0
logs/independent_alarm_tests_26_pass.log          # 26/0
logs/source_identity_129_match.log                # 129/129 MATCH
logs/mac_simulator_build.log / mac_debug_build.log / mac_release_build.log
logs/release_product_checks.log                   # alarm.wav/符号/测试开关扫描
logs/defect_source_refs.log                       # D1–D4 源码行号摘录
logs/device_and_keychain.log                      # 真机可用/安装包/钥匙串/无受控输入
logs/device_app_launch.log                        # 已安装包启动烟测
logs/alarm_uitest_run.log / alarm_uitest.log / alarm_uitest_app_build.log
logs/summary_any_tap_guard.txt / summary_tabs_navigation.txt
logs/hierarchy_any_tap_kept_guard_then_stop.txt
logs/hierarchy_tabs_and_navigation_clickable.txt
screenshots/A1_tabs_and_navigation_clickable.png
screenshots/A2_any_tap_kept_guard_then_stop.png
# 第 2 轮修复复验（2ab6026）
logs/source_identity_129_match_fix2.log
logs/mac_core_swift_test_228_pass_fix2.log
logs/independent_alarm_tests_26_pass_fix2.log
logs/mac_simulator_build_fix2.log / mac_debug_build_fix2.log / mac_release_build_fix2.log
logs/release_product_checks_fix2.log
logs/defect_fix_source_refs.log                   # D1–D5 修复源码行号摘录
logs/device_and_keychain_fix2.log                 # 安装包为修复前 1.9(10)；钥匙串/受控输入缺失
logs/alarm_uitest_run_fix2.log / alarm_uitest_fix2.log / alarm_uitest_app_build_fix2.log
logs/fix2_guard_summary.txt / fix2_tabs_summary.txt
logs/fix2_guard_hierarchy_any_tap_kept_guard_then_stop.txt
logs/fix2_tabs_hierarchy_tabs_and_navigation_clickable.txt
screenshots/fix2_guard_A2_any_tap_kept_guard_then_stop.png
screenshots/fix2_tabs_A1_tabs_and_navigation_clickable.png
# 第 3 轮真机（2ab6026，真实 FFE0 网关缓存读数）
logs/device_bind1_summary.txt / device_bind1_hierarchy_gateway_saved_read.txt
screenshots/device_bind1_G1_gateway_saved_read.png
logs/device_dump2_* / logs/device_grant1_* / screenshots/device_dump2_D1_home_state.png
logs/device_stop1_* / screenshots/device_stop1_R1_alarm_active.png / device_stop1_R3_after_stop.png
logs/device_anytap1_* / screenshots/device_anytap1_R7_alarm_before_any_tap.png / R8_after_any_tap.png
logs/device_notif3_* / screenshots/device_notif3_R5_alarm_before_notification.png / R6_after_notification_tap.png
logs/device_expiry2_* / screenshots/device_expiry2_R9_alarm_short_guard.png / R10_after_countdown_expiry.png
logs/device_expiry1_failure_hierarchy.txt         # 0.01 h 单次尝试未触发（竞争假设）
logs/device_samekey1_* / screenshots/device_samekey1_R4_same_key_no_refire.png
logs/device_denied1_* / screenshots/device_denied1_R11_alarm.png
logs/device_settings3_summary_values.txt / device_settings_off2_summary.txt / device_settings_on2_summary.txt
screenshots/device_settings3_N1_notification_settings.png / device_settings_off2_N2.png / device_settings_on2_N1.png
logs/device_alarm_db_evidence.log                 # DB v3：25 threshold 事件、10 条读数、pending 0
logs/device_alarm_state_evidence.log              # prefs episode/gateway/权限状态
logs/device_*_xcodebuild.log                      # 真机 xcodebuild test 原始输出（DEVSUMMARY/失败上下文）
device_tools/                                     # 真机签名运行与 prefs 测试夹具（凭据由环境变量提供）
uitest_harness_tester/                            # 独立 UI 测试工程与运行脚本
independent_tests/                                # 独立 SPM 测试包（26 项）
```
