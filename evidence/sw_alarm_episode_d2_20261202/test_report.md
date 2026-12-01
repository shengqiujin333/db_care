# 软件验证 TestEvidence：D2 普通报警 episode 去重真机复测（AA-007 A-2）

- 工作项：`dengbei14/android/alarm-episode-dedup/v1`（D2 / D-44 / D-45 / D-46 / D-47 / D-48）
- 被测对象（subject）：`artifacts/android_implementation_alarm_episode.md` 对应源码提交与 debug APK；真机数据源为既有 CH592 网关真实 BLE FFE2 缓存
- 上游：`EV-SW-ALM-20261127` §4 D2；TD-SW-ALM-001 `SW-REP-01` / `SW-GRD-02` / `SW-REP-03`
- 执行时间：2026-12-02 01:07 – 03:19（设备本地 UTC+8；报告内均为设备本地时间）
- 结论：**TEST_FAIL**（`failure_cause=EXTERNAL_CONDITION_UNEXECUTED`；未测出本项产品缺陷）
  - `SW-REP-01`（同一真实缓存值 ≥20 min、≥6 周期、覆盖 ≥900 s 不重复）：**PASS**
  - `SW-REP-03`（进程重启后同值观察）：**PASS（观察项）**
  - `SW-GRD-02` 的“守护关闭期间新值”子项：**NOT EXECUTED**（无固件注入构建、当前正式包无 A-4 A-TEST、观察窗口内真实缓存值未变化；按任务要求不得用同一旧缓存值替代）
  - `SW-GRD-02` 的“关闭期间已评估、重启守护后不报警”回归：以**同一真实值**另作显式守护会话边界观察（FIRE 一次），仅作补充证据，不冒充“新值”子项通过

> 本报告只对本次实际安装字节、实际网关缓存值、实际手机状态与时间窗有效。传感器与网关未烧录/未修改；测试侧未修改产品源码、既有 MyPrefs 键、SQLite 结构或告警判据。

---

## 1. 版本、构建与安装身份

| 项 | 值 | 证据 |
|---|---|---|
| 仓库/分支 | `D:\mypro\beiwo2\AIP`，`main`，实现提交 `e9f4d41` | `git log/show`；工作区源码无未提交产品改动 |
| 实现文件 | 新增 `telemetry/AlarmEpisodeTracker.kt`、`AlarmEpisodeStore.kt`；修改 `MqtttService.kt`；新增 2 个测试套件 | `git show --stat e9f4d41` |
| 构建 | `cd dengbei_care && ./gradlew clean :app:assembleDebug --offline` → BUILD SUCCESSFUL，36 tasks executed；Kotlin 告警 10 条（均为既有文件告警，新文件无告警） | `evidence/sw_alarm_episode_d2_20261202/20_clean_assembleDebug.log` |
| 被测 APK | `app-debug.apk`，10,381,228 B（clean 构建），versionCode 10 / versionName 1.9，applicationId `com.jinyuni.dengbei_care` | `24_apk_badging.txt` |
| APK SHA-256 | `b6f4abcc75aaf5eb8016c35b88fb7fd2b1de085497b6bc7719e29ef0dc71120d`（保留副本 `app-debug-tested.apk`） | `sha256sum`；`android_test install` 回读设备侧 sha256 与之一致 |
| 签名 | Android Debug，cert SHA-256 `773e4ef63f06b85b2a1d20fd65a8df6b8dfafce1a41fcb2adddfd513b08d9255`，v2 校验通过 | `25_apksigner_verify.txt` |
| 清单 | 与 A-1 基线 `android_alarm_stop_a1_20261201/apk_badging.txt` 147 行逐行一致（0 差异），无新增组件/权限 | `24_apk_badging.txt`、`27_badging_vs_a1.diff`（空） |
| dex 核查 | `lastAlarmTime` 0；`AlarmEpisodeTracker` 24、`AlarmEpisodeStore` 15；`ATEST_INGEST`/`TestFeedReceiver`/`com/jinyuni/dengbei_care/atest` 均为 0 | `26_apk_dex_markers.txt` |
| 无字节复现说明 | 同一 clean 源码连续两次 clean assembleDebug 产生不同 APK SHA（仅打包非确定性），故以**本次实际安装字节**的 SHA-256 与设备回读为准；源码/版本/清单/签名一致 | 两次构建记录；安装工具回读 |
| 安装/版本 | 覆盖安装（保留数据），`lastUpdateTime=2026-12-02 01:07:09`，versionCode 10 / versionName 1.9 | `05_dumpsys_after_install.txt` |
| 手机 | Redmi 8A `olivelite`，序列号 `12f046690506`，Android 10 / API 29，蓝牙开启、屏幕常亮 | `00_pm_list.txt`、`12_power.txt` |
| 网关/设备绑定 | `gateway_ble_addr=84:C2:E4:03:02:02`；`macid_name_map={"6A002C00":"t1"}`；真实读取 `GwID=B1:17:9C:7A:4E:E0, dev=1` | prefs、`13_logcat_cycle2.txt` |
| 报警参数 | 全局默认 `tempmin=29 / tempmax=35 / hummin=40 / hummax=75 / tempdrop=2 / humdrop=0.1`；震动/铃声/阈限开关均为 1 | `02_prefs_before.txt`、`06_prefs_after_install.txt` |

### 1.1 宿主机测试（独立执行）

| 项 | 结果 | 证据 |
|---|---|---|
| 全量 `:app:testDebugUnitTest --rerun-tasks --offline` | BUILD SUCCESSFUL；**42 套件 / 354 项 / 0 失败 / 0 错误 / 0 跳过** | `23_unit_tests_final.log`、`22_unit_test_summary.txt` |
| 新增矩阵 `AlarmEpisodeTrackerTest` | 35 项全通过 | 同上 |
| 新增持久化/接线 `AlarmEpisodeDedupItem002VerificationTest` | 12 项全通过 | 同上 |
| 覆盖 | 同值跨 900 s/6 周期、值/类型变化、NONE/NOT_CONFIGURED 清除、guard off/重启、floor 899999/900000/900001、encode/decode 往返、损坏串、24 h 过期、量化负数/0.1/非有限值、连续读取顺序、并发（调用方锁）只一次副作用、紧急误传防御、9 台上限淘汰 | `AlarmEpisodeTrackerTest.kt`、`AlarmEpisodeDedupItem002VerificationTest.kt` |

> 宿主机测试只证明纯逻辑与静态接线；以下真机结论均来自实际 APK + 真实网关缓存，不以宿主机替代。

---

## 2. 真机执行时间线（关键事件）

| 时间 | 事件 | 证据 |
|---|---|---|
| 01:07:56 | 点击「启动」开启守护；服务收到 START_STOP_GUARD 1.0，`AlarmEpisodeStore cleared=0 removed=0`；`measure_state=stopping` | `07_logcat_after_start.txt`、prefs |
| 01:14:48.229 | 首次成功读取真实缓存 `id=6A002C00, H=36.4%, T=20.9°C` | `31b_logcat_repeat_window2.txt` |
| 01:14:48.400 | **A1 FIRE**：`key=THRESHOLD\|209\|364 reason=FIRE fire=true fired=true`；震动 `Waveform[0,500,1000]`；铃声 MediaPlayer 启动；通知尝试被 MIUI 拦截 | `13_logcat_cycle2.txt`、`15_vibrator_after_first_alarm.txt`、`17_notification_after_first_alarm.txt` |
| 01:15:00.753 | activity_touch 静音（铃声停止、震动取消），守护保持 `stopping` | `13_logcat_cycle2.txt`、prefs |
| 01:26:59.712 | **值变化**：`T=21.7°C H=35.2%` → 新 key `THRESHOLD\|217\|352`；距 A1 731 s < 900 s → `reason=FLOOR_NOT_ELAPSED fire=false`（无副作用） | `31b_logcat_repeat_window2.txt` |
| 01:42:26.719 | **A2 FIRE**（floor 后首次同 key）：`key=THRESHOLD\|217\|352 reason=FIRE fire=true`；震动/铃声/通知尝试 | `31b_logcat_repeat_window2.txt`、`35_vibrator_after_second_alarm.txt` |
| 01:42:40.137 | activity_touch 静音；守护保持 `stopping` | `31b_logcat_repeat_window2.txt` |
| 01:54:46.403 | 同 key 读取：`reason=EPISODE_ALREADY_ALARMED fire=false`（距 A2 740 s） | `31b_logcat_repeat_window2.txt` |
| 02:10:18.116 | 同 key 读取：`reason=EPISODE_ALREADY_ALARMED fire=false`（距 A2 **≈1672 s ≈ 27 min 52 s**，已过 ≥900 s；此间 ≥7 个 180 s 读取周期） | `31b_logcat_repeat_window2.txt` |
| 02:14:38 | `am force-stop`；进程结束；MyPrefs 中 episode 状态保留（`updatedAt=02:10:18`） | `54_prefs_after_force_stop.txt` |
| 02:14:50 | 重新启动 App（pid 7121）；守护按 `measure_state=stopping` 恢复为「停止」；未见 `clearEpisodes` | `55_logcat_after_relaunch.txt`、`83_ui_home_after_relaunch.xml` |
| 02:23:00.261 | 进程重启后同 key 读取：`key=THRESHOLD\|217\|352 reason=EPISODE_ALREADY_ALARMED fire=false`（floor 早已过期，证明持久化生效） | `58_logcat_rep03_read3.txt` |
| 02:28:02 | 点击「停止」关闭守护：`cleared=1 removed=0`；episode key/alarmed 清除、`lastSideEffectAt` 保留；`measure_state=starting` | `60_prefs_guard_off.txt`、`61_logcat_guard_stop.txt` |
| 02:35:20.833 | 守护关闭期间读取：`key=THRESHOLD\|217\|352 reason=GUARD_OFF fire=false`（只记录、不副作用） | `63_logcat_guardoff_2.txt` |
| 02:47:41.101 | 守护关闭期间读取：`reason=GUARD_OFF`（同值） | `65_logcat_guardoff_4.txt` |
| 03:00:01.318 | 守护关闭期间读取：`reason=GUARD_OFF`（同值） | `67_logcat_guardoff_6.txt` |
| 03:08:27 | 点击「启动」重启守护：`cleared=1 removed=0`；key/alarmed 清除、`lastSideEffectAt=1796146946615`（01:42:26）保留；`measure_state=stopping` | `68_prefs_guard_restart.txt`、`69_logcat_guard_restart.txt` |
| 03:12:20.896 | 重启守护后首次同值读取：`key=THRESHOLD\|217\|352 reason=FIRE fire=true fired=true`（显式会话边界新 episode，floor 已过）；震动/铃声/通知尝试 | `70_logcat_after_guard_restart.txt`、`71_vibrator_after_restart_alarm.txt` |
| 03:12:33.781 | activity_touch 静音；守护保持 `stopping` | `70_logcat_after_guard_restart.txt` |

---

## 3. 逐项验收对照

### 3.1 `SW-REP-01`：同一真实缓存值不重复报警 —— PASS

- 真实缓存值 key `THRESHOLD|217|352` 自 01:26:59 起保持不变（直至 03:12 的显式守护边界，期间无值变化）。
- 该 key 首次副作用 **01:42:26**；其后：
  - 01:54:46（+12 min 20 s ≈ 740 s）同 key → `EPISODE_ALREADY_ALARMED`，无震动/铃声/通知；
  - 02:10:18（**+27 min 52 s ≈ 1672 s**）同 key → `EPISODE_ALREADY_ALARMED`，无震动/铃声/通知；
  - 期间读取周期：01:45:26、01:49:54、01:54:07、01:57:46、02:01:50、02:06:02、02:10:15，**≥7 个 180 s 周期**。
- 副作用独立核对（REP-01 观察窗：A2 01:42:26 至 force-stop 02:14:38）：
  - vibrator 历史中 `com.jinyuni.dengbei_care` 的报警震动仅 **01:14:48** 与 **01:42:26** 两次（A1/A2）；02:10 之后至 force-stop 前无新增；
  - 15 s 轮询（01:18:40–02:53，374 个样本）中 `mCurrentVibration` 仅 **1 次非空**（01:42:38，A2），无第二次；
  - 通知侧：`NotificationService: notification blocked by assistant request` 仅出现在 01:14:48、01:42:26、03:12:20 三个 FIRE 时刻；同 key 抑制读取时刻无通知尝试（03:12:20 为后续“显式重启守护”观察，见 §3.4）。
- 静音：A2 后由 `AlarmSilencer source=activity_touch` 静音（01:42:40），守护 `measure_state=stopping` 保持；测试在 01:44:54 另执行空白区域点击时报警已被停，未产生新 silence 记录（如实记录）。
- 结论：**同一未变化值首次副作用后，经过 ≥900 s 且 ≥3 个 180 s 读取周期不再产生第二次震动/铃声/通知**；原 D2“900 s 定时复报”未复现。

### 3.2 值变化 → 新 episode；floor 后首次同 key 触发一次 —— PASS

- 01:26:59 真实缓存由 `20.9/36.4` 变为 `21.7/35.2`（key 由 `209|364` 变为 `217|352`），距 A1 731 s → `FLOOR_NOT_ELAPSED`，无副作用；
- floor 后 01:42:26 首次同 key 读取 → `FIRE` **一次**；随后同 key 持续 `EPISODE_ALREADY_ALARMED`。
- 与验收“值任一位 ×10 变化且仍越限时形成新 episode，floor 后首次同 key 读取触发一次”一致。

### 3.3 守护关闭期间只记录、不副作用 —— PASS（同值观察）

- 02:35:20、02:47:41、03:00:01 三次成功读取均在 `guardOn=false` 下判定为 `GUARD_OFF`，`fire=false`，episode key 只更新，无震动/铃声/通知；
- `lastSideEffectAt` 保持 01:42:26 不被消耗。
- 注：该窗口内真实缓存值始终为 `21.7/35.2`，**未出现新值**（见 §4）。

### 3.4 重启守护后当前越限值可报警一次 —— PASS（同值观察，非“新值”子项）

- 03:08:27 显式「启动」守护：`clearEpisodes` 清除 key/alarmed、保留 `lastSideEffectAt`；
- 03:12:20 下一成功读取（同值）→ `FIRE` 一次；表明“守护关闭期间已评估”不会导致重启后不报警（`SW-GRD-02` 的原始回归点未复现）；
- 该观察使用同一真实缓存值，**仅作为显式会话边界语义证据**，不替代 §4 的“新值”子项。

### 3.5 进程重启同 key 不重复 —— PASS（观察项，`SW-REP-03`）

- 02:14:38 force-stop；02:14:50 重启；守护按 prefs 恢复；
- 02:23:00 同 key 读取 → `EPISODE_ALREADY_ALARMED`，无副作用；此时 floor 已过期（距 A2 约 40.5 min），证明是持久化状态而非时间节流抑制；
- MyPrefs 新键 `alarm_episode_6A002C00` 跨进程保留；既有键未改。

### 3.6 持久化与兼容面 —— PASS（设备观察 + 宿主矩阵）

- 新键仅 `alarm_episode_<devId>`；设备观察既有键（`dev_*`、`tempmin`、`macid_name_map` 等）不变；SQLite 表结构与类型/文案不变（`alarm_events` 仍为 `threshold/温湿度超限报警`）。
- `alarm_events` 仍按每次 WARNING/ALARM 落库：本轮成功评估共新增 10 行（含 floor 抑制、同 key 抑制、guard off、进程重启后、重启守护后各次），**不因去重而减少**；`temperature` 行仍只在守护开启时写入。
- 损坏/缺失/过期状态、9 台设备上限、开关全 0 不消耗、并发双触发：由宿主机 354 项用例覆盖（含损坏串、24 h 边界、899999/900000/900001、并发线程只 1 次副作用）；**未在真机注入损坏/过期 prefs**（避免改动用户数据），不作为真机通过证据。
- 日志字段：`AlarmEpisode` 行含 `devId/key/reason/lastSideEffectAt/guardOn/fire/fired`，无敏感信息；`AlarmEpisodeStore` 行含 `cleared/removed` 或损坏/过期原因。

### 3.7 紧急 >65 ℃ 与告警判定不变 —— 代码/宿主覆盖，真机未执行

- 本项未修改 `AlarmEvaluator`、通知文案、`alarm_events` 类型、入库/上传/守护门控、180 s 节拍（`git show --stat` 仅 3 个实现文件 + 测试）；
- 紧急路径在 `MqtttService` 中仍独立于 `handleAlarmEpisode`，每次读取触发且不更新普通 `lastSideEffectAt`（静态核查 + 单测防御分支）；
- 真机无 >65 ℃ 真实值，紧急路径**未在真机执行**，不以模拟代替。

---

## 4. 未执行项、外部条件与异常

| 项 | 状态 | 原因/实际 |
|---|---|---|
| `SW-GRD-02`：守护关闭期间**新值**、重启守护后报警 | **NOT EXECUTED** | ① 无传感器固件注入测试构建（当前缺失，且烧录不属本能力）；② 当前正式 debug 包无 A-4 A-TEST/L1 注入入口（dex 标记均为 0）；③ 守护关闭窗口 02:28:02–03:08:27（40 min 25 s，3 次成功读取）真实缓存始终为 `21.7/35.2`，未自然变化。按任务要求不得用同一旧缓存值替代。 |
| 条件先清除后重新越限 | 宿主覆盖，真机未执行 | 观察窗口内缓存始终越限，无“条件清除”真实样本；未人为改参/造值。 |
| 紧急 >65 ℃ | 宿主/静态覆盖，真机未执行 | 无真实 >65 ℃ 值，未调温。 |
| 开关全 0 不消耗 episode | 宿主覆盖，真机未执行 | 设备开关为 1；未改用户设置以避免破坏后续观测。 |
| 损坏/过期 prefs 真机注入 | 未执行 | 宿主用例已覆盖；真机未改写用户 prefs。 |
| MIUI 通知送达 | 环境限制 | 每个 FIRE 时刻系统日志 `NotificationService: notification blocked by assistant request`（MIUI 通知助手/静默），App 已调用 `sendAlarmNotification`；三次拦截与 FIRE 一一对应，抑制读取时刻无尝试。属系统通知策略，不是本项去重缺陷。 |
| BLE 读取成功率 | 环境/链路 | 成功读取约每 12–15 min 一次，期间多轮 `configureMTU - No connection` / `status=133` / 16 s 超时；App 未崩溃，失败轮次无读数、无副作用。本报告只对成功读取样本下结论。 |
| 报警自动静音来源 | 观察 | A1/A2/重启后报警均在开始后约 12–14 s 出现 `AlarmSilencer source=activity_touch`（非本测试定时注入，来源未完全定位）；守护状态保持 `stopping`。未影响“是否重复触发”的判定。 |

---

## 5. 证据清单（均在本目录）

- 构建/身份：`20_clean_assembleDebug.log`、`21_unit_tests_rerun.log`、`22_unit_test_summary.txt`、`23_unit_tests_final.log`、`24_apk_badging.txt`、`25_apksigner_verify.txt`、`26_apk_dex_markers.txt`、`27_badging_vs_a1.diff`、`app-debug-tested.apk`
- 安装/设备：`00_dumpsys_package.txt`、`00_pm_list.txt`、`01_prefs_list.txt`、`02_prefs_before.txt`、`05_dumpsys_after_install.txt`、`06_prefs_after_install.txt`、`11_bt_dumpsys.txt`、`12_power.txt`
- 报警/重复窗口：`13_logcat_cycle2.txt`、`14_prefs_after_first_alarm.txt`、`15_vibrator_after_first_alarm.txt`、`16_audio_after_first_alarm.txt`、`17_notification_after_first_alarm.txt`、`30_sideeffect_poll.txt`、`76_poll_analysis.txt`、`31_logcat_repeat_window.txt`、`31b_logcat_repeat_window2.txt`、`34_prefs_after_second_alarm.txt`、`35_vibrator_after_second_alarm.txt`、`39_logcat_cycle_a2_1.txt`…`47_logcat_a2_cycle6.txt`、`50_logcat_a2_cycle7.txt`、`51_vibrator_end_rep01.txt`、`52_prefs_end_rep01.txt`、`53_notification_end_rep01.txt`
- 进程重启：`54_prefs_after_force_stop.txt`、`55_logcat_after_relaunch.txt`、`56_logcat_rep03_read.txt`、`57_logcat_rep03_read2.txt`、`58_logcat_rep03_read3.txt`、`83_ui_home_after_relaunch.xml`
- 守护关闭/重启：`59_prefs_before_guard_stop.txt`、`60_prefs_guard_off.txt`、`61_logcat_guard_stop.txt`、`62_logcat_guardoff_1.txt`…`67_logcat_guardoff_6.txt`、`68_prefs_guard_restart.txt`、`69_logcat_guard_restart.txt`、`70_logcat_after_guard_restart.txt`、`71_vibrator_after_restart_alarm.txt`
- 数据库：`db_snapshot.sqlite(-journal)`、`43_db_query.txt`、`db_final.sqlite(-journal)`、`75_db_final_query.txt`、`42_db_list.txt`
- UI：`80_home_after_first_alarm.png`、`82_ui_home_0119.xml`、`84_home_final_card.png`、`85_ui_home_final.xml`
- 脚本：`poll_sideeffect.py`、`analyze_poll.py`、`query_db.py`、`scan_dex_markers.py`、`summarize_junit.py`（均为只读/测试辅助，未进正式包）

---

## 6. 结论与建议

1. **D2 修复在真机核心场景通过**：同一未变化真实缓存值在首次副作用后跨越 ≥900 s、≥7 个 180 s 读取周期、进程重启、守护关闭再重启等场景，均未出现第二次普通副作用；值变化形成新 episode 且 floor 后只触发一次；`alarm_events`/入库/上传/UI/守护门控/180 s 节拍/告警文案与类型未变。
2. **本项整体仍返回 TEST_FAIL**：`SW-GRD-02` 的“守护关闭期间新值”子项因缺少固件注入或 A-TEST 注入而 **NOT EXECUTED**，且真实缓存窗口内未自然变化；按“未执行不等于通过”不将其计为通过。`failure_cause=EXTERNAL_CONDITION_UNEXECUTED`，未测出本项产品缺陷，建议 Runtime 阻断无意义的实现返工。
3. **后续可执行条件**（任一即可补齐 `SW-GRD-02` 新值子项）：
   - 提供可注入 `y≠x` 的传感器固件测试构建（并保留真实 433/BLE 链路）；或
   - 提供 A-4 的 A-TEST（L1，App 读取级）正式受控入口并在测试变体启用、正式包排除；或
   - 在真实缓存窗口内由现场提供一次温度变化（>0.9 ℃ 或无光条件满足）以产生新值。
4. 未执行的紧急 >65 ℃、开关全 0、损坏/过期 prefs 真机注入继续沿用宿主矩阵证据，不扩充为真机通过结论；MIUI 通知拦截与 BLE 链路成功率作为环境事实单独记录。
