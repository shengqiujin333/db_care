# iOS UI 交互对齐 独立验证报告（dengbei14/ios/ui-parity/v1）

- 结论：**TEST_FAIL**。发现 1 个阻塞验收第 4 条（我的/账户）的产品缺陷 **F-UI-01**：同一 Form 行内的两个按钮共享整行点击区域，
  单击「保存」会同时触发保存与打开扫码页、单击「扫码」会同时触发保存、单击「注册」会同时打开传感器扫码页，
  导致校验/未登录提示被全屏相机页遮挡。
- 被验实现：Git `903d184c21eb72242461fe342bab1a1c8e214b5f`（`[role:ios_engineer] Update project work`，2026-12-10 23:26:42 +0800），
  设计基线 `artifacts/ios_implementation.md`（第 617-618 行「设定」「我的/账户」验收口径）。
- 验证方式：真实 iPhone 13 上运行独立 XCUITest 测试包（仅测试工具，产品源码未改动）；
  共 13 个真机 UI 用例 + 1 个模拟器尺寸用例，其中 12 个真机用例通过，`testUIParityProfileCodeValidation` 按缺陷断言失败。
- 验证日期：2026-12-11 至 2026-12-12（Mac 本地时间）。
- 证据目录：`evidence/ios_ui_verify_20261210/`（`logs/` 14 份运行日志，`screenshots/` 14 个用例的截图与层级快照）。
- 人工确认延期（**NOT EXECUTED，不写成 PASS**）：`IOS-MQTT-01` 真实平台联测（真实 TLS/CONNACK、发布/订阅、`/a/s0` 状态帧）
  及其中 `IOS-UPL-01` 真实上传。本轮未执行、未以任何本地桩数据替代。

---

## 1. 被测对象与环境

| 项 | 值 |
|---|---|
| 源提交 | `903d184c21eb72242461fe342bab1a1c8e214b5f`；工作区仅测试清单文件与新增证据目录变化，产品源码未改 |
| App | `AiShouHu`，Bundle `com.jinyuni.aishouhu`，版本 1.9，Build 10 |
| Mac | `mac@192.168.0.100`（操作者既有授权；口令未写入仓库/证据/日志） |
| macOS / Xcode | macOS 15.5 (24F74) / Xcode 16.4 (16F6)，iPhoneOS SDK 18.5 |
| 真机 | iPhone 13，iOS 17.6.1，devicectl `9933C55E-D770-55AD-8866-A02EFA325B3F`，XCTest destination `00008110-001179523E53801E` |
| 签名 | Team `M72X5MLWSN`，Apple Development；构建/安装由远程脚本执行成功 |
| 模拟器 | iPhone 16 Pro Max（440×956），UDID `5DA64AC7-3191-44F1-AECF-2D05A0C2FF00` |
| 测试数据 | 测试侧 `seed_ui_fixture.py` 种子化本地库/偏好（设备、网关、登录态、报告、报警、守护态）；不含真实账号口令 |
| 网络 | 本轮 UI 用例不发起真实业务请求；`testUIParityProfileCodeValidation` 明确记录 `network_call=false` |

## 2. 结论与缺陷 F-UI-01

### 2.1 缺陷描述

`ios/AiShouHu/Features/Profile/ProfileView.swift` 在同一个 Form `Section` 行中使用 `HStack` 并排放置两个无样式按钮：

- 第 51-54 行：`Button("保存") { saveGatewayCode() }` 与 `Button("扫码") { showGatewayScanner = true }`；
- 第 102-105 行：`Button("注册") { registerSensor() }` 与 `Button("扫码") { showSensorScanner = true }`。

SwiftUI Form 行默认按钮样式使整行成为单一点击目标，因此一次点击会同时触发同一行两个 Button 的 action。
真机实测三类表现：

1. 网关编码输入 `12345` 后单击「保存」：既写入“请输入12个字符”校验，又弹出全屏扫码页；用户看不到校验提示。
2. 未登录、输入合法 12 位编码后单击「扫码」：既执行保存并写入“mac 设置失败，请先登录”，又打开扫码页。
3. 传感器编码/别称为空时单击「注册」：既写入“请输入传感器编码和别称”，又打开传感器扫码页。

### 2.2 期望与影响

- 期望（设计第 618 行）：12 位网关编码的保存/扫码/未登录提示、8 位传感器编码+别称的注册/扫码提示均应可见、按钮行为互不串扰。
- 实际：第 4 条要求的校验与未登录提示虽已生成，但被全屏相机页遮挡；且「扫码」会产生非预期的保存副作用。
- 影响：验收第 4 条不满足；这不是测试工具问题，测试侧仅按产品行为断言。

### 2.3 复现步骤（真机）

1. 安装/启动 `com.jinyuni.aishouhu`，进入「我的」。
2. 网关编码输入 `12345`，单击一次「保存」。
3. 观察全屏扫码页“请将二维码放入框内扫描”覆盖了“请输入12个字符”。
4. 重新启动，清除登录态，网关编码输入 `000000000001`，单击一次「扫码」。
5. 观察扫码页出现，同时出现“mac 设置失败，请先登录”。
6. 重新启动，传感器编码与别称留空，单击一次「注册」；观察扫码页与“请输入传感器编码和别称”同时出现。

### 2.4 证据

| 证据 | 路径/位置 | 说明 |
|---|---|---|
| 运行日志 | `logs/device_testUIParityProfileCodeValidation.log:3097-3099` | 第 1388 行缺陷断言失败；`XCTAssertFalse failed - 缺陷：点击「保存」同时打开扫码页，校验/未登录提示被相机页遮挡`；用例失败于 556.138s |
| PC1 截图 | `screenshots/testUIParityProfileCodeValidation/PC1_save_row_invalid_code.png` | 单击「保存」后全屏相机页 |
| PC1 层级 | `.../hierarchy_pc1_save_row.txt:69-70,78,182` | 保存 `{{45.4,349.8},{31.8,18.7}}` 与 扫码 `{{84.5,349.8},{31.8,18.7}}` 同一行；同一次点击后 “请输入12个字符”(78) 与 “请将二维码放入框内扫描”(182) 同时存在 |
| PC2 截图 | `.../PC2_scan_row_not_logged_in.png` | 单击「扫码」后全屏相机页 |
| PC2 层级 | `.../hierarchy_pc2_scan_row.txt:69-70,87,185` | “mac 设置失败，请先登录”(87) 与扫码页文案(185) 同时存在 |
| PC3 截图 | `.../PC3_register_row_empty.png` | 单击「注册」后全屏相机页 |
| PC3 层级 | `.../hierarchy_pc3_register_row.txt:142-143,151,184` | 注册/扫码均位于 y=713.6 同一行；“请输入传感器编码和别称”(151) 与扫码页文案(184) 同时存在 |
| 汇总值 | `.../summary_values.txt` | `defect_save_row_opens_scanner=true`、`defect_scan_row_triggers_save=true`、`defect_register_row_opens_scanner=true` |
| 产品源码 | `ios/AiShouHu/Features/Profile/ProfileView.swift:51-54,102-105` | 缺陷根因（同行双按钮，未隔离点击区域） |

> 说明：测试包在缺陷断言前已完成全部 7 个步骤的截图/层级采集；断言失败是预期用于固定缺陷的 TEST_FAIL 证据，
> 不代表测试执行步骤中断。

## 3. 九条验收项逐条结果

| # | 验收项 | 结果 | 实测证据（真机，除注明外） |
|---|---|---|---|
| 1 | 首页：守护按钮文字/颜色/状态；可点击链路到设定或网关配置提示；卡片名称、四态芯片（未收到/正常/警告/紧急，无“离线”）、最新温湿度、≤30 点 sparkline、相对最近读取时间与“按条件上报”提示、当前报警文案；空态“去添加”；点卡片进详情 | **PASS** | `testUIParitySetupAndHome`：`chip_after_silence=正常`、`chip_alarm=警告`、`alarm_text=温湿度超限报警`、`banner=停止报警`、`gateway_read=最近读取`、`detail_title=床头`；`testUIParityEmptyAndUnconfigured`：`home_empty=还没有传感器 / 去添加`；`testUIParityNeverReceivedAndGateway`：`never_received_chip=true`、`never_received_values=--`。四态映射与“不提供离线”见 `BrandTheme.swift:68,74-78`；sparkline ≤30 见 `SparklineView.swift:58`（`limit: 30`）。紧急态本轮无可控场景，仅源码核对（`.alarm → "紧急"`），未观察到真机界面 |
| 2 | 设备详情：标题=名称/ID、返回；未收到显示 `--`；`>35.0 ℃` 红色 + “· 高温”，恰好 35.0 不强调；原始规则文案；双轴图左 -30..70 ℃ 红、右 0..100 %RH 青、35.0 ℃ 虚线参考、X 轴 HH:mm；起止 >24h 或非法提示且不查询；报警列表最近 24h 与空文案 | **PASS** | `testUIParityHighTemperatureStyling`：`exactly_35.0_high_temp=false`、`above_35.0_high_temp=true`、`chart_axes=-30/70 left, 0/50/100 right`、`red_temperature_style=visual_screenshot`；`testUIParityNeverReceivedAndGateway`：`detail_latest=--`、`detail_alarm_empty=最近 24 小时无报警`；`testUIParityDetailRangeValidation`：`range_error=时间范围必须在 24 小时以内`、`queried=false`、`chart_after_invalid=false`；`testUIParitySetupAndHome`：`detail_alarm_rows=温湿度超限报警 | 超限报警 · 12-11 22:40:48 | ...`；模拟器尺寸用例核对“上报规则”标题。35.0 虚线参考线与 HH:mm 轴标签由截图目视核对 |
| 3 | 设定：全局/每设备选择；字段/默认值/优先级；0..100 最多两位小数；精确非法文案；全局与独立保存提示不同；默认仅重置输入不落库；守护时长影响下一次守护 | **PASS** | `testUIParitySettings`：`defaults_checked=8`、`reset_checked=8`、`invalid_message=输入 0 到 100的整数或者一位小数.`、`two_decimals_accepted=1.23`、`global_save=已保存全局默认参数`、`device_save=已保存 [床头] 的独立参数`、`device_priority=6`、`global_priority=8`、`guardtime_effect=守护中 · 剩余 00:05:xx`；截图 `S1-S5` 与 4 份层级 |
| 4 | 我的/账户：登录状态；登录/注册互斥且禁用字段；12 位网关编码保存/扫码/未登录提示；传感器 8 位编码+别称注册/扫码/≤9；打开传感器列表；今日报告；网关/上传设置入口；注册/登录/登出/注销/重复登录/30 次上限/隐私政策可达；忘记密码与联系文案 | **FAIL（F-UI-01）** | 文案本身均正确：`gateway_invalid=请输入12个字符`、`gateway_not_logged_in=mac 设置失败，请先登录`、`gateway_local_saved=000000000001`、`gateway_cleared=已清除网关编码`、`sensor_empty=请输入传感器编码和别称`、`sensor_invalid_id=设备编码必须是 8 位十六进制（0-9、A-F）`、`sensor_invalid_name=别称需为中文 1-3 字，或英文/数字 1-8 位`、`sensor_added=添加传感器成功：test（01020310）`、`sensor_duplicate=该设备编码已存在`、`network_call=false`；账户侧 `testUIParityAccount`/`AccountLoggedIn`/`AccountLoginLimit`：互斥与禁用字段、手机号/密码/确认密码校验、重复登录、登出、未登录注销、30 次上限、隐私协议/服务条款、忘记密码与联系文案均通过；传感器容量 `最多支持 9 台设备...` 属于第 5 条用例。**但**保存/扫码/注册按钮串扰使校验与未登录提示被全屏扫码页遮挡（详见 §2），故本项判 FAIL |
| 5 | 传感器列表：名称→ID 排序；单删；多选批量删除；删除清理参数；空态/计数；容量上限提示 | **PASS** | `testUIParitySensorListAndReport`：`count_initial=9`、`capacity_message=最多支持 9 台设备，请先删除一台再添加`、`after_batch_delete=7`、`after_single_delete=6`、`after_add=7`、`param_cleanup_checked_in_prefs=dev_01020301_*`；层级 `hierarchy_sensor_list_nine.txt` 观察到 a1..a9 后床头、计数“已保存 9 / 9 台”；空态见 `testUIParityEmptyAndUnconfigured`（`sensor_count=0`，截图 `E2`） |
| 6 | 网关与上传设置：有界扫描进度/超时/蓝牙关/权限拒绝/无候选/扩大搜索；候选展示；保存校验与清除；MQTT 各状态与上传状态/待发条数/最近结果/手动重试可见 | **PASS（UI 可见部分）；真实 MQTT/上传 NOT EXECUTED** | `testUIParityNeverReceivedAndGateway`：`mqtt_state=未配置`、`upload_section=true`（“待发条数”“最近结果”可见）、`gate=守护未启动`、`retry_button_absent=true`（无待发/失败条目时按钮不出现）；`testUIParityPermissionNotices`：`gateway_scan_bluetooth_off=蓝牙未开启：请打开系统蓝牙后重试`、`configure_link_present=true`；`testUIParityProfileCodeValidation`：保存校验与清除提示；网关身份/扫描页见 `G1`/`G2` 截图与层级。连接中/已联网/断网/认证失败及手动重试需真实 MQTT/上传链路，属 `IOS-MQTT-01`/`IOS-UPL-01`，人工确认延期、未执行，不写入 PASS |
| 7 | 报告页：缓存报告/生成时间/空态/重新生成进度/按钮禁用与恢复；文案与设计一致 | **PASS** | `testUIParitySensorListAndReport`：`report_empty=暂无报告`、`report_title=爱守护 - 早起报告`、`generated_at=生成时间：2026-12-11 22:00:15`、`button_after_generate=重新生成`、`real_yesterday_data=48 samples / 2 alarms`；截图 `RP1-RP4`（含重启后缓存态）与 4 份层级；`testUIParityEmptyAndUnconfigured`：`report_no_devices=暂无设备数据。` |
| 8 | 深色模式与至少两种 iPhone 尺寸无截断/重叠；权限拒绝、蓝牙关、网关未配置、无设备、未收到、无报警均有可见状态；无伪造 0/占位数据 | **PASS** | 真机 iPhone 13 + 模拟器 iPhone 16 Pro Max 440×956：`sim_testUIParitySimulatorSizeCoverage`：`horizontal_overflow=0`、首页链路/卡片/详情/设定/网关入口均可见；`testUIParityDarkModeScreenshots`：`pages=home/detail/settings/profile/gateway`、`dark_mode=system`；空态见 `E1-E4`，未收到见 `H1`/`H2`（`--`），无报警见 `detail_alarm_empty`；无伪造 0 值 |
| 9 | 真机主导航、输入、扫码/手输、空态/数据态截图或录像；模拟器截图不能替代真机证据；不得改动 Android 布局/文案 | **PASS** | 第 1-8 条均以真机 iPhone 13 截图/层级为主证据（14 个截图目录，27 MB）；扫码页在真机实际打开并截图（PC1/PC2/PC3、G1）；模拟器仅用于第 8 条的尺寸补充；Android 源码/布局未触碰（工作区状态见 §6） |

## 4. 延期与未执行项

| 项 | 状态 | 说明 |
|---|---|---|
| `IOS-MQTT-01` 真实平台联测 | **NOT EXECUTED（已人工确认延期）** | 真实 TLS/CONNACK、发布/订阅、1010 入站与 `/a/s0` 状态帧未执行 |
| `IOS-UPL-01` 真实上传 | **NOT EXECUTED（已人工确认延期）** | 真实上传服务未调用，未用本地桩结果替代 |
| MQTT 连接中/已联网/断网/认证失败、上传“重试上传” | **NOT EXECUTED** | 依赖上述真实链路；本轮仅验证“未配置”态与上传区块标签可见 |
| 真实账号注册/登录/短信验证码 | **NOT EXECUTED** | 无可控真实账号/验证码；已完成本地校验与状态转换路径 |
| 紧急报警芯片真机呈现 | 未观察到 | 本轮无紧急报警可控场景；四态映射以源码核对，未用伪造数据替代 |

以上未执行项不计入 PASS；本报告的 TEST_FAIL 仅由已复现的 F-UI-01 决定。

## 5. 执行轮次与测试工具调整

| 轮次 | 用例 | 结果 | 说明 |
|---|---|---|---|
| 1 | 旧版资料页用例 | 失败（测试工具问题） | 点击「保存」后扫码页遮挡校验文本，随后键盘焦点丢失；据此确认产品缺陷并重构用例 |
| 2 | `testUIParityProfileCodeValidation` | 失败（测试工具问题） | 重启动后表单未完成渲染即取输入框；`focusField` 增加存在性等待 |
| 3 | 同上 | 失败（测试工具问题） | SwiftUI Form 虚拟化导致按索引取 TextField 不稳定；改为按占位符定位并放宽成功文案断言 |
| 4 | 同上（缺陷证据轮） | **TEST_FAIL（缺陷复现）** | 7 次启动完成全部步骤；3 个缺陷标志均为 true；PC1-PC7 截图、3 份缺陷行层级完整；断言失败于 556.1s |
| 通过轮 | 其余 12 个真机用例 + 1 个模拟器用例 | 全部 exit 0 / TEST SUCCEEDED | 日志见 `logs/device_testUIParity*.log`、`logs/sim_testUIParitySimulatorSizeCoverage.log` |

测试工具改动仅限 `evidence/ios_alarm_verify_20261204/uitest_harness_tester/TesterUITests/TesterShellUITests.swift`
（新增/调整 UI 用例、等待与按占位符定位）；产品源码未被测试侧修改。

## 6. 安全与只读核对

- 仓库/证据/日志中未写入 Mac 口令、MQTT 业务凭据、CA 私钥、AES 密钥或完整手机号；界面手机号仅显示后 4 位。
- 未新增任何 `Authorization`/token/签名请求头；资料页流程断言 `network_call=false`，未触发 `/setmac`。
- 未放宽或关闭证书校验，未修改 ATS 例外配置；未直连数据库；未改动或重新部署既有服务。
- Git 工作区（验证结束）：
  - `HEAD = 903d184c21eb72242461fe342bab1a1c8e214b5f`；
  - 仅 `evidence/ios_alarm_verify_20261204/uitest_harness_tester/TesterUITests/TesterShellUITests.swift` 修改（测试工具）；
  - 新增未跟踪目录 `evidence/ios_ui_verify_20261210/`（本报告与证据）。

## 7. 证据清单

- 日志：`logs/` 下 14 份（13 份真机 + 1 份模拟器；含本次失败用例）。
- 截图与层级：`screenshots/<用例名>/` 下 14 个目录，共 111 个文件：
  - 首页/详情：`testUIParitySetupAndHome`、`testUIParityHighTemperatureStyling`、`testUIParityDetailRangeValidation`、`testUIParityNeverReceivedAndGateway`；
  - 设定/账户：`testUIParitySettings`、`testUIParityAccount`、`testUIParityAccountLoggedIn`、`testUIParityAccountLoginLimit`；
  - 列表/报告：`testUIParitySensorListAndReport`；
  - 空态/权限/深色：`testUIParityEmptyAndUnconfigured`、`testUIParityPermissionNotices`、`testUIParityDarkModeScreenshots`；
  - 资料页缺陷：`testUIParityProfileCodeValidation`（PC1-PC7）；
  - 尺寸：`testUIParitySimulatorSizeCoverage`（模拟器，仅作尺寸补充）。
- 每个用例目录内 `summary_values.txt` 为用例断言的实际值快照；`hierarchy_*.txt` 为 XCTest 导出的界面层级。
