# iOS 报警与静音（`dengbei14/ios/alarm-silence/v1`）实现证据

日期：2026-12-04（Mac/设备本地时间）
角色：iOS 工程（实现侧自检；不替代软件测试的独立验收）

前置说明：
- 本轮先复核第 4 项 `mqtt-upload/v1` 复验报告：`evidence/ios_mqtt_verify_20261202/test_report.md` 已为 **TEST_PASS**
  （7a7d7f9 FAIL → 6325f3c 修复复验 → 第 3 轮重建/复测），本增量未改动 MQTT/上传代码；
  `IOS-MQTT-01`/`IOS-UPL-01` 仍为人工批准的 **NOT EXECUTED (APPROVED_DEFERRED)**。
- 操作方提供的 Mac 地址 `192.168.0.103:22` 实际是本 Windows 执行机的 Wi-Fi 地址（连接被拒）；
  本轮使用已核验可达的 `192.168.0.100:22`（macOS 15.5 / Xcode 16.4），未把 `.103` 写成可用。

## 1. 范围与实现

- Core（`AiShouHuCore/Alarm/`、`AiShouHuCore/Reading/`）：
  - `AlarmEvaluator`：`temperature > 65.0` 严格紧急（65.0 不触发，与开关/守护无关）；阈值严格比较；
    5/10/15 分钟下降窗口各取 `[now-W-1800, now-W]` 内**最新**有限样本；温度与湿度下降均严格大于阈值、任一窗口命中；
    优先级 `EMERGENCY > THRESHOLD > DROP > NONE`（同时成立用超限文案）；两开关全 0 → `NOT_CONFIGURED/未设置报警`。
  - `AlarmEpisodeTracker`：仅 DROP/THRESHOLD；`(outcome,temperature×10,humidity×10)` 为 key；
    NONE/NOT_CONFIGURED 清 key/alarmed 保留 `lastSideEffectAt`；新 key 不消费；同 key 已消费不再触发；
    `now-lastSideEffectAt < 900000` 不触发；守护关闭只记录 key 不消费；显式启动/停止清除 key/alarmed 但保留 floor；
    `updatedAt` 超过 24 h 丢弃；损坏状态按空（并清理键）；紧急不进入本模块、不更新普通 `lastSideEffectAt`。
  - `AlarmEpisodeStore`：每设备键 `alarm_episode_<devId>`；损坏/过期清理；最多 9 条，第 10 条按 `updatedAt` 最旧淘汰
    （损坏优先）；`clearEpisodes` 只清 key/alarmed。
  - `AlarmNotificationContent`：`identifier=<devId>`、`[设备名] 报警`（空名回退 `[devId] 报警`）、
    正文报警文案 + `设备: 名称`、`category=alarm`、动作 `stop_alarm`。
  - `AlarmSilenceController`：音频/震动/通知端口 + 唯一静音入口 `silence(reason:)`；
    普通报警按 `zhendongalarm/xianglingalarm` 开关，紧急忽略开关；至少一项副作用成功才返回 true；
    静音幂等（重复调用不重复停音频/不覆盖原因）；通知/音频/震动全部失败不进入提醒态、不消费 episode；
    不撤回已投递通知、不删除 `alarm_events`、不改守护状态。
  - `ReadingProcessingPipeline`：固定顺序 基准 → 判定 → 卡片报警 → `alarm_events`（WARNING/ALARM）
    → 守护门控写 `temperature` → 上传入队（守护中）→ 卡片读数 → 普通 episode 副作用；
    紧急每次提醒；整条管线在递归锁内串行（BLE/MQTT/夹具不会对同一 episode 双触发）。
- App：
  - `Platform/Alarm/AlarmController.swift`：`AVAudioPlayer` 循环随包 `alarm.wav`（自生成，44 144 B）、
    音频会话 `.playback`；每 1.7 s 系统震动；`UNNotificationCategory alarm` + “停止报警”动作；
    通知 delegate 前台只展示横幅/列表（App 内音频/震动为主，避免重复声），后台按系统提示音策略；
    点击/动作统一静音；镜像 `activeAlarms` 供横幅/卡片。
  - `Platform/Alarm/WindowTapSilencer.swift`：窗口级 `UITapGestureRecognizer`
    （`cancelsTouchesInView=false`、允许同时识别），任意位置单击静音且不吞按钮/导航/页签点击。
  - `Platform/Reading/ReadingPipeline.swift`：实现 `AlarmPipelineEnvironment`，把 Core 管线接到
    SQLite / 参数簿 / 报警控制器；保留卡片最近判定（`alarmStates`）用于严重级别，静音清空。
  - `LocalDataStore`：报警参数解析（每设备 → 全局 → 代码默认；非法数值回退）、基准查询、`alarm_events` 写入、
    episode 存取与守护边界清理、近 24 h 报警记录；启动/停止/到期/非法结束时间清除 episode（保留 floor）。
  - `HomeView`：报警横幅 + “停止报警”；卡片严重级别/文案；详情页真实 24 h 报警记录（库不可用时显示存储提示）。
  - `AppState`：接线全部依赖；守护停止/到期 → 静音；删除设备 → 移除卡片报警状态。

## 2. 宿主测试（Mac，`swift test`）

环境：macOS 15.5 / Xcode 16.4（`192.168.0.100`）。
结果：**228 tests / 0 failures**；clean 重跑 **228 / 0**。日志：`evidence/ios_local_data_20261202/mac/swift_test_mac.log`、
`swift_test_mac_clean.log`。

| 套件 | 用例数 | 覆盖要点 |
| --- | --- | --- |
| `AlarmEvaluatorTests` | 12 | 65.0/65.1 紧急边界、阈值等于不触发、5/10/15 窗口上下界与最新样本、温湿 AND、严格大于、文案优先级、非有限值 |
| `AlarmEpisodeTrackerTests` | 13 | 首次/同 key 不重复、变值新 key、899999/900000/900001、24 h 过期、损坏、NONE/NOT_CONFIGURED 清理、清除保留 floor、紧急排除、序列化往返 |
| `AlarmEpisodeStoreTests` | 6 | 存取往返、损坏/过期清理、边界清除保留 floor、9 台上限淘汰最旧、损坏优先淘汰 |
| `ReadingProcessingPipelineTests` | 9 | 调用顺序、守护关闭不入库/不入队/不副作用、紧急每条提醒、开关全 0 不消费、全部失败不消费且下次重试、同 key 一次、NONE 清 episode、非法 ID/非有限值、并发串行（max 1） |
| `AlarmSilenceControllerTests` | 10 | 通知/音频/震动启动、开关、紧急忽略开关、静音幂等、无报警 no-op、全部失败、仅通知成功、四类来源、删除设备、并发静音 |
| `AlarmNotificationTests` | 3 | 标题/正文/设备名回退、identifier 稳定、category/动作标识 |

## 3. 构建与产物

- `xcodebuild -scheme AiShouHu -configuration Debug -destination 'generic/platform=iOS'`：`** BUILD SUCCEEDED **`；
  `clean build` 同样成功（日志 `evidence/ios_local_data_20261202/mac/xcodebuild_app_debug*.log`）。
- 产物检查（`mac/built_app_inspection.log`）：`alarm.wav` 44 144 B 已随包；
  `AlarmController`/`AlarmSilenceController`/`AlarmEpisodeTracker`/`WindowTapSilencer` 符号存在；
  `jd-ca.crt` 仍为 1 512 B；pbxproj 注册 `Platform/Alarm` 组、Swift 源与音频资源。
- 语法/结构检查：`check_swift_syntax.py` 覆盖 69 个 Swift 文件、0 失败（tree-sitter；LF/UTF-8 无 BOM）。

## 4. 模拟器 UI 自检

复用软件测试者的模拟器用例（只读其工程，不改测试代码）：
`testGatewayScanUnavailableStateIsVisible` → **TEST SUCCEEDED**（`mac_uitest/uitest_scan_state.log`）。

自检发现：把“任意点击静音”直接作为 SwiftUI 根容器 `simultaneousGesture` 会破坏页签/导航点击
（首版两次复跑失败：页签“我的”与“网关与上传设置”不可达）。改为窗口级 `UITapGestureRecognizer`
（不取消触摸、允许同时识别）后该用例恢复通过；这是实现侧自检，不替代独立验收。

## 5. 真机检查

- 签名构建 → 安装 → 启动：`evidence/ios_ble_device_20261202/`（`signed_build`/`device_install`/`device_launch` 均成功，
  `app process visible: True`）。用于确认加入报警模块后启动无崩溃、签名包可安装。
- **报警触发、通知“停止报警”动作、前台音频/震动 ≤2 s 静音、后台/锁屏行为：NOT EXECUTED**。
  原因：本增量没有受控读数注入入口（读取级 fixture 属于后续 `integration-fixture/v1`），
  真实传感器/网关无法在该时间窗内人为制造 DROP/THRESHOLD/EMERGENCY；不使用占位数据或伪造报警来“验证”。
  这些项目待受控输入交付后在真机复测，当前只以宿主状态机/管线测试为证据。
- 已知平台限制（不写成通过）：后台/锁屏/被系统挂起时不保证循环音与震动；无 critical alert entitlement；
  已投递通知不可由 App 撤回/停止。

## 6. 与 Android 的有意差异

- Android 在尝试副作用前就把 episode 标记为已触发（`fired=true`）；iOS 按验收要求仅在**至少一项副作用成功**时消费 episode。
  副作用正常时两者可观察行为一致；失败时 iOS 会在下一次同 key 读数重试，不会永久静默。
- 震动使用 1.7 s 周期定时器（架构约 1.5–2 s），不是 Android 的无界循环；系统不提供“停止震动”API，取消定时器后不再发起新震动。
- 守护倒计时按真实剩余秒实现，不复刻 Android 恢复时的已知约 60 倍放大缺陷（沿用既有设计决定）。

## 7. 未执行 / 延期（不得写成通过）

- `IOS-MQTT-01` 真实平台联测（含 `IOS-UPL-01` 真实上传）：人工已批准延期，
  **NOT EXECUTED (APPROVED_DEFERRED)**；缺 12 位平台编码/业务凭据、可达 8883 网络、1010 入站来源、
  `registerphone` 与上传授权。
- 真机报警/静音受控验证：**NOT EXECUTED**（无受控读数入口，见 §5）。
- 通知权限拒绝/勿扰/锁屏等系统分支：未做真机矩阵，只记录平台限制。

## 8. 敏感信息与边界

- 本增量未新增任何凭据、密钥、证书或手机号；`alarm.wav` 为自生成正弦音，无版权依赖。
- 日志仅记录设备 ID、判定结果、副作用成功/失败与静音来源；不打印温湿度以外的凭据，不写完整手机号。
- 未改 Android/固件/网关/服务源码；未改协议、库表结构、MQTT topic/字段/认证。
- 报警记录读取真实 `alarm_events`；库不可用时显示存储提示，不伪造“无报警”。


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
