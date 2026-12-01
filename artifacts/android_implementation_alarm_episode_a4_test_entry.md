# Android 实现记录：AA-007 A-4 测试专用受控读数入口（A-TEST / APP-CI），用于 D2 的 SW-GRD-02 复测

- 工作项：`dengbei14/android/alarm-episode-dedup/v1`（D2；关联 AA-007 A-2 / A-4；D-44…D-48、D-53…D-57）
- 上游依据：`artifacts/android_architecture.md` AA-007 rev 7.0 §3 A-4、§4 D-53…D-57；
  `artifacts/software_test_design_mobile.md` v1.5 §4.3.2 / §4.4 / §6.1；`EV-SW-ALM-20261127` §4 D2；TD-SW-ALM-001 `SW-GRD-02`
- 返工输入：`evidence/sw_alarm_episode_d2_20261202/test_report.md`（TEST_FAIL，`failure_cause=EXTERNAL_CONDITION_UNEXECUTED`）
- 实现日期：2026-12-02
- 结果：**IMPLEMENTED**（A-TEST 入口已交付并通过宿主机验证；真机 `SW-GRD-02` 由软件测试用本记录的两个包独立复测）

## 1. 返工原因与范围

上一轮 A-2（episode 去重）实现已在真机通过 `SW-REP-01`（同一真实缓存值 ≥20 min / ≥7 个 180 s 周期不复发）、
`SW-REP-03`（进程重启同值不重复）与守护关闭/重启的同值观察；未测出产品缺陷。

`SW-GRD-02` 要求的**“守护关闭期间出现新值 y≠x → 重启守护后报警一次”** 无法执行，原因是当时：

1. 无固件注入测试构建（不属本能力）；
2. **A-FINAL（debug）中不存在 A-4 的 A-TEST 受控读数入口**（上一轮 `evidence/sw_alarm_episode_d2_20261202/26_apk_dex_markers.txt` 中 `atest`/`TestFeedReceiver` 均为 0）；
3. 观察窗内真实网关缓存值未自然变化。

因此本轮交付 A-4 契约中**已在设计中批准、但此前未实现**的 `atest` 构建类型与受控读数入口，
使 `SW-GRD-02` 的新值子项可在同一工作项下用 A-TEST 复测（证据层级固定为 App 读取级：AA-007 记 L1，TD-MOB-001 记 L2a）。
本轮**不修改** A-2 的判定语义、阈值、文案、`alarm_events` 类型、入库/上传/UI/守护门控或 180 s 节拍。

## 2. 交付内容（仅测试包；A-FINAL 不含）

### 2.1 新增/修改文件与角色

| 文件 | 类型 | 用途 |
|---|---|---|
| `dengbei_care/app/build.gradle.kts` | 修改（正式构建也含，但只新增关闭的开关） | 新增 `atest` buildType（`initWith(debug)`、`versionNameSuffix="-atest"`、同 `applicationId`、debug 签名）；`defaultConfig` 增 `buildConfigField("boolean","ATEST_INGEST","false")`，`atest` 内覆盖为 `"true"`；`buildFeatures.buildConfig=true`（AGP 8 需要）。**依赖块未改**（未新增/升级任何依赖） |
| `dengbei_care/app/src/main/java/com/jinyuni/dengbei_care/MqtttService.kt` | 修改（正式包内有效，语义不变） | ①`processTemperatureHumidityData(..., timeOverride: Long? = null, skipCloudUpload: Boolean = false)`：只在“入队云上传”处加 `&& !skipCloudUpload`，判定/副作用/落库/UI/守护门控不变；②新增只读 `companion object { fun current(): MqtttService? }`（`WeakReference`，`onCreate` 注册、`onDestroy` 清空），不改变生命周期/通知/前台语义 |
| `dengbei_care/app/src/atest/AndroidManifest.xml` | **新增（仅 atest 源集）** | 唯一清单条目：`<receiver android:name=".atest.TestFeedReceiver" android:enabled="true" android:exported="true"/>`；只在 `atest` 构建合并 |
| `dengbei_care/app/src/atest/java/com/jinyuni/dengbei_care/atest/AtestFeedCommand.kt` | **新增（仅 atest 源集）** | 纯逻辑（无 Android import）：action 常量、extras 名、值域、时间窗、非递减校验、`dev_id` 规范化；`object AtestFeedCommand` / `validate()` / `normalizeDevId()` / `Reason.*` |
| `dengbei_care/app/src/atest/java/com/jinyuni/dengbei_care/atest/TestFeedReceiver.kt` | **新增（仅 atest 源集）** | `class TestFeedReceiver : BroadcastReceiver`：`onReceive()`、`handleFeed()`、`isFeedEnabled()`；进程内存开关、服务实例变更复位、单线程串行、日志；合法读数调用 `processTemperatureHumidityData(..., skipCloudUpload = true)` |
| `dengbei_care/app/src/test/java/com/jinyuni/dengbei_care/verification/AtestExclusionVerificationTest.kt` | 新增（共享单测源集，两变体都跑） | 4 项：`ATEST_INGEST=false/true` 只按设计分布、`atest` 入口类与编译标记同进同出（用 `Class.forName` 区分变体）、`main` 源集/主清单无 atest 符号、atest 入口只在 atest 源集 |
| `dengbei_care/app/src/testAtest/java/com/jinyuni/dengbei_care/atest/AtestFeedCommandTest.kt` | **新增（仅 atest 单测源集）** | 20 项参数校验矩阵与接线边界（见 §3、§5） |

> 正式包**不含**任何 `app/src/atest/`、`app/src/testAtest/` 源码；`TestFeedReceiver`/`AtestFeedCommand`/`atest.ENABLE`/`atest.FEED` 全部只来自 atest 源集。

### 2.2 受控入口契约（与设计 A-4 一致）

| 入口 | 触发方式 | 参数 | 行为 |
|---|---|---|---|
| `ATEST_ENABLE` | `adb shell am broadcast -n com.jinyuni.dengbei_care/.atest.TestFeedReceiver -a com.jinyuni.dengbei_care.atest.ENABLE` | 无 | 置**进程内存**开关（默认 false；进程死亡复位；服务被销毁/重建后自动复位：新服务实例接管前需重新 ENABLE）；日志 `ATEST_ENABLE ok ingest=true` |
| `TEST_FEED_READING` | 同上组件，`-a com.jinyuni.dengbei_care.atest.FEED` | `dev_id`（8 HEX，已绑定）、`t_x10`（−400…1000）、`h_x10`（0…1000）、`time_sec`（可选，默认 now，须 ∈`[now−3600, now]`，同设备非递减、同秒重放合法）、`seq`（可选，仅关联，最大保留 64 字符） | 校验失败：`ATEST_FEED reject reason=<...>`，无副作用；成功：`ATEST_FEED accept dev=… t=… h=… time=… seq=… layer=reading`，随后调用 `processTemperatureHumidityData(devId, tX10/10.0, hX10/10.0, timeSec, skipCloudUpload = true)` |

拒绝原因（固定字符串，便于逐项核对）：`not_enabled`、`service_not_running`、`bad_dev_id`、`unbound`、
`missing_t`、`missing_h`、`t_out_of_range`、`h_out_of_range`、`time_out_of_window`、`time_decreasing`。
`not_enabled` 另可带 `detail=service_recreated|service_gone`（服务重建后开关已复位）。
`ATEST_ENABLE` 是注入会话边界：重新 ENABLE 会清空该设备的非递减时间记录（只影响测试入口，不写 prefs、不影响业务语义）。

处理链边界：注入点在 BLE 解密/守卫/解码**之后**，与真实读数同一生产入口；不产生 BLE/GATT/433 流量、不改
`GatewayReadState`、不写网关缓存、不伪造帧；仅跳过云上传入队。守护关闭时注入读数按既有 `storeflag` 语义
**不入本地库**（与生产一致），但 episode 状态仍记录 —— 这正是 `SW-GRD-02` 需要的路径。

## 3. 宿主机验证（已执行）

命令：`cd dengbei_care && ./gradlew clean :app:assembleDebug :app:assembleAtest :app:testDebugUnitTest :app:testAtestUnitTest --offline`

| 项 | 结果 | 证据 |
|---|---|---|
| clean 构建（debug + atest + 两套单测） | BUILD SUCCESSFUL，85 tasks executed | `evidence/android_alarm_episode_a4_20261202/10_clean_build_and_tests.log` |
| Kotlin 告警 | 去重后 **10 条**，与 A-1/A-2 基线一致；全部在既有文件，新增文件无告警 | `12_kotlin_warnings.txt` |
| `testDebugUnitTest`（A-FINAL 变体） | **43 套件 / 358 项 / 0 失败 / 0 错误 / 0 跳过** | `11_unit_test_summary.txt` |
| `testAtestUnitTest`（A-TEST 变体，含 `src/test`+`src/testAtest`） | **44 套件 / 378 项 / 0 失败 / 0 错误 / 0 跳过** | 同上 |
| 新增 `AtestFeedCommandTest` | 20 项全通过：启用/服务/`dev_id` 格式与绑定/缺失值/温湿度边界（−400、1000、0、1001 等）/时间窗（`now−3600`、`now`、超窗）/同秒重放与递减/`seq` 截断/量化 −40.0、0.1、−0.5/守护关闭期新值 + 重启后再注入 | 同上 |
| 新增 `AtestExclusionVerificationTest` | 4 项全通过（两变体各跑一次：debug 下 `ATEST_INGEST=false` 且 atest 类不存在；atest 下 `true` 且类存在；`main` 与主清单无 atest 符号） | 同上 |
| A-2 既有矩阵 | `AlarmEpisodeTrackerTest` 35 项、`AlarmEpisodeDedupItem002VerificationTest` 12 项仍全通过 | 同上 |

## 4. 两个包的身份（分别记录，结论不跨字节移交）

| 项 | A-FINAL（交付包） | A-TEST（仅受控输入用，非交付对象） |
|---|---|---|
| 构建变体 | `debug` | `atest`（`initWith(debug)` + `ATEST_INGEST=true`） |
| 构建命令 | `./gradlew :app:assembleDebug --offline` | `./gradlew :app:assembleAtest --offline` |
| APK 路径 | `dengbei_care/app/build/outputs/apk/debug/app-debug.apk` | `dengbei_care/app/build/outputs/apk/atest/app-atest.apk` |
| 大小 | 10,381,944 B | 10,392,719 B |
| SHA-256 | `0ff8c00f2293950caeda09ca17c1b477d2a6789821f3cccb10641e8c20bc0d15` | `9820de5daa3766cf03051785a04c3b8c6892599bd4cb985a009efe61fa0dc690` |
| applicationId / 版本 | `com.jinyuni.dengbei_care` / versionCode **10**、versionName **1.9** | 同 applicationId / versionCode **10**、versionName **1.9-atest** |
| minSdk / targetSdk / compileSdk | 26 / 34 / 34 | 26 / 34 / 34 |
| 签名 | Android Debug 证书 SHA-256 `773e4ef63f06b85b2a1d20fd65a8df6b8dfafce1a41fcb2adddfd513b08d9255`（`apksigner verify --print-certs` 通过） | 同一 debug 证书（覆盖安装/回装不因签名冲突失败） |
| 权限 | 22 项 | 22 项，**与 A-FINAL 集合完全相同**（0 差异） |
| 依赖 | 与上一提交相同的 `dependencies` 块（`libs.versions.toml` 未改），未新增/升级依赖 | 同左 |
| 源码基线 | 上一提交 `6cdacf3`；本轮工作区改动见 `27_source_changes.txt`（能力提交由 Runtime 在接收结果后创建） | 同一工作区 |
| 证据 | 本目录 §4/§6 | `22_dex_markers.txt`、`23_manifest_components.txt` |

> 同一 clean 源码的两次打包可能产生不同 APK SHA（打包非确定性）。上述摘要对应本目录记录的同一次
> `clean` 构建产物；复测须以**安装后设备回读的 `base.apk` 摘要**与上表对应包的 SHA-256 比对。

## 5. 正式包排除验证（本次实际执行方法与结果）

| 验证 | 方法 | A-FINAL（debug） | A-TEST（atest） |
|---|---|---|---|
| 清单组件 | `aapt dump xmltree … AndroidManifest.xml` | `receiver` 9 个，`atest/TestFeed` 标记 **0** | `receiver` 10 个，含 `com.jinyuni.dengbei_care.atest.TestFeedReceiver` |
| dex 符号 | 解包 `classes*.dex` 后按字节扫描（`scan_apk_markers.py`） | `com/jinyuni/dengbei_care/atest`=0、`TestFeedReceiver`=0、`AtestFeedCommand`=0、`atest.ENABLE`=0、`atest.FEED`=0 | 分别为 28 / 23 / 20 / 1 / 1 |
| 编译标记 | `BuildConfig.ATEST_INGEST` + 类存在性（单测，两变体各一次） | `false`，且 atest 类不在 classpath | `true`，且类在 classpath |
| 源码隔离 | 单测扫描 `app/src/main`（kt/xml）与主清单 | 无 `atest` 包/`TestFeedReceiver`/`AtestFeedCommand`/action | 仅 `app/src/atest/` 与其单测源集出现 |
| 权限面 | `aapt dump badging` 权限集合对比 | 22 项 | 22 项，差异为空 |
| D2 修复仍在包内 | dex 标记 | `lastAlarmTime`=0、`alarm_episode_`=1、`AlarmEpisodeStore`=15、`EPISODE_ALREADY_ALARMED`=1、`FLOOR_NOT_ELAPSED`=1 | 同左 |

证据文件：`21_apk_badging.txt`、`22_dex_markers.txt`、`23_manifest_components.txt`（含 `23a/23b` 原始 xmltree）、
`24_identity_and_permission_diff.txt`、`25_apksigner_verify.txt`、`26_dex_d2_markers.txt`。

另外单独验证了 `release` 构建（A-FINAL 的正式构建类型）：

- `./gradlew :app:assembleRelease -x lintVitalAnalyzeRelease -x lintVitalReportRelease -x lintVitalRelease --offline`
  → BUILD SUCCESSFUL（**跳过 lint-vital 仅因离线缓存缺少 lint 31.3.2 工件**，与本轮改动无关，属既有环境限制）；
- `app-release.apk` SHA-256 `0a4b0e1c45ae11dd43f0cb28074e023607f945cd5e2cc1ef0330d5b2e1a59136`，8,388,650 B，`versionName=1.9`；
- 清单 `receiver` 9 个、`atest/TestFeed` 标记 0；dex 中 `atest` 包/`TestFeedReceiver`/`AtestFeedCommand`/`atest.ENABLE`/`atest.FEED` 均为 0。
- 证据：`28_release_dex_markers.txt`、`28a_manifest_release.txt`、`28b_release_manifest_check.txt`。

## 6. 交给软件测试的 `SW-GRD-02`（新值子项）复测步骤

前提：Redmi 8A（`12f046690506`）在线；网关已绑定（8 位 HEX `dev_id`，如 `6A002C00`）。层级固定为 **App 读取级（L1/L2a）**，
不得写成真实 433/BLE/传感器通过。

1. **安装 A-TEST**（保留数据）：`adb -s 12f046690506 install -r app-atest.apk`，回读 `dumpsys package` 的
   `versionName=1.9-atest`、`lastUpdateTime` 与 `base.apk` SHA-256（应为 `9820de5d…c690`）。
2. **准备基线 x**：启动 App 并「启动」守护，等待服务运行且至少一次真实读取（记录 key `THRESHOLD|t10|h10`）；
   也可直接注入 x（`t_x10/h_x10` 取当前缓存值）作为基线。
3. **启用入口**：发送 `ATEST_ENABLE`（见 §2.2），记录 `ATEST_ENABLE ok`。**进程重启/服务重建后必须重新发送**。
4. **关闭守护**：UI「停止」→ 日志应出现 `AlarmEpisodeStore … cleared=1 removed=0` 与 `measure_state=starting`。
5. **守护关闭期间注入新值 y≠x**：
   ```text
   adb shell am broadcast -n com.jinyuni.dengbei_care/.atest.TestFeedReceiver \
     -a com.jinyuni.dengbei_care.atest.FEED \
     --es dev_id 6A002C00 --ei t_x10 195 --ei h_x10 400 --el time_sec <now> --es seq grd02-y
   ```
   期望：`ATEST_FEED accept … layer=reading`；`AlarmEpisode … key=THRESHOLD|195|400 reason=GUARD_OFF fire=false`；
   `alarm_events` 新增一行 `threshold/温湿度超限报警`；**无震动/铃声/通知**（守护关闭）。
   注：守护关闭时该读数不写本地库（既有 `storeflag` 语义），因此不会污染下降判定基准。
6. **重启守护**：UI「启动」→ `clearEpisodes`（`cleared=1`，`lastSideEffectAt` 保留）。
7. **再次注入 y**（`time_sec` ≥ 上一条，同值同 key 合法）→ 期望 `reason=FIRE fire=true fired=true`，**只一次**副作用；
   之后同 key 再注入 → `EPISODE_ALREADY_ALARMED`（无第二次副作用）。同时验证 `SW-REP-03` 观察项：
   `am force-stop` 后重启 App 并重新 `ATEST_ENABLE`，**不触碰守护启动/停止**（否则会 `clearEpisodes`，测到的是会话边界而非持久化），
   再注入同 key → 仍 `EPISODE_ALREADY_ALARMED`。
8. **归因（R12）**：真实 BLE 轮询仍在线，自然的 x 读数会形成自己的 key/episode 并可能触发副作用；
   只把与注入 `seq`/时间戳一一对应的 `AlarmEpisode`/`ATEST_FEED` 行计入注入 trial，不要把自然流量算作注入结论，
   也不因自然流量把 trial 判失败。
9. **恢复**：测试结束重装 A-FINAL（`app-debug.apk`，`0ff8c00f…0d15`），回读 `base.apk` 摘要与 `versionName=1.9`，
   确认清单无 `atest` 组件（重跑 §5 的清单/dex 扫描）。

设备事实：本轮**未连接手机、未安装、未运行真机用例**（本能力只做源码/构建/宿主机验证）；MIUI 通知拦截、
BLE 读取成功率等环境事实沿用上一轮报告，不作为本项结论。

## 7. 兼容面与未改动项

- `AlarmEvaluator`、阈值/文案/优先级、`alarm_events` 类型与逐次落库、入库、上传门控/退避、UI 卡片、守护门控、
  180 s 节拍：**未改**。
- 既有 `MyPrefs` 键、`alarm_episode_<devId>` 格式、SQLite v3、版本号 10/1.9、签名配置：**未改**。
- 紧急 >65 ℃ 路径：**未改**（每次读取提醒，不进入普通 episode/floor）。
- 正式包新增内容仅为：`BuildConfig.ATEST_INGEST=false` 字段、`MqtttService.current()` 只读访问器、
  `skipCloudUpload` 默认 false 的内部参数（生产调用点行为不变）。
- 风险：A-TEST 的读数只证明 App 层行为；`SW-GRD-02` 的“真实传感器/网关新值”仍未被证明，需在报告中明确层级。

## 8. CodeGraph 索引同步

本轮修改了索引覆盖的 Android 源码，交付前执行：

- `cd dengbei_care && codegraph sync` → `Synced 7 changed files`（`Added: 5, Modified: 2`，344 nodes）；索引状态 `Files: 124 / Nodes: 3,312`；
- 定向确认：`codegraph query TestFeedReceiver` 命中 `class TestFeedReceiver`、`onReceive`、`handleFeed`；
  `codegraph explore AtestFeedCommand validate` 命中 `validate`（2 个调用点）与 `AtestFeedCommandTest`。
