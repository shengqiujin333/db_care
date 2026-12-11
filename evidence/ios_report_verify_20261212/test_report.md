# iOS 早起报告与后台任务 独立验证报告（dengbei14/ios/report-background/v1）

- 结论：**TEST_FAIL**（未满足 AC3 手动生成进度/禁用、AC7 交付宿主测试覆盖；其余可执行项已验证，后台实际触发未发生，按 NOT TRIGGERED 记录）。
- 被测实现：Git `1e5e4b7`（`[role:ios_engineer] Update project work`），`artifacts/ios_implementation.md` 的早起报告与后台任务增量。
- 验证角色：software_tester / software_verification（独立 SPM 用例、独立 XCUITest、真机执行、只读静态核对）。
- 验证日期：2026-12-12 04:10–05:00（Mac/设备本地时间，Asia/Shanghai）。
- 证据目录：`evidence/ios_report_verify_20261212/`。
- 产品源码未修改；本目录仅含测试脚本、测试夹具、证据与报告。

---

## 1. 被测对象与环境

| 项 | 值 |
|---|---|
| 源提交 | `1e5e4b7`，工作区只新增本证据目录/清单 |
| Mac | `mac@192.168.0.100`（macOS 15.5 / Xcode 16.4）；口令未写入证据 |
| iPhone | iPhone 13，iOS 17.6.1，devicectl `9933C55E-D770-55AD-8866-A02EFA325B3F`，XCTest 目标 `00008110-001179523E53801E` |
| App | `com.jinyuni.aishouhu` 1.9 (10)，Team `M72X5MLWSN`，Apple Development 签名 |
| 测试数据 | SQLite v3 + prefs 夹具：设备 `a1`/`a2`/`床头`；昨日（2026-12-11）`床头` 48 条、`a2` 10 条、`a1` 0 条；9 条报警（1 紧急 + 3 下降 + 5 超限） |
| 后台观察 | `report_time=04:45`，2026-12-12 04:40:38 将 App 退到后台且不再回前台；屏幕停留在主屏（未锁屏），设备充电中，5G |

**测试工具**（均不进入 App 构建）：

- `uitest_harness_tester/`：独立 XCUITest 工程，仅通过 UI 操作 App，不修改产品源码。
- `independent_tests/`：独立 SPM 包，仅路径依赖交付的 `AiShouHuCore`。
- Mac 侧运行脚本位于仓库外临时目录，用于上传夹具/用例、执行 `swift test`/`xcodebuild test`、导出附件和采集 OSLog。
- 原始 XCTest 屏幕录像（`.mp4`）与重复的二进制层级附件未入库；保留截图、文本层级、`manifest.json`、运行日志与汇总值。通知中心截图中的无关个人通知已裁除/清洗，证据中不含真实个人手机号、账号、余额等个人信息（测试代码中的 `13000000000` 为合成占位号码）。

## 2. 结论与失败项

| 严重度 | 编号 | 失败项 | 证据 |
|---|---|---|---|
| 高 | **F1** | **AC7 交付的宿主测试未覆盖多设备与正向“超限≥5”阈值**。`UIParityRulesTests` 仅有 3 个报告文本用例，全部为单设备；`threshold` 只测 1 次并断言“无超限建议”，没有 ≥5 的正向断言，也没有多设备排序/逐设备无样本混合场景。虽然独立包 12/12 与真机文本均通过，但不满足“宿主测试覆盖 空设备/无样本/单设备/多设备/建议阈值/跨天窗口/文本”的交付要求。 | `ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/UIParityRulesTests.swift:41-90`、`logs/mac_core_swift_test.log` |
| 中 | **F2** | **AC3 手动生成无可见进度、按钮未实际禁用**。真机记录 `entry_progress_visible=false`、`entry_disabled_after_tap=false`、`page_progress_label_seen=false`、`page_progress_button_disabled=false`。源码把生成后的数据库统计同步放在主队列执行（`DispatchQueue.main.async` 内同步调用 `generateAndCacheDailyReport`），主线程在完成前无法渲染“生成中…”或禁用态；完成后同一轮立即恢复。 | `screenshots/testReportManualGenerationFullText/summary_values.txt`、`logs/device_testReportManualGenerationFullText.log:609-624`、`ios/AiShouHu/Platform/Report/ReportCoordinator.swift:197-219`、`ios/AiShouHu/Features/Profile/ReportView.swift:53-56,72-85` |
| 低 | **F3** | **报告入口先自动生成再打开报告页**，正常导航时看不到“缓存/空态”（有设备时入口直接触发生成）；报告页还把标题渲染两次（页面标题 + 报告正文首行）。不影响文本数据正确性，但偏离“报告页显示缓存/空态”的交互预期。 | `screenshots/testReportManualGenerationFullText/summary_values.txt`、`screenshots/testReportManualGenerationFullText/hierarchy_report_manual_full_text.txt:23-25`、`ios/AiShouHu/Features/Profile/ProfileView.swift:120-127`、`ios/AiShouHu/Features/Profile/ReportView.swift:38,46` |

## 3. 验收项逐条结果

| 验收项 | 结果 | 说明与证据 |
|---|---|---|
| 1. 昨日 00:00–今日 00:00 本地窗口，按设备独立；零样本无 `DailyStats`；跨日/月末/时区正确 | **PASS** | 窗口由 `Calendar` 的 `startOfDay` + `date(byAdding:.day,-1)` 生成，SQL 使用设备过滤与 `BETWEEN` 闭区间；生成路径只读统计，不写 `DailyStats`，零样本不伪造统计行；真机 `a1` 无数据、`a2` 10 条、`床头` 48 条独立统计，无“采样 0 条”。宿主 `ReportWindowTests` 7 项覆盖上海跨月、闰日/跨年、DST 23h、UTC 与上海日键、解析、下次时间、补做；独立包覆盖 DST 25h/UTC。 | `ios/AiShouHu/Platform/Storage/LocalDataStore.swift:172-199`、`ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/ReportWindowTests.swift`、`logs/mac_core_swift_test.log`、`logs/mac_independent_report_tests.log`、`screenshots/testReportManualGenerationFullText/summary_values.txt` |
| 2. 报告文本逐项符合设计；无设备跳过并保持空态；直接生成器输出“暂无设备数据。” | **PASS** | 真机精确文本：标题、`昨日(2026-12-11)共上报 58 条数据（按条件上报，条数非等间隔），触发 9 次报警。`；`a1` 昨日无上报；`a2` 10 条温湿度；`床头` 48 条 + 9 次报警；4 条建议（紧急 1、下降 3、超限 5、样本 10<24），无“建议:”空段。无设备时定时/手动生成返回空消息并保留空态；宿主 `testReportNoDevices` 验证直接调用生成器含“暂无设备数据。”。 | `screenshots/testReportManualGenerationFullText/hierarchy_report_manual_full_text.txt:25-50`、`screenshots/testReportNoDevicesKeepsEmptyState/summary_values.txt`、`screenshots/testReportNoSamplesSkipsNotification/hierarchy_report_no_samples.txt`、`ios/Packages/AiShouHuCore/Sources/AiShouHuCore/UI/UIParityRules.swift:110-135` |
| 3. 缓存键与 Android 同名；报告页显示缓存/时间/空态；手动生成有进度、按钮禁用/恢复、重复点击不并行 | **FAIL（F2/F3）** | 键名同名：`last_report_text`/`last_report_time`（Android `DailyReportWorker.kt:22-23`，iOS `ReportModels.swift:42-43`）；页面显示缓存与生成时间，空态“暂无报告”可达；重复点击由 `generationInFlight`/`generating` 守卫，未观察到并行。但真机未观察到入口或页面的进度与禁用态；入口先生成再打开，正常路径看不到空态；标题重复。 | 同 F2/F3；`screenshots/testReportManualGenerationFullText/summary_values.txt`、`logs/device_testReportManualGenerationFullText.log:609-624` |
| 4. 读取 `report_time`（默认 07:00）；注册 BG 标识；启动/前台补做；仅在成功后发通知；不保证准点；未运行不伪造“已生成” | **PASS（调度与前台补做）／后台实际触发另见 AC8** | `report_time` 默认 07:00，缺失/非法回退 07:00；Info.plist 注册 `.report.refresh`/`.report.processing`；前台补做真机生成于 04:21:48，通知标题“爱守护 - 早起报告”、正文为摘要、点击打开报告页；无设备任务直接跳过，未运行时不写缓存/日键，不伪造“已生成”。 | `ios/AiShouHu/Resources/Info.plist:47-59`、`ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Storage/ParamsBook.swift:40,58,75`、`screenshots/testReportAutoCatchUpNotificationAuthorized/RB4_report_notification_center.png`、`summary_values.txt`、`logs/device_testReportAutoCatchUpNotificationAuthorized.log:624-631`、`logs/prefs_after_bg_wait_15m.json` |
| 5. 通知拒绝时报告仍生成/可查看；不投递且记录状态；不崩溃；无设备/无样本不发空通知 | **PASS** | 关闭通知后报告仍生成于 04:29:13 并完整可见，无报告通知、无崩溃；OSLog 记录 `report notification skipped: authorization=1`。无样本时 0 条缓存、各设备“昨日无上报”、无建议、无通知；无设备不生成。 | `screenshots/testReportNotificationDeniedStillGenerates/summary_values.txt`、`screenshots/testReportNotificationDeniedStillGenerates/hierarchy_report_notification_denied.txt:25-50`、`logs/oslog_notification_denied.txt:5`、`screenshots/testReportNoSamplesSkipsNotification/summary_values.txt` |
| 6. BG 注册/取消/重配有界；调用 `setTaskCompleted`；异常有记录不挂起；前后台不重复生成同日报告 | **PASS（静态 + 调度日志）** | 注册幂等；每次调度先 `cancel` 两个标识再 `submit`，失败 `catch` 并记录；`handle(task:)` 的 `finish` 只调用一次 `setTaskCompleted`，过期回调 `finish(false)`，无设备 `finish(true)`，生成完成按成功与否结束；前台/后台日志均为“cancel+重提”，无注册/提交失败；真机前台/后台切换后同日报告缓存时间不变。 | `ios/AiShouHu/Platform/Report/ReportCoordinator.swift:78-166`、`logs/oslog_notification_denied.txt:4-9`、`logs/oslog_bg_observation.txt:3-11`、`screenshots/testReportManualGenerationFullText/summary_values.txt`（`foreground_same_day_regenerated=false`）、`screenshots/testReportAutoCatchUpNotificationAuthorized/summary_values.txt`（同） |
| 7. 宿主测试覆盖空设备/无样本/单设备/多设备/建议阈值/跨天窗口/文本；`swift test` 通过 | **FAIL（F1）** | 交付宿主套件 241 tests / 0 failures；独立包 12/12 通过。但交付的 `UIParityRulesTests` 只有 3 个报告文本用例且全为单设备，缺少多设备与正向超限≥5 断言；跨天窗口由 `ReportWindowTests` 覆盖。 | `logs/mac_core_swift_test.log`、`logs/mac_independent_report_tests.log`、`UIParityRulesTests.swift:41-90` |
| 8. 真机记录手动生成、通知授权/拒绝、后台/锁屏实际触发；未触发记录实际时间与系统状态，不写成通过 | **已执行并记录；后台实际触发 NOT TRIGGERED** | 手动生成、通知允许/拒绝均已真机执行并留证（上文）。后台：`report_time=04:45`，04:40:38 退后台、未回前台；04:47:59 与 04:59:24 两次读取 prefs，`last_report_text`/`last_report_time`/`last_report_generated_day` 均不存在，OSLog（截至 04:59:43）无后台任务生成记录。记录为 **NOT TRIGGERED（观察截止 2026-12-12 04:59:24；退后台时主屏、未锁屏、充电中、5G，观察期间未回前台）**，不作为通过。 | `logs/prefs_after_bg_wait.json`、`logs/prefs_after_bg_wait_15m.json`、`logs/oslog_bg_observation.txt`、`logs/oslog_bg_observation_15m.txt`、`screenshots/testReportBackgroundTaskObservation/BG2_after_background.png`、`summary_values.txt` |

## 4. 宿主测试结果

| 套件 | 结果 | 日志 |
|---|---|---|
| 交付 `AiShouHuCore` 宿主套件（clean 后） | **241 tests / 0 failures**，`SWIFT_TEST_EXIT=0` | `logs/mac_core_swift_test.log` |
| 独立验证包 `IndependentReportChecksTests` | **12 tests / 0 failures**，`INDEPENDENT_TEST_EXIT=0` | `logs/mac_independent_report_tests.log` |

独立包覆盖（12 项）：空设备精确文本；多设备精确文本（58 条 / 9 报警 / 4 建议）；紧急 1 / 下降 3 / 超限 5 / 样本 23<24 的阈值边界；不伪造统计；上海跨月；纽约 DST 23h/25h；闰日；UTC 与上海日键；补做；跨月下次时间；时间解析。独立包用于补强验证，**不能替代交付宿主测试的 AC7 覆盖要求**。

## 5. 真机测试结果

| 用例 | 实际观察 | 证据 |
|---|---|---|
| 手动生成全文（`testReportManualGenerationFullText`） | 入口“查看今日报告”点击后生成；首次 04:16:34，重新生成 04:16:41；精确全文、4 条建议、无 0 条采样；重新生成按钮恢复；前后台切换不重复生成 | `logs/device_testReportManualGenerationFullText.log:609-624`、`screenshots/testReportManualGenerationFullText/` |
| 前台补做 + 通知允许（`testReportAutoCatchUpNotificationAuthorized`） | `report_time=00:00`，启动/前台补做于 04:21:48；通知中心出现标题/摘要；点击进入报告页并显示缓存，未手动重生成；前后台不重复生成 | `logs/device_testReportAutoCatchUpNotificationAuthorized.log:624-631`、`screenshots/testReportAutoCatchUpNotificationAuthorized/` |
| 通知拒绝（`testReportNotificationDeniedStillGenerates`） | 通知关闭（开关 0）后报告仍生成于 04:29:13、完整可查看；无报告通知、无崩溃；OSLog `authorization=1` | `logs/device_testReportNotificationDeniedStillGenerates.log:659-664`、`logs/oslog_notification_denied.txt`、`screenshots/testReportNotificationDeniedStillGenerates/` |
| 无样本（`testReportNoSamplesSkipsNotification`） | 0 条缓存、三设备均“昨日无上报”、无“建议:”、无通知；生成时间 04:36:04 | `logs/device_testReportNoSamplesSkipsNotification.log:645-650`、`screenshots/testReportNoSamplesSkipsNotification/` |
| 无设备（`testReportNoDevicesKeepsEmptyState`） | 报告页“暂无报告”；手动生成提示“暂无设备数据。”；未创建假报告 | `logs/device_testReportNoDevicesKeepsEmptyState.log:538-542`、`screenshots/testReportNoDevicesKeepsEmptyState/` |
| 通知开关（`testDisableNotificationsInSettings` / `testEnableNotificationsInSettings`） | Settings 中通知开关 1 → 0 → 1 均可操作 | `logs/device_testDisableNotificationsInSettings.log:268-270`、`logs/device_testEnableNotificationsInSettings.log:279-281` |
| 后台调度观察（`testReportBackgroundTaskObservation`） | 04:40:38 退后台；OSLog 记录 `scheduled report refresh earliest=1797021900`（=2026-12-12 04:45:00 CST）；未回前台 | `logs/device_testReportBackgroundTaskObservation.log:513-518`、`screenshots/testReportBackgroundTaskObservation/` |

## 6. 后台实际触发（NOT TRIGGERED）

- 排队时间：**2026-12-12 04:45:00**（`report_time=04:45`，OSLog epoch `1797021900`）。
- 退后台：**04:40:38**；退后台时系统状态（BG2 截图）：主屏、未锁屏、充电中、5G；观察期间未重新激活 App。
- 第一次检查：**04:47:59**，prefs 无 `last_report_text` / `last_report_time` / `last_report_generated_day`。
- 延长观察至 **04:59:24**，第二次检查仍无缓存/日键；OSLog（采集截至 04:59:43）无 `report background task` 生成或 `report generated` 记录。
- 结论：**NOT TRIGGERED（观察窗口内，距排队时间约 14 分 24 秒）**。按验收要求记录实际时间与系统状态，不写成通过；这不证明实现错误，只说明系统未在观察窗口内运行 BGTask。

## 7. 明确未执行（NOT EXECUTED，保留在最终报告）

| 项 | 原因 | 状态 |
|---|---|---|
| `IOS-MQTT-01` 真实 MQTT TLS/CONNACK/发布订阅/`/a/s0` | 人工确认的延期范围；无业务凭据/不新增鉴权头 | **NOT EXECUTED**，不计 PASS |
| `IOS-UPL-01` 真实上传链路 | 同上 | **NOT EXECUTED**，不计 PASS |

## 8. 限制与说明

- 后台触发由 iOS 系统决定，不承诺 07:00 准点；本轮只观察到未触发，不能据此推断实现缺陷。
- 未对真实生产数据库/服务做任何变更；未直连数据库服务；所有数据来自 App 容器内的测试夹具。
- 报告文本统计来自 SQLite 夹具（昨日 58 条样本/9 条报警），不是真实传感器读数。
- 安全：证据/日志中未写入 Mac 口令、MQTT 业务凭据、CA 私钥、AES 密钥、真实个人手机号；通知中心无关个人通知已移除。
- 测试工具未修改产品源码；`1e5e4b7` 工作区除本证据目录/清单外无产品变更。

## 9. 复现入口

- 真机用例：`evidence/ios_report_verify_20261212/uitest_harness_tester/TesterUITests/TesterShellUITests.swift`。
- 独立用例：`evidence/ios_report_verify_20261212/independent_tests/Tests/IndependentReportChecksTests/IndependentReportChecksTests.swift`。
- 原始执行日志：`logs/device_*.log`；Mac 宿主日志：`logs/mac_*.log`；OSLog：`logs/oslog_*.txt`。
