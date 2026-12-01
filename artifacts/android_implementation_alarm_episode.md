# Android 实现记录：AA-007 A-2 普通报警 episode 去重（D2）

- 工作项：`dengbei14/android/alarm-episode-dedup/v1`（D2 / D-44 / D-45 / D-46 / D-47）
- 上游：`artifacts/android_architecture.md` AA-007 rev 7.0 §3 A-2；`EV-SW-ALM-20261127` §4 D2；TD-SW-ALM-001 SW-REP-01/SW-GRD-02/SW-REP-03
- 实现日期：2026-12-02
- 结果：**IMPLEMENTED（宿主机范围）**；真机重复报警/守护重启/进程重启项交软件测试用本轮 APK 独立复测，本记录不声称真机通过。

## 1. 目标与实现摘要

D2 问题：同一未变化缓存值每 900 s 再次产生震动/铃声/通知。A-2 将“普通报警去重”从
`DeviceHistory.lastAlarmTime` 的时间节流改为 **episode 去重**：

| 文件 | 变更 |
|---|---|
| `telemetry/AlarmEpisodeTracker.kt`（新增，纯逻辑） | `(outcome, 温度×10, 湿度×10)` 组成 episode key；同 key 只放行一次副作用；`900 s` 仅作为新 episode 的最小副作用间隔（floor）；NONE/NOT_CONFIGURED 清除 episode；guardOff 只记录不消费；非有限值不触发；`encode/decode` 与 24 h 过期判定；无 Android import |
| `AlarmEpisodeStore.kt`（新增，Android 适配） | 每设备一条 `MyPrefs` 新键 `alarm_episode_<devId>`；损坏/缺失/过期按空处理并记日志；设备状态上限 9（淘汰最久未更新）；显式清除保留 `lastSideEffectAt`；**不写既有键、不碰 SQLite** |
| `MqtttService.kt`（修改） | 每次 `AlarmEvaluator` 评估后（紧急除外）调用 tracker；删除 `DeviceHistory/lastAlarmTime`；只有 `decision.fireSideEffect && 至少一个震动/响铃开关=1` 才震动/铃声/通知；实际触发后 `onSideEffectFired`；开关全 0 不消费；`START_STOP_GUARD`（1.0/0.0）调用 `clearEpisodes`；`alarm_events` 落库文案/类型/逐次语义不变 |

新增并发保护：`alarmEpisodeLock` 包住“读状态→判定→副作用→写状态”，BLE 与 MQTT 回调并发时同一 episode 不会双触发。

## 2. 判定语义（与设计 A-2 一致）

1. 状态缺失或 `now - updatedAt > 24 h` → 视为空状态。
2. `NONE` / `NOT_CONFIGURED` → 清除 `episodeKey/episodeAlarmed`，保留 `lastSideEffectAt`，不副作用。
3. `DROP` / `THRESHOLD`：`key = "类型|t10|h10"`；key 变化或从空开始 = 新 episode（`episodeAlarmed=false`）；同 key 沿用消费标记。
   - `guardOn=false` → `GUARD_OFF`：只记录 key，不消费、不副作用。
   - `episodeAlarmed=true` → `EPISODE_ALREADY_ALARMED`：不再副作用（不因 900 s 到期复报）。
   - `now-lastSideEffectAt < 900000` → `FLOOR_NOT_ELAPSED`：新 episode 等到 floor 后第一次同 key 读取再触发。
   - 否则 `FIRE`。
4. 副作用实际发出后 `onSideEffectFired`：`episodeAlarmed=true`、`lastSideEffectAt=now`、`updatedAt=now`。
5. 紧急 `>65 ℃`：**不进入本模块**；每次读取/判定独立提醒，不更新普通 `lastSideEffectAt`、不受普通 episode/floor/开关/守护停止影响（保持现状）。
6. 显式守护边界：服务收到 `START_STOP_GUARD`（1.0 或 0.0）→ 清除全部 `episodeKey/episodeAlarmed`，保留 `lastSideEffectAt`；重新启动守护后当前越限值可报警一次（仍受 900 s floor），随后同值不再重复。

量化：温度/湿度 `×10` 四舍五入，支持负数与 0.1；NaN/Inf/越界返回 null，按无报警处理。

## 3. 保持不变的兼容面

- 告警判定/阈值/文案/优先级：`AlarmEvaluator` 未改。
- `alarm_events`：仍按每次 WARNING/ALARM 落库，类型与文案不变。
- 入库、云上传、UI 卡片、守护门控（`startData==1`）、180 s 节拍、通知渠道：未改。
- 既有 `MyPrefs` 键、SQLite v3、版本号/签名配置：未改。
- 正式包无新增组件/权限/测试入口；本项未新增测试专用源码或 buildType。

## 4. 新增/修改文件

| 文件 | 说明 |
|---|---|
| `dengbei_care/app/src/main/java/com/jinyuni/dengbei_care/telemetry/AlarmEpisodeTracker.kt` | 新增纯逻辑模块 |
| `dengbei_care/app/src/main/java/com/jinyuni/dengbei_care/AlarmEpisodeStore.kt` | 新增持久化适配器 |
| `dengbei_care/app/src/main/java/com/jinyuni/dengbei_care/MqtttService.kt` | 替换普通节流、接入持久化与守护清除、日志 |
| `dengbei_care/app/src/test/java/com/jinyuni/dengbei_care/telemetry/AlarmEpisodeTrackerTest.kt` | 新增 35 项纯逻辑矩阵 |
| `dengbei_care/app/src/test/java/com/jinyuni/dengbei_care/verification/AlarmEpisodeDedupItem002VerificationTest.kt` | 新增 12 项持久化/接线核查 |

## 5. 已执行的构建与测试

| 项 | 命令 | 结果 |
|---|---|---|
| clean 构建 | `./gradlew clean :app:assembleDebug --offline` | BUILD SUCCESSFUL，36 tasks executed；Kotlin 告警 10 条（与 A-1 交付基线一致，无新增） |
| 全量宿主机用例 | `./gradlew :app:testDebugUnitTest --offline` | BUILD SUCCESSFUL；42 套件 / 354 项 / 0 失败 / 0 错误 / 0 跳过（基线 40/307；本项新增 2 套件 / 47 项） |

矩阵覆盖：同值跨 900 s 与 6 个 180 s 周期不复发、值变化（温度或湿度任一 ×10 变化）、类型变化（DROP↔THRESHOLD）、
正常清除后重越限、guard off/重启、floor 899999/900000/900001、持久化往返、损坏串、24 h 过期边界、
量化负数与 0.1、非有限值、连续读取顺序、紧急误传防御、9 台上限淘汰。

## 6. 构建产物身份

- 变体：`debug`；`applicationId com.jinyuni.dengbei_care`；versionCode 10 / versionName 1.9
- APK：`dengbei_care/app/build/outputs/apk/debug/app-debug.apk`，10,381,196 B
- SHA-256：`ed67a44cd96943470ebd61e604da9ae78fcc3754233dc8ecfe9fffd49c2b8646`
- MD5：`15287535bb4a1631615fb98f28b7f7e4`
- 签名：Android Debug，APK Signature Scheme v2 通过；cert SHA-256 `773e4ef63f06b85b2a1d20fd65a8df6b8dfafce1a41fcb2adddfd513b08d9255`
- 清单与 A-1 包逐行一致（147 行，0 差异）；dex 中 `lastAlarmTime` 计数 0，`AlarmEpisodeTracker/AlarmEpisodeStore` 存在
- 源码：`f86768d` 基础上的工作区修改（Runtime 负责交接提交）；文件 SHA-256 见 `evidence/android_alarm_episode_a2_20261201/source_changes.txt`

## 7. 证据位置

- `evidence/android_alarm_episode_a2_20261201/clean_assembleDebug.log`
- `evidence/android_alarm_episode_a2_20261201/unit_tests.log`、`test_summary.txt`
- `evidence/android_alarm_episode_a2_20261201/build_identity.txt`
- `evidence/android_alarm_episode_a2_20261201/apk_badging.txt`、`apksigner_verify.txt`、`apk_dex_check.txt`
- `evidence/android_alarm_episode_a2_20261201/source_changes.txt`
- `evidence/android_alarm_episode_a2_20261201/test_evidence.md`
- `evidence/android_alarm_episode_a2_20261201/verification_notes.md`

CodeGraph 索引同步：最后一次源码修改后，在 `dengbei_care` 分两轮执行 `codegraph sync`（首轮 11 个变更文件，Added 6 / Modified 5，496 nodes；补并发用例后第二轮 Modified 1，50 nodes），并用 `codegraph query AlarmEpisodeTracker`、`codegraph query AlarmEpisodeTrackerTest`、`codegraph explore` 定向确认 `AlarmEpisodeTracker` → `AlarmEpisodeStore` / `MqtttService.handleAlarmEpisode` 的调用关系；索引库为既有 `dengbei_care/.codegraph`。

## 8. 未执行项与剩余风险

真机未执行（本能力未操作设备，属软件测试职责）：

- **SW-REP-01**：同一真实缓存值持续 ≥20 min、≥6 个 180 s 周期、覆盖 ≥900 s；首次报警后空白静音并保持守护，确认无第二次震动/铃声/通知。
- **SW-GRD-02**：守护关闭期间出现新值，重启守护后报警。新值优先固件注入；无固件注入时需 A-4 的 A-TEST（L1，App 读取级）注入 `y≠x`——**A-4 属独立任务，本项未实现 A-TEST**，若两者均不可用应记 `NOT EXECUTED`，不得用同一旧缓存值替代。
- **SW-REP-03**：进程重启后同值行为作为观察项记录（持久化状态应避免重复报警）。
- `alarm_events` 单独统计，不作为唯一判据；不以宿主机断言代替真机。

剩余风险：

- 24 h 过期是设计取舍：同一值持续越限超过 24 h 且期间状态未被刷新（例如长期无读取）后，下一次读取会重新获得一次报警资格，避免无限抑制。
- 显式启动/停止守护会清除 episode（设计 D-45），因此用户每次切换守护后当前越限值可再报警一次（仍受 900 s floor）。
- 网关缓存复读与“新的同值采样”在 BLE 协议上不可区分；本实现按保守规则视为同一 episode（设计已确认）。
- 并发保护为进程内锁；多进程场景不存在（服务单进程）。
