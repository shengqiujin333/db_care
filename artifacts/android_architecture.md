# Android App 方案设计（AA-007）

状态：Android 方案设计，供实现与独立真机验证消费；`DESIGN_READY` 只表示本版增量可实施，**不代表产品验收通过**。
版本：7.0（替代 rev 6.0；AA-006 rev 5.0 及更早内容保留在 Git 与实现记录中，不改写）。rev 7.0 只做三件事：①按 2026-12-01 仓库/构建/环境事实复核 6.0 的 A-1/A-2/A-3 仍适用；②新增 A-4 测试专用受控读数入口，回应已批准测试设计把 `APP-CI` 列为报警/新 episode 验证必要条件的缺口；③更新已过时的版本/构建/交付状态描述。`A-1`/`A-2`/`A-3` 的技术结论未改。
负责角色：Android 工程。
范围：仅 Android App（`dengbei_care`，Kotlin）。不含固件、网关、既有服务、iOS、硬件与随包手册内容。
工程基线（本版复核）：Git `4bb4a9eb877b4a3e42bcb8a2b441d8efc431d79f`；Android 子树 `7caa53518f75d8ca8823e1909f37903090654c91`；`dengbei_care/app/src/main` 与 `app/build.gradle.kts` 相对 `a12d12b` 零差异；复核开始时工作区干净（复核命令与结果见 §9）。本版仅修改本文件、`artifacts/android_tasks.yaml` 与 `file_manifest.txt`。
身份：包名 `com.jinyuni.dengbei_care`，`versionCode 10 / versionName 1.9`，`minSdk 26 / targetSdk 34`。当前唯一修复候选为 AB-004：`4390650919448b6a7ba4b5b546b69ecc582fc40fd06f87445a433499bdc9b689`（10,370,984 B，交付源码 `b56ead1`，产品源码仍为 `a12d12b`）；设备上安装的仍是历史 AB-003 `80232c50f5b132da8747d389fb11402e5110faaf0f740107da202ef8e7d3de4b`。AB-003/AB-004 都**不含** A-1/A-2/A-3/A-4，不能作为其修复证据；实现交付后必须产生新的源码提交与新 APK 摘要。
检查时点：2026-12-01（Asia/Shanghai）。

本版工作方式：只读源码、工件、构建产物与既有证据；**未连接手机/网关、未安装、未构建、未运行测试、未写数据、未改任何产品源码**。设备在线状态、安装身份与链路条件引用 `artifacts/test_environment_plan_mobile.md`（2026-12-01）的记录，本能力未独立复验设备。CodeGraph 以 `artifacts/codegraph_mobile_index.md` 的既有索引入口为准；本轮以限定路径的原生读取/检索核对源码，未重新建索引。

输入来源（本版实际读取）：
- Project Goal（Runtime 注入的当前目标）与 `readme.txt` 原始需求；
- `artifacts/system_analysis_mobile_current.md`（当前双端需求/状态/接口/缺口）；
- `artifacts/software_test_design_alarm_chain.md`（TD-SW-ALM-001 rev 1.0，修复判据 SW-STP/SW-REP/SW-GRD）；
- `artifacts/software_e2e_plan_alarm_chain.md`、`artifacts/embedded_test_design_alarm_chain.md`（链路与注入边界）；
- `artifacts/test_environment_plan_mobile.md`（当前设备/构建/链路条件）；
- `artifacts/android_feasibility.md`（AF-001 真机/模拟环境可行性，历史 WORK_FAILED）；
- `evidence/sw_alarm_chain_20261126/test_report.md`（EV-SW-ALM-20261127，D1/D2/D3 实测与 D4/D6 未定性）；
- `artifacts/failure_resolution_alarm_chain.md`（FR-009，原失败与责任边界）；
- `artifacts/android_build.md`（AB-004）、`artifacts/software_test_design_mobile.md`（TD-MOB-001 v1.3，A-1/A-2/A-3 与 `APP-CI`）、`artifacts/android_implementation.md`（AIMPL-002）、`evidence/aa006_software_test_20261113/ST-AA006.md`、`evidence/android_package_check_20261113/test_report.md`；
- 当前 Android 源码：`MqtttService.kt`、`HomeFragment.kt`、`BaseActivity.kt`、`RingtonePlayer.kt`、`VibrationPlayer.kt`、`AlarmEvaluator.kt`、`DeviceParamsBook.kt`、`DashboardFragment.kt`、`MainActivity.kt`、`HomeViewModel.kt`、`protocol/*`、`report/*`；
- `artifacts/android_tasks.yaml`、`file_manifest.txt`、最近提交与工作区状态。

---

## 0. 本轮结论（优先于下文历史描述）

1. **既有 AA-006 设计仍然适用且已交付**：N-1（扫描权限结果与自动续跑）、N-2（BLE 读取终态）、N-3（报告再生成反馈）已在 `a12d12b` 实现；`evidence/aa006_software_test_20261113/ST-AA006.md` 给出限定范围 `TEST_PASS`，`evidence/android_package_check_20261113/test_report.md` 记录真机验证（授权后 73 ms 自动扫描/10 s 有界停止、真实网关两周期 `GATEWAY_NO_DEVICE`、零设备重新生成提示）。本轮**不复做、不改写**这三项，仍以“限定范围通过”记录，不外推为完整产品通过。
2. **当前目标新增的真实 Android 缺陷是报警链路的 D1/D2/D3**：
   - D1：点「停止」只关守护，不停止正在播放的铃声与震动（实测点击后 +9 s / +45 s 仍在）；
   - D2：同一未变化的网关缓存值在 900 s 节流到期后再次报警（A4 00:28:54 → A5 00:45:10，值始终 23.4 ℃ / 35.8 %RH）；
   - D3：首页空白区域静音只在内容顶部窄条生效。
   三项均有可复现原始证据，且当前源码与 `a12d12b` 一致，因此是确定性的实现缺陷，不是环境归因。
3. **D4/D6 尚未定性，本轮设计的是诊断能力，不是预设修复**：D4（`zhendongalarm`/`xianglingalarm` 在无测试保存动作时被改为 0）根因未定；D6-b（`alarm_channel` 通知在 MIUI 不可见）无法区分 App 未投递与 ROM 过滤；D6-a（BLE 读取成功率）属稳定性观察。设计只增加可复核的写入/投递/周期诊断，不提前断言根因，不改变报警业务规则。
4. **未发现其他可由本轮证据支撑的 Android 功能缺口**：M01–M10 共同功能中，Android 侧既有实现仍覆盖当前需求（见 §2）；iOS 原生实现不在本能力范围。真正未闭合的是真实链路/真实物理刺激/平台与多设备联调等外部条件，按 `NOT EXECUTED` 保留（见 §6.3、§7）。

5. **新增 A-4 测试专用受控读数入口**：TD-MOB-001 v1.3 §4.4 把 `APP-CI`（Android `TEST_FEED_READING`）列为 M06 下降/紧急与 A-2 新值恢复的**必要验证条件**，并明确由 Android 实现提供；2026-12-01 环境计划把其缺失列为 Android 功能验证缺口。6.0 只写“如另有受控实现/授权”，未定义契约，导致实现无法交付、测试新值路径长期 `NOT_EXECUTED`。本版按“最小、默认关闭、正式包排除”补齐设计。该入口只提供 App 层读数，不证明 BLE/433/传感器判定。
6. **明确不做**：不设计/不实现固件注入构建、不改网关、不改既有服务、不改 iOS、不调温/调光/测功耗、不改变 BLE 布局/AES/topic/`/upload_data`/SQLite 结构/告警阈值与文案、不修改历史测试证据、不改产品安全规则（紧急报警 >65 ℃ 的“每次读取/判定提醒”保持现状，紧急去重属产品/安全范围决定）。A-4 只在独立 `atest` 构建类型与独立源集内实现，不作为交付包内容。
7. **DESIGN_READY 边界**：仅表示 A-1/A-2/A-3/A-4 四项增量可供实现；修复版必须重新构建、重新安装并在真机独立复测 D1/D2/D3 及受影响回归；A-TEST 结论只能证明 App 层行为。产品整体验收仍受外部条件与阶段门禁限制，不能由本设计或后续实现宣布通过。

---

## 1. 现有设计与本轮目标的逐项复核

### 1.1 既有增量（不得重做）

| 既有项 | 文件位置/版本 | 当前证据 | 本轮复核结论 | 处置 |
|---|---|---|---|---|
| AA-006 N-1 扫描权限结果与自动续跑 | `ui/notifications/NotificationsFragment.kt`、`ui/gateway/GatewayBleSettingsDialog.kt`；rev 5.0 | ST-AA006 ITEM-001；真机授权后 73 ms 自动扫描、10 s 停止、拒绝/蓝牙关/定位关分别提示 | 需求与代码未变，仍适用 | 不重做；作为 A-1/A-3 的回归项 |
| AA-006 N-2 读取终态链路状态 | `protocol/GatewayReadState.kt`、`MqtttService.kt`；rev 5.0 | ST-AA006 ITEM-002；真机两周期 `GATEWAY_NO_DEVICE`（间隔 182.7 s，MTU 240，`devCount=0`） | 需求与代码未变，仍适用 | 不重做；A-2 不得改变其映射与门控 |
| AA-006 N-3 报告再生成反馈 | `report/ReportRegenerateFeedback.kt`、`report/ReportActivity.kt`；rev 5.0 | ST-AA006 ITEM-003；零设备重新生成有终态与提示 | 需求与代码未变，仍适用 | 不重做；A-1 触屏拦截不得影响报告页按钮 |
| AA-005 G-1…G-7、D-AA005-1、D-01…D-04a | 既有实现记录 AIMPL-002；版本 10/1.9 | 宿主机/真机限定范围通过 | 仍适用 | 作为回归面，不重新设计 |
| 人工范围决定 `FW-LIGHT-DEF2-ENABLE=APPROVED_DEFERRED` / `BOT-01=REASSESS(PASS)` | Runtime 注入与历史记录 | 属固件/需求与已闭合项 | 不是 Android 返工依据 | 不重复询问、不据此定义任务 |
| 原 `PRODUCT-ACCEPTANCE-002` R4 范围错误 | 已由 RECHECK-002 纠正 | 无光判据启用 = NOT EXECUTED（人工延期），不是 Android 缺陷 | 维持纠正后的分解 | 不改写历史 |

### 1.2 当前目标到 Android 的落点（仅核对，不新增需求）

| 当前目标/共同功能 | Android 现有落点 | 本轮状态 | 本轮是否新增设计 |
|---|---|---|---|
| M01 注册/登录/退出、账号状态 | 既有页面与 API 接线 | 既有；真实账号流程本轮未重验 | 否 |
| M02 设备增删、名称/ID、网关发现绑定 | `MacIdBook`、`GatewayDiscovery`、N-1 | 既有；容量 ≤9 拒绝第 10 台已实现 | 否 |
| M03 接收、按 ID 分流、无效数据拒绝、链路提示 | `GatewayFrameCodec`、`GatewayReadGuard`、`GatewayReadState`、`BleObservation` | 既有；真实缓存→手机已验证，真实多设备/负温/未知 ID 未证 | 否（A-2 不改解码/守卫） |
| M04 首页卡片、详情、历史图表、报警记录 | `HomeViewModel`、`DeviceCardAdapter`、`DetailPresentation`、SQLite v3 | 既有；本轮不改页面结构 | 否（A-1 仅触屏静音） |
| M05 全局守护、时长、到期、停止、重启恢复 | `HomeFragment`、`MqtttService`、`MyPrefs.measure_state` | 既有；D1 使“停止”不能取消当前报警 | **是：A-1** |
| M06 下降/超限/紧急、取消、再触发 | `AlarmEvaluator` + `MqtttService` 副作用 | 判定正确；D1/D2/D3 为副作用/去重/触屏缺陷 | **是：A-1/A-2**；A-4 提供 M06 可测输入 |
| M07 全局与每设备参数、开关 | `DeviceParamsBook`、`DashboardFragment` | 既有；D4 写入根因未定 | **是：A-3 诊断** |
| M08 早起报告、手动再生成、通知 | `DailyReportWorker`、`ReportActivity`、N-3 | 既有 | 否 |
| M09 云连接、上传、异常保留/重试 | `CloudUploadRepository`、`UploadOutbox`、`UploadResult` | 既有；真实写入/回读/401 未证 | 否（A-3 不改上传） |
| M10 本轮构建与真机独立验收 | 构建与测试能力 | 修复版 APK 未产出；当前 `build/outputs/apk/debug/` 为空 | 否（设计给出复测矩阵，执行由测试承担） |

结论：**既有设计仍覆盖 N-1…N-3 与 AA-005 的验收面；本轮只有报警副作用/去重/触屏与诊断是新增设计工作**。没有证据支持新增产品功能，不应以“补齐”为名扩张范围。

### 1.3 旧清单仍覆盖的验收项与本次复核的状态路径

- **N-1（扫描权限）**：launcher 发起/消费、授权后自动扫描且有界停止、拒绝/蓝牙关闭/定位关闭分别提示、拒绝不自动重复请求、销毁清理、宿主机静态核查、真机 API29 首次授权路径。本次复核的状态路径：`IDLE → PERMISSION_REQUESTING → POLICY_RECHECK → SCANNING | REASON_SHOWN → IDLE`，未发现代码/需求变化。
- **N-2（读取终态）**：`DATA_OK/GATEWAY_NO_DATA/GATEWAY_NO_DEVICE/READ_INCOMPLETE/READ_INVALID` 映射、`onCharacteristicRead` 全分支设置终态、不残留 `CONNECTING`、真实 `devCount=0` 两周期显示、宿主机矩阵。本次复核的状态路径：`CONNECTING → READ_SUCCESS|REJECTED|LENGTH_REFUSED → 终态`，未发现变化。
- **N-3（报告再生成）**：零设备/无样本/空内容/成功/失败/重复点击矩阵，进度与按钮恢复，文案与存储键不变，宿主机矩阵与真机零设备路径。本次复核的状态路径：`IDLE → GENERATING → REFRESHED | NO_DATA | FAILED`，未发现变化。
- **AA-005 既有增量**：权限策略、网关身份、批次转发、占位/合法零值、上传分类与全局暂停、容量/完整性、文案与布局，继续作为 A-1/A-2/A-3 的回归面；本版不重新定义其验收。
- **旧清单的未执行项**：真实多设备/9 台、真实 `devCount` 变化、真实上传/回读/401、API 31+、真实升温/光强/功耗等仍为 `NOT EXECUTED`，旧清单不把它们写成通过，本版也不写成通过。
- **AF-001 的处置**：该探索（2026-10-27，`WORK_FAILED`）指出的 F-1（API 29 直连被错误要求定位权限）与 F-2（硬编码网关 MAC、无发现流程）已由后续 AA-005 的 `BlePermissionPolicy`/`GatewayIdentity` 与 AA-006 N-1 修复，并在 `android_package_check_20261113` 真机记录中复核；其 U-1（MIUI 长跑/FGS）、U-3（真实 GATT/MTU）、U-4（服务网络）、U-6（覆盖安装）仍未闭合，继续保持未决，不因本设计关闭。

### 1.4 本版实现/交付状态（只读核对，2026-12-01）

| 项 | 源码/产物事实 | 结论 |
|---|---|---|
| A-1 停止/静音 | 无 `AlarmSilencer.kt`；`BaseActivity` 仍仅覆写 `onTouchEvent`；`HomeFragment` 停止分支未调用播放器停止；`VibrationPlayer.stopVibration` 仅取消缓存引用 | **未实现**；设计仍适用，任务保留 |
| A-2 episode 去重 | 无 `telemetry/AlarmEpisodeTracker.kt`；`MqtttService` 仍以 `DeviceHistory.lastAlarmTime` + `>900_000 ms` 作为普通副作用条件 | **未实现**；设计仍适用，任务保留 |
| A-3 诊断 | 无 `diag/` 包；`sendAlarmNotification` 仍有“不可用即静默 return”；无周期汇总 | **未实现**；设计仍适用，任务保留 |
| A-4 受控读数 | `app/build.gradle.kts` 仅有默认 `debug`/`release`；`app/src/atest` 不存在 | **本版新增设计**，待实现 |
| 候选 APK | `app-debug.apk` = `43906509…b689`（AB-004），构建于 `b56ead1`，产品源码同 `a12d12b` | 候选**不含**上述四项；不得以其字节宣称缺陷已修 |
| 设备安装 | 2026-12-01 环境计划记录设备仍为 AB-003 `80232c50…de4b` | 仅环境记录；本能力未连接设备 |
| 既有 N-1/N-2/N-3 | 产品源码自 `a12d12b` 未变，`evidence/aa006_software_test_20261113/` 的限定范围结论仍指向同一字节逻辑 | 不重做，作为回归面 |

> 说明：本节是设计侧只读事实，不替代独立测试；AB-004 的构建成功与哈希不等于任何功能通过。

---

## 2. 当前实现事实（设计依据）

### 2.1 报警处理链（`MqtttService.processTemperatureHumidityData`）

- 每个 BLE 样本都会调用一次：`AlarmEvaluator.evaluate` 用本地库 5/10/15 分钟窗口判定 `DROP/THRESHOLD/EMERGENCY`。
- 普通报警（DROP/THRESHOLD）副作用当前仅按**时间**门控：`now - history.lastAlarmTime > 900_000 ms` 才震动/铃声/通知；`lastAlarmTime` 只存在内存。
- 紧急报警（`>65.0 ℃`）在守护门控之前执行，每次读取都触发，不更新 `lastAlarmTime`，不受震动/响铃开关影响（当前产品安全规则）。
- `alarm_events` 对每次 WARNING/ALARM 判定都落库，不受 900 s 节流；它是历史记录，不是副作用判据。
- `startData` 来自 UI 的守护状态；守护关闭时不产生普通副作用，`alarm_events` 仍记录。
- 读取/入库/上传/UI 更新与副作用相互独立保护；本轮不得改变这些步骤的顺序与容错语义。

### 2.2 停止与触屏（`HomeFragment`、`BaseActivity`、播放器）

- `HomeFragment.toggleButton()` 的停止分支只发送 `START_STOP_GUARD`（`guardaction=0.0`）、更新 `measure_state/finish_guard_time`，**未调用** `RingtonePlayer.stopAlarm()` / `VibrationPlayer.stopVibration()`。
- 当前唯一的停止入口是 `BaseActivity.onTouchEvent(ACTION_DOWN)`；`onTouchEvent` 只接收**未被子 View 消费**的触摸，因此首页卡片/标题栏/列表区域的触摸通常不会到达，形成 D3。
- `RingtonePlayer` 是进程级单例 `MediaPlayer`；`VibrationPlayer` 缓存 `Vibrator` 引用。震动使用 `VibrationEffect.createWaveform(..., repeat=0)` 无限循环；若缓存引用为空（进程重启/服务重建），`stopVibration` 不会取消系统仍在进行的震动。
- 停止路径没有统一的“取消当前报警”语义：停止守护、空白触摸、铃声/震动分别处理，容易出现只停一部分。

### 2.3 参数与通知

- `zhendongalarm` / `xianglingalarm` 的 App 内写入点：`MainActivity.setupDefaultPreferences`（首次运行）、`DashboardFragment.saveCurrentValues`（用户点击保存，全局或单设备）、`DeviceParamsBook.initFromGlobalIfAbsent`（新设备首次初始化复制全局值）。读取点在 `MqtttService.loadDeviceParams` 与 `DashboardFragment`。
- 现有代码没有记录“谁在何时把开关从 1 改成 0”，D4 无法仅凭源码和 prefs 快照区分 App 写入、系统/ROM 行为或输入异常。
- `sendAlarmNotification` 在 `areNotificationsEnabled()` 为 false 时**静默返回**，不记录任何日志；通知渠道重要性、POST_NOTIFICATIONS 状态、`notify()` 后的实际投递均无诊断。D6-b 因此无法区分 App 未 post 与 MIUI 过滤。
- BLE 读取失败已有 `status=133`/超时日志，但缺少“每个读取周期一行”的成功/失败/重试/耗时汇总，D6-a 只能靠人工拼接日志。

### 2.4 已确认缺陷与未定性项的边界

| 项 | 证据 | 性质 | 本轮设计 |
|---|---|---|---|
| D1 | `15/16/17_*.txt`、`03_app_logcat.txt` | 已实测产品缺陷 | A-1 修复 |
| D2 | `39/40/42/54_*.txt` | 已实测产品缺陷 | A-2 修复 |
| D3 | `18/19/20_*.txt` | 已实测产品缺陷 | A-1 修复 |
| D4 | `37/40/44/45/03_*.txt` | 根因未定，可能是 App/系统/输入 | A-3 只加诊断，不预设定论 |
| D5 | 网关源码与 23.4/35.8 缓存 | 跨组件观察；网关不改 | 不设计网关；A-2 在 App 侧按“同值同 episode”去重 |
| D6-a | 8 成功 / 10 次达最大重试 | 稳定性风险，未定性 | A-3 增加周期汇总，不改重试策略 |
| D6-b | `alarm_channel` 无 `NotificationRecord`、MIUI `muted 11/11` | 无法区分 App 与 ROM | A-3 增加投递诊断 |

---

## 3. 设计增量（可独立检验）

### A-1 停止/静音的单一取消路径（D1 + D3）

**目标**：任何“用户要求停止当前报警”的动作（停止按钮、停止守护、首页任意空白/非空白触摸、守护倒计时到期）都在 **≤2 s** 内实际停止 App 的铃声与震动；停止按钮同时保持既有“关闭守护”的语义；触屏静音不改变守护状态。

**新增/修改模块**

| 文件 | 变更 |
|---|---|
| `AlarmSilencer.kt`（新增，`com.jinyuni.dengbei_care`） | 统一取消入口 `silence(context, source): SilenceOutcome`：调用 `RingtonePlayer.stopAlarm()` 与 `VibrationPlayer.stopVibration(context)`；两者均不抛异常；记录 `source`、耗时、结果；可重复调用 |
| `RingtonePlayer.kt` | `startAlarm/stopAlarm` 加同步（`@Synchronized` 或显式锁）；`startAlarm` 若已有未播放的旧实例先释放；`stopAlarm` 保持 stop→release→置空；任何异常只记日志 |
| `VibrationPlayer.kt` | `stopVibration(context)` 即使缓存引用为空也重新解析系统 `Vibrator`/`VibratorManager` 并 `cancel()`；缓存引用与解析引用都尝试取消；`vibratePhone` 与停止路径同步 |
| `HomeFragment.kt` | 停止分支（`isStarted == true`）在发送 `START_STOP_GUARD` 前后调用 `AlarmSilencer.silence(requireContext(), "stop_button")`；按钮状态/`measure_state` 语义不变 |
| `MqtttService.kt` | `onStartCommand` 收到 `START_STOP_GUARD` 且 `guardaction == "0.0"` 时调用 `AlarmSilencer.silence(this, "service_guard_stop")`；不改 `publish_start_data/time_cali_cnt` 与主题载荷 |
| `BaseActivity.kt` | 用 `dispatchTouchEvent(ev)` 在 `ACTION_DOWN` 时先调用 `AlarmSilencer.silence(this, "activity_touch")`，再 `HomeViewModel.clearAllDeviceAlarms()`，最后 `return super.dispatchTouchEvent(ev)`；删除/停用仅靠 `onTouchEvent` 的旧路径，避免双路径不一致 |

**行为规则**

1. 停止按钮：点击后立即静音/停震，随后关闭守护；按钮文字变「启动」、`measure_state="starting"`；再次点「启动」可恢复守护。不得因静音失败阻止守护状态切换。
2. 空白触摸：首页卡片下方、标题栏、内容顶部窄条、RecyclerView 空白区均触发；不改变守护状态、不改变 `measure_state`、不误触卡片/底部导航的原有点击。
3. 其他页面（设定/我的/详情/报告）的触摸同样通过 `BaseActivity.dispatchTouchEvent` 静音；对话框是独立 Window，窗口内触摸不在本项保证范围（沿用现状，可在关闭对话框后点停止）。
4. 守护倒计时 `onFinish` 走 `buttonToggle.callOnClick()` 的停止分支，因此同样静音。
5. 服务收到停止守护 intent 时再次静音（幂等），覆盖非 UI 来源的停止。
6. 保护现有语义：`clearAllDeviceAlarms()` 仍清除卡片报警状态；不删除 `alarm_events`、不改阈值/文案/节流。
7. 线程安全：副作用可能由 BLE/MQTT 回调线程启动、由 UI 线程停止；同步块只包住播放器引用操作，不在锁内做 I/O 或 UI 操作。
8. 失败降级：播放器/震动服务不可用时记录日志并继续后续步骤；不因停止失败跳过守护关闭、入库或上传。
9. 紧急边界：停止/静音只取消**当前**播放；紧急（>65 ℃）在下一次读数仍会再次提醒（现状安全行为，见 D-58），不得把“点过停止”写成紧急报警已永久关闭。

**状态/接口**

- `AlarmSilencer.silence` 的输入是 `Context` 与来源字符串，输出为可记录的 `ringtoneStopped`/`vibrationCancelAttempted`/`elapsedMs`；不向调用方抛异常。
- 停止语义不引入新的持久状态；守护状态仍由 `MyPrefs.measure_state/finish_guard_time` 与 `startData` 决定。

**正常/异常目标**

| 场景 | 目标 |
|---|---|
| 报警中点击「停止」 | ≤2 s 内 `dumpsys vibrator` 无当前震动、App 无活跃 `MediaPlayer`；守护关闭；按钮/状态正确 |
| 报警中点击卡片下方空白 | ≤2 s 静音；守护仍开启；卡片仍可点击进入详情 |
| 报警中点击标题栏/顶部窄条/列表空白 | 同上 |
| 无报警时点击停止/空白 | 无异常、无崩溃；状态不被误改 |
| 倒计时到期 | 与点击停止一致 |
| 播放器已停止/服务不可用 | 幂等、无异常、日志可读 |

**验证条件**

- 宿主机：静态核查所有停止入口都调用 `AlarmSilencer`、`VibrationPlayer.stopVibration` 不依赖非空缓存、`dispatchTouchEvent` 返回 `super` 结果、无新增编译告警；现有全部宿主机用例通过。
- 真机（软件测试执行）：按 `SW-STP-01/02` 在报警中分别点停止按钮、卡片下方空白、标题栏空白、内容顶部窄条，记录点击时刻 +0/1/2/5/30 s 的 `dumpsys vibrator/audio`、UI dump、守护/prefs；复测卡片点击与底部导航不受影响。

---

### A-2 普通报警的 episode 去重（D2）

**目标**：同一设备、同一报警类型、同一量化读数（温度 ×10 / 湿度 ×10）构成一个报警 episode；**同一 episode 只产生一次普通报警副作用**，不因 900 s 到期或同一缓存值被反复读取再次响铃/震动/通知。值变化、条件清除后重新越限、显式重新启动守护可以形成新 episode；900 s 仅作为新 episode 的最小副作用间隔（floor），不再作为“同一值定时复报”的机制。紧急报警（>65 ℃）保持现状，不纳入本去重。

**新增纯逻辑模块**：`telemetry/AlarmEpisodeTracker.kt`（无 Android 依赖）

```kotlin
object AlarmEpisodeTracker {
    const val SIDE_EFFECT_FLOOR_MS = 900_000L     // 新 episode 的最小副作用间隔
    const val MAX_EPISODE_AGE_MS = 24 * 60 * 60 * 1000L // 过期状态不参与抑制

    enum class Reason { NO_ALARM, GUARD_OFF, EPISODE_ALREADY_ALARMED, FLOOR_NOT_ELAPSED, FIRE }
    data class State(
        val episodeKey: String?,          // "THRESHOLD|234|358"；null=当前无报警 episode
        val episodeAlarmed: Boolean,      // 本 episode 是否已产生副作用
        val lastSideEffectAt: Long,       // 最近一次普通副作用时刻（epoch ms）
        val updatedAt: Long               // 用于过期回收
    )
    data class Decision(val fireSideEffect: Boolean, val nextState: State, val reason: Reason)

    fun onEvaluation(
        state: State?,
        outcome: AlarmEvaluator.Outcome,   // 只允许 DROP/THRESHOLD/NONE/NOT_CONFIGURED
        temperatureX10: Int?,
        humidityX10: Int?,
        nowMs: Long,
        guardOn: Boolean
    ): Decision

    fun onSideEffectFired(state: State, nowMs: Long): State

    fun quantizeX10(value: Double): Int?  // 非有限值返回 null
    fun encode(state: State): String
    fun decode(raw: String?): State?
}
```

**判定算法（确定性）**

1. `state` 为空或 `nowMs - updatedAt > MAX_EPISODE_AGE_MS` 时按空状态处理。
2. `outcome` 为 `NONE` / `NOT_CONFIGURED`：`episodeKey=null`、`episodeAlarmed=false`，保留 `lastSideEffectAt`；`fire=false`，`reason=NO_ALARM`。
3. `outcome` 为 `DROP` / `THRESHOLD`：
   - `temperatureX10 == null || humidityX10 == null`（非有限值）→ 按 `NO_ALARM` 处理，不产生副作用；
   - `key = "${outcome.name}|$temperatureX10|$humidityX10"`；
   - `key != state.episodeKey` 或 `state.episodeKey == null` → 新 episode：`episodeAlarmed=false`，保留 `lastSideEffectAt`；
   - `key == state.episodeKey` → 沿用 `episodeAlarmed`；
   - `guardOn == false` → `fire=false`，`reason=GUARD_OFF`（**不消耗** episode；guard 关闭期间的新值仍保留待触发资格）；
   - `episodeAlarmed == true` → `fire=false`，`reason=EPISODE_ALREADY_ALARMED`；
   - `nowMs - lastSideEffectAt < FLOOR` → `fire=false`，`reason=FLOOR_NOT_ELAPSED`（新 episode 延迟到 floor 后第一次同 key 读取再触发；不会为同一 key 反复触发）；
   - 否则 `fire=true`，`reason=FIRE`。
4. `outcome == EMERGENCY`：调用方**不得**把紧急路径交给本模块；紧急仍按现状每次读取/判定触发、不更新 `lastSideEffectAt`、不受普通 episode 去重影响。
5. 副作用实际发出后，调用方用 `onSideEffectFired` 写 `episodeAlarmed=true`、`lastSideEffectAt=now`、`updatedAt=now`，并持久化。
6. 若震动/响铃开关均为 0，不产生副作用，**不**调用 `onSideEffectFired`，episode 保持未消费；用户随后打开开关且值未变时，仍可在 floor 后触发一次。

**调用点改造（`MqtttService.processTemperatureHumidityData`）**

- 在 `AlarmEvaluator.evaluate` 之后、`alarm_events` 落库之前，调用 tracker（普通路径）；用返回的 `nextState` 更新每设备状态。
- 替换现有 `if (now - history.lastAlarmTime > 900_000)` 块：只有 `decision.fireSideEffect && (vibrationAlarmFlag==1 || voiceAlarmFlag==1)` 时才震动/铃声/通知；成功后 `onSideEffectFired`。
- 守护门控仍为 `startData == 1`；guard 关闭时 tracker 仍更新 `episodeKey`，但不置 `episodeAlarmed`，保证 `SW-GRD-02` 的“停止守护期间出现新值、重启守护后仍报警”。
- `alarm_events` 的逐次记录语义**保持不变**（历史记录仍按每次 WARNING/ALARM 落库）；下游判据以副作用时间线为主，`alarm_events` 单独统计。
- 每设备状态替代 `DeviceHistory.lastAlarmTime`；日志输出 `devId/key/decision.reason/lastSideEffectAt/guardOn`（不含敏感信息）。
- 并发：BLE 与 MQTT 两个来源可能同时调用；用服务级单锁保护“读状态→判定→副作用→写状态”的整段（或按 devId 串行），避免同一 episode 双触发。

**持久化**

- 新接口 `AlarmEpisodeStore`（纯逻辑可测的编码 + Android 适配器）：
  - `load(devId): State?`、`save(devId, state)`、`clearEpisodes()`；
  - Android 适配器写 `MyPrefs` 的新键 `alarm_episode_<devId>`，值为 `encode(state)`；**不修改任何既有键**；
  - 读取失败/格式非法 → 视为空状态并记录日志；设备数上限 9，键数量有界；
  - App 进程重启后恢复状态：同一 key 不重复报警（`SW-REP-03` 观察项可据此记录）；
  - 超过 `MAX_EPISODE_AGE_MS` 的状态在下次读取时丢弃，避免长期停机后无限抑制。
- **显式守护切换清除**：服务收到 `START_STOP_GUARD`（`1.0` 或 `0.0`）时调用 `clearEpisodes()`：清除全部 `episodeKey/episodeAlarmed`，但**保留 `lastSideEffectAt`**（floor 继续生效）。语义：用户重新启动/停止守护是一次显式会话边界；启动守护后当前越限值重新获得一次报警资格，但若距上次副作用不足 900 s 则仍受 floor 约束；之后同一值不再重复。该规则同时消除 `SW-GRD-02` 中“守护关闭期间已评估新值导致开启后不报警”的风险。
- 版本/迁移：新键与旧 `lastAlarmTime` 无冲突；首次运行无状态按空处理；不写数据库、不改 SQLite v3。

**决策边界（明确回答上游未决问题）**

> 由于 BLE 帧没有采样序号/代次，App 无法区分“新的同值采样”与“网关缓存复读”。本设计选择保守规则：同一量化值视为同一 episode，宁可不对同值重复提醒，也不把缓存复读当成新事件；只有值变化、条件清除或显式守护会话边界才允许新 episode。这是本轮针对 D2 的行为决定，不声称网关缓存失效，也不删除历史读数/事件。

| 情形 | 行为 |
|---|---|
| 同一值持续越限，读取 N 次 | 第一次副作用后不再响；不论经过多少个 900 s 窗口 |
| 值变化（任一位 ×10 变化）且仍越限 | 新 key → 新 episode；受 900 s floor 约束，floor 后首次同 key 读取触发一次 |
| 条件先清除（NONE/NOT_CONFIGURED）后再次越限 | 新 episode；受 floor 约束 |
| 守护关闭期间值变化 | 记录新 key、不副作用；重新开启守护（清除状态）后当前值可触发一次 |
| 进程重启、守护未变 | 持久化状态恢复；同一 key 不重复；状态过期（>24 h）则重新获得一次资格 |
| 用户点「停止」关闭守护 | 立即静音（A-1）+ 清除 episode；再次启动守护后当前值可再触发一次 |
| 用户仅空白触摸静音、守护保持 | 当前 episode 已消费，不重复；值变化/条件清除后按新 episode |
| 紧急 >65 ℃ | 保持现状：每次读取/判定均提醒，不受普通 episode/floor/开关/守护停止影响；是否去重属产品安全决定，未决前不改 |
| `alarm_events` | 语义不变；不作为“是否响过”的唯一判据 |

**正常/异常目标**

- 正常：同值 ≥900 s 且 ≥3 个读取周期无第二次震动/铃声/通知；值变化后（floor 之后）可再次报警；条件清除后再越限可报警；守护重启后的新值可报警；进程重启同值不报警。
- 异常：损坏/过期持久化状态不导致崩溃或永久抑制；并发评估不双触发；开关关闭不产生副作用且不消耗 episode；紧急路径不被普通去重误伤；无新增崩溃/ANR。

**验证条件**

- 宿主机：`AlarmEpisodeTracker` 矩阵（同值/变值/类型变化/正常清除/守门关/floor 边界 899999/900000/900001/持久化往返/损坏串/过期/量化负数与 0.1/非有限值/并发顺序）；现有 300 项宿主机用例全通过；`assembleDebug` 成功且无新增告警。
- 真机（软件测试执行）：按 `SW-REP-01` 用同一真实缓存值持续 ≥20 min（≥6 周期 + ≥1 个 900 s 窗口），首次报警后空白静音、守护保持，确认无第二次副作用；按 `SW-GRD-02` 在守护关闭期间出现 `THR_NEW`、重启守护后确认报警；按 `SW-REP-03` 记录进程重启后同值行为；`alarm_events` 单独统计。

---

### A-3 D4/D6 可复核诊断（不预设根因）

**目标**：让下一次真机窗口能回答三个问题，而不改变业务行为：
1. `zhendongalarm`/`xianglingalarm` 是否被 App 的某条路径写成 0？谁在何时写？
2. `alarm_channel` 通知是否被 App 实际 `notify()`、渠道是否可用、系统是否仍持有该通知？
3. 每个 BLE 读取周期的成功/失败/重试/耗时汇总是什么？

**新增/修改模块**

| 文件 | 变更 |
|---|---|
| `diag/PrefsAudit.kt`（新增） | `alarmSwitchWrite(context, caller, scope, key, oldValue, newValue)`：统一格式写 logcat（tag `PrefsAudit`），包含 caller、global/device、devId（如有）、key、old→new、epoch ms；只审计 `zhendongalarm`/`xianglingalarm`，不打印整份 prefs/凭据 |
| `MainActivity.kt` | `setupDefaultPreferences` 首次写入两开关时审计（caller=`first_run_defaults`）；不改变默认值 |
| `DashboardFragment.kt` | 全局保存前读取旧值，写后审计两开关（caller=`dashboard_global_save`）；单设备保存后审计（caller=`dashboard_device_save`，scope=`device:<id>`）；不改变保存/校验逻辑 |
| `DeviceParamsBook.kt` | `initFromGlobalIfAbsent` 复制两开关时审计（caller=`device_init_from_global`）；`set` 不改变签名与行为 |
| `diag/NotificationAudit.kt`（新增） | 记录 `areNotificationsEnabled()`、`NotificationManager.getNotificationChannel("alarm_channel")` 的 importance、API≥33 的 POST_NOTIFICATIONS 状态、`notify()` 前后 `activeNotifications` 是否包含本通知 id；异常路径记录异常类型/消息 |
| `MqtttService.sendAlarmNotification` | 移除“不可用即静默 return”：先审计再 return；`notify()` 后审计实际持有状态；用户可见行为不变 |
| `MqtttService.kt` | 每个 BLE 读取周期结束输出一行 `BleCycleSummary`：`attempts`、最终结果（`DATA_OK/GATEWAY_NO_*/READ_*/CONNECT_FAILED`）、`elapsedMs`、`mtu`、`valueSize`、`devCount`（可得时）；不改变重试次数/超时/门控 |

**D4 调查协议（设计约束）**

- 下一次窗口保持连续 logcat，测试侧**不执行**「设定」保存动作；读取 prefs 前后值。
- 若 `PrefsAudit` 无对应写入行而值变化 → 证据指向非 App 写入（系统/ROM/输入异常），继续记录系统事件；不得写成“App 已修复”。
- 若存在写入行 → caller/时间戳定位到具体路径，再形成新的修复设计；本任务不预写修复，不通过重置默认值或强制回写掩盖症状。
- 不新增无障碍/虚拟输入检测，不读取系统私有数据，不修改权限。

**D6 诊断协议**

- 报警时抓 `AlarmNotify`/`NotificationAudit` 与 `dumpsys notification`：若 `activeNotifications` 含本 id 而用户不可见 → 证据指向 ROM/通知过滤；若不含 → 检查 `areNotificationsEnabled`/渠道 importance/异常，再决定后续修复。
- 不在 App 内关闭/绕过 MIUI 限制，不新增系统设置修改；用户侧设置指引由后续报告给出。
- BLE 汇总只用于稳定性证据，不单独判产品失败，不改变重试策略。

**正常/异常目标**

- 正常：日志格式稳定、字段可解析；无凭据/完整手机号；审计不改变开关值；通知行为与现状一致；BLE 汇总每周期一行。
- 异常：通知被禁用、渠道缺失、`notify()` 抛异常、prefs 缺失/损坏、日志写入失败均不得导致崩溃或跳过报警/入库/上传。

**验证条件**

- 宿主机：静态核查审计调用点覆盖四条开关写入路径（首次默认值、全局保存、单设备保存、设备从全局初始化）、`sendAlarmNotification` 在禁用/异常路径有日志、BLE 汇总不改变控制流；现有用例与构建通过。
- 真机（软件测试执行）：在稳定窗口复现 D4（无测试保存动作）并保存 `PrefsAudit` 原文；报警时保存 `NotificationAudit` + `dumpsys notification`；读取周期保存 `BleCycleSummary` 与原始 logcat。诊断结论必须与证据一致，未定就写未定。

---

### A-4 测试专用受控读数入口（`APP-CI`，仅 A-TEST）

**目标**：在当前物理条件下（不能调温/调光、发布固件无光判据未启用、真实网关只复读同一缓存）为 M06 下降/紧急、A-2 新 episode 与 `SW-GRD-02` 提供可区分的 App 层读数，使“值变化/新读数”路径可被真机验证。该入口**不是产品功能**：不进入交付包 `A-FINAL`、不改变正式包的可见行为、不证明 BLE/433/网关/传感器判定。

**构建与源集隔离（必须）**

| 项 | 设计 |
|---|---|
| 构建类型 | `app/build.gradle.kts` 新增 `buildTypes.create("atest") { initWith(getByName("debug")); versionNameSuffix = "-atest"; isDebuggable = true }`；`applicationId` 保持 `com.jinyuni.dengbei_care`（替换安装，数据保留；测试后重装 A-FINAL） |
| 标记 | `defaultConfig` 增 `buildConfigField("boolean", "ATEST_INGEST", "false")`；`atest` 内改为 `"true"`；`buildFeatures.buildConfig = true`（AGP 8 需显式开启）；`atest` 接收器内再以 `BuildConfig.ATEST_INGEST` 作防御性校验 |
| 测试代码位置 | 受控入口、导出组件、清单条目只放 `app/src/atest/`（`java/.../atest/TestFeedReceiver.kt`、`AndroidManifest.xml`）；`main` 源集不出现 `TestFeed*` 类、测试 action 常量或导出组件 |
| 正式包排除 | `A-FINAL` = `assembleDebug`/正式构建，清单无 `TestFeedReceiver`、dex 无 `com.jinyuni.dengbei_care.atest` 包、无测试 action；验收用 `aapt dump xmltree` + dex/字符串扫描证明 |
| 身份 | A-TEST 单独记录 `versionName=1.9-atest`、源码提交、APK SHA-256/大小/签名；A-TEST 结论不跨字节移交给 A-FINAL |

**新增/修改模块**

| 文件 | 变更 |
|---|---|
| `app/build.gradle.kts` | 新增 `atest` buildType、`ATEST_INGEST` 字段、`buildFeatures.buildConfig=true`；不改 default/release 行为 |
| `app/src/atest/AndroidManifest.xml`、`app/src/atest/java/.../atest/TestFeedReceiver.kt`（新增） | 显式组件广播入口、输入校验、内存开关、日志；只随 `atest` 打包 |
| `MqtttService.kt` | ①`processTemperatureHumidityData` 增加 `skipCloudUpload: Boolean = false`（在入队上传处判断）；②新增通用 `current()` 只读访问器，供 atest 获取在运行的服务实例（不改生命周期/通知/前台语义） |
| `MacIdBook.kt`（只读） | atest 校验 `dev_id` 已绑定；不新增修改入口 |

**接口契约（`atest` 源集实现，复用生产处理链）**

| 入口 | 输入 | 行为 |
|---|---|---|
| `ATEST_ENABLE`（显式组件广播） | 无 | 置内存开关 `feedEnabled=true`（默认 false，进程死亡/服务重建即复位）；输出 `ATEST_ENABLE ok` |
| `TEST_FEED_READING` | `dev_id`（8 位 HEX 大写）、`t_x10`（int，−400…1000）、`h_x10`（int，0…1000）、`time_sec`（可选，Unix 秒，默认 now；必须 ∈ `[now−3600, now]`）、`seq`（可选日志关联） | 校验失败只记 `ATEST_FEED reject reason=…`，无副作用；成功则调用**与 BLE 解码后相同**的 `processTemperatureHumidityData(devId, tX10/10.0, hX10/10.0, timeSec, skipCloudUpload = true)`，日志 `ATEST_FEED accept dev=… t=… h=… time=… seq=…` |
| 组件/action | `com.jinyuni.dengbei_care/.atest.TestFeedReceiver`，action `com.jinyuni.dengbei_care.atest.ENABLE` / `.FEED` | 只用显式组件 + 固定 action；`exported=true` 仅存在于 atest 清单；调用示例：`adb shell am broadcast -n com.jinyuni.dengbei_care/.atest.TestFeedReceiver -a com.jinyuni.dengbei_care.atest.FEED --es dev_id 6A002C00 --ei t_x10 360 --ei h_x10 550 --el time_sec <unix> --es seq grd-01` |
| 前置条件 | `feedEnabled==true`、`MqtttService.current()!=null`、`dev_id` 已在 `MacIdBook` 绑定 | 不满足时拒绝并记原因（`not_enabled`/`service_not_running`/`unbound`）；不自动启动服务、不自动创建绑定 |

**处理链边界（必须明示）**

1. 注入点在 BLE 解密/守卫/解码**之后**：与真实有效读数走同一 `processTemperatureHumidityData`，因此参数加载、`AlarmEvaluator`、episode 判定、`alarm_events`、本地库、卡片/详情更新与副作用一致。
2. **上传跳过**：`processTemperatureHumidityData` 增加内部参数 `skipCloudUpload: Boolean = false`；BLE/MQTT 调用点保持默认 `false` 不变；只有 `atest` 传 `true`，避免测试值写入既有服务。该参数不改变门控、入队条件或失败语义。
3. **不宣称链路**：不产生 BLE/GATT/433 流量，不改变 `GatewayReadState`，不写入网关缓存；证据层级固定为 L1（App 读取级），不得写成 I-FINAL 真实链路通过。
4. **时间与顺序**：同一设备同一会话内**注入的** `time_sec` 必须非递减（真实 BLE/MQTT 行不受此约束）；测试可先注入历史基准（如 `now−360 s`）再注入当前值以构造 5/10/15 分钟下降窗口；`time_sec` 不改变系统时钟，副作用 floor 仍用 `System.currentTimeMillis()`。
5. **可逆与清理**：A-TEST 数据行、`alarm_episode_<devId>`、`alarm_events` 属测试数据，按 TD-MOB-001 §8 记录/恢复；A-TEST 不得作为交付对象，测试结束重装 A-FINAL 并回读身份。

**正常/异常目标**

| 场景 | 目标 |
|---|---|
| 未发送 `ATEST_ENABLE` | 任何 `TEST_FEED_READING` 被拒绝，无读数、无库写入、无报警 |
| 合法注入（守护开、已绑定） | 与真实读数同样的判定/显示/落库；日志含 dev/值/时间/seq；无网络上传 |
| 构造下降/超限/紧急 | 可分别命中 `DROP/THRESHOLD/EMERGENCY`；紧急仍每次提醒；去除刺激后不再误报 |
| 构造 `x→停止→y≠x→floor→启动→消费 y` | 支持 `SW-GRD-02` 的真机执行，且不依赖固件注入 |
| 非法 `dev_id`/超范围值/未绑定/时间越界/服务未运行 | 逐项拒绝并记原因，不崩溃、不改参数、不报警 |
| 并发/重复广播 | 与生产路径相同的并发保护；重复相同值按 A-2 视为同一 episode（不产生第二次副作用） |
| A-FINAL | 无测试组件、无测试入口；正常业务路径不因新增内部参数改变 |

**验证条件**

- 宿主机：`atest` 能构建；`assembleDebug` 产物无 `atest` 包/接收器/action；`processTemperatureHumidityData` 生产调用点均使用默认 `skipCloudUpload=false`；输入校验（devId 格式、范围、时间、未启用/未绑定/服务缺失）矩阵通过；现有套件全通过。
- 真机（软件测试执行）：按 TD-MOB-001 §4.4 `APP-CI` 与 §6 用例使用 A-TEST；记录 A-TEST 安装身份、开关状态、每次注入的 `seq` 与日志；A-TEST 结论只标注 L1；完成后重装 A-FINAL 并记录身份。
- 不要求、也不允许把 A-TEST 的读数写成传感器判定、433/BLE 链路或物理刺激通过。

---

## 4. 设计决策（本版新增）

| ID | 决策 |
|---|---|
| D-41 | “取消当前报警”收敛为唯一入口 `AlarmSilencer`；停止按钮、守护停止 intent、Activity 触屏、倒计时到期都必须经过它；任一入口失败不得阻断守护状态切换 |
| D-42 | 触屏静音改在 `Activity.dispatchTouchEvent(ACTION_DOWN)` 观察后放行，不再依赖被子 View 消费后的 `onTouchEvent`；只静音与清 UI 报警态，不改变守护/参数/数据库 |
| D-43 | `VibrationPlayer.stopVibration` 必须在缓存引用为空时重新解析系统震动服务并 `cancel()`；播放器启停同步化，避免跨线程竞态与残留播放 |
| D-44 | 普通报警去重以 `(outcome, temp×10, hum×10)` 为 episode key；同 key 只副作用一次；`900 s` 降级为新 episode 的最小间隔，不再对同 key 定时复报 |
| D-45 | 守护关闭期间只记录 episode key，不消费副作用资格；显式启动/停止守护清除 episode key/alarmed（保留 `lastSideEffectAt` 以继续 floor），使新会话可按当前值报警一次；避免 `SW-GRD-02` 的“关闭期间评估导致开启后不报警” |
| D-46 | episode 状态持久化到 `MyPrefs` 新键（每设备一条，24 h 过期），不改既有键/数据库；进程重启后同 key 不重复 |
| D-47 | 紧急报警（>65 ℃）保持现状，不纳入普通 episode/floor；紧急去重与守护例外是产品/安全范围决定，未决前不改 |
| D-48 | `alarm_events` 逐次落库语义不变；副作用时间线与事件表分别统计，不用事件行数证明“响过”或“没响” |
| D-49 | D4/D6 只增加日志/审计，不预设根因、不改开关默认值/通知策略/BLE 重试；诊断证据不足时如实记“未定” |
| D-50 | 版本保持 `10 / 1.9`，修复版以新的源码提交 + APK SHA-256/大小/签名区分；不改变包名、签名方式、minSdk/targetSdk；正式 release 签名不在本轮自动增加 |
| D-51 | 本轮不改 BLE 帧布局/AES/GATT UUID/`0xA1` 分块/`gateway_ble_addr`/`mac_addr`/topic/`time:temps:humis`/`/upload_data`/SQLite v3/告警阈值与文案；A-1/A-2 只改副作用与状态 |
| D-52 | iOS 原生实现由 iOS 责任角色在同一仓库完成；Android 侧保持协议与字段不变，不以 Android 结论替代 iOS 真机验证 |
| D-53 | `APP-CI` 由 Android 实现，只存在于独立 `atest` 构建类型与 `src/atest` 源集；`A-FINAL` 不包含导出测试组件、测试 action 或 `atest` 包；取消该交付需明确范围决定，不由测试自行降级 |
| D-54 | 受控读数注入点在 BLE 解码/守卫之后，复用 `processTemperatureHumidityData`；不伪造帧、不改 `GatewayReadState`、不证明 BLE/433/传感器判定，结论层级固定 L1 |
| D-55 | 注入读数跳过云端上传（内部参数默认 `false`，仅 `atest` 传 `true`），避免测试值写入既有服务；本地库/UI/报警路径仍与生产一致 |
| D-56 | 注入默认关闭：每次进程启动后必须先 `ATEST_ENABLE`；校验 devId 格式、值范围、时间窗、绑定与服务在线，非法输入全部拒绝并记原因 |
| D-57 | 既有 N-1/N-2/N-3 与 AA-005 结论不因本版重写；A-TEST 与 A-FINAL 身份分开记录，结论不跨字节移交 |
| D-58 | 停止守护只取消**当前**铃震；紧急 >65 ℃ 仍在下一次读数再次提醒（现状安全行为），A-1/A-2 不改该语义；是否改变属产品/安全决定 |

沿用决策：D-01…D-40（BLE 布局、纯逻辑可测、不重算门控、上传分类、容量/完整性、文案与观测语义等）不变。

---

## 5. 兼容面（不得改动）

BLE 记录布局/字节序/符号、AES/ECB 与密钥、GATT UUID、`0xA1` 头与分块、`gateway_ble_addr`/`mac_addr` 语义、topic 与 `time:temps:humis`、`/upload_data` 字段与单位、SQLite v3 表结构与 `(dev_id,time)` 键、`alarm_events` 类型/文案、告警阈值/开关/紧急规则、180 s 节拍、守护时长与 `measure_state` 语义、报告统计/存储键、通知渠道名 `alarm_channel` 与前台服务渠道。仅新增取消入口、episode 状态、诊断日志、新的 `MyPrefs` 键与独立 `atest` 构建类型。

构建面新增：`atest` buildType + `app/src/atest/` 源集；`defaultConfig.buildConfigField("boolean","ATEST_INGEST","false")` 与 `buildFeatures.buildConfig=true`；`processTemperatureHumidityData` 新增带默认值的 `skipCloudUpload: Boolean = false`（既有调用点语义不变）。交付包仍为 `assembleDebug`/正式构建，不得以 A-TEST 代替。

---

## 6. 验证策略

### 6.1 宿主机（实现阶段必须给出）

| 目标 | 断言 |
|---|---|
| A-1 | 静态：所有停止入口调用 `AlarmSilencer`；`dispatchTouchEvent` 返回 `super`；`stopVibration` 不依赖非空缓存；无新增编译告警 |
| A-2 | `AlarmEpisodeTracker` 全矩阵：同值/变值/类型变化/NONE/NOT_CONFIGURED/guard off/floor 899999/900000/900001/持久化往返回损坏串/过期/量化边界/非有限值/重复调用；无 Android import |
| A-3 | 静态：四条开关写入路径均有审计；通知禁用/缺失渠道/异常均有日志；BLE 汇总不改变重试/超时/门控 |
| A-4 | `atest` 可构建；`assembleDebug` 产物无 `atest` 包/接收器/action；生产调用点 `skipCloudUpload` 均为默认 `false`；输入校验矩阵（未启用/未绑定/服务未运行/格式/范围/时间）通过 |
| 回归 | 现有宿主机套件全部通过；`clean assembleDebug` 成功；APK/版本/签名身份记录；既有 AA-005/AA-006 用例不回归 |

### 6.2 真机（软件测试执行，使用本轮 APK）

1. **身份**：记录源码提交、APK SHA-256/大小/`versionCode`/`versionName`/签名；安装后回读设备 `base.apk` 摘要一致；不复用 `80232c50…`（AB-003）或 `43906509…`（AB-004，不含本轮四项）作为修复版；A-TEST 与 A-FINAL 分别记录。
2. **D1/D3（SW-STP-01/02）**：报警进行中分别点「停止」与卡片下方空白、标题栏空白、内容顶部窄条；点击后 +0/1/2/5/30 s 记录 `dumpsys vibrator/audio`、UI dump、`measure_state`；确认停止按钮关闭守护、空白点击不关闭守护；卡片点击/底部导航回归。
3. **D2（SW-REP-01）**：同一真实缓存值持续 ≥20 min（≥6 个 180 s 周期、覆盖 ≥900 s）；首次报警后空白静音、守护保持；确认无第二次震动/铃声/通知；`alarm_events` 单独统计。
4. **D2 新事件（SW-GRD-02）**：守护关闭期间出现新值（优先固件注入 `THR_NEW`；无固件注入时用 A-TEST `TEST_FEED_READING` 注入 `y≠x`，证据层标 L1），重启守护后确认报警；两路径均不可用时记 `NOT EXECUTED`，不得用同一旧缓存值替代。
5. **M06 下降/紧急**：使用 A-TEST 按 §A-4 构造基准+当前读数（示例：基准 `now−360 s` 高值、当前低值）与 >65 ℃ 值；A-TEST 结论只证明 App 判定/副作用，不写成传感器/433/BLE 通过；未注入时相关子项保持 `NOT EXECUTED`。
6. **D2 重启（SW-REP-03）**：报警结束后 `force-stop` 并重启 App，守护保持，记录同值是否再报警；本设计预期同值不再报警（持久化），若未达成交实现复核。
7. **D4**：稳定窗口内不执行保存动作，连续 logcat + prefs 前后快照；有/无 `PrefsAudit` 写入行分别记录，根因未定就写未定。
8. **D6**：报警时保存 `NotificationAudit`、`dumpsys notification`、渠道/权限状态；区分 App 未投递与 ROM 过滤；BLE 每周期 `BleCycleSummary` 汇总，不单判产品失败。
9. **回归**：首页/设定/我的/报告/详情/传感器列表/网关对话框、冷启动、守护启停、现有 AA-006 N-1/N-2/N-3 路径、BLE 扫描/连接/读取终态与占位/截断拒绝路径；无 FATAL/ANR。
10. **完整链路**：传感器新 433 事件→网关→App 同一事件、下降/紧急/正常不误报、平台写入/回读等仍需固件注入构建/外部条件；未取得时保持 `NOT EXECUTED`，不得用旧缓存值、A-TEST 或宿主机测试替代。

### 6.3 不在本设计验证范围

真实升温/超温、真实下降、真实 >65 ℃、光强双态、功耗、真实多设备/9 台、API 31+、平台 `/upload_data` 持久化/回读/401、iOS、`docs/` 随包手册内容。均保持 `NOT EXECUTED` 或相应责任角色，不以模拟替代。

---

## 7. 未决与交接

| ID | 内容 | 归属/处置 |
|---|---|---|
| U-1 | 固件测试注入/强制上报构建（`NORM/THR/THR_NEW/DROP_BASE/DROP_CUR/EMG/EMG_NEW` + `TINJ`，默认关闭、发布排除） | 固件实现；当前缺失，阻塞“传感器真实判定→433→网关”完整链路；A-4 只能在 L1 层替代 App 输入，不能替代此链路 |
| U-2 | 修复版真机复测 D1/D2/D3/M06 与受影响回归 | 软件测试；需新 APK + 稳定手机窗口；本设计不执行 |
| U-3 | D4 根因（App 写 prefs / 系统/ROM / 输入异常） | A-3 诊断后定性；未定前不改业务行为 |
| U-4 | D6-b App 未投递 vs MIUI 过滤 | A-3 诊断 + 稳定/标准 Android 对照；未定前不改通知策略 |
| U-5 | D6-a BLE 成功率与 `status=133` 成分 | 稳定性观察；不单独判产品失败，不改变重试策略 |
| U-6 | 紧急 >65 ℃ 是否去重/停止守护后是否静默 | 产品/安全范围决定；未决前保持现状 |
| U-7 | 网关旧缓存长期有效（D5）与 App 陈旧判定 | 产品/跨组件评估；本轮不改网关，A-2 只按同值去重 |
| U-8 | API 31+、多设备/9 台、双手机并发、平台写入/回读/401 | 外部条件/后续阶段；保持 NOT EXECUTED |
| U-9 | 产品级验收与阶段交付门禁 | 验收范围所有者；本设计不关闭 |
| U-10 | iOS 原生实现、Mac/签名/iPhone 真机验证 | iOS 责任角色；不在本文件范围 |
| U-11 | `docs/` 随包手册与 Android 说明书同步 | 技术文档角色；本轮不改随包手册 |
| U-12 | A-TEST 的安装/卸载、测试数据恢复与 A-FINAL 回装 | 软件测试按 TD-MOB-001 §8 执行；需操作者确认数据可丢时才能卸载；本设计不执行 |

---

## 8. 自检

- [x] 复核既有 AA-006 N-1/N-2/N-3 与 AA-005 交付状态，未重复设计已通过项，未把限定范围通过写成产品通过
- [x] 逐项核对当前 Project Goal 与 M01–M10，只把有实测证据的 D1/D2/D3 定义为修复增量，D4/D6 定义为诊断
- [x] 每项增量有独立文件/接口/状态/预期行为、正常与异常目标、设备条件和验证分工
- [x] D1/D3 覆盖停止按钮、守护停止、触屏空白、倒计时到期；D2 明确同值/变值/清除/守护开关/进程重启/紧急边界；D4/D6 不预设根因
- [x] 未改 BLE 协议/表结构/上传契约/阈值文案/版本/签名；仅新增 `MyPrefs` 新键、日志与独立 `atest` 构建类型
- [x] A-4 只存在于 `atest` 源集/构建类型，交付包无导出测试组件；注入复用生产处理链、跳过云端上传、默认关闭、结论限 L1
- [x] 未操作设备、未构建、未安装、未运行；真实链路/物理刺激/平台/iOS 未执行项保留并标明责任
- [x] 紧急安全规则、网关缓存判定、产品验收门禁保持未决，不擅自改写
- [x] 未修改其他角色工件；`docs/` 交技术文档，固件注入交固件实现

任务清单见 `artifacts/android_tasks.yaml`（4 项：A-1 停止/静音、A-2 episode 去重、A-3 D4/D6 诊断、A-4 测试专用受控读数入口）。

---

## 9. 本版复核实证（2026-12-01，只读）

### 9.1 仓库与构建事实

| 检查 | 命令/对象 | 结果 |
|---|---|---|
| HEAD / 工作区 | `git rev-parse HEAD`、`git status --short` | `4bb4a9eb877b4a3e42bcb8a2b441d8efc431d79f`；复核开始时干净（写入本版产物前） |
| Android 子树 | `git rev-parse HEAD:dengbei_care` | `7caa53518f75d8ca8823e1909f37903090654c91`（与 rev 6.0 记录一致） |
| 产品源码变更 | `git diff a12d12b..HEAD -- dengbei_care/app/src/main`、`-- app/build.gradle.kts` | 均无差异（既有 N-1/N-2/N-3 结论仍指向同一逻辑） |
| 候选 APK | `sha256sum dengbei_care/app/build/outputs/apk/debug/app-debug.apk` | `4390650919448b6a7ba4b5b546b69ecc582fc40fd06f87445a433499bdc9b689`，10,370,984 B（AB-004） |
| 三项实现文件 | 目录枚举 `telemetry/`、根包、`diag/`、`app/src/atest/` | 无 `AlarmEpisodeTracker.kt`、无 `AlarmSilencer.kt`、无 `diag/`、无 `atest` 源集 |
| 构建类型 | `app/build.gradle.kts` | 仅默认 `debug`/`release`，无 `atest`；无 `buildConfigField` |

### 9.2 设计依据的代码状态路径（逐项核对）

| 设计断言 | 实际位置/事实 |
|---|---|
| 停止按钮不取消铃震 | `ui/home/HomeFragment.kt` 的 `toggleButton()`（约 163–210 行）仅发 `START_STOP_GUARD` 并写 `measure_state`；`startCountDown` 的 `onFinish`（约 241–243 行）调用 `buttonToggle.callOnClick()` |
| 触屏静音仅未消费触摸 | `BaseActivity.kt` 仅覆写 `onTouchEvent`，调 `RingtonePlayer.stopAlarm()`、`VibrationPlayer.stopVibration(this)`、`clearAllDeviceAlarms()` |
| 震动停止依赖缓存引用 | `VibrationPlayer.stopVibration` 只对 `vibrator?.cancel()`，无重新解析 |
| 铃声启停无同步 | `RingtonePlayer` 的 `mediaPlayer` 无 `@Synchronized`，`stopAlarm` 直接 stop/release/置空 |
| 普通报警按 900 s 时间节流 | `MqtttService.processTemperatureHumidityData` 约 1212–1230 行：`startData==1` 且 `now - history.lastAlarmTime > 900*1000` 时振动/铃声/通知；`DeviceHistory.lastAlarmTime` 仅内存（约 144–149 行） |
| 紧急不受节流/开关/守护门控 | 约 1135–1147 行：`EMERGENCY` 在守护判断前每读触发，不更新 `lastAlarmTime` |
| 通知不可用静默返回 | `sendAlarmNotification`（约 1461 行起）无审计 |
| 四条开关写入路径 | `MainActivity.setupDefaultPreferences`（约 139–157 行）、`ui/dashboard/DashboardFragment.saveCurrentValues`（全局约 229–247 行、单设备约 258–261 行）、`DeviceParamsBook.initFromGlobalIfAbsent`（约 75 行起） |
| 注入点可用 | `MqtttService.processTemperatureHumidityData(devId, temperature, humidity, timeOverride)` 为公开方法；BLE 路径约 996–998 行在解码/分类后调用 |

### 9.3 本版未验证（不得写成通过）

- 未连接手机/网关、未安装、未构建、未运行任何用例；设备身份、权限、通知渠道、真实报警行为引用 `artifacts/test_environment_plan_mobile.md` 的 2026-12-01 记录，不是本设计实测。
- AB-004 仅证明“该提交可构建出该字节”，不证明 A-1/A-2/A-3/A-4 已实现。
- 真实 RF/传感器判定、下降/紧急物理边界、光强双态、功耗、平台写入/回读、iOS 均未在本版涉及。
