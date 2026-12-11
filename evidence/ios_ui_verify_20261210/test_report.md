# iOS UI 交互对齐 独立验证报告（dengbei14/ios/ui-parity/v1）

- 结论：**TEST_PASS**。在修复提交 `324198b` 上重做此前失败的验收第 4 条（我的/账户），
  原缺陷 **F-UI-01**（同一 Form 行内「保存/扫码」「注册/扫码」共享整行点击区域）已消除；
  随后完成全部 13 个真机 UI 用例 + 1 个模拟器尺寸用例，14/14 通过。
- 被验实现：Git `324198b55f7ded49908aa1a098f8302956119348`（`[role:ios_engineer] Update project work`，2026-12-12 01:10:13 +0800）。
  相对上一轮失败版本 `903d184`，产品侧仅修复 `ProfileView`/`CodeScannerView`/`GatewaySettingsView` 的按钮点击隔离与扫码页关闭入口。
- 设计基线：`artifacts/ios_implementation.md`（「设定」「我的/账户」验收口径及 §32 修复记录）。
- 验证方式：真实 iPhone 13 上运行独立 XCUITest 测试包（仅测试工具，产品源码未被测试侧改动）；
  模拟器仅用于第 8 条的尺寸补充。
- 验证日期：2026-12-12（Mac 本地时间）。
- 证据目录：`evidence/ios_ui_verify_20261210/`（运行日志、签名构建日志、14 个用例目录的当前版本截图/层级，
  以及 `screenshots/before_fix_20261211/` 保留的修复前缺陷证据）。
- 人工确认延期（**NOT EXECUTED，不写成 PASS**）：`IOS-MQTT-01` 真实平台联测（真实 TLS/CONNACK、发布/订阅、`/a/s0` 状态帧）
  及其中 `IOS-UPL-01` 真实上传。本轮未执行、未以任何本地桩数据替代。

---

## 1. 被测对象与环境

| 项 | 值 |
|---|---|
| 源提交 | `324198b55f7ded49908aa1a098f8302956119348`；测试侧仅修改 `evidence/ios_alarm_verify_20261204/uitest_harness_tester` 下的 UI 用例与夹具，产品源码未改 |
| App | `AiShouHu`，Bundle `com.jinyuni.aishouhu`，版本 1.9，Build 10 |
| 构建 | 远程 Mac 上 Debug 签名构建（`generic/platform=iOS`），`BUILD SUCCEEDED`、`CODESIGN_EXIT=0`，耗时 36.2s；日志 `logs/device_signed_build_20261212.log` |
| Mac | `mac@192.168.0.100`（操作者既有授权；口令未写入仓库/证据/日志） |
| macOS / Xcode | macOS 15.5 (24F74) / Xcode 16.4 (16F6)，iPhoneOS SDK 18.5 |
| 真机 | iPhone 13，iOS 17.6.1，devicectl `9933C55E-D770-55AD-8866-A02EFA325B3F`，XCTest destination `00008110-001179523E53801E` |
| 签名 | Team `M72X5MLWSN`，Apple Development |
| 模拟器 | iPhone 16 Pro Max（440×956），UDID `5DA64AC7-3191-44F1-AECF-2D05A0C2FF00` |
| 测试数据 | 测试侧 `seed_ui_fixture.py` 种子化本地库/偏好（设备、网关、登录态、报告、报警、守护态）；不含真实账号口令 |
| 网络 | UI 用例不发起真实业务请求；资料页/登录上限用例明确记录 `network_call=false` |

## 2. 原失败项 F-UI-01 的修复后复验

### 2.1 修复内容

- `ios/AiShouHu/Features/Profile/ProfileView.swift:51-54,102-105`：保存/扫码、注册/扫码按钮增加
  `.buttonStyle(BorderlessButtonStyle())`，两按钮不再共享 Form 整行点击目标。
- `ios/AiShouHu/Features/Profile/CodeScannerView.swift`：扫码页改用导航栏尾部「关闭」按钮退出；
  `GatewaySettingsView.swift` 同步隔离「开始扫描/重新扫描」「停止」按钮。
- 修复前缺陷证据保留在 `screenshots/before_fix_20261211/`（构建 `903d184`），便于对照。

### 2.2 修复后真机复验结果（`testUIParityProfileCodeValidation`）

| 行为 | 本轮结果 |
|---|---|
| 网关编码 `12345` 后单击「保存」 | “请输入12个字符”可见，未打开扫码页；`defect_save_row_opens_scanner=false` |
| 未登录、输入 12 位编码后单击「扫码」 | 只打开扫码页；无“mac 设置失败，请先登录”副作用；`scan_row_scanner_only=true` |
| 关闭扫码页后单击「保存」 | “mac 设置失败，请先登录”可见，未打开扫码页；`save_row_prompt_visible=true` |
| 传感器空输入单击「注册」 | “请输入传感器编码和别称”可见，未打开扫码页；`defect_register_row_opens_scanner=false` |
| 其余编码/别称/重复校验 | 8 位 HEX、别称长度、注册成功、重复编码提示均通过 |
| 网络副作用 | `network_call=false` |

复验结论：三个缺陷标志均为 `false`，两个正向标志均为 `true`，用例 `exit=0` / `TEST SUCCEEDED`（592.3s）。

### 2.3 证据

| 证据 | 路径 | 说明 |
|---|---|---|
| PC1 截图 | `screenshots/testUIParityProfileCodeValidation/PC1_save_row_invalid_code.png` | 修复后：校验提示可见，无扫码页 |
| PC2 截图 | `.../PC2_scan_row_scanner_only.png` | 修复后：扫码仅打开扫码页，右上角「关闭」 |
| PC2b 截图 | `.../PC2b_save_row_not_logged_in.png` | 修复后：未登录保存提示可见，无扫码页 |
| PC3 截图 | `.../PC3_register_row_empty.png` | 修复后：注册校验可见，无扫码页 |
| 层级 | `.../hierarchy_pc1_save_row.txt`、`hierarchy_pc2_scan_row.txt`、`hierarchy_pc2b_save_row.txt`、`hierarchy_pc3_register_row.txt` | 对应状态的可访问性层级 |
| 汇总 | `.../summary_values.txt` | `scan_row_scanner_only=true`、`save_row_prompt_visible=true`、三个 defect 标志 `false` |
| 修复前对照 | `screenshots/before_fix_20261211/PC1..PC3` 与层级、`summary_values.txt` | 构建 `903d184`：校验/未登录提示与扫码页同时存在，三个 defect 标志为 `true` |
| 产品源码 | `ios/AiShouHu/Features/Profile/ProfileView.swift:51-54,102-105` | 修复点 |

## 3. 九条验收项逐条结果

| # | 验收项 | 结果 | 实测证据（真机，除注明外） |
|---|---|---|---|
| 1 | 首页：守护按钮文字/颜色/状态；可点击链路到设定或网关配置提示；卡片名称、四态芯片（未收到/正常/警告/紧急，无“离线”）、最新温湿度、≤30 点 sparkline、相对最近读取时间与“按条件上报”提示、当前报警文案；空态“去添加”；点卡片进详情 | **PASS** | `testUIParitySetupAndHome`：`gateway_read=最近读取`、`home_card=床头`、`chip_after_silence=正常`、`chip_alarm=警告`、`alarm_text=温湿度超限报警`、`banner=停止报警`、`detail_title=床头`、`reading_labels` 含“最近读取 02:10:54”与“按条件上报，可能长时间无数据”；`testUIParityEmptyAndUnconfigured`：`home_empty=还没有传感器 / 去添加`；`testUIParityNeverReceivedAndGateway`：`never_received_chip=true`、`never_received_values=--`。四态映射与不提供“离线”见 `BrandTheme.swift`；sparkline `limit: 30` 见 `SparklineView.swift`。紧急态本轮无可控场景，仅源码核对（`.alarm → "紧急"`），未观察到真机界面 |
| 2 | 设备详情：标题=名称/ID、返回；未收到显示 `--`；`>35.0 ℃` 红色 + “· 高温”，恰好 35.0 不强调；原始规则文案；双轴图左 -30..70 ℃ 红、右 0..100 %RH 青、35.0 ℃ 虚线参考、X 轴 HH:mm；起止 >24h 或非法提示且不查询；报警列表最近 24h 与空文案 | **PASS** | `testUIParityHighTemperatureStyling`：`exactly_35.0_high_temp=false`、`above_35.0_high_temp=true`、`chart_axes=-30/70 left, 0/50/100 right`、`red_temperature_style=visual_screenshot`；`testUIParityNeverReceivedAndGateway`：`detail_latest=--`、`detail_alarm_empty=最近 24 小时无报警`；`testUIParityDetailRangeValidation`：`range_before=12-11 02:08 ~ 12-12 02:08`、`range_after=12-11 01:08 ~ 12-12 02:08`、`range_error=时间范围必须在 24 小时以内`、`queried=false`、`chart_after_invalid=false`；`testUIParitySetupAndHome`：`detail_reading=19.6 | 36 | 19.6 | 36`、`detail_alarm_rows=温湿度超限报警 | 超限报警 · 12-11 03:00:00 | … · 12-11 14:00:00`。35.0 虚线参考线与 HH:mm 轴标签由截图目视核对；规则原文见 `DeviceDetailView.swift:147` |
| 3 | 设定：全局/每设备选择；字段/默认值/优先级；0..100 最多两位小数；精确非法文案；全局与独立保存提示不同；默认仅重置输入不落库；守护时长影响下一次守护 | **PASS** | `testUIParitySettings`：`defaults_checked=8`、`reset_checked=8`、`invalid_message=输入 0 到 100的整数或者一位小数.`、`two_decimals_accepted=1.23`、`global_save=已保存全局默认参数`、`device_save=已保存 [床头] 的独立参数`、`device_priority=6`、`global_priority=8`、`guardtime_effect=守护中 · 剩余 00:05:xx`；截图 `S1-S5` 与 4 份层级 |
| 4 | 我的/账户：登录状态；登录/注册互斥且禁用字段；12 位网关编码保存/扫码/未登录提示；传感器 8 位编码+别称注册/扫码/≤9；打开传感器列表；今日报告；网关/上传设置入口；注册/登录/登出/注销/重复登录/30 次上限/隐私政策可达；忘记密码与联系文案 | **PASS** | 修复后 `testUIParityProfileCodeValidation` 全通过：`gateway_invalid=请输入12个字符`、`gateway_not_logged_in=mac 设置失败，请先登录`、`gateway_local_saved=000000000001`、`gateway_cleared=已清除网关编码`、`sensor_empty=请输入传感器编码和别称`、`sensor_invalid_id=设备编码必须是 8 位十六进制（0-9、A-F）`、`sensor_invalid_name=别称需为中文 1-3 字，或英文/数字 1-8 位`、`sensor_added=添加传感器成功：test（01020310）`、`sensor_duplicate=该设备编码已存在`、`scan_row_scanner_only=true`、`save_row_prompt_visible=true`、`network_call=false`；账户侧 `testUIParityAccount`/`AccountLoggedIn`/`AccountLoginLimit`：互斥与禁用字段、手机号/密码/确认密码校验、重复登录、登出、未登录注销、30 次上限、隐私协议/服务条款、忘记密码与联系文案均通过。传感器容量提示属第 5 条用例 |
| 5 | 传感器列表：名称→ID 排序；单删；多选批量删除；删除清理参数；空态/计数；容量上限提示 | **PASS** | `testUIParitySensorListAndReport`：`count_initial=9`、`capacity_message=最多支持 9 台设备，请先删除一台再添加`、`after_batch_delete=7`、`after_single_delete=6`、`after_add=7`、`param_cleanup_checked_in_prefs=dev_01020301_*`；层级 `hierarchy_sensor_list_nine.txt` 观察到 a1..a9 后床头、计数“已保存 9 / 9 台”；空态见 `testUIParityEmptyAndUnconfigured`（`sensor_count=0`，截图 `E2`） |
| 6 | 网关与上传设置：有界扫描进度/超时/蓝牙关/权限拒绝/无候选/扩大搜索；候选展示；保存校验与清除；MQTT 各状态与上传状态/待发条数/最近结果/手动重试可见 | **PASS（UI 可见部分）；真实 MQTT/上传 NOT EXECUTED** | `testUIParityNeverReceivedAndGateway`：`mqtt_state=未配置`、`upload_section=true`（“待发条数”“最近结果”可见）、`gate=守护未启动`、`retry_button_absent=true`（无待发/失败条目时按钮不出现）；修复后保存网关编码时界面可见 `MQTT=断网`（未登录/未配置链路状态）；`testUIParityPermissionNotices`：`gateway_scan_bluetooth_off=蓝牙未开启：请打开系统蓝牙后重试`、`configure_link_present=true`；`testUIParityProfileCodeValidation`：保存校验与清除提示；网关身份/扫描页见 `G1`/`G2` 截图与层级。连接中/已联网/认证失败及真实手动重试需真实 MQTT/上传链路，属 `IOS-MQTT-01`/`IOS-UPL-01`，人工确认延期、未执行，不写入 PASS |
| 7 | 报告页：缓存报告/生成时间/空态/重新生成进度/按钮禁用与恢复；文案与设计一致 | **PASS** | `testUIParitySensorListAndReport`：`report_empty=暂无报告`、`report_title=爱守护 - 早起报告`、`generated_at=生成时间：2026-12-12 02:20:44`、`button_after_generate=重新生成`、`real_yesterday_data=48 samples / 2 alarms`；截图 `RP1-RP4`（含重启后缓存态）与 4 份层级；正文为“昨日(2026-12-11)共上报 48 条数据…触发 2 次报警”，床头“采样 48 条、报警 2 次”，其余设备“昨日无上报”；`testUIParityEmptyAndUnconfigured`：`report_no_devices=暂无设备数据。` |
| 8 | 深色模式与至少两种 iPhone 尺寸无截断/重叠；权限拒绝、蓝牙关、网关未配置、无设备、未收到、无报警均有可见状态；无伪造 0/占位数据 | **PASS** | 真机 iPhone 13 + 模拟器 iPhone 16 Pro Max 440×956：`testUIParitySimulatorSizeCoverage`：`horizontal_overflow=0`、首页链路/卡片/详情/设定/网关入口均可见；`testUIParityDarkModeScreenshots`：`pages=home/detail/settings/profile/gateway`、`dark_mode=system`、`restored=light`；空态见 `E1-E4`，未收到见 `H1`/`H2`（`--`），无报警见 `detail_alarm_empty`；无伪造 0 值 |
| 9 | 真机主导航、输入、扫码/手输、空态/数据态截图或录像；模拟器截图不能替代真机证据；不得改动 Android 布局/文案 | **PASS** | 第 1-8 条均以真机 iPhone 13 截图/层级为主证据（14 个当前版本用例目录 + 修复前对照目录）；扫码页在真机实际打开/关闭并截图（PC1/PC2/PC2b/PC3、G1）；模拟器仅用于第 8 条尺寸补充；Android 源码/布局未触碰（工作区见 §6） |

## 4. 延期与未执行项

| 项 | 状态 | 说明 |
|---|---|---|
| `IOS-MQTT-01` 真实平台联测 | **NOT EXECUTED（已人工确认延期）** | 真实 TLS/CONNACK、发布/订阅、1010 入站与 `/a/s0` 状态帧未执行 |
| `IOS-UPL-01` 真实上传 | **NOT EXECUTED（已人工确认延期）** | 真实上传服务未调用，未用本地桩结果替代 |
| MQTT 连接中/已联网/认证失败、真实“重试上传” | **NOT EXECUTED** | 依赖上述真实链路；本轮仅验证“未配置/断网”可见态与上传区块标签 |
| 真实账号注册/登录/短信验证码 | **NOT EXECUTED** | 无可控真实账号/验证码；已完成本地校验与状态转换路径 |
| 紧急报警芯片真机呈现 | 未观察到 | 本轮无紧急报警可控场景；四态映射以源码核对，未用伪造数据替代 |

以上未执行项不计入 PASS；本报告 TEST_PASS 仅覆盖已执行且通过的验收目标。

## 5. 执行轮次与测试工具调整

| 轮次 | 用例 | 结果 | 说明 |
|---|---|---|---|
| 构建 | 修复提交 `324198b` 签名构建 | 成功 | `BUILD SUCCEEDED`、`CODESIGN_EXIT=0`；`logs/device_signed_build_20261212.log` |
| 1 | `testUIParityProfileCodeValidation`（原失败目标） | **PASS** | 修复后 569.4s；三个 defect 标志全为 false |
| 2 | 全量回归（13 真机 + 1 模拟器） | 13 PASS / 1 FAIL | 唯一失败为报告样本数断言，定位为夹具跨日边界：01:44 种子时“最近 30 点”中 11 点回落到前一日，报告实际 59 条（48+11）；产品报告逻辑与库内容一致 |
| 3 | 上述失败项（修正夹具后） | **PASS** | 同一构建 `324198b`：`real_yesterday_data=48 samples / 2 alarms`、`exit=0`；夹具问题说明见 `logs/fixture_boundary_failure_20261212.txt` |
| 4 | `testUIParityProfileCodeValidation`（补采修复后保存提示截图/层级） | **PASS** | 592.3s；新增 `PC2b_save_row_not_logged_in.png` 与 `hierarchy_pc2b_save_row.txt`，汇总 `scan_row_scanner_only=true`、`save_row_prompt_visible=true` |
| 最终 | 13 个真机用例 + 1 个模拟器尺寸用例 | **14/14 PASS** | 各用例日志见 `logs/device_testUIParity*.log`、`logs/sim_testUIParitySimulatorSizeCoverage.log` |

测试工具改动仅限 `evidence/ios_alarm_verify_20261204/uitest_harness_tester/TesterUITests/TesterShellUITests.swift`
（修复后行为断言、保存提示证据采集、按占位符定位与等待）；`seed_ui_fixture.py` 为测试夹具，
本轮仅修正“最近 30 点”跨本地日的锚定，保证日报样本数可重复。产品源码未被测试侧修改。

## 6. 安全与只读核对

- 仓库/证据/日志中未写入 Mac 口令、MQTT 业务凭据、CA 私钥、AES 密钥或完整手机号；界面手机号仅显示后 4 位。
- 未新增任何 `Authorization`/token/签名请求头；资料页/登录上限流程断言 `network_call=false`，未触发 `/setmac` 或真实登录。
- 未放宽或关闭证书校验，未修改 ATS 例外配置；未直连数据库；未改动或重新部署既有服务。
- Git 工作区（验证结束）：
  - `HEAD = 324198b55f7ded49908aa1a098f8302956119348`（产品修复提交，由 ios_engineer 提交）；
  - 测试侧修改：`evidence/ios_alarm_verify_20261204/uitest_harness_tester/TesterUITests/TesterShellUITests.swift`；
  - 本轮更新/新增：`evidence/ios_ui_verify_20261210/` 下的日志、截图与 `file_manifest.txt`。

## 7. 证据清单

- 日志：`logs/` 下本轮相关 44 份：14 份真机/模拟器执行日志、14 份 seed、14 份 orchestrator、1 份签名构建日志、
  1 份夹具边界说明（另有历史失败排查日志保留）。
- 截图与层级：`screenshots/` 下 15 个目录、119 个文件：
  - 当前版本 14 个用例目录（共 112 个文件）：`testUIParitySetupAndHome`、`testUIParityHighTemperatureStyling`、
    `testUIParityDetailRangeValidation`、`testUIParityNeverReceivedAndGateway`、`testUIParitySettings`、
    `testUIParityAccount`、`testUIParityAccountLoggedIn`、`testUIParityAccountLoginLimit`、
    `testUIParitySensorListAndReport`、`testUIParityEmptyAndUnconfigured`、`testUIParityPermissionNotices`、
    `testUIParityDarkModeScreenshots`、`testUIParityProfileCodeValidation`、
    `testUIParitySimulatorSizeCoverage`（模拟器，仅作尺寸补充）；
  - 修复前对照 7 个文件：`screenshots/before_fix_20261211/`（构建 `903d184`，仅用于 F-UI-01 前后对照）。
- 每个用例目录内 `summary_values.txt` 为用例断言的实际值快照；`hierarchy_*.txt` 为 XCTest 导出的界面层级。
- 测试证据清单：`evidence/ios_ui_verify_20261210/evidence_test.yaml`（`type: TestEvidence`）。
