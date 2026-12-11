# iOS 界面与交互对等（`dengbei14/ios/ui-parity/v1`）实现证据

日期：2026-12-07（Mac/设备本地时间）
角色：iOS 工程（实现侧自检；不替代软件测试的独立验收）

## 1. 范围与实现

- **首页**：守护卡片、链路卡片（未绑定显示“去配置网关”）、权限降级提示、设备卡片墙/空态。
  卡片显示名称、四态 chip（未收到/正常/警告/紧急，不显示离线）、最新温湿度、最近最多 30 点温度
  sparkline、相对时间（刚刚/N 分钟前/N 小时前/N 天前）与“按条件上报”提示、当前报警文案；点击进入详情。
  启动时从 SQLite 恢复每设备最新读数用于展示（不触发报警/上传）。
- **设备详情**（`Features/Detail/DeviceDetailView.swift`）：最新读数未收到 `--`；`> 35.0 ℃` 红色 + “· 高温”
  （`= 35.0` 不强调）；规则说明原文；自绘双轴图（左 -30..70 ℃ 红、右 0..100 %RH 青绿、35.0 ℃ 虚线参考线、
  X 轴 HH:mm、线宽 1.5/圆点 2、末点数值）；起止时间选择与 ≤24 h 校验（超限提示
  “时间范围必须在 24 小时以内”且不查询）；最近 24 h 报警列表与空态。
- **设定**（`SettingsView.swift`）：全局/每设备选择器；守护时间、报警间隔、温度/湿度下降、温度/湿度上下限、
  四个开关；`确定` 按范围写入全局扁平键或 `dev_<id>_*`；`默认值` 只重置输入（1,4,35,29,70,40,8,5 与开关开）；
  0..100 最多两位小数校验与原文提示；全局/独立保存提示区分。
- **我的**（`ProfileView.swift`）：登录状态（仅显示后 4 位）、账户入口、12 位网关编码保存/清除/扫码、
  未登录时保存本机并提示“mac 设置失败，请先登录”、已登录调用 `/setmac`；传感器 8 位编码+别称注册/扫码、
  ≤9 容量提示、传感器列表入口；报告、网关与上传设置、隐私/条款、支持邮箱与版本。
- **账户**（`AccountView.swift` + `Platform/Cloud/AccountService.swift`）：登录/注册互斥勾选与字段/按钮禁用；
  手机号 `1[3-9]\d{9}`、6 位验证码、密码 6-16 位与确认一致；获取验证码成功才启动 60 s 倒计时；
  注册先 verifyCode 再 register，成功写 `registerphone` 并返回；登录检查已登录、`LOGIN_CNT` >30 限制；
  退出/注销（连续点击 >3 次，使用 Android 同款固定替换口令，源码内保留，不写日志/文档）、忘记密码与联系文案。
- **传感器列表**（`SensorListView.swift`）：按 name→id 排序、计数 `N/9`、单项左滑删除、多选批量删除、
  删除清理 `dev_<id>_*`、空态；保留新增表单。
- **网关与上传设置**：沿用已有有界扫描/候选/保存/清除、MQTT 状态、上传待发/最近结果/被拒/手动重试。
- **报告**（`ReportView.swift` + Core `DailyReportGenerator`）：读取真实 `dailyStats` 与 `alarm_events` 生成昨日
  报告文本（标题/摘要/每设备采样/温湿度最低最高平均/报警数/建议），写 `last_report_text/time` 缓存；
  展示缓存与生成时间；空态、生成中禁用、重新生成；无设备不覆盖缓存并提示“暂无设备数据。”。
- **扫码**（`CodeScannerView.swift`）：AVFoundation 二维码/条码；相机权限拒绝显示可见降级与系统设置入口。
- **深色模式**：品牌色 assets 均提供 dark 外观；模拟器 dark 外观下完成导航截图。

## 2. 宿主测试与构建

- Core `swift test`：**234 tests / 0 failures**（新增 `UIParityRulesTests` 6 项：设定数值、24 h 范围、账户校验、
  报告无设备/分节/建议/无样本）。日志：`evidence/ios_local_data_20261202/mac/swift_test_mac*.log`。
- 结构检查：`check_swift_syntax.py` 覆盖 **86** 个 Swift 文件、0 失败。
- Debug 构建与 `clean build`：`** BUILD SUCCEEDED **`；产物检查通过（`built_app_inspection.log`）。
- 产物仍包含 `alarm.wav`、CA、报警符号；未新增第三方依赖（扫码使用系统 AVFoundation）。

## 3. 模拟器 UI 自检（独立测试者工程只读副本）

用例 `testUIParityNavigationAndEmptyStates`（`evidence/ios_ui_parity_20261207/uitest_harness_ui/`）：

- 首页 → 设定（含“守护时间（小时）”）→ 我的 → 注册/登录（含“手机号与验证码”）→ 传感器列表空态 →
  报告空态/生成按钮 → 网关与上传设置（含“网关身份”）全部可达；
- 浅色与深色外观各跑一次，均 **TEST SUCCEEDED**（`simulator_uitest_light.log` / `simulator_uitest_dark.log`；深色截图 `screenshots/simulator_dark/U*.png`）。
- 该用例只覆盖导航/空态，不代表数据态、表单提交、扫码或真实账户。

## 4. 真机检查

- iPhone 13（`9933C55E-D770-55AD-8866-A02EFA325B3F`）签名构建、安装、启动成功。
- 同一 UI 用例在真机执行：**TEST SUCCEEDED**（`device_uitest.log`），截图
  `screenshots/device/U1_home.png` … `U7_gateway_settings.png`（首页/设定/我的/账户/传感器列表/报告/网关）。
- 真机仅验证页面导航与空态；未构造真实读数、真实网关或真实账户。

## 5. 未执行（不得写成通过）

| 验收项 | 状态 | 条件 |
|---|---|---|
| 真机有数据态卡片/详情图表/报警列表 | **NOT EXECUTED** | 无可用网关/受控读数入口；不以占位数据伪造 |
| 真机设定输入/保存、每设备覆盖 | **NOT EXECUTED** | UI 用例只做导航；未在真机键盘输入保存 |
| 真机账户注册/登录/退出/注销/验证码 | **NOT EXECUTED** | 无可用测试账号/验证码/授权；只验证页面与本地校验路径 |
| 真机扫码（相机权限/二维码） | **NOT EXECUTED** | 无实物二维码/相机操作窗口；代码路径已实现 |
| 真机深色模式、不同 iPhone 尺寸 | **NOT EXECUTED** | 仅 iPhone 13；深色仅在模拟器验证 |
| 真实报告（昨日有数据） | **NOT EXECUTED** | 无真实历史数据；空态/生成按钮已验证 |
| `IOS-MQTT-01`/`IOS-UPL-01` | **NOT EXECUTED (APPROVED_DEFERRED)** | 沿用人工批准延期 |

## 6. 已知差异与边界

- 扫码使用 AVFoundation（不引入 Android 的 barcode 库）；权限拒绝有可见提示。
- 账户注销使用 Android 当前固定替换口令（源码内），属既有实现风险，未改服务；不在日志/文档回显。
- 报告仅手动生成；后台定时/通知属后续 `report-background/v1`。
- `delayalarm` 仍保存但不参与 900 s 节流；每设备 `guardtime` 仍只保存不用于全局守护（沿用 Android 现状）。
- 深色模式依赖 assets；真机深色/多尺寸矩阵未执行。
- 未改 Android 布局/文案、协议、告警规则、数据库结构或既有服务。

## 7. 复现命令

```
# Core
cd ios/Packages/AiShouHuCore && swift test        # 234/0

# 模拟器/真机 UI（只读测试者工程副本）
MAC_SSH_PASSWORD=... HARNESS_DIR=.../uitest_harness_ui \
  UITEST_NAME=TesterUITests/TesterShellUITests/testUIParityNavigationAndEmptyStates \
  python evidence/ios_local_data_20261202/run_ble_uitest.py
MAC_SSH_PASSWORD=... HARNESS_DIR=.../uitest_harness_ui \
  UITEST_NAME=TesterUITests/TesterShellUITests/testUIParityNavigationAndEmptyStates \
  python evidence/ios_ble_device_20261202/run_device_uitest.py
```


## 8. 独立复验 F-UI-01 修复（2026-12-12）

复验报告：`evidence/ios_ui_verify_20261210/test_report.md`（TEST_FAIL / F-UI-01）。

- **根因**：`ProfileView` 同一 Form 行的「保存/扫码」「注册/扫码」使用默认按钮样式，
  Form 行级点击会同时触发同行两个 action；一次点击既执行校验/保存又打开全屏扫码页，提示被遮挡。
- **修复**：四处按钮加 `.buttonStyle(BorderlessButtonStyle())` 隔离点击区域；
  `GatewaySettingsView` 的「开始扫描/停止」同样处理；扫码页补充导航栏「关闭」，避免相机正常时无法退出。
- **验证**：
  - 新增真机/模拟器用例 `testUIParityProfileRowButtonsIsolated`（测试工程副本）：
    非法编码点「保存」只显示“请输入12个字符”，不打开扫码页；点网关「扫码」只打开扫码页，
    不显示“mac 设置失败，请先登录”；空输入点「注册」只显示“请输入传感器编码和别称”，不打开扫码页。
  - iPhone 13 真机：**TEST SUCCEEDED**（`device_uitest_isolation.log`）。
  - 模拟器：**TEST SUCCEEDED**（`simulator_uitest_isolation.log`）。
  - Mac `swift test` 234/0、Debug/clean build 成功（修复后重跑）。
- 未执行项与既有延期不变（真实 MQTT/上传、真实账号等）；F-UI-01 修复不改变协议/数据/告警规则。
