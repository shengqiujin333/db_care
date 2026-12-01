# 软件验证 TestEvidence（AA-007 A-3 D4/D6 诊断修复复验）

- 证据编号：`EV-SW-ALM-DIAG-A3FIX-20261202`
- 工作项：`dengbei14/android/alarm-diagnostics/v1`（AA-007 A-3 / D-49；D4、D6-a、D6-b）
- 被测对象（subject）：`artifacts/android_implementation_alarm_diagnostics_a3_fix.md` 对应的源码提交
  **`34868dc414ed46a9de967d336f014862e6b3107b`**（`[role:android_engineer] Update project work`，工作区干净）
- 被测修复：成功/全占位路径接入 `BleCycleTracker`、`CONNECTING` 不再成为 `final`、跨线程 `@Volatile`；
  并复验此前已交付的 PrefsAudit / NotificationAudit 未被改坏
- 执行时间：2026-12-02 06:25–06:47（设备本地 UTC+8）
- 结论：**TEST_PASS**（本次范围内诊断交付与真机证据满足验收；D4/D6 根因仍“未定”，未写成已修复）

> 本报告只判定 A-3 诊断是否可复核、是否改变业务行为。D4（开关被改为 0）、D6-b（系统侧移除通知）
> 的根因不在本项范围；诊断结论按证据写成“未定”或“系统侧过滤”，不据此宣称产品修复。

---

## 1. 版本与身份（实际安装字节）

| 项 | 值 | 证据 |
|---|---|---|
| 仓库 / 基线 | `D:\mypro\beiwo2\AIP`，`main`，被测 HEAD `34868dc`，起始 `git status` 干净 | `git log` / `git status` |
| 宿主机 clean 构建 | **BUILD SUCCESSFUL in 20s**，85 tasks executed（debug + atest + 两套单测） | `10_host_clean_build.log` |
| 本机 A-FINAL（debug） | `app-debug.apk`，10,399,820 B，SHA-256 **`e2cd78eae4a053dd48f1976c83cb7bfe678399fbc61bed5c0b59bee19812f8b0`**，versionCode 10 / versionName 1.9 | `11_host_test_summary.txt`；`33_badging_debug.txt` |
| 本机 A-TEST（atest） | `app-atest.apk`，10,410,635 B，SHA-256 `d14c773c534a2496eba0cf1b4e783c4e30537fadbb7a05901673e53ee5f1b789`，versionName 1.9-atest | 同上 |
| 实际安装（阶段 A，A-FINAL） | 设备回读 SHA-256 **`e2cd78ea…f8b0`**、versionCode 10 / versionName 1.9 | `30_install_identity_debug.txt`；`android_test install` 回读 |
| 实际安装（阶段 B，A-TEST） | 设备回读 SHA-256 **`d14c773c…b789`**、versionCode 10 / versionName 1.9-atest | `31_install_identity_atest.txt` |
| 手机 | Redmi 8A `olivelite`，序列号 `12f046690506`，Android 10 / API 29（MIUI） | `01_device_sdk.txt`；`android_test devices` |
| 网关（既有配置） | `gateway_ble_addr=84:C2:E4:03:02:02`；成功周期读到 `GwID=B1:17:9C:7A:4E:E0, dev=1` | `20_logcat_stable_window.txt:6802` |

- 安装前设备为上一轮被测版本（versionName 1.9，lastUpdateTime 05:52:31），prefs 两键已为 0/0
  （`02_package_before_install.txt`、`03_prefs_before_install.txt`）。
- 阶段 A/B 的 APK SHA-256 均由 `android_test install` 从设备回读，与宿主机产物一致；
  打包非确定性不影响本结论（以实际安装字节为准）。

---

## 2. 宿主机验证（实际执行）

命令（`dengbei_care/`）：

```bash
./gradlew clean :app:assembleDebug :app:assembleAtest :app:testDebugUnitTest :app:testAtestUnitTest --offline
```

| 项 | 结果 | 证据 |
|---|---|---|
| clean 构建 + 两套单测 | **BUILD SUCCESSFUL in 20s**，85 tasks executed | `10_host_clean_build.log` |
| `testDebugUnitTest` | **47 套件 / 401 项 / 0 失败 / 0 错误 / 0 跳过** | `11_host_test_summary.txt` |
| `testAtestUnitTest` | **48 套件 / 421 项 / 0 失败 / 0 错误 / 0 跳过** | 同上 |
| Kotlin 告警 | 去重 **10 条**，全部在既有文件（MacIdBox / MqtttService / TemperatureDatabaseHelper / 3 个 UI Fragment）；`diag/*` 与新增用例 **0 条**，与上一轮基线同一批 | `10_host_clean_build.log` |
| 四条开关写入路径静态核查 | `MainActivity.kt:146/168`（first_run_defaults）、`DashboardFragment.kt:233-238/255-263`（dashboard_global_save）、`DashboardFragment.kt:277-287`（dashboard_device_save）、`DeviceParamsBook.kt:81/92-98`（device_init_from_global）；主源集无其它两键写入点 | `14_static_coverage.txt`；宿主机用例通过 |
| 通知投递审计静态核查 | `sendAlarmNotification` preflight/skip/notify/post(immediate+delayed_800ms)/notify_error 全路径有审计；门控仍只由 `areNotificationsEnabled()` 决定 | `MqtttService.kt:1590-1667`；`14_static_coverage.txt` |
| BLE 汇总调用点 | `connectToBluetoothDevice()` 的 `finally` 每周期一次；全源集 `BleCycleSummary.emit(` 仅 1 处（:674）；成功/全占位均经 `setCycleStatus` | `MqtttService.kt:669-676/1051/1059`；`14_static_coverage.txt` |
| 修复点静态确认 | `processBleSamples(parsed, size, cycle)`；`TRANSIENT_STATES={CONNECTING}`；tracker 5 字段 `@Volatile`；异常路径 `READ_INVALID` | `14_static_coverage.txt` |
| 权限/组件 | debug 包 **22 权限**、versionCode 10 / versionName 1.9；修复提交未改 Manifest / 依赖 | `33_badging_debug.txt`；`34_manifest_debug.txt` |
| A-4 测试入口排除 | 本机 debug dex 中 `TestFeedReceiver`/`AtestFeedCommand`/`ATEST_FEED`/`ATEST_ENABLE`/`atest.ENABLE`/`atest.FEED` 全部 **0**；诊断类 `diag/PrefsAudit`、`diag/NotificationAudit`、`diag/BleCycleSummary` 均存在 | `35_dex_markers_debug.txt` |

宿主机结论：构建、既有全部用例、静态覆盖与测试入口排除均通过。

---

## 3. 真机稳定窗口：D4（开关被改为 0）

- 窗口：**2026-12-02 06:28:35 → 06:42:22（13 分 47 秒）**，连续 `adb logcat -v threadtime` 落盘 **7522 行**：
  `20_logcat_stable_window.txt`。
- 窗口内测试侧**未执行任何「设定」保存动作**，未点按页面、未清理数据、未修改系统设置。

### 3.1 PrefsAudit 正向对照（窗口之前，证明 tag/接线可用）

在「设定」页保持两个开关不变（均为 0）点击「确定」，实际输出：

```text
12-02 06:28:01.080 15423 15423 I PrefsAudit: PrefsAudit caller=dashboard_global_save scope=global key=zhendongalarm old=0 new=0 epochMs=1796164081080
12-02 06:28:01.081 15423 15423 I PrefsAudit: PrefsAudit caller=dashboard_global_save scope=global key=xianglingalarm old=0 new=0 epochMs=1796164081080
```

证据：`11_logcat_positive_control_save.txt:106-107`。保存后 prefs 两键仍为 0/0
（`12_prefs_after_positive_control.txt`），说明审计只观察、未改变值；输出字段符合
`caller/scope/key/old→new/epochMs`，未打印整份 prefs、凭据或手机号。

### 3.2 窗口前后值

| 时刻 | zhendongalarm | xianglingalarm | 证据 |
|---|---|---|---|
| 安装前 06:26 | 0 | 0 | `03_prefs_before_install.txt` |
| 窗口前 06:28 | 0 | 0 | `12_prefs_after_positive_control.txt` |
| 窗口后 06:42 | 0 | 0 | `21_prefs_after_stable_window.txt` |

- 窗口内 `PrefsAudit` 行数 = **0**（全文检索）。
- 同期 `alarm_episode_6A002C00` 由
  `v1|THRESHOLD|192|373|0|1796160349547|1796163935205` 变为
  `v1|THRESHOLD|204|356|0|1796160349547|1796164763003`，说明本次窗口确实有数据处理与
  prefs 更新；变化不涉及两个被审计键。

### 3.3 D4 结论

- 本次窗口内**未观察到 App 对 `zhendongalarm`/`xianglingalarm` 的写入**（无 PrefsAudit 行，前后均 0/0）。
- 当前 0/0 在安装本诊断修复版**之前**就已存在；上一轮证据
  `evidence/sw_alarm_chain_20261126/52_prefs_final.txt`（2026-11-27 00:48）为 1/1，
  1→0 发生在 2026-11-27 00:48 与 2026-12-02 05:32 之间，早于本诊断版本。
- **D4 根因：未定**。本窗口既不能证明“App 写了 0”，也不能证明“系统/ROM/输入异常写了 0”；
  未重置用户参数，未改写安全规则。
- 真机仅覆盖 `dashboard_global_save`；`first_run_defaults`（需清数据/首装）、
  `dashboard_device_save`（会创建单设备参数）、`device_init_from_global`（无生产调用点）
  由静态核查 + 宿主机用例覆盖，未在真机执行（见 §7）。

---

## 4. 真机通知投递审计：D6-b（L1 受控输入）

### 4.1 刺激方式与层级

安装 A-TEST（`d14c773c…`，1.9-atest）后，使用既有受控输入入口（仅测试构建，证据层级 **L1 / App 读取级**）：

```text
06:43:01.144 AtestFeed: ATEST_ENABLE ok ingest=true
06:43:02.371 AtestFeed: ATEST_FEED accept dev=6A002C00 t=700 h=350 time=1796164982 seq=diagA3fix layer=reading
```

70.0 ℃ 走紧急报警分支 `processTemperatureHumidityData → sendAlarmNotification`（与生产同一函数），
不产生 BLE/433 流量，不证明真实传感器报警。紧急路径同时触发了既有响铃/震动副作用
（`RingtonePlayer.startAlarm`，含既有 `alarm_alert_cache` MediaPlayer 告警），属产品现状，未被诊断改动。

### 4.2 原始审计（`41_logcat_atest_notification.txt:116/130/337`）

```text
NotificationAudit stage=preflight dev=6A002C00 notifyId=-1399241572 notifyAllowed=true notificationsEnabled=true channel=alarm_channel channelExists=true channelImportance=4 postNotifications=na sdk=29 blockers=-
NotificationAudit stage=post dev=6A002C00 notifyId=-1399241572 result=ok check=immediate activeBeforeContains=false activeBeforeCount=1 activeAfterContains=true activeAfterCount=2 notificationsEnabled=true channelExists=true channelImportance=4 postNotifications=na blockers=-
NotificationAudit stage=post dev=6A002C00 notifyId=-1399241572 result=ok check=delayed_800ms activeBeforeContains=false activeBeforeCount=1 activeAfterContains=false activeAfterCount=1 notificationsEnabled=true channelExists=true channelImportance=4 postNotifications=na blockers=-
```

### 4.3 系统侧对照（notify 后约 3 s）

- `dumpsys notification --noredact`：`com.jinyuni.dengbei_care` 只剩前台服务通知
  `id=1 channel=MqttServiceChannel`；**没有 `alarm_channel` / `notifyId=-1399241572` 的 NotificationRecord**。
- AppSettings 中 `alarm_channel` 存在且 `mImportance=4`（`IMPORTANCE_HIGH`），渠道未被降级。
- MIUI 通知频次统计：`post_frequency{pkg=com.jinyuni.dengbei_care,day=0,count=44,muted=44/44,demoted=0}`
  （其余日期同为 muted=count/count）。
- 原始证据：`40_notification_state_before_inject.txt`（注入前完整 dump，1803 行）与
  `42_dumpsys_notification_after_inject_excerpt.txt`（注入后实际输出摘录）。

> 采集说明：注入后的 dumpsys 原始文件在 06:43:28 被一次补采集命令覆盖（此时手机 USB 已断开，
> adb 返回 device not found，覆盖结果保存在 `42b_*`）。`42_*_excerpt.txt` 如实摘录了 06:43:05
> 实际终端输出中的相关原始行，未改写；App 侧主动观测以 `41_logcat_atest_notification.txt` 为准。

### 4.4 D6-b 结论

- App 侧：通知总开关开、渠道存在且 `IMPORTANCE_HIGH(4)`、`notify` 成功返回；
  API 29 上 `POST_NOTIFICATIONS=na`（该权限 API 33 才存在），符合预期。
- 系统侧：`notify` 后**立即** `activeNotifications` 含本 id（count 1→2），**+800 ms 后**已不含
  （count 2→1）；约 3 s 后系统通知列表无该记录；MIUI `post_frequency` 显示该应用所有投递均 `muted`。
- 结论：**证据指向系统/ROM 在投递后移除或静音该通知**；App 侧未发现取消该 id 的路径。
  未在标准 Android 对照、未取得 MIUI 过滤的直接配置项，**具体机制未定**；不写成“通知已修复”或产品通过。
- 未在真机执行通知总开关关闭、渠道缺失、`notify` 抛异常等路径（需改系统设置或故障注入）；
  这些路径由静态核查 + 宿主机用例覆盖，不等同真机通过。

---

## 5. 真机 BLE 读取周期：D6-a（修复复验）

窗口内共 3 个周期，原始汇总行（`20_logcat_stable_window.txt:1854/4530/6859`）：

```text
06:30:57.934  BleCycleSummary attempts=5 final=CONNECT_FAILED elapsedMs=72845 mtu=na valueSize=na devCount=na
06:35:26.058  BleCycleSummary attempts=5 final=CONNECT_FAILED elapsedMs=88118 mtu=na valueSize=na devCount=na
06:39:23.109  BleCycleSummary attempts=4 final=DATA_OK elapsedMs=57046 mtu=240 valueSize=160 devCount=1
```

成功周期（06:39）同周期原始链路：

```text
06:39:22.227  MTU negotiated: mtu=240 (status=0), expectedDevices=1, requiredMtu=35
06:39:22.982  GwID=B1:17:9C:7A:4E:E0, dev=1, valueSize=160, mtu=240
06:39:23.036  link_state=DATA_OK msg=网关已连接（最近读取 06:39）
06:39:23.036  BLE batch: gw=B1:17:9C:7A:4E:E0 dev=1 valid=1 placeholder=0 valueSize=160 mtu=240
06:39:23.109  BleCycleSummary attempts=4 final=DATA_OK elapsedMs=57046 mtu=240 valueSize=160 devCount=1
```

- **上一轮实测缺陷（成功周期 `final=CONNECTING`）未复现**；成功周期现在输出 `final=DATA_OK`，
  且 `attempts/mtu/valueSize/devCount` 与同周期 `link_state=DATA_OK`、`BLE batch` 一致。
- 两个失败周期输出 `CONNECT_FAILED`，与同周期 `Max attempts reached` / `link_state=CONNECT_FAILED` 一致。
- 逐次尝试次数与既有策略一致（5 次、约 18 s/次超时）；未改重试次数、超时、MTU 请求或门控。
- 数据接收路径正常：`id=6A002C00, H=35.6%, T=20.4°C` 进入既有处理链
  （`AlarmEpisode ... reason=GUARD_OFF`），未写库/上报行为异常。

**D6-a 诊断结论：修复成立**（诊断汇总正确）；成功读取率本身仍受网关可达性影响，
本轮 3 周期中 1 成功 2 失败，不据此判定产品失败或改写重试策略。

---

## 6. 回归与同窗口复核

| 项 | 结果 | 说明 |
|---|---|---|
| BLE 扫描/连接/读取终态 | 观察 `CONNECT_FAILED` ×2、`DATA_OK` ×1；`mtu=240/valueSize=160/devCount=1` | 终态来自既有 `link_state`，与汇总一致 |
| 数据接收/告警判定 | 真实 BLE 读取 `6A002C00`，产生 `AlarmEpisode reason=GUARD_OFF` | 与诊断前业务链一致 |
| 崩溃/ANR | 窗口内 `FATAL EXCEPTION`=0、`ANR in`=0 | `20_logcat_stable_window.txt` |
| 占位/截断拒绝 | **NOT EXECUTED** | 本窗口网关返回 `valid=1, placeholder=0`，未出现占位/未对齐/长度拒绝样本；源码 diff 显示该路径未被本次修复改动 |
| 重试/超时/门控 | 5 次尝试、约 18 s/次、MTU 240；源码 diff 未改 | 未发现因 A-1/A-2/A-3 变化 |
| 通知用户可见性 | 见 §4；系统侧移除/静音，未修复 | 不写成产品通过 |
| 稳定窗口无保存动作 | 窗口内 PrefsAudit=0；prefs 前后 0/0 | 满足 D4 稳定窗口要求 |

---

## 7. 未执行 / 范围限制 / 环境事件（如实保留）

- 未在真机执行 `first_run_defaults`（需清数据/首装）、`dashboard_device_save`（会创建单设备参数）、
  `device_init_from_global`（当前源码无生产调用点）；三者只有静态 + 宿主机用例证据。
- 未在真机执行通知禁用、渠道缺失、`notify` 抛异常路径（需改系统设置或故障注入）。
- 未执行真实传感器报警：两开关 0/0、守护关闭，普通报警不发通知；紧急路径用 A-TEST L1 注入。
- 未执行 BLE 占位/截断拒绝样本（本窗口未出现），标记 NOT EXECUTED。
- 未在标准 Android 设备做通知可见性对照，MIUI 具体过滤机制未定。
- **环境事件**：06:43:28 起手机 USB 与 adb 断开（`adb devices` 为空；`adb reconnect`、重启 adb server、
  多次等待重试均未恢复；Windows USB 列表中也无该手机）。断开发生在全部必需证据采集之后。
  因此**未能把设备恢复为 A-FINAL（debug）**，当前设备上仍是 A-TEST（versionName 1.9-atest，
  SHA-256 `d14c773c…`，含仅测试包的 `TestFeedReceiver`）。
  **后续动作**：手机重新连接后，安装 `dengbei_care/app/build/outputs/apk/debug/app-debug.apk`
  （SHA-256 `e2cd78ea…f8b0`）或正式发布包以恢复生产构建；此操作不改变本报告结论。
- 未修改任何产品源码、系统设置或用户参数；未烧录/复位传感器或网关。

---

## 8. 结论

| 验收项 | 结果 |
|---|---|
| PrefsAudit 四条路径（静态+宿主机）与稳定窗口证据 | **PASS**（真机仅执行 global_save 正向对照；其余三路径静态+宿主用例） |
| 审计只观察、不改值、不泄露 | **PASS**（prefs 前后 0/0；审计仅两键与脱敏 token） |
| NotificationAudit 各路径与 post active 状态 | **PASS**（正常路径真机；禁用/渠道缺失/异常路径静态+宿主用例） |
| BleCycleSummary 每周期一行、成功周期 DATA_OK | **PASS**（真机 3 行，含 1 个成功周期） |
| 宿主机 clean 构建/全部用例/无新增告警/提交与 SHA-256 | **PASS** |
| 稳定窗口、报警审计、BLE 汇总、原始 logcat | **PASS**（附 §4.3 采集覆盖说明） |
| 同窗口回归 | **PASS**（占位/截断真机样本 NOT EXECUTED，已披露） |
| D4/D6 根因 | 不在本项范围；**未定**，未宣称修复 |

**判定：TEST_PASS（本任务与当前版本、当前证据范围）。**
本结论只证明 A-3 诊断在上述范围可复核且未改变业务行为；不证明 D4/D6 根因已修复，
也不证明通知在用户侧已可见或 BLE 成功率已提升。设备当前仍为 A-TEST 构建，需按 §7 恢复正式包。

---

## 9. 证据索引（`evidence/sw_alarm_diagnostics_a3fix_20261202/`）

| 文件 | 内容 |
|---|---|
| `01_device_sdk.txt` | API 29 / Android 10 / Redmi 8A |
| `02_package_before_install.txt` / `03_prefs_before_install.txt` | 安装前版本（1.9）与 prefs（0/0） |
| `04_notification_before_install.txt` | 安装前通知状态 |
| `05_package_after_install.txt` / `05_ui_home.xml` | 安装后包信息与首页 UI 树 |
| `10_host_clean_build.log` | clean 构建 + 两套单测完整日志 |
| `11_host_test_summary.txt` | 401/421 项汇总、APK 大小与 SHA-256、告警清单 |
| `11_logcat_positive_control_save.txt` | PrefsAudit 正向对照原文 |
| `12_prefs_after_positive_control.txt` | 对照后 prefs（0/0） |
| `13_stable_window_start.txt` / `22_stable_window_end.txt` | 稳定窗口起止（06:28:35 / 06:42:22） |
| `14_static_coverage.txt` | 四条写入路径、通知审计、BLE 汇总调用点静态核查 |
| `15_process_state.txt` | 窗口期间进程/服务在线（pid 15423，前台服务） |
| `20_logcat_stable_window.txt` | 13 分 47 秒连续 logcat（7522 行） |
| `21_prefs_after_stable_window.txt` | 窗口后 prefs（0/0） |
| `30/31_install_identity_*.txt` | debug/atest 设备安装回读（包名/版本/权限/时间） |
| `33_badging_debug.txt` / `34_manifest_debug.txt` | 22 权限、versionCode 10 / versionName 1.9 |
| `35_dex_markers_debug.txt` | debug 包无 TestFeedReceiver/atest 标记；诊断类入包 |
| `40_notification_state_before_inject.txt` | 注入前完整 `dumpsys notification` |
| `41a/41b_broadcast_*.txt` | ATEST ENABLE / FEED 广播回执 |
| `41_logcat_atest_notification.txt` | 注入与 NotificationAudit 原文 |
| `42_dumpsys_notification_after_inject_excerpt.txt` | 注入后系统侧相关原始行摘录（见 §4.3 说明） |
| `42b/43b/44b_*` | USB 断开后补采集失败的原始错误（设备 not found） |
| `test_report.md` | 本报告 |
