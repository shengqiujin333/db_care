# 软件验证 TestEvidence：D2 普通报警 episode 去重 + AA-007 A-4 受控读数入口真机复测

- 工作项：`dengbei14/android/alarm-episode-dedup/v1`（D2 / D-44…D-48；AA-007 A-2 / A-4）
- 被测对象（subject）：`artifacts/android_implementation_alarm_episode_a4_test_entry.md`（源码提交 `bd85c96`）构建的
  **A-TEST（atest）** 与 **A-FINAL（debug）** 两个包；真机目标 Redmi 8A `12f046690506`（Android 10 / API 29）
- 上游判据：`EV-SW-ALM-20261127` §4 D2；TD-SW-ALM-001 `SW-REP-01` / `SW-GRD-02` / `SW-REP-03`
- 执行时间：2026-12-02 04:00 – 04:51（设备本地 UTC+8）
- 结论：**TEST_PASS**（本工作项本版本已测范围）
  - `SW-REP-01`：**PASS**（同一未变化 key 首副作用后 21 min 49 s / 8 次同 key 判定 / ≥900 s 无第二次震动/铃声/通知）
  - `SW-GRD-02`：**PASS**（守护关闭期间新值只记录；重启守护后同一新值报警一次；重复读取不再触发）
  - `SW-REP-03`：**PASS（观察项）**（进程重启后同 key `EPISODE_ALREADY_ALARMED`，持久化状态生效）
  - 紧急 >65 ℃：**部分真机 + 代码/宿主**（每次判定触发已真机确认；不更新普通 `lastSideEffectAt` 已真机确认；
    “守护停止仍触发”由代码与宿主用例覆盖，本轮未单独真机注入）
  - 宿主机：两变体 **358 + 378 项全部通过**；`clean assembleDebug` 成功、10 条既有告警、无新增

> 证据层级声明：`SW-GRD-02` 的新值 `y≠x` 与 `SW-REP-01` 的 180 s 周期读数使用 AA-007 A-4 的
> **A-TEST（L1，App 读取级）** 注入；读数进入 BLE 解码后的同一生产处理入口，但**不证明**真实传感器/433/BLE 产生该值。
> 本轮另有两笔真实 BLE 缓存读数（04:19:40、04:44:18，均为 `T=20.6°C / H=35.5%`）作为真实链路端点证据。
> 传感器、网关未烧录/未修改；测试侧未修改产品源码、既有 MyPrefs 键、SQLite 结构或告警判据。

---

## 1. 版本、构建与安装身份

| 项 | 值 | 证据 |
|---|---|---|
| 仓库/分支 | `D:\mypro\beiwo2\AIP`，`main`，实现提交 `bd85c96`（工作区无未提交产品改动） | `git log/show` |
| A-TEST（真机功能测试包） | `app-atest.apk`，10,392,719 B，`versionName=1.9-atest`，versionCode 10 | `21/22/23*` 安装回读 |
| A-TEST SHA-256 | `9820de5daa3766cf03051785a04c3b8c6892599bd4cb985a009efe61fa0dc690`（设备回读一致） | `android_test install` 返回 |
| A-FINAL（独立 clean 构建） | `clean :app:assembleDebug` BUILD SUCCESSFUL，37 tasks；10,381,944 B，`versionName=1.9` | `38_clean_assembleDebug.log`、`32_badging_afinal_cleanbuild.txt` |
| A-FINAL SHA-256（本轮 clean 构建） | `ca25b32584d0a2ad02273b125617b4064c0e6870bebf01ddf5479141e7865575`（设备回读一致） | 安装回读；打包非确定性导致与实现轮 `0ff8c00f…` 不同 |
| 正式包排除 | A-FINAL：receiver **9**、`TestFeedReceiver`/`atest` 符号 **0**、权限 **22**；A-TEST：receiver **10**、含 `TestFeedReceiver`、`atest` 符号 28/23/20/1/1 | `34/35_manifest_xmltree*`、`36/37_dex_markers*` |
| 恢复后安装态 | `versionName=1.9`、`lastUpdateTime=04:48:26`，`dumpsys package` 无 `TestFeedReceiver`/`atest` | `60_dumpsys_afinal_restored.txt` |
| 手机/绑定 | Redmi 8A `olivelite`，`12f046690506`；网关 `84:C2:E4:03:02:02`，设备 `6A002C00`（t1） | `00_device_props.txt`、prefs |
| 报警参数 | `tempmax=35 / tempmin=29 / hummax=75 / hummin=40 / tempdrop=2 / humdrop=0.1`；`zhendongalarm=1`、`dengbeialarm=1`、`yuzhialarm=1`、`xianglingalarm=1` | `63_prefs_final.txt`（参数键全程未变，会话内多次 prefs 读取一致） |
| 既有数据 | 既有 MyPrefs 键、SQLite（`temperature`/`alarm_events`/`pending_uploads`）结构未改；版本 10/1.9 未改 | prefs、`db_final.sqlite` |

### 1.1 宿主机独立复跑

| 项 | 结果 | 证据 |
|---|---|---|
| `:app:testDebugUnitTest --rerun-tasks --offline` | **43 套件 / 358 项 / 0 失败 / 0 错误 / 0 跳过** | `31_host_unit_test_summary.txt` |
| `:app:testAtestUnitTest --rerun-tasks --offline` | **44 套件 / 378 项 / 0 失败 / 0 错误 / 0 跳过** | 同上 |
| 矩阵覆盖 | 同值跨 900 s/多周期、值/类型变化、NONE/NOT_CONFIGURED 清除、guard off/重启、floor 899999/900000/900001、encode/decode、损坏串、24 h 过期、量化负数/0.1/非有限值、并发只 1 次、紧急误传防御、9 台上限 | `AlarmEpisodeTrackerTest.kt`、`AlarmEpisodeDedupItem002VerificationTest.kt` |
| A-4 入口矩阵 | 启用/服务/`dev_id`/绑定/缺失值/范围/时间窗/非递减/同秒重放/量化/守护关闭期新值 | `AtestFeedCommandTest.kt`、`AtestExclusionVerificationTest.kt` |
| clean 构建告警 | Kotlin 10 条，全部既有文件（MacIdBox / MqtttService / TemperatureDatabaseHelper / 三个 UI Fragment），新增文件 0 | `38_clean_assembleDebug.log` |

> 宿主机结果只证明纯逻辑与静态接线，以下结论来自实际安装包与真实设备操作。

---

## 2. 真机执行时间线（关键事件）

| 时间 | 事件（原始日志） | 证据 |
|---|---|---|
| 04:01:35 | 安装 A-TEST（保留数据），`versionName=1.9-atest`，SHA `9820de5d…c690` | 安装工具回读、`02_dumpsys_after_install.txt` |
| 04:04:19 | 启动 App（pid 10728），首页按钮「停止」= 守护运行；服务前台运行 | `10_ui_home_start.xml`、`12_services_after_launch.txt` |
| 04:05:02.777 | `ATEST_FEED accept t=250 h=550 seq=rep01-x1`；04:05:02.910 `key=THRESHOLD\|250\|550 reason=FIRE fire=true fired=true lastSideEffectAt=1796155502793 guardOn=true`；震动波形 `[0,500,1000]`、通知尝试 | `13_logcat_first_inject.txt`、`14/15/16_*_fire1` |
| 04:05:28.146 | 空白区域静音 `AlarmSilencer source=activity_touch`，守护保持运行 | `17_logcat_after_blank_tap.txt`、`18_vibrator_after_silence.txt` |
| 04:07:23.764 | **真实 BLE 读数** `id=6A002C00, H=35.5%, T=20.6°C` → 04:07:23.789 `key=THRESHOLD\|206\|355 reason=FLOOR_NOT_ELAPSED fire=false`（值变化形成新 key，floor 内不副作用） | `21_rep01_round_2.app.log` |
| 04:09:08.974 | 同值再次注入 `250\|550`，距 04:05:02 约 246 s → `FLOOR_NOT_ELAPSED`（无副作用） | 同上 |
| 04:19:40.945 | **真实 BLE 读数** 同值 `20.6/35.5` → `key=THRESHOLD\|206\|355 reason=FLOOR_NOT_ELAPSED` | `24_app_log_k1_fire.txt` |
| 04:20:29.043 | 注入真实缓存 key `206\|355`（floor 到期后首次）→ **`reason=FIRE fire=true fired=true lastSideEffectAt=1796156428950`**；震动开始 04:20:28、通知尝试 04:20:29.135 | `24_app_log_k1_fire.txt`、`24_k1_*` |
| 04:20:48.190 | 空白区域静音（`activity_touch`），守护保持 `stopping` | `24b_app_log_after_k1_silence.txt` |
| 04:23:52 – 04:42:18 | 同一 key `206\|355` 以约 180 s 间隔注入 **7 次**（seq `rep01-k-1…k-7`），全部 `reason=EPISODE_ALREADY_ALARMED fire=false`，`lastSideEffectAt` 保持 `1796156428950`；各轮 `mCurrentVibration=null` | `25_rep01_loop2_control.txt`、`26_rep01_loop2_round_1…7.*` |
| 04:44:18.604 | **真实 BLE 读数** `20.6/35.5` → 04:44:18.634 `key=THRESHOLD\|206\|355 reason=EPISODE_ALREADY_ALARMED`（距 K1 **23 min 49 s**，仍无副作用） | `40_logcat_guard_stop.txt` |
| 04:44:27.240 | UI「停止」：`source=stop_button`、`service_guard_stop`；04:44:27.285 `AlarmEpisodeStore cleared=1 removed=0`；prefs `v1\|\|0\|1796156428950\|…`、`measure_state=starting`（key/alarmed 清除，`lastSideEffectAt` 保留） | `40_logcat_guard_stop.txt`、prefs |
| 04:44:49.143 | 守护关闭期间注入新值 `y=195\|390` → **`reason=GUARD_OFF fire=false fired=false`**；`lastSideEffectAt` 未变；`mCurrentVibration=null`；无通知尝试 | `41_logcat_guardoff_y.txt`、`41a/41c` |
| 04:45:13.650 | UI「启动」：`AlarmEpisodeStore cleared=1 removed=0`；prefs `v1\|\|0\|1796156428950\|…`、`measure_state=stopping` | `42_logcat_guard_restart.txt`、prefs |
| 04:45:36.324 | 重启守护后注入同一 `y=195\|390` → **`reason=FIRE fire=true fired=true lastSideEffectAt=1796157936231 guardOn=true`**；震动开始 04:45:36、通知尝试 04:45:36.411 | `43_logcat_after_restart_y_fire.txt`、`43a/43c` |
| 04:45:48.182 | 空白区域静音，守护保持运行 | 同上 |
| 04:46:01.685 | 再次注入同值 `y` → **`reason=EPISODE_ALREADY_ALARMED fire=false`**；`mCurrentVibration=null`；无新通知 | `44_logcat_y_repeat.txt`、`44a/44b` |
| 04:46:22 | `am force-stop`，进程结束；prefs 保留 `v1\|THRESHOLD\|195\|390\|1\|1796157936231\|…` | 进程查询、prefs |
| 04:46:34 | 重启 App（pid 11960），服务前台恢复；**无 `clearEpisodes`**；04:46:51 `ATEST_ENABLE ok` | `50/51/52*` |
| 04:46:53.111 | 进程重启后注入同 key `y` → **`reason=EPISODE_ALREADY_ALARMED fire=false fired=false lastSideEffectAt=1796157936231`**；无震动/通知 | `52_logcat_rep03_samekey.txt`、`52a/52b` |
| 04:47:13.668 | 紧急注入 `66.0/55.0`（emg-1）→ 震动开始、通知尝试 | `53_logcat_emergency1.txt`、`53a/53b` |
| 04:47:31.672 | 紧急再次注入 `66.0/55.0`（emg-2）→ 再次通知尝试；普通 episode 状态与 `lastSideEffectAt` 不变 | `54_logcat_emergency2.txt`、`54a/54b`、prefs |
| 04:48:26 | 重装 A-FINAL（clean 构建 `ca25b325…`，`1.9`），`dumpsys package` 无 atest 组件；04:48:42 启动，MainActivity 前台，无 FATAL | `60/61*` |
| 04:49:53 | 恢复守护运行：`measure_state=stopping`，`finish_guard_time=2026-12-02 12:49:53`，episode key 为空、`lastSideEffectAt=1796157936231` 保留 | 最终 prefs |

---

## 3. 逐项验收对照

### 3.1 `SW-REP-01` 同一未变化值不重复报警 —— PASS

- 首次普通副作用（K1）**04:20:29**，key `THRESHOLD|206|355`，`lastSideEffectAt=1796156428950`。
- 之后同一 key 判定 **8 次**（K1 后 7 次注入 + 04:44:18 一笔真实 BLE 读数），时间跨度 **21 min 49 s（注入窗）**
  至 **23 min 49 s（最后一笔真实读数）**，全部 `EPISODE_ALREADY_ALARMED`，无第 2 次 `fire=true`。
- 副作用独立核对：
  - 7 个注入轮次的 `dumpsys vibrator` 均为 `mCurrentVibration=null`；
  - `NotificationService: notification blocked …` 仅出现在 04:05:02（x1）、04:20:29（K1）、04:45:36（GRD-02 FIRE）与两次紧急注入，
    同 key 抑制读取时刻**没有**通知尝试；
  - 04:20:48 空白区域静音后守护保持运行（直到 04:44:27 显式停止）。
- 判据满足：首副作用后 ≥900 s 且 ≥3 个读取周期（实际 8 次）内无第二次普通副作用；原 D2“900 s 定时复报”未复现。
- **层级说明**：180 s 周期读数由 A-TEST（L1，App 读取级）注入同一真实缓存值；期间真实 BLE 链路在
  04:40:57 达到 `Max attempts reached. Connection failed`，故窗口内无更多自然读数；04:19:40 与 04:44:18 两笔
  真实 BLE 读数使用同一 key（`20.6/35.5`），后者在首副作用 23 min 49 s 后仍被 `EPISODE_ALREADY_ALARMED` 抑制。

### 3.2 值变化 / 新 episode —— PASS

- 04:05:02 注入 `25.0/55.0`（`THRESHOLD|250|550`）首副作用；04:07:23 真实缓存变为 `20.6/35.5`
  （`THRESHOLD|206|355`）→ 新 key 在 floor 内 `FLOOR_NOT_ELAPSED`；04:20:28 floor 到期后首次同 key → `FIRE` 一次。
- 说明“值任一位 ×10 变化且仍越限时形成新 episode，floor 后首次同 key 读取触发一次”；未出现同 key 定时复报。

### 3.3 守护关闭期间只记录、不副作用；重启后报警 —— `SW-GRD-02` PASS

- 04:44:27 显式「停止」：`clearEpisodes cleared=1 removed=0`，key/alarmed 清除、`lastSideEffectAt` 保留；
  `measure_state=starting`。
- 守护关闭期间注入新值 `y=195|390`（与旧值 `206|355`、`250|550` 均不同）：`reason=GUARD_OFF fire=false`，
  prefs 记录 `key=195|390, alarmed=0`，`lastSideEffectAt` 未消耗；无震动/铃声/通知。
- 04:45:13 显式「启动」：`clearEpisodes cleared=1 removed=0`，key/alarmed 清除、`lastSideEffectAt` 保留。
- 04:45:36 再次注入 `y` → `FIRE` 一次（floor 已过，距 K1 约 25 min），震动/铃声调用/通知尝试均出现；
  04:46:01 再注入同值 → `EPISODE_ALREADY_ALARMED`，无第二次副作用。
- **“守护关闭期间已评估导致重启后不报警”的 SW-GRD-02 缺陷未复现**。

### 3.4 进程重启后同值不重复 —— `SW-REP-03` PASS（观察项）

- 04:46:22 `force-stop`；04:46:34 冷启动，服务恢复且**未触发 `clearEpisodes`**；04:46:53 同 key 注入 → `EPISODE_ALREADY_ALARMED`。
- 该时刻距上次副作用仅 77 s（floor 未过）。若持久化状态丢失，同一注入应记录 `FLOOR_NOT_ELAPSED`
  （本轮 04:09:09 已有该分支实际日志对照）；实际为 `EPISODE_ALREADY_ALARMED`，证明从 MyPrefs
  `alarm_episode_6A002C00` 恢复了 `episodeKey/episodeAlarmed`。
- 强制停止前 prefs 为 `v1|THRESHOLD|195|390|1|1796157936231|1796157961672`，重启后未经显式守护边界。

### 3.5 紧急 >65 ℃ —— 部分真机 + 代码/宿主

- 真机注入 `66.0/55.0` 两次（04:47:13、04:47:31），每次都出现通知尝试（`notification blocked by assistant request`），
  第一次震动开始时间 `04:47:13`；说明紧急路径每次判定触发、不受普通 episode 去重影响。
- 两次紧急注入后，普通 episode 仍为 `THRESHOLD|195|390|1`，`lastSideEffectAt` 保持 `1796157936231` 不变
  —— 紧急不更新普通 `lastSideEffectAt`。
- “守护停止时紧急仍触发”本轮未单独真机注入（A-TEST 已随 A-FINAL 恢复而移除）；由源码（紧急块在守护门控之前）
  与宿主 `service_emergencyPathStaysOutsideEpisodeDedup` 覆盖，**不作为真机通过项**。

### 3.6 `alarm_events`、入库、UI、守护门控、180 s 节拍 —— PASS

- 本轮 `alarm_events` 新增 20 行（id 119–138），逐次评估一行，包含 FIRE、floor 抑制、同 key 抑制、guard off、
  重启守护、进程重启后、紧急各情形；类型/文案未变：
  - `threshold / 温湿度超限报警`（1796155502…1796158012）
  - `emergency / 紧急报警，温度超过65度，谨防火灾`（1796158033、1796158050）
- 守护关闭时注入读数不写 `temperature` 表（既有 `storeflag` 语义），与生产一致；A-TEST 仅跳过云上传入队
  （`skipCloudUpload=true`），正式调用点默认 false，上传门控/退避未改。
- UI 卡片在读取后更新（`警告`、`20.6°C`）；守护按钮状态与 `measure_state` 一致；180 s 读取节拍与 BLE 重连行为未改。
- 日志字段完整：`alarm_episode dev=… key=… reason=… lastSideEffectAt=… guardOn=… fire=… fired=…`，无敏感信息。

### 3.7 持久化 / 兼容面 —— PASS（设备 + 宿主）

- 仅新增 `alarm_episode_6A002C00`（每设备一条），既有键未改；SQLite 结构与版本未改。
- 损坏/缺失/24 h 过期、9 台上限、开关全 0 不消耗 episode、并发顺序：宿主矩阵覆盖；
  **真机未改写用户 prefs/开关**，不冒充真机通过。
- 守护关闭/重启只清除 episode key/alarmed，保留 `lastSideEffectAt`（prefs 逐次核对）。

### 3.8 正式包与测试入口隔离 —— PASS

- A-FINAL（本轮 clean 构建 `ca25b325…`）：清单 receiver 9、`TestFeedReceiver`=0、dex 中
  `atest` 包/`TestFeedReceiver`/`AtestFeedCommand`/`atest.ENABLE`/`atest.FEED` 全 0；权限 22 项。
- A-TEST：receiver 10（含 `com.jinyuni.dengbei_care.atest.TestFeedReceiver`）、上述符号 28/23/20/1/1；权限同样 22 项。
- 恢复安装后 `dumpsys package` 中无 atest 组件；正式包冷启动 MainActivity 前台、无 FATAL/ANR。

---

## 4. 未执行项、环境异常与竞争假设

| 项 | 状态 | 原因/实际 |
|---|---|---|
| 固件注入（INJ-S/INJ-L/INJ-F） | NOT EXECUTED | 不属本能力；按任务允许改用 A-4 A-TEST（L1），已标明层级 |
| 真实 BLE 持续读数 | 受环境限制 | 04:40:57 `Max attempts reached. Connection failed`；窗口内成功读数仅 04:07:23、04:19:40、04:44:18。窗口内 180 s 周期由 L1 注入补齐 |
| 开关全 0 不消耗 episode | 宿主覆盖，真机未执行 | 设备四开关为 1；未改用户设置以避免破坏后续观测 |
| 损坏/过期 prefs 真机注入 | 未执行 | 宿主矩阵覆盖；未改写用户数据 |
| 条件先清除（NONE）后重新越限 | 宿主覆盖，真机未执行 | 观测窗内真实缓存始终越限；未人为构造 NONE |
| 紧急 + 守护停止 真机子项 | 未单独执行 | A-TEST 已移除后不再注入；代码/宿主覆盖，未计为真机通过 |
| MIUI 通知送达 | 环境限制 | 每个 FIRE/紧急时刻系统日志 `notification blocked by assistant request`；App 已调用 `sendAlarmNotification`，属系统通知策略 |
| 铃声资源 | 环境异常 | 04:45:36 起 `MediaPlayer: Couldn't open content://0@settings/system/alarm_alert_cache`；堆栈显示 `RingtonePlayer.startAlarm` 已调用，属系统铃声资源不可用；震动与通知尝试仍可用于区分副作用 |
| 自动化重复触摸 | 环境异常 | 紧急阶段 04:47:42–04:47:58 出现多次非测试主动输入的 `activity_touch`，并在 04:47:48 触发 `stop_button` 停止守护（`cleared=1`）。该事件发生在全部必需判据测量完成之后；随后已用 UI 恢复守护运行。未据此认定产品缺陷 |

**竞争假设与排除**：
1. *“之前 SW-GRD-02 无法执行是产品缺陷”* → 本轮用 A-TEST（L1）实际执行，守护关闭期间新值 `GUARD_OFF`、
   重启后 `FIRE` 一次，未复现原缺陷；此前的 NOT EXECUTED 确为缺少注入入口。
2. *“同 key 抑制是 900 s 时间节流”* → 进程重启后 77 s（floor 未过）同 key 仍为 `EPISODE_ALREADY_ALARMED`，
   且 floor 到期后同 key 仍不触发；证明由持久化 episode 状态抑制，而非时间节流。
3. *“新旧值混读导致误判”* → 04:07/04:09 出现 `250|550` 与 `206|355` 交替，已定位为真实缓存值变化 + 注入值交错；
   随后把注入值对齐真实缓存 key `206|355`，同 key 窗口内无其它 key 插入（唯一真实读数同为该 key）。
4. *“通知被拦截说明未触发”* → 通知尝试时间与每次 FIRE/紧急一一对应，且抑制读取时刻无尝试；拦截属 MIUI 系统策略。

---

## 5. 证据清单（本目录）

- 安装/身份：`00_device_props.txt`、`01_dumpsys_package_before.txt`、`02_dumpsys_after_install.txt`、`03_prefs_list.txt`、`63_prefs_final.txt`、`10_ui_home_start.xml`、`12_services_after_launch.txt`、`32/33_badging_*`、`34/35_manifest_xmltree*`、`36/37_dex_markers*`、`60_dumpsys_afinal_restored.txt`
- 首副作用与静音：`13_logcat_first_inject.txt`、`14_vibrator_after_fire1.txt`、`15_audio_after_fire1.txt`、`16_notification_after_fire1.txt`、`17_logcat_after_blank_tap.txt`、`18_vibrator_after_silence.txt`
- REP-01 同 key 窗口：`24_app_log_k1_fire.txt`、`24_k1_vibrator.txt`、`24_k1_audio.txt`、`24_k1_notification.txt`、`24b_app_log_after_k1_silence.txt`、`25_rep01_loop2_control.txt`、`26_rep01_loop2_round_1…7.{app,sys,vibrator}.log/txt`
- GRD-02：`40_logcat_guard_stop.txt`、`40a_vibrator_guard_stop.txt`、`41_logcat_guardoff_y.txt`、`41a_vibrator_guardoff_y.txt`、`41b_notification_guardoff_y.txt`、`41c_sys_notification_guardoff_y.txt`、`42_logcat_guard_restart.txt`、`43_logcat_after_restart_y_fire.txt`、`43a_vibrator_after_restart_y.txt`、`43b_audio_after_restart_y.txt`、`43c_sys_notification_after_restart_y.txt`、`44_logcat_y_repeat.txt`、`44a_vibrator_y_repeat.txt`、`44b_sys_notification_y_repeat.txt`
- REP-03：`50_services_after_relaunch.txt`、`51_logcat_after_relaunch.txt`、`52_logcat_rep03_samekey.txt`、`52a_vibrator_rep03.txt`、`52b_sys_notification_rep03.txt`
- 紧急：`53_logcat_emergency1.txt`、`53a_vibrator_emergency1.txt`、`53b_sys_notification_emergency1.txt`、`54_logcat_emergency2.txt`、`54a_vibrator_emergency2.txt`、`54b_sys_notification_emergency2.txt`
- 宿主机/构建：`31_host_unit_test_summary.txt`、`38_clean_assembleDebug.log`、`32_badging_afinal_cleanbuild.txt`、`34_manifest_xmltree_afinal_cleanbuild.txt`、`36_dex_markers_afinal_cleanbuild.txt`
- 数据库：`db_final.sqlite`、`db_final.sqlite-journal`（`alarm_events` 共 138 行，其中本轮 119–138；类型/文案见 §3.6）
- 正式包启动：`61_logcat_afinal_start.txt`、`62_full_logcat_buffer_after_restore.txt`
- 测试脚本（仅宿主机/测试侧，未进任何 APK）：`capture.py`、`scan_apk_markers.py`、`summarize_junit.py`、`pull_and_query_db.py`、`run_clean_build.py`、`rep01_loop.sh`、`rep01_samekey_loop.sh`

---

## 6. 结论与建议

1. 本版本（提交 `bd85c96`，A-TEST `9820de5d…c690`，A-FINAL clean `ca25b325…5575`）在真机完成
   `SW-REP-01`、`SW-GRD-02`、`SW-REP-03` 复测：同一未变化 key 只产生一次普通副作用，跨 ≥900 s / 8 次判定不复发；
   守护关闭期间新值只记录，重启守护后报警一次；进程重启后同 key 由持久化状态抑制。
2. `alarm_events` 逐次记录、类型/文案、入库/上传门控（A-TEST 仅跳过上传）、UI、守护门控、180 s 节拍与紧急路径未发现回归；
   正式包不含 A-4 测试入口，权限面与 A-2 基线一致（22 项）。
3. 宿主机两变体 358/378 项全部通过，`clean assembleDebug` 成功且无新增告警。
4. 环境限制与未执行项已如实列出：真实 BLE 链路不稳定、MIUI 通知拦截、铃声资源不可用、紧急+守护停止未单独真机执行、
   开关全 0/损坏过期 prefs/条件清除仍以宿主矩阵为准；未把这些写成真机通过，也未发现本项产品缺陷。
