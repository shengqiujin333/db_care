# Android 实现记录：AA-007 A-3 D4/D6 可复核诊断（PrefsAudit / NotificationAudit / BleCycleSummary）

- 工作项：`dengbei14/android/alarm-diagnostics/v1`（AA-007 A-3 / A-3 D-49；D4、D6-a、D6-b）
- 上游依据：`artifacts/android_architecture.md` AA-007 rev 7.0 §3「A-3 D4/D6 可复核诊断」
  （`diag/PrefsAudit.kt`、`diag/NotificationAudit.kt`、`MqtttService` 周期汇总的模块/字段约定）；
  `artifacts/failure_resolution_alarm_chain.md` §5 S4/S6（D4 调查、D6-b 分离要求）；
  `evidence/sw_alarm_chain_20261126/test_report.md`（EV-SW-ALM-20261127）§4 D4 / D6；
  `artifacts/software_test_design_alarm_chain.md`（TD-SW-ALM-001 `SW-REG-02` / `SW-REP-01` 证据要求）
- 实现日期：2026-12-02
- 结果：**IMPLEMENTED**（仅新增观察日志与内部诊断类；D4/D6 根因未定性、未修复，真机证据由软件测试采集）

> 本记录不宣称 D4（开关被改为 0 的根因）或 D6（通知不可见 / BLE 读取成功率）已被修复。
> 本图标交付的是**可复核证据链**，结论仍必须以真机证据为准，无法区分时写“未定”。

---

## 1. 范围与边界（未改业务行为）

| 项 | 本次处理 |
|---|---|
| 开关默认值/保存校验/设备初始化条件 | **未改**（默认仍 `zhendongalarm=1`、`xianglingalarm=1`；`isValidInput`、`hasAnyParams` 早退、`PARAMS` 复制范围不变） |
| 通知策略 | **未改**：是否 `notify()` 仍只由 `areNotificationsEnabled()` 决定；渠道 `alarm_channel`、importance、声音/震动、文案、`notifyId` 全部不变；不绕过系统限制、不降级渠道 |
| BLE 重试/超时/门控/入库/上传 | **未改**：`maxAttempts=5`、`retryDelay=2000L`、`withTimeout(18000L)`、`withTimeout(16_000)`、`requestMtu(240)`、`GatewayReadGuard` 判定顺序与终态映射均原样保留 |
| 报警规则 | **未改**：`AlarmEvaluator`（阈值/下降/紧急 >65 ℃）、`AlarmEpisodeTracker.SIDE_EFFECT_FLOOR_MS=900_000L`、守护门控、`alarm_events` 类型与文案 |
| 权限/组件/版本/签名/DB | **未改**：权限仍 22 项（0 差异）、无新增组件、versionCode 10 / versionName 1.9、debug 签名、SQLite 结构不变 |
| 新增 | 3 个内部诊断文件 + 4 处调用接线 + 4 个宿主机用例套件；**无**新 prefs 键、无新权限 |

只观察的证据写入全部包在 `try/catch(Throwable)` 内：logcat 失败不影响保存、设备初始化、通知、报警、入库或上传。

---

## 2. 交付内容

### 2.1 新增文件（全部在正式源集，随正式包发布，只写 logcat）

| 文件 | 类型 | 用途 |
|---|---|---|
| `dengbei_care/app/src/main/java/com/jinyuni/dengbei_care/diag/PrefsAudit.kt` | 新增 | 开关写入审计：四个 caller 常量、`global`/`device:<id>` scope、键白名单 `zhendongalarm`/`xianglingalarm`、值脱敏 token、写前快照、稳定单行格式、日志独立保护 |
| `dengbei_care/app/src/main/java/com/jinyuni/dengbei_care/diag/NotificationAudit.kt` | 新增 | 通知投递审计：`areNotificationsEnabled`、`alarm_channel` 存在性/importance、API≥33 `POST_NOTIFICATIONS`、`notify` 前后 `activeNotifications` 是否含本 id、异常类型/消息（单行截断）、原因矩阵纯函数 |
| `dengbei_care/app/src/main/java/com/jinyuni/dengbei_care/diag/BleCycleSummary.kt` | 新增 | `BleCycleSummary` 稳定单行格式 + `BleCycleTracker`（本周期 attempts/终态/mtu/valueSize/devCount 累加器，纯逻辑） |

### 2.2 修改文件（接线，共 4 个）

| 文件 | 修改 |
|---|---|
| `MainActivity.kt` | `setupDefaultPreferences`：写前 `PrefsAudit.snapshot`，默认值 `apply()` 后 `recordChanges(caller=first_run_defaults, scope=global)`；默认值与写入顺序未改 |
| `ui/dashboard/DashboardFragment.kt` | `saveCurrentValues`：写前只快照两个开关；全局分支写后 `caller=dashboard_global_save`、单设备分支写后 `caller=dashboard_device_save`（`scope=device:<devId>`）；校验、Toast、写入顺序未改 |
| `DeviceParamsBook.kt` | `initFromGlobalIfAbsent`：复制逻辑不变，复制后对两个开关记录 `caller=device_init_from_global`、`scope=device:<devId>`；`set()` 签名与行为未改（其唯一调用点在 DashboardFragment 已审计） |
| `MqtttService.kt` | ①`sendAlarmNotification` 增加投递审计并移除“通知不可用即静默 return”（改为先审计再 return，行为等价）；②BLE 读取周期包装 `connectToBluetoothDevice()` → `readCycle(cycle)` + `finally` 输出一行汇总；③`setCycleStatus()` 仅把终态抄进本周期累加器 |

### 2.3 新增宿主机用例

| 文件 | 项数 | 覆盖 |
|---|---|---|
| `app/src/test/java/com/jinyuni/dengbei_care/diag/PrefsAuditTest.kt` | 7 | 键白名单、四条 caller/scope 常量、值脱敏（不外泄手机号样式内容）、单行字段可解析、白名单外键不外泄、任何调用不抛异常 |
| `app/src/test/java/com/jinyuni/dengbei_care/diag/NotificationAuditTest.kt` | 10 | 既有门控只由 `areNotificationsEnabled` 决定、禁用/渠道缺失/importance NONE/POST_NOTIFICATIONS 未授予的 blockers 矩阵、渠道不可读不误报缺失、`post=na`（API29）、skip 行不再静默、notify 前后 active 字段、active 不可读记 `na`、异常单行截断、日志 helper 不抛 |
| `app/src/test/java/com/jinyuni/dengbei_care/diag/BleCycleSummaryTest.kt` | 8 | 单行格式/字段解析、`na` 兜底、attempts 与“最后一次终态”、frame 元数据仅本周期有值、空白状态忽略、elapsed 非负、五个既有终态码原样透传、emit 不抛 |
| `app/src/test/java/com/jinyuni/dengbei_care/verification/AlarmDiagnosticsItem003VerificationTest.kt` | 13 | 四条写入路径静态核查、主源集无未审计写入点、审计代码不写 prefs/不读凭据、无新增特权权限、`sendAlarmNotification` 无静默 return 且有 pre/post/error 审计、每周期一次汇总且在 `finally`、重试/超时/MTU/门控未改、报警规则未改 |

---

## 3. 日志契约（真机证据按此解析）

### 3.1 `PrefsAudit`（tag 稳定为 `PrefsAudit`）

```text
PrefsAudit caller=<caller> scope=<global|device:ID> key=<key> old=<token> new=<token> epochMs=<ms>
```

- `caller` ∈ `first_run_defaults` / `dashboard_global_save` / `dashboard_device_save` / `device_init_from_global`；
- `scope` = `global` 或 `device:<8位HEX devId>`；
- `token` ∈ `0` / `1` / `absent`（键不存在）/ `non01(len=N)`（损坏或非 0/1，只记长度，不回显内容）；
- 只输出 `zhendongalarm`/`xianglingalarm`；不遍历 `prefs.all`，不输出 `mac_addr`/账号/凭据/完整手机号；
- 同一路径即使 `old==new` 也会输出（证明“该路径确实执行过”，这是 D4 区分“App 未写”的必要证据）。

### 3.2 `NotificationAudit`（tag 稳定为 `NotificationAudit`）

```text
NotificationAudit stage=preflight dev=<id> notifyId=<hash> notifyAllowed=.. notificationsEnabled=.. channel=alarm_channel channelExists=.. channelImportance=.. postNotifications=<granted|denied|na|unknown> sdk=<n> blockers=<r1,r2|-> 
NotificationAudit stage=skip      ... 同上 ... outcome=return_without_notify
NotificationAudit stage=post      dev=.. notifyId=.. result=ok check=<immediate|delayed_800ms> activeBeforeContains=.. activeBeforeCount=.. activeAfterContains=.. activeAfterCount=.. notificationsEnabled=.. channelExists=.. channelImportance=.. postNotifications=.. blockers=..
NotificationAudit stage=notify_error dev=.. notifyId=.. result=exception exception=<类名> message=<单行≤120字符> notificationsEnabled=.. channelExists=.. channelImportance=.. postNotifications=..
```

- `blockers` 原因串：`notifications_disabled`、`channel_missing`、`channel_importance_none`、`post_notifications_denied`；
- `dev` = 8 位 HEX 设备 ID（沿用 App 既有设备标识，不是手机号）；
- `notifyId` = `devId.hashCode()`（`6A002C00` → `-1399241572`，见 `evidence/.../31_notify_id_ref.txt`），用于与 `dumpsys notification` 的 id 对齐；
- `active*=na` 表示 `activeNotifications` 查询失败（不伪造 false）；
- API 29（本轮真机）`postNotifications=na`，因为 `POST_NOTIFICATIONS` 自 API 33 才存在。

### 3.3 `BleCycleSummary`（tag 稳定为 `BleCycleSummary`，每周期一行）

```text
BleCycleSummary attempts=<n> final=<state> elapsedMs=<ms> mtu=<n|na> valueSize=<n|na> devCount=<n|na>
```

- `final` 取本周期最后一次链路状态：`DATA_OK` / `GATEWAY_NO_DATA` / `GATEWAY_NO_DEVICE` / `READ_INCOMPLETE` / `READ_INVALID` / `CONNECT_FAILED`，
  以及既有早退码 `GATEWAY_UNSET` / `BINDING_CAPACITY_EXCEEDED` / 权限原因码（早退时 `attempts=0`、`mtu/valueSize/devCount=na`）；
- 不改变任何控制流：只在 `connectToBluetoothDevice()` 的 `finally` 中输出，早退与异常路径同样输出一次。

---

## 4. 宿主机验证（本次实际执行）

命令：

```bash
cd dengbei_care
./gradlew clean :app:assembleDebug :app:assembleAtest :app:testDebugUnitTest :app:testAtestUnitTest --offline
```

| 项 | 结果 | 证据 |
|---|---|---|
| clean 构建 + 两套单测 | **BUILD SUCCESSFUL**，85 tasks executed | `evidence/android_alarm_diagnostics_a3_20261202/10_clean_build_and_tests.log` |
| `testDebugUnitTest`（A-FINAL 变体） | **47 套件 / 396 项 / 0 失败 / 0 错误 / 0 跳过** | `11_unit_test_summary.txt` |
| `testAtestUnitTest`（A-TEST 变体） | **48 套件 / 416 项 / 0 失败 / 0 错误 / 0 跳过** | 同上 |
| 新增用例 | 7 + 10 + 8 + 13 = **38 项全通过**（基线上轮为 358 / 378） | 同上 |
| Kotlin 告警 | 去重后 **10 条**，与上一轮基线完全一致（MacIdBox / MqtttService / TemperatureDatabaseHelper / 三个 UI Fragment）；**新增文件 0 条** | `12_kotlin_warnings.txt` |
| 四条写入路径静态核查 | 见 §2.2 行号与 `16_static_coverage.txt`；`PrefsAudit.recordChanges` 的 3 个生产调用点由 CodeGraph 确认（§7） | `16_static_coverage.txt`、`40_codegraph_sync_and_query.txt` |
| 未审计写入点 | 主源集内 `zhendongalarm`/`xianglingalarm` 写入点只有 4 处（MainActivity 全局默认、DashboardFragment 全局、DashboardFragment 单设备、DeviceParamsBook 复制），均带审计 | 同上 + 用例 `noUnauditedAlarmSwitchWriterInMainSources` |
| 权限/组件 | debug 22 权限 / 9 receiver / atest 标记 0；atest 22 权限（**0 差异**）/ 10 receiver / 含 `TestFeedReceiver` | `21*/23*/25_identity_and_permission_summary.txt` |
| A-4 排除回归 | debug dex 中 `atest`/`TestFeedReceiver`/`AtestFeedCommand`/`atest.ENABLE`/`atest.FEED` 全为 **0**；atest 包分别为 28/23/20/1/1 | `22_dex_markers_debug.txt` / `22a_dex_markers_atest.txt` |
| A-3 诊断类入包 | debug 与 atest 的 dex 均含 `diag/PrefsAudit`、`diag/NotificationAudit`、`diag/BleCycleSummary`、`diag/BleCycleTracker` | 同上 |

### 4.1 APK 身份（本次 clean 构建，两个包分别记录）

| 项 | A-FINAL（交付包，`debug`） | A-TEST（仅受控输入，`atest`） |
|---|---|---|
| 路径 | `dengbei_care/app/build/outputs/apk/debug/app-debug.apk` | `dengbei_care/app/build/outputs/apk/atest/app-atest.apk` |
| 大小 | **10,399,500 B** | **10,410,275 B** |
| SHA-256 | `af743c68f1d544cdc27303f9dad50629cb813761b55313579db889fcbd4f3df2` | `862eeb08e826e1bb52eb47cfb7411748e3c2233342e442a96457ef856ecd15ac` |
| versionCode / versionName | 10 / `1.9` | 10 / `1.9-atest` |
| applicationId | `com.jinyuni.dengbei_care` | 同 |
| 签名 | debug 证书 SHA-256 `773e4ef63f06b85b2a1d20fd65a8df6b8dfafce1a41fcb2adddfd513b08d9255`（`apksigner verify --print-certs` 通过） | 同一 debug 证书 |
| 权限 | 22 | 22（集合 0 差异） |
| minSdk / targetSdk / compileSdk | 26 / 34 / 34 | 同 |
| 依赖 | `dependencies` 块未改（`libs.versions.toml` 未改），无新增/升级依赖 | 同左 |
| 源码基线 | 上一提交 `1e6dc1a`；本轮工作区改动见 `15_source_changes.txt`（能力提交由 Runtime 在接收结果后创建） | 同一工作区 |

> 打包非确定性：同源重复 clean 构建可能得到不同 SHA-256。上表只对应本次构建；
> 复测须以**安装后设备回读的 `base.apk` 摘要**与本表比对。

---

## 5. 交给软件测试的真机复测说明（本能力未操作设备）

设备事实（本轮只读检查，`30_device_readonly_state.txt`）：Redmi 8A（`12f046690506`，API 29）在线，
当前安装仍是**上一轮 A-FINAL**（`versionName=1.9`、`lastUpdateTime=2026-12-02 04:48:26`），
**不含本轮 A-3 日志**。本能力未安装、未点按、未改设置、未清理数据。

### 5.1 安装与身份

1. 安装本轮 A-FINAL（或 A-TEST，需注入时）：`adb -s 12f046690506 install -r app-debug.apk`
   （A-TEST 用 `app-atest.apk`，覆盖安装后需重新 `ATEST_ENABLE`）。
2. 回读 `dumpsys package com.jinyuni.dengbei_care` 的 `versionName`/`lastUpdateTime` 与设备 `base.apk` SHA-256，
   与本记录 §4.1 对应包的 SHA-256 比对（A-FINAL 只用于纯观察；A-TEST 记 `1.9-atest`）。

### 5.2 D4（开关被改为 0，根因未定）

1. **稳定窗口**：连续 `adb logcat -v threadtime` 落盘；测试侧**不执行任何「设定」保存动作**，不清理后台、不触发系统手势。
2. 读取 prefs 前后值（只读）：
   ```bash
   adb -s 12f046690506 shell run-as com.jinyuni.dengbei_care cat shared_prefs/MyPrefs.xml
   ```
   记录 `zhendongalarm`/`xianglingalarm` 的**前后值**与读取时刻。
3. 保存 `logcat | grep PrefsAudit` 原文。判定（必须与证据一致）：
   - 若值变化且**有** `PrefsAudit` 行 → 用 `caller`/`epochMs` 定位到具体路径（首装默认/全局保存/单设备保存/设备初始化），交后续修复设计；
   - 若值变化且**无** `PrefsAudit` 行 → 证据指向非 App 写入（系统/ROM/输入异常），继续记录系统事件，
     **不得**写成“App 已修复”，也**不得**用重置默认值掩盖症状；
   - 无法区分时写**未定**。
4. 备注：`device_init_from_global` 在当前源码中**没有生产调用点**（历史遗留公开方法）；本轮只保证“若被调用则留痕”，
   静态核查见 §4。若后续版本新增调用点，`AlarmDiagnosticsItem003VerificationTest` 的写入点扫描会要求同时带审计。

### 5.3 D6-b（报警通知不可见）

1. 触发一次真实普通报警（守护运行 + 网关缓存值超限；或用 A-TEST 注入，证据层级标 L1）。
2. 同时保存：`logcat | grep NotificationAudit`、`dumpsys notification --noredact`（可裁掉无关应用）、
   渠道/权限状态（`dumpsys notification` 内 `alarm_channel` importance、`dumpsys package … POST_NOTIFICATIONS`）。
3. 判定：
   - `notifyAllowed=false` 或 `stage=skip` + `blockers=notifications_disabled` → App 侧按既有门控未发，属通知总开关关闭；
   - `stage=post result=ok activeAfterContains=true` 而用户不可见 → 证据指向 ROM/系统过滤（记录 MIUI 设置指引，不写成产品通过）；
   - `activeAfterContains=false`（且 `immediate`/`delayed_800ms` 都 false）→ 检查 `blockers`/`stage=notify_error`，转后续修复设计；
   - `active*=na` 或证据不足 → 写**未定**。
4. 注意：API 29 上 `postNotifications=na` 属正常（该权限自 API 33 存在）；不得据此判失败。

### 5.4 D6-a（BLE 读取周期）

1. 至少有 2 个读取周期（≥180 s）后执行 `adb logcat -d | grep BleCycleSummary`，保存原文。
2. 逐行记录 `attempts`/`final`/`elapsedMs`/`mtu`/`valueSize`/`devCount`，与同窗口的 `link_state=` 行、
   `dumpsys bluetooth_manager` 失败码对齐；失败率与原因只作为稳定性证据，
   **不单独判产品失败**，不据此改重试策略。
3. 若发现回归（例如终态与首页链路条不一致、`attempts` 与实际 `Attempt n` 行不匹配），记录实际现象交回实现。

### 5.5 回归（同一窗口）

按 `SW-REG-02`/`SW-REP-01` 复核：首页/设定/我的/报告/详情/传感器列表/网关对话框可达、冷启动、守护启停、
扫描-连接-读取终态与占位/截断拒绝路径未因本次日志接线改变；无 FATAL/ANR；`alarm_events` 与副作用时间线一致。
诊断日志只作为证据，**不得**被当作功能通过。

### 5.6 本能力未执行项（如实保留）

- 未安装/未运行新包、未执行任何真机用例、未采集 logcat、未读取设备 prefs、未点按 UI、未改系统设置；
- 未验证 D4/D6 根因、未验证真实报警通知可见性、未测 BLE 成功率；
- 未构建/安装 release 包；未对既有服务/平台/数据库做任何操作。

---

## 6. 兼容面与未改动项（可审计）

- `AlarmEvaluator`、`AlarmEpisodeTracker`/`AlarmEpisodeStore`、`AlarmSilencer`、`HomeFragment`、`BaseActivity`、
  `RingtonePlayer`、`VibrationPlayer`：**零改动**（`git diff --stat` 仅 4 个文件 + 新增文件）。
- `MyPrefs` 键集合、SQLite v3 结构、`alarm_events` 类型、上传门控/退避、180 s 节拍、ATC/MTU/守卫阈值：**未改**。
- 紧急 >65 ℃ 语义（每次判定提醒、不受守护停止影响）：**未改**。
- 版本号/签名/权限/组件/依赖：**未改**。
- 风险：日志量增加（每周期 1 行 + 每次报警数行）；`BleCycleSummary` 的 `final` 采用“本周期最后一次状态”，
  与首页链路条语义一致，但若同一周期内先成功后被后续写失败覆盖，需结合原始 `link_state` 行判读。

---

## 7. CodeGraph 索引同步

本轮改动覆盖了既有索引的 Android 源码，交付前已同步并定向确认：

```text
cd dengbei_care && codegraph sync
→ Synced 11 changed files / Added: 7, Modified: 4 — 516 nodes
codegraph query PrefsAudit        → class/methods（diag/PrefsAudit.kt:26，deviceScope/token/line/snapshot/record/recordChanges）
codegraph query NotificationAudit → class/methods（diag/NotificationAudit.kt:32，blockers/postedLine/errorLine/...）
codegraph query BleCycleSummary   → class + Summary/line/emit 与 BleCycleTracker
codegraph callers recordChanges   → 3 个生产调用点：initFromGlobalIfAbsent / setupDefaultPreferences / saveCurrentValues
codegraph callers sendAlarmNotification → processTemperatureHumidityData / handleAlarmEpisode（调用方未变）
```

证据：`evidence/android_alarm_diagnostics_a3_20261202/40_codegraph_sync_and_query.txt`（含定向查询输出）。

---

## 8. 证据索引（`evidence/android_alarm_diagnostics_a3_20261202/`）

| 文件 | 内容 |
|---|---|
| `10_clean_build_and_tests.log` | clean 构建（debug + atest）与两套单测完整日志 |
| `11_unit_test_summary.txt` | 47/396 与 48/416 汇总 + 新增套件明细 |
| `12_kotlin_warnings.txt` | 去重后 10 条既有告警（新增文件 0 条） |
| `15_source_changes.txt` | 工作区改动清单与 `git diff --stat` |
| `16_static_coverage.txt` | 四条写入路径/通知审计/周期交换点的 `rg` 行号清单 |
| `20_apk_identity.txt` | 两个包的大小与 SHA-256 |
| `21_badging_debug.txt`、`21a_badging_atest.txt` | `aapt dump badging`（版本/权限集合） |
| `22_dex_markers_debug.txt`、`22a_dex_markers_atest.txt` | dex 标记（诊断类入包 + A-4 排除回归） |
| `23_manifest_debug.txt`、`23a_manifest_atest.txt` | `aapt dump xmltree` 清单（receiver 9 / 10） |
| `24_apksigner_debug.txt`、`24a_apksigner_atest.txt` | 签名证书校验 |
| `25_identity_and_permission_summary.txt` | 身份/权限/组件/排除汇总（由脚本生成） |
| `30_device_readonly_state.txt` | 只读设备状态（当前安装仍为上一轮 A-FINAL） |
| `31_notify_id_ref.txt`、`notify_id_ref.py` | `notifyId = devId.hashCode()` 参考值计算 |
| `40_codegraph_sync_and_query.txt` | 索引同步与定向查询输出 |
| `41_manifest_readback.txt` | 清单回读结果（新增条目全部存在、三段式格式正确） |
| `scan_apk_markers.py`、`summarize_identity.py`、`check_manifest_entries.py` | 上述核查的复现脚本（只读本地产物/清单） |
