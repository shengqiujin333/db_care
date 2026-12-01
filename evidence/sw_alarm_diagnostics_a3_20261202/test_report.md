# 软件验证 TestEvidence（AA-007 A-3 D4/D6 可复核诊断）

- 证据编号：`EV-SW-ALM-DIAG-20261202`
- 工作项：`dengbei14/android/alarm-diagnostics/v1`（AA-007 A-3 / D-49；D4、D6-a、D6-b）
- 被测对象（subject）：`artifacts/android_implementation_alarm_diagnostics_a3.md` 对应的 Android 源码提交
  `e9319f9`（`[role:android_engineer] Update project work`），在宿主机重新 clean 构建并安装到 Redmi 8A
- 执行时间：2026-12-02 05:29–05:53（设备本地 UTC+8）
- 结论：**TEST_FAIL**（`failure_cause=MEASURED_DEFECT`）
- 主要失败项：`BleCycleSummary` 在**读取成功**的周期把 `final` 记成 `CONNECTING`，不是验收要求的
  `DATA_OK`（也不是任何终态码），导致成功周期无法从汇总中识别，D6-a 的成功/失败比率不可复核。
- 说明：D4/D6 的根因修复不在本项范围；本报告只判定 A-3 诊断交付与真机证据是否满足验收，不把诊断日志当功能通过。

---

## 1. 版本与身份（实际安装字节）

| 项 | 值 | 证据 |
|---|---|---|
| 仓库 / 基线 | `D:\mypro\beiwo2\AIP`，`main`，被测 HEAD `e9319f9` | `git log`；工作区干净 |
| 实现记录 | `artifacts/android_implementation_alarm_diagnostics_a3.md` | 声明 4 修改 + 3 新增诊断类 + 4 宿主机套件 |
| 宿主机 clean 构建 | **BUILD SUCCESSFUL in 22s**，85 tasks executed | `60_host_clean_build.log` |
| 本机重建 APK（A-FINAL debug） | `app-debug.apk`，10,399,484 B，SHA-256 `4ce3f012f7ee7ec71ddc95586ddadffdda9046efd38e49407f6844b558d3fc86` | `60_host_clean_build.log`；`61_host_test_summary.txt` |
| 本机重建 APK（A-TEST atest） | `app-atest.apk`，SHA-256 `01bc1f51583b31191921b70fa2eee9ed0d87ef1397e55b3a0b60baf344fff18d` | 同上 |
| 实现侧声明 APK | A-FINAL `af743c68…f3df2` / A-TEST `862eeb08…15ac` | `artifacts/android_implementation_alarm_diagnostics_a3.md` §4.1 |
| 实际安装（最终） | `com.jinyuni.dengbei_care`，versionCode 10 / versionName **1.9**，设备回读 SHA-256 **`4ce3f012…fc86`** | `android_test install` 工具回读；`70_package_final_4ce3.txt` |
| 手机 | Redmi 8A `olivelite`，序列号 `12f046690506`，Android 10 / API 29（MIUI） | `03_device_sdk.txt`；`android_test devices` |
| 网关（既有配置） | `gateway_ble_addr=84:C2:E4:03:02:02`；本轮实际读到 `GwID=B1:17:9C:7A:4E:E0, dev=1` | `20_logcat_stable_window.txt:3522` |

> 打包非确定性：同源 clean 构建得到与实现侧不同的 SHA-256。本报告的设备结论只对应**实际安装**的
> 字节；该字节由 `android_test install` 回读并核对，不是从构建产物推断。

本报告涉及三次实际安装（源码均为 HEAD `e9319f9`）：

| 阶段 | 安装包 | 实际回读 SHA-256 | 用途 |
|---|---|---|---|
| A（D4 稳定窗口 + D6-a） | A-FINAL debug | `92f80ef318f3a87da75c7ec262afacb0f11bca3422b03e0f6ce2c0a017fefbc4` | §3/§5 的真机运行字节 |
| B（D6-b 通知审计） | A-TEST atest | `6a3229cf63effc30b4fdafe199c7f278643f5c5553b1ebc6edf4c8ce52e4808e` | §4 的受控输入字节（L1） |
| C（交付终态） | A-FINAL debug | `4ce3f012f7ee7ec71ddc95586ddadffdda9046efd38e49407f6844b558d3fc86` | 重新 clean 构建（带完整日志）后恢复正式包；§2 的构建证据 |

阶段 A/B/C 的安装回读记录分别为 `80_install_identity_A.json`、`81_install_identity_B.json`、
`82_install_identity_C.json`（`android_test install` 工具回读的包名/版本/SHA-256）；阶段 A/B 的运行
现象另见 `50/53`，阶段 C 见 `70/72`。
A/C 为同一源码提交的同源构建，仅因 APK 打包非确定性而摘要不同。

---

## 2. 宿主机验证（实际执行）

命令（`dengbei_care/`）：

```bash
./gradlew clean :app:assembleDebug :app:assembleAtest :app:testDebugUnitTest :app:testAtestUnitTest --offline
```

| 项 | 结果 | 证据 |
|---|---|---|
| clean 构建 + 两套单测 | **BUILD SUCCESSFUL**，85 tasks executed | `60_host_clean_build.log` |
| `testDebugUnitTest` | **47 套件 / 396 项 / 0 失败 / 0 错误 / 0 跳过** | `61_host_test_summary.txt` |
| `testAtestUnitTest` | **48 套件 / 416 项 / 0 失败 / 0 错误 / 0 跳过** | 同上 |
| Kotlin 告警 | 去重 **10 条**，全部位于既有文件（MacIdBox / MqtttService / TemperatureDatabaseHelper / 3 个 UI Fragment）；新增 `diag/*` **0 条** | `62_kotlin_warnings.txt` |
| 四条开关写入路径静态核查 | `MainActivity.kt:159-160`（first_run_defaults）、`DashboardFragment.kt:252-253/277-278`（global/device）、`DeviceParamsBook.kt:86-97`（initFromGlobalIfAbsent）均带审计；主源集无其它 `zhendongalarm`/`xianglingalarm` 写入点 | 源码核查；`AlarmDiagnosticsItem003VerificationTest`（宿主用例通过） |
| 通知路径静态核查 | `sendAlarmNotification` 中 preflight→skip/notify→post/error 全路径有审计；原 `if (!nm.areNotificationsEnabled()) return` 改为先审计再 return，门控条件未变 | `MqtttService.kt:1578-1655` |
| BLE 汇总调用点 | `connectToBluetoothDevice()` 的 `finally` 每周期输出一次 | `MqtttService.kt:669-676`；真机 3 行已观测 |
| 权限/组件 | debug 包仍为 **22 权限 / 9 receiver**，清单中无 `TestFeedReceiver`/`atest` | `30_badging_debug.txt`；`31_manifest_tree_debug.txt` |
| A-4 排除（正式包运行时） | 最终 A-FINAL 包 `dumpsys package` 不含 `TestFeedReceiver`；显式广播后无 `AtestFeed` 行 | `70_package_final_4ce3.txt`；`72_logcat_final_launch.txt` |

宿主机结论：构建、既有用例、静态覆盖与 A-4 排除均通过；但宿主用例只验证了 `BleCycleTracker` 纯逻辑，
未覆盖“生产读取成功路径是否把 `DATA_OK` 喂给 tracker”，因此未发现下述真机缺陷。

---

## 3. 真机稳定窗口：D4（开关被改为 0）

- 窗口：**2026-12-02 05:36:12 → 05:48:18（12 分 06 秒，设备本地时间）**，连续 `adb logcat -v threadtime`
  落盘 6709 行：`20_logcat_stable_window.txt`。
- 窗口内测试侧**未执行任何「设定」保存动作**；窗口前（05:35:19）执行过一次不改值的保存作为正向对照。

### 3.1 PrefsAudit 正向对照（证明 tag/四条路径接线可用）

在「设定 → 全局默认值」保持两个开关不变（均为 0）点击「确定」，实际输出：

```text
PrefsAudit caller=dashboard_global_save scope=global key=zhendongalarm old=0 new=0 epochMs=1796160919774
PrefsAudit caller=dashboard_global_save scope=global key=xianglingalarm old=0 new=0 epochMs=1796160919774
```

证据：`11_logcat_positive_control_save.txt:723-724`。保存前后 prefs 两键仍为 0/0
（`12_prefs_after_positive_control.txt`），说明审计只观察、未改变值。

### 3.2 窗口前后值

| 时刻 | zhendongalarm | xianglingalarm | 证据 |
|---|---|---|---|
| 安装前 05:32（上一版 1.9） | 0 | 0 | `02_prefs_before_install.txt` |
| 窗口前 05:35 | 0 | 0 | `12_prefs_after_positive_control.txt` |
| 窗口后 05:47 | 0 | 0 | `21_prefs_after_stable_window.txt` |

窗口内 `PrefsAudit` 行数 = **0**（`20_logcat_stable_window.txt` 全文检索）。
同期 prefs 确有其它写入：`alarm_episode_6A002C00` 由
`v1||0|1796160349547|1796160375077` 变为 `v1|THRESHOLD|204|354|0|1796160349547|1796161294109`
（`diff 12 vs 21`），说明“本次窗口没有任何 prefs 文件变化”的解释不成立；变化不涉及两个被审计键。

### 3.3 D4 结论

- 本次窗口内**未观察到 App 对 `zhendongalarm`/`xianglingalarm` 的任何写入**（无 PrefsAudit 行，前后值均 0/0）。
- 当前 0/0 在安装本诊断版**之前**就已存在；上一轮证据 `evidence/sw_alarm_chain_20261126/52_prefs_final.txt`
  （2026-11-27 00:48）两键为 **1/1**。因此 1→0 的再次发生位于 **2026-11-27 00:48 与 2026-12-02 05:32 之间**，
  早于本诊断版本，无法用本版日志追溯。
- **D4 根因：未定**。本窗口既不能证明“App 写了 0”，也不能证明“系统/输入异常写了 0”；
  按验收要求不写成已修复或产品通过，也不重置用户参数掩盖症状。
- 真机仅覆盖 `dashboard_global_save` 一条路径；`first_run_defaults`（需清数据/首装）、
  `dashboard_device_save`（会创建单设备参数）、`device_init_from_global`（当前源码无生产调用点）
  未在真机执行，仅由静态核查 + 宿主机用例覆盖。

---

## 4. 真机通知投递审计：D6-b（L1 受控输入）

### 4.1 刺激方式与层级

当前设备两开关为 0/0、守护关闭，普通报警不会产生通知（`AlarmEpisode ... reason=GUARD_OFF`；
即使守护开启，`vibrateWanted/ringWanted` 均为 false 也会 `suppressed=switches_off`）。
为不改用户参数，使用既有 A-TEST 受控输入入口（仅测试构建，证据层级 **L1 / App 读取级**）：

```text
ATEST_ENABLE ok
ATEST_FEED accept dev=6A002C00 t=700 h=350 time=1796161743 seq=diagA3 layer=reading
```

70.0 ℃ 走紧急报警分支 `processTemperatureHumidityData → sendAlarmNotification`（与生产同一函数），
不产生 BLE/433 流量，不证明真实传感器报警。

### 4.2 原始审计（`41_logcat_atest_notification.txt:119/139/347`）

```text
NotificationAudit stage=preflight dev=6A002C00 notifyId=-1399241572 notifyAllowed=true notificationsEnabled=true channel=alarm_channel channelExists=true channelImportance=4 postNotifications=na sdk=29 blockers=-
NotificationAudit stage=post dev=6A002C00 notifyId=-1399241572 result=ok check=immediate activeBeforeContains=false activeBeforeCount=1 activeAfterContains=true activeAfterCount=2 notificationsEnabled=true channelExists=true channelImportance=4 postNotifications=na blockers=-
NotificationAudit stage=post dev=6A002C00 notifyId=-1399241572 result=ok check=delayed_800ms activeBeforeContains=false activeBeforeCount=1 activeAfterContains=false activeAfterCount=1 notificationsEnabled=true channelExists=true channelImportance=4 postNotifications=na blockers=-
```

### 4.3 系统侧对照（notify 后约 4 s，`42_dumpsys_notification_after_inject.txt`）

- `com.jinyuni.dengbei_care` 只剩前台服务通知：`id=1 channel=MqttServiceChannel`；
  **没有 `alarm_channel` / `notifyId=-1399241572` 的 NotificationRecord**。
- MIUI 通知频次统计：`post_frequency{pkg=com.jinyuni.dengbei_care,day=0,count=40,muted=40/40,demoted=0}`
  （其余日期同为 muted=count/count）。

### 4.4 D6-b 结论

- App 侧：通知总开关开、渠道存在且 `IMPORTANCE_HIGH(4)`、`notify` 成功返回；`POST_NOTIFICATIONS`
  在 API 29 记为 `na`（该权限 API 33 才存在），符合预期。
- 系统侧：`notify` 后**立即** `activeNotifications` 含本 id（count 1→2），**+800 ms 后**已不含（count 2→1）；
  4 s 后 `dumpsys notification` 无该记录；MIUI `post_frequency` 显示该应用所有投递均 `muted`。
- 结论：**证据指向系统/ROM 在投递后移除或静音该通知**；App 侧未发现取消该 id 的路径。
  但未在标准 Android 对照、也未取得 MIUI 过滤的直接配置项，**具体机制未定**；
  不得写成“通知已修复”或“产品通过”。
- 未在真机执行：通知总开关关闭（`notifications_disabled`）、渠道缺失、`notify` 抛异常等路径
  （需改系统设置或故障注入，本轮未做）；这些路径由宿主机用例覆盖，不等同真机通过。

---

## 5. 真机 BLE 读取周期：D6-a（发现失败项）

### 5.1 周期汇总原文（`20_logcat_stable_window.txt`）

```text
05:37:55.366  BleCycleSummary attempts=5 final=CONNECT_FAILED elapsedMs=72862 mtu=na valueSize=na devCount=na
05:41:34.252  BleCycleSummary attempts=3 final=CONNECTING     elapsedMs=38878 mtu=240 valueSize=160 devCount=1
05:45:31.813  BleCycleSummary attempts=5 final=CONNECT_FAILED elapsedMs=57557 mtu=na valueSize=na devCount=na
```

第二个周期是**成功读取**，同周期原始链路为：

```text
05:41:33.614  MTU negotiated: mtu=240 (status=0), expectedDevices=1, requiredMtu=35
05:41:34.081  GwID=B1:17:9C:7A:4E:E0, dev=1, valueSize=160, mtu=240
05:41:34.145  link_state=DATA_OK msg=网关已连接（最近读取 05:41）
05:41:34.145  BLE batch: gw=B1:17:9C:7A:4E:E0 dev=1 valid=1 placeholder=0 valueSize=160 mtu=240
05:41:34.252  BleCycleSummary attempts=3 final=CONNECTING ...
```

`attempts=3 / mtu=240 / valueSize=160 / devCount=1` 与同周期完全对应，且时间戳相差 107 ms，
可确认该汇总就是这次成功周期。

### 5.2 缺陷（MEASURED_DEFECT）

- 期望（验收）：`final` ∈ `DATA_OK` / `GATEWAY_NO_*` / `READ_*` / `CONNECT_FAILED`；
  成功周期必须是 `DATA_OK`。
- 实际：成功周期输出 `final=CONNECTING`。`CONNECTING` 是周期开始时的中间状态，不是终态；
  按该行无法识别成功，D6-a 的“8 成功 / 10 失败”式统计不可复核。
- 静态根因：`processBleSamples()` 在成功/全占位时调用的是
  `setLinkStatus(linkStatus.code.name, …)`（`MqtttService.kt:1039/1047`），**没有**调用
  `setCycleStatus(cycle, …)`，也没有把 `cycle` 传入该函数；因此 `BleCycleTracker.finalState`
  停留在 `readCycle()` 开始时写入的 `CONNECTING`。
- 同一根因还影响 `GATEWAY_NO_DATA`（全占位）终态：同样不会进入汇总。
- 线程备注：成功状态由 BLE 回调线程写入（pid/线程 `13701/13719`），汇总由读取协程输出
  （`13701/13735`）；修复时需保证跨线程可见性（同步或原子/volatile），只改调用点而不处理可见性
  仍可能偶发丢失。
- 复现：任一 BLE 周期读取成功 → `adb logcat -d | grep BleCycleSummary`，观察 `final` 与同周期
  `link_state=DATA_OK` 不一致。证据：`63_ble_summary_defect.txt`。

### 5.3 无法归为业务回归

同周期读数 `id=6A002C00, H=35.4%, T=20.4°C` 已进入既有处理链：
`AlarmEpisode dev=6A002C00 ... reason=GUARD_OFF`，无 FATAL/ANR。
A-1/A-2 的重试（5 次）、超时、MTU 240、入库/上传门控未观察到变化；本缺陷只属于 A-3 诊断输出，
但已使 A-3 验收不成立。

---

## 6. 回归与同窗口复核

| 项 | 结果 | 说明 |
|---|---|---|
| BLE 扫描/连接/读取终态 | 观察到 `CONNECT_FAILED` ×2、`DATA_OK` ×1；`mtu=240/valueSize=160/devCount=1` | 终态本身来自既有 `link_state`，业务链路未见回归 |
| 数据接收路径 | 真实 BLE 成功读取并处理 `6A002C00` 读数，写 `alarm_episode` | `20_logcat_stable_window.txt` |
| 占位/截断拒绝 | **NOT EXECUTED** | 本窗口网关返回 `valid=1, placeholder=0`，未出现占位或未对齐/长度拒绝样本 |
| 重试/超时/门控 | 5 次尝试、约 18 s/次、MTU 240；源码 diff 未改 | 未发现因 A-1/A-2 变化 |
| 崩溃/ANR | 窗口内 `FATAL EXCEPTION`=0、`ANR in`=0 | `20_logcat_stable_window.txt` |
| 通知用户可见性 | 见 §4；系统侧移除，未修复 | 不写成产品通过 |
| A-4 正式包排除 | 最终包无 `TestFeedReceiver`，广播后无 `AtestFeed` 执行 | `70/72` |

---

## 7. 未执行 / 范围限制（如实保留）

- 未在真机执行 `first_run_defaults`（需清数据/首装）、`dashboard_device_save`（会创建单设备参数）、
  `device_init_from_global`（无生产调用点）；三者只有静态 + 宿主机用例证据。
- 未在真机执行通知禁用、渠道缺失、`notify` 抛异常路径（需改系统设置或故障注入）。
- 未执行真实传感器报警：当前两开关 0/0、守护关闭，普通报警不会发通知；紧急路径用 A-TEST L1 注入。
- 未在标准 Android 设备做通知可见性对照，因此 MIUI 具体过滤机制未定。
- 未执行 BLE 占位/截断拒绝样本（本窗口未出现）。
- 未修改任何产品源码、系统设置或用户参数；未烧录/复位传感器或网关。

---

## 8. 修复建议（交回实现）

1. `processBleSamples` 接收本周期 `BleCycleTracker`，成功与全占位分支改用
   `setCycleStatus(cycle, linkStatus.code.name, linkStatus.text)`，使 `final` 为 `DATA_OK` /
   `GATEWAY_NO_DATA`；保持 `setLinkStatus` 的 UI/日志行为不变。
2. 处理 `BleCycleTracker` 的跨线程可见性（BLE 回调写入、读取协程读取），例如同步方法或
   `@Volatile`/原子引用；并覆盖“同一周期先成功后被后续失败覆盖”的语义断言。
3. 增加**接线级**测试：不是只测 `BleCycleTracker` 纯逻辑，而是断言生产成功路径（含全占位）会把终态写入 tracker；
   可用静态扫描 + 小范围可测函数抽取，避免再次出现“纯逻辑通过、接线漏掉”。
4. 修复后重跑：clean assembleDebug + 两套单测 + 真机至少 2 个周期，确认成功周期 `final=DATA_OK`、
   失败周期终态正确、业务行为与 A-1/A-2 不变。

---

## 9. 证据索引（`evidence/sw_alarm_diagnostics_a3_20261202/`）

| 文件 | 内容 |
|---|---|
| `01_package_before_install.txt` / `02_prefs_before_install.txt` | 安装前版本与 prefs（两键已为 0/0） |
| `03_device_sdk.txt` | API 29 |
| `04/05/06/07_*` | 安装后 prefs、包信息、APK 路径、进程状态 |
| `09_notification_state_before.txt` | 安装后初始通知状态 |
| `10_logcat_after_launch.txt` | 旧进程日志（无 A-3 标签，用于区分版本） |
| `11_logcat_positive_control_save.txt` | PrefsAudit 正向对照（dashboard_global_save，0→0） |
| `12_prefs_after_positive_control.txt` | 对照后 prefs（0/0） |
| `20_logcat_stable_window.txt` | 12 分 06 秒稳定窗口连续 logcat（3 个 BleCycleSummary；PrefsAudit=0） |
| `21_prefs_after_stable_window.txt` | 窗口后 prefs（0/0；仅 alarm_episode 变化） |
| `30_badging_debug.txt` / `31_manifest_tree_debug.txt` | 22 权限 / 9 receiver / 无 atest |
| `40_atest_service_state.txt` | A-TEST 期间服务在线 |
| `41_logcat_atest_notification.txt` | A-TEST 注入 + NotificationAudit 原文 |
| `42_dumpsys_notification_after_inject.txt` | 系统侧通知记录（无 alarm_channel，MIUI muted 计数） |
| `43_package_permissions_after_inject.txt` | A-TEST 包权限与版本 |
| `44/45/46_*` | 注入后震动/音频/通知状态（静音后 mCurrentVibration=null） |
| `47_ui_after_emergency_injection.png` | 注入后界面截图 |
| `50/51/52/53_*` | 第一次最终安装（`92f80ef3…`）的包/prefs/atest 排除/logcat |
| `60_host_clean_build.log` | clean 构建 + 两套单测完整日志 |
| `61_host_test_summary.txt` | 396/416 项汇总与新 APK SHA-256 |
| `62_kotlin_warnings.txt` | 去重 10 条既有告警（新增文件 0 条） |
| `63_ble_summary_defect.txt` | 成功周期原始日志 + 源码行（缺陷定位） |
| `64_notification_audit_evidence.txt` | NotificationAudit 与系统侧对照摘录 |
| `70/71/72_*` | 最终安装（`4ce3f012…`）的包/prefs/启动 logcat |
