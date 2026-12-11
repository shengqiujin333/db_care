# iOS 早起报告与后台任务（`dengbei14/ios/report-background/v1`）实现证据

日期：2026-12-13（Mac/设备本地时间）
角色：iOS 工程（实现侧自检；不替代软件测试的独立验收）

## 1. 范围与实现

- **统计窗口**（Core `ReportScheduleRules`）：昨日 00:00:00 至今日 00:00:00（本地 `Calendar`），
  `startOfDay` + `date(byAdding: -1 day)`，不使用固定 `now-86400`，覆盖跨日/月末/闰日/DST/时区。
- **报告文本**（Core `DailyReportGenerator`）：标题、摘要（上报条数/报警次数/按条件上报非等间隔）、
  每设备段落（无样本“昨日无上报”，否则采样/温度最低最高平均/湿度最低最高平均/报警次数）、
  建议阈值（紧急≥1、下降≥3、超限≥5、样本<24）；无设备输出“暂无设备数据。”。
- **缓存**：沿用 `last_report_text` / `last_report_time`；新增内部 `last_report_generated_day` 用于同日去重。
- **ReportCoordinator**：
  - 读取 `report_time`（默认 07:00），计算下一次时刻；`BGTaskScheduler` 注册
    `...report.refresh` 与 `...report.processing`，两者都提交 `BGAppRefreshTaskRequest` /
    `BGProcessingTaskRequest`（不要求外接电源/网络）；提交前 cancel 旧请求，失败只记录。
  - App 启动/回前台补做：未生成今日且已过 report_time 时生成；已生成则跳过。
  - 后台任务：无设备直接 `setTaskCompleted(true)` 跳过；生成成功/已生成今日 → `true`，
    失败/过期 → `false`；`expirationHandler` 显式完成，不挂起系统任务。
  - 生成后写缓存并标记当日；自动路径发本地通知（标题“爱守护 - 早起报告”，正文摘要）；
    无设备或无样本不发送空通知；通知权限拒绝只记录，不影响生成/查看。
  - 通知点击：`userInfo["report"]="1"` → AppState 切到“我的”并打开报告页；报警通知处理不受影响。
- **AppDelegate**：`didFinishLaunching` 中注册 BGTask；进入后台时提交下一次任务。
- **ReportView**：缓存/生成时间/空态/生成按钮禁用与恢复；手动生成走同一协调器（不并行、不发送自动通知）。

## 2. 宿主测试

Mac `swift test`：**241 tests / 0 failures**（新增 `ReportWindowTests` 7 项：上海时区跨月、闰日/跨年、
美国 DST 23 小时日、UTC/上海日键差异、HH:mm 解析/默认、下一次 07:00、补做条件）。
报告文本既有 `UIParityRulesTests` 覆盖无设备/无样本/单设备/建议阈值。

## 3. 构建与真机自检

- Debug 构建、`clean build` 均 `** BUILD SUCCEEDED **`；产物检查通过，Info.plist 含
  `com.jinyuni.aishouhu.report.refresh` / `com.jinyuni.aishouhu.report.processing` 与
  `bluetooth-central/audio/fetch/processing` 后台模式；产物含 ReportCoordinator/AppDelegate 符号。
- 模拟器：新增 `testReportManualGenerationSmoke` → **TEST SUCCEEDED**（`simulator_report_manual.log`）。
- 真机 iPhone 13：`testReportManualGenerationSmoke` → **TEST SUCCEEDED**（`device_report_manual.log`）；
  手工进入报告页、点击生成、页面保持、按钮恢复；有数据/无设备两种结果均不崩溃。
- 真机签名、安装、启动成功（`evidence/ios_ble_device_20261202/`）。

## 4. 未执行（不得写成通过）

| 项 | 状态 | 实际条件 |
|---|---|---|
| BGAppRefreshTask/BGProcessingTask 真机实际触发 | **NOT EXECUTED** | 系统调度不保证；本轮无 07:00 后台窗口，未使用调试器伪造触发 |
| 生成后的本地通知实际投递/点击打开报告页 | **NOT EXECUTED** | 需后台触发或自动路径；手动生成按设计不发通知 |
| 通知权限拒绝下自动生成 | **NOT EXECUTED** | 未构造后台自动生成窗口；代码在权限非 authorized 时只记录、不崩溃 |
| 锁屏/勿扰矩阵 | **NOT EXECUTED** | 需系统设置与后台触发窗口 |
| 真实昨日数据报告 | **NOT EXECUTED** | 当前设备/模拟器无受控历史数据；文本生成由宿主测试覆盖 |
| `IOS-MQTT-01`/`IOS-UPL-01` | **NOT EXECUTED (APPROVED_DEFERRED)** | 沿用人工批准延期 |

## 5. 已知边界

- 不承诺 07:00 准点或后台必达；任务未执行时不写“已生成”。
- 无设备跳过；有设备但 0 样本时仍生成/缓存报告（含“昨日无上报”），但不发送空通知。
- 报告仅由本地 SQLite 生成；不改服务端、协议、统计窗口或建议阈值。
- `last_report_time` 继续使用既有字符串格式（键名与 Android 相同），不改变读取方。
- BGTask 标识使用 `$(PRODUCT_BUNDLE_IDENTIFIER).report.refresh/.processing`，与 Info.plist 一致。
