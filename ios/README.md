# 爱守护 iOS 工程（基线）

负责角色：iOS 工程。

本目录是本轮新增的原生 iOS App 工程基线：Xcode 工程 + 本地 Swift Package `AiShouHuCore` + 配置 + 同步/构建脚本。
本增量只交付**工程骨架、协议/域/报表/上传策略的类型与常量、权限与隐私流程、三页签壳、品牌资源**；
BLE 读取、MQTT/上传、报警与静音、完整 UI、早起报告、受控测试夹具由后续增量在 `artifacts/ios_tasks.yaml` 的对应项中实现。
因此本基线**不代表**任何真机功能已通过，也不含任何真实温湿度读数。

## 1. 目录结构

```
ios/
├── AiShouHu.xcodeproj/                 # Xcode 工程（objectVersion 56，Xcode 14+ 可读）
│   ├── project.pbxproj
│   ├── project.xcworkspace/
│   └── xcshareddata/xcschemes/AiShouHu.xcscheme   # 共享 scheme，xcodebuild -list 可见
├── AiShouHu/
│   ├── App/                            # 入口、AppState、根视图、隐私同意页、三页签
│   ├── Features/                       # 首页 / 设定 / 我的 / 详情壳 / 法律文本
│   ├── Platform/                       # 偏好键、本地域（Storage）、权限、后台任务标识、日志
│   └── Resources/                      # Info.plist、entitlements、Assets.xcassets、Legal/*.html
├── Packages/AiShouHuCore/              # 本地 Swift Package（iOS 14 / macOS 11）
│   ├── Sources/AiShouHuCore/{Protocol,Telemetry,Domain,Report,Storage,Upload}
│   └── Tests/AiShouHuCoreTests/
└── Config/                             # Base.xcconfig、Signing.example.xcconfig
scripts/ios/                            # sync_to_mac.sh、run_core_tests_on_mac.sh、build_install_on_mac.sh
```

`AiShouHuCore` 不 import UIKit / CoreBluetooth / CocoaMQTT，可在 Mac 上直接 `swift test`，不需要模拟器。
后续所有纯逻辑（帧解码、归因、告警判定、待发箱策略、报告文案）测试都放在该包。
`Storage/` 只依赖 Foundation + 系统 `libsqlite3`：设备簿/参数簿/守护倒计时纯逻辑，`SQLiteStore` 用 v3 三表。

### 1.1 本地域（2026-12-02 起）

| 主题 | 现状 |
|---|---|
| 设备簿 | `DeviceBook`：8 位 HEX 大写、中文 ≤3 字 / 英数 1-8 位、重复拒绝、第 10 台拒绝并提示容量、name→id 排序、`macid_name_map` JSON |
| 删除设备 | `DeviceRegistry` / `LocalDataStore`：清 `dev_<id>_` 参数 + 立即刷新卡片（Android 的 `removeDevice` 未接线，iOS 为明确差异） |
| 参数 | `ParamsBook`：`dev_<id>_<param>` → 全局 → 代码默认；首装默认 `humdrop=0.1`/`delayalarm=10`；设定页「恢复默认」输入 1/4/35/29/70/40/8/5（只重置输入） |
| 数据库 | `SQLiteStore`：`bwtemperature_database1.sqlite`，`user_version=3`，三表 + 三索引；同 `(time, device_id)` 幂等；不读取/迁移 Android 数据库 |
| 查询 | 最新读数、`[now-W-30min, now-W]` 基线、设备/全部报警、日统计、最近 30 条 sparkline；无数据返回空，不返回 0 值 |
| 待发箱 | `UploadOutbox`：幂等入队、`attempts<20` 到期取批、60→1800 s 指数退避、ack 删除、park、手动 reset、pendingCount；DB 异常降级不崩溃 |
| 守护 | `GuardCountdown`：`measure_state`（starting=停止/stopping=运行）、`finish_guard_time` 字符串、`remaining=finish-now` 秒；到期/非法/跨日处理；不复刻 Android 的 60 倍放大 |

### 1.2 BLE 网关链路（`ble-link/v1`）

| 主题 | 现状 |
|---|---|
| 发现 | `CBCentralManager` 有界扫描 10 s（默认 FFE0 过滤，可切换不过滤）；候选按 FFE0→RSSI→标识排序，展示名称/RSSI/标识后 4 位；不自动连接 |
| 连接身份 | 保存 `CBPeripheral.identifier`（`gateway_peripheral_identifier`/`_name`），不使用 MAC；清除不回退默认 |
| 读取/解码 | 连接 FFE0 → 读 FFE2 → AES-128/ECB/NoPadding → `GatewayReadEvaluator` 按 `state_order` 落终态；不 requestMtu |
| 占位/零值 | 8 B 全零占位跳过并计入；合法 ID 的 0.0 ℃/0.0 %RH 保留 |
| 绑定写入 | 每次 FFE2 读取回调后按绑定列表写一次 `[0xA1,count,ids…]`（≤9 台）；withResponse 优先，仅 writeWithoutResponse 时降级；按 `maximumWriteValueLength` 检查；无响应写只记“已发送” |
| 调度 | 前台 180 s；进入前台/保存/启动守护/手动立即读取；停止守护不停止读取；后台不承诺节拍（本增量未注册 BGTask）；冷启动等 `poweredOn` 后自动执行排队读写，不误报“蓝牙关闭” |
| 诊断 | 每轮一行：终态/返回字节数/期望字节数/devCount/占位数/reason/耗时/标识后 4 位；不含密钥/密文 |

### 1.3 MQTT 与云上传（`mqtt-upload/v1`）

| 主题 | 现状 |
|---|---|
| MQTT 连接 | CocoaMQTT 3.1.1（2.4.2）：`ssl://8.140.23.253:8883`、TLS1.2 + 随包 `jd-ca.crt`（证书固定，不降级）、keepalive 20、QoS1、随机 clientId、自动重连 |
| 分支 | 平台编码空→未配置不连接；`1010` 开头→仅订阅（不启动 BLE 轮询）；否则→发布 BLE 整批不订阅 |
| 载荷 | `<epoch>:<temps>:<humis>`；数量/ID/重复/顺序/全占位拒绝；离线仅保留最近 1 批；入站严格归因、同 epoch 去重、状态帧镜像既有 `/a/s0` |
| 上传 | `POST /upload_data`（`phone/mac/readings[devId,time,temperature,humidity]`）；门控=守护中且 `registerphone` 非空；2xx 删除、401/403/其他 4xx 保留并暂停、408/429/5xx/网络退避 60→1800/20 次、手动重试 |
| 状态展示 | MQTT：未配置/连接中/已联网/断网/认证失败/TLS 失败（含 CONNACK 与失败阶段）；上传：待发数、最近结果、被拒时间、重试上传、门控 |
| 安全 | 不添加 token/Authorization、不关闭证书校验、日志不输出口令/密文/完整手机号；CA 缺失则拒绝连接 |
| 本地展示 | 解码后的有效读数（含未绑定 ID）以内存态展示在首页卡片/详情（温度一位小数、湿度整数、最近接收时间）；未收到仍 `--`，不推测在线/离线；尚不写库/不报警 |

### 1.4 报警与静音（`alarm-silence/v1`，2026-12-04）

- `Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/`：判定、episode 去重/持久化、通知文案、副作用状态机；
- `Packages/AiShouHuCore/Sources/AiShouHuCore/Reading/ReadingProcessingPipeline.swift`：固定顺序的读数管线；
- `AiShouHu/Platform/Alarm/AlarmController.swift`：循环音频/周期震动/通知类别与“停止报警”动作；
- `AiShouHu/Platform/Alarm/WindowTapSilencer.swift`：窗口级单击静音（不影响按钮/导航/页签）；
- `AiShouHu/Resources/alarm.wav`：自生成报警音，随包。

## 2. 身份与配置注入

| 项 | 值/来源 |
|---|---|
| 显示名 | 爱守护（Info.plist `CFBundleDisplayName`） |
| Bundle ID | `com.jinyuni.aishouhu`（占位，`Config/Base.xcconfig` 的 `PRODUCT_BUNDLE_IDENTIFIER`） |
| 版本 / 构建号 | `1.9` / `10`（`MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`，与当前 Android 版本对齐） |
| 部署目标 | `IPHONEOS_DEPLOYMENT_TARGET = 14.0` |
| 支持设备 | iPhone（`TARGETED_DEVICE_FAMILY = 1`），不支持 iPad/Mac Catalyst |
| 开发 Team | `DEVELOPMENT_TEAM` 留空，由 `Config/Signing.local.xcconfig` 或 Xcode 账号注入 |

`Config/Signing.example.xcconfig` 只含占位值，不含真实 Team、证书、口令或私钥。
Bundle ID、版本、构建号、部署目标、Team 都不在 Swift 源码里散落；BGTask 标识由
`$(PRODUCT_BUNDLE_IDENTIFIER).report.refresh` / `.processing` 推导，改 Bundle ID 时无需改代码。

## 3. 依赖

| 依赖 | 版本 | 来源 | 说明 |
|---|---|---|---|
| CocoaMQTT | 2.4.2（exactVersion） | `https://github.com/emqx/CocoaMQTT.git` | 唯一直接第三方依赖，经 SPM 进 Xcode 工程 |
| Starscream | 4.0.8 | CocoaMQTT 的传递依赖 | 由 CocoaMQTT 的 Package.swift 声明（4.0.8..<6.0.0），非本项目单独选型 |
| MqttCocoaAsyncSocket | 1.0.8 | CocoaMQTT 的传递依赖 | 同上，CocoaMQTT 内部 socket 层 |

`Package.resolved` 位于 `ios/AiShouHu.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`，
修订号取自上游 tag（`git ls-remote` 实测：CocoaMQTT 2.4.2 = `236ff06…`，Starscream 4.0.8 = `c6bfd1a…`，
MqttCocoaAsyncSocket 1.0.8 = `ce3e186…`）。**2026-12-02 已在 Mac 上完成 SPM 实际解析复核**：
Xcode 16.4 解析出的版本与修订与上表、与仓库 `Package.resolved` 完全一致，`Package.resolved` 未被改写。
SQLite 使用系统 `libsqlite3`，图表自绘，状态管理与网络不引入第三方。

## 4. 权限、后台模式与 ATS

Info.plist 只声明实际使用的能力：

- `NSBluetoothAlwaysUsageDescription`：发现并读取网关缓存数据；
- `NSCameraUsageDescription`：扫描网关/传感器编码二维码；
- `UIBackgroundModes`：`bluetooth-central`、`audio`、`fetch`、`processing`；
- `BGTaskSchedulerPermittedIdentifiers`：`$(PRODUCT_BUNDLE_IDENTIFIER).report.refresh`、`.processing`；
- `NSAppTransportSecurity.NSAllowsArbitraryLoads = true`；
- 不含位置、健康、麦克风、通讯录等未使用权限；`AiShouHu.entitlements` 刻意为空（无推送、
  无 critical alerts、无 App Groups/关联域）。

**ATS 风险（必须保留在本说明中）**：既有服务是明文 HTTP + IP 地址（`http://8.140.23.253:5000`），
ATS 无法用 `NSExceptionDomains` 精确表达，只能全局放行任意加载。风险是应用进程内任何明文 HTTP 都可被加载，
可能被恶意配置或第三方代码利用。当前缓解：App 只对既有服务使用 HTTP，MQTT 使用 TLS 1.2 + 随包 CA，
不接入其他明文域，不关闭/放宽 8883 的证书校验。把服务迁到 HTTPS 属于服务端工作，不在 App 内改协议。

## 5. 首次启动与权限流程

1. 未同意隐私政策时只显示同意页，可打开随包的《隐私政策》《服务条款》（与 Android assets 同源副本）；
2. 点“同意并继续”后写入 `privacy_policy_accepted`，进入三页签，并请求通知权限、触发蓝牙授权；
3. 拒绝通知/蓝牙时，首页与网关设置页显示可见降级提示，并提供“打开系统设置”，不反复弹系统弹窗；
4. 点“不同意”不写入同意状态、不请求任何权限。iOS 没有受支持的“退出应用”API，按产品要求调用
   `exit(0)` 终止进程；这是本轮已知风险（见第 8 节），后续如产品改为“停留在不可用页”，需按产品决定调整。

## 6. 构建与测试（Mac）

前置：Mac 上已装 Xcode 与命令行工具；iPhone 已信任电脑并开启开发者模式（真机安装时）。
工程不依赖 XcodeGen 等额外生成工具，`project.pbxproj` 由仓库直接维护。

```bash
# 1) 从 Windows 开发机同步（也可在 Mac 上直接使用仓库工作区）
bash scripts/ios/sync_to_mac.sh

# 2) 核心包宿主测试（不需要模拟器）
bash scripts/ios/run_core_tests_on_mac.sh
#   等价于：cd ios/Packages/AiShouHuCore && swift test

# 3) 工程/scheme 可见性
xcodebuild -list -project ios/AiShouHu.xcodeproj

# 4) 真机构建 + 签名 + 安装（Team 由环境变量或 Signing.local.xcconfig 提供）
DEVELOPMENT_TEAM=<TEAM_ID> INSTALL_DEVICE_UDID=<UDID> bash scripts/ios/build_install_on_mac.sh
```

脚本使用 `ssh -o BatchMode=yes`，没有可用密钥/凭据时会立即失败并说明原因，不会退化成猜测身份。

## 7. 当前验证状态（2026-12-02 Mac 实测）

2026-11-29 曾因 `LegalDocumentView.swift` 的 Binding 投影误用导致 App target 编译失败（`IOS-SCAFFOLD-D01`）。
修复入库后，2026-12-02 在 Mac（macOS 15.5 / Xcode 16.4 / iPhoneOS SDK 18.5）上重新构建，结果：

| 项目 | 结果 |
|---|---|
| `xcodebuild -list` | 列出 Targets `AiShouHu`、Schemes `AiShouHu` / `AiShouHuCore` |
| 原失败命令 `... -destination "generic/platform=iOS" -derivedDataPath /tmp/aishouhu_dd CODE_SIGNING_ALLOWED=NO build` | `** BUILD SUCCEEDED **`，退出码 0，0 error |
| 清空 DerivedData 干净重建 | `** BUILD SUCCEEDED **`，98 次 SwiftCompile，0 error |
| `swift test`（AiShouHuCore） | `Executed 21 tests, with 0 failures`（含清空 `.build` 的干净重跑） |
| SPM 解析 | CocoaMQTT 2.4.2 / Starscream 4.0.8 / MqttCocoaAsyncSocket 1.0.8，与 `Package.resolved` 一致 |
| 部署目标 / 身份 | 产物 `MinimumOSVersion=14.0`、Bundle ID `com.jinyuni.aishouhu`、1.9(10)，Team 为空未注入 |
| Info.plist / entitlements | 必需键齐全、无多余权限键、entitlements 为空字典 |
| 模拟器 UI | 隐私同意页、同意后才请求通知、拒绝后可见降级且不重复弹窗、三页签/空态/`--` 占位、法律文本可打开 |

原始输出与截图：`evidence/ios_scaffold_recheck_20261202/`（汇总 `verification_report_20261202.md`）。

### 7.1 本地域增量（`dengbei14/ios/local-data/v1`，2026-12-02）

| 项目 | 结果 |
|---|---|
| Mac `swift test`（Xcode 16.4 / SDK 18.5 / Swift 6.1.2） | `Executed 77 tests, with 0 failures`（21 基线 + 56 本次；含 `swift package clean` 后重跑） |
| App target `xcodebuild`（Debug、generic/platform=iOS、不签名） | `** BUILD SUCCEEDED **`；删除 DerivedData 干净重建仍成功（106 次 `SwiftCompile`，0 error） |
| 产物身份（只读） | Bundle ID `com.jinyuni.aishouhu`、1.9(10)、`MinimumOSVersion=14.0`；未签名；新代码符号在 `AiShouHu.debug.dylib` 中确认 |
| Swift 语法树 / 工程结构 / 清单 | 22 文件无语法错误；pbxproj 对象引用完整；清单格式与路径 0 失败 |
| 真机安装与签名 | **NOT EXECUTED**：iPhone 未连接、无签名身份 |

原始输出：`evidence/ios_local_data_20261202/`（`checks.txt`、`verification_note.md`、`mac/`）。
本次还修了一处实测缺陷：macOS `DateFormatter` 宽容接受分隔符差异，导致 `finish_guard_time`
解析比 Android 宽松；已改为固定形状校验 + 规范化回写比对，Mac/Linux 双方 77/0。

**未执行（不得写成通过）**：

| 项目 | 原因 |
|---|---|
| 真机安装/启动/权限与后台行为 | iPhone 未连接；模拟器无蓝牙硬件，不能代替真机 |
| 签名、Archive/IPA、`devicectl` 安装 | 本轮显式 `CODE_SIGNING_ALLOWED=NO`，仓库无 Team/证书/描述文件 |
| iOS 14 运行时 | 仅装 iOS 18.6 模拟器运行时；14.0 只经构建设置与 `MinimumOSVersion` 证实 |

脚本 `scripts/ios/*.sh` 仍使用 `ssh -o BatchMode=yes`；无可用密钥/凭据时立即失败并说明原因。

### 7.2 BLE 网关链路增量（`dengbei14/ios/ble-link/v1`，2026-12-02）

| 项目 | 结果 |
|---|---|
| Mac `swift test`（含 `swift package clean` 重跑） | `Executed 126 tests, with 0 failures`（77 既有 + 49 本次） |
| App 构建与删除 DerivedData 的干净重建 | 两次均 `** BUILD SUCCEEDED **`；干净重建 114 次 `SwiftCompile`、0 error |
| 产物符号（只读） | `BleGatewayClient` 390、`GatewayCoordinator` 430、`GatewayReadEvaluator` 73、`AES128ECB` 131；FFE0/FFE2 常量均在 |
| 真机扫描/连接/读取/0xA1 写入 | **NOT EXECUTED**（真机条件已就绪；实现侧已用开发 Team 签名、安装并启动，真实蓝牙扫描自检通过，网关读取仍待测试者执行） |
| 后台/锁屏读取 | **NOT EXECUTED**；本增量未注册 BGTask，后台不承诺节拍 |

原始输出：`evidence/ios_local_data_20261202/`（`verification_note_ble_link.md`、`checks.txt`、`mac/`）。
真机条件就绪后的实现侧自检（签名/安装/启动/真实蓝牙扫描）见 `evidence/ios_ble_device_20261202/`，
**不代表**真实网关读取与 0xA1 写入已验收。
实现边界：解码后的整批读数经 `GatewayCoordinator.onReadings` 交付，入库/报警/上报由后续读数管线增量接入；
本增量不写库、不发送 MQTT/HTTP。

### 7.3 MQTT 与上传增量（`mqtt-upload/v1`，2026-12-03）

| 项目 | 结果 |
|---|---|
| Mac `swift test`（含 `swift package clean`） | `Executed 175 tests, with 0 failures` |
| App Debug 构建与 `clean build` | 两次 `** BUILD SUCCEEDED **`（0 error） |
| 产物 | MQTT/上传/管线符号、服务器地址字面量、`jd-ca.crt`（1512 B）均存在 |
| MQTT TLS/CONNACK（模拟器 + 占位编码） | TLS 握手成功（随包 CA），CONNACK 拒绝 → 认证失败；用例 `TEST SUCCEEDED` |
| MQTT 真机 | 手机到 8883 `EHOSTUNREACH` → 断网（不是 TLS 失败）；另外真机网络条件未满足 |
| 真实上传 | **NOT EXECUTED**：`registerphone` 尚无入口（账户增量未交付），未向生产写测试数据 |

原始输出：`evidence/ios_mqtt_upload_20261202/`（`verification_note.md`、`logs/`、`attachments/`）。

## 8. 已知差异与限制（有意为之，不写成通过）

- iOS 不能用蓝牙 MAC 连接外设，使用系统 `CBPeripheral.identifier`；与 Android 按 MAC 直连不同；
- 180 s 轮询只在 App 前台承诺；后台依赖 `bluetooth-central`/BGTask 尽力触发，不承诺固定节拍；
- 后台/锁屏的循环响铃与震动不保证；没有 critical alert entitlement，不假设强提醒必达；
- 守护倒计时按真实剩余秒实现，**不复刻** Android 恢复时约 60 倍的已知缺陷；
- 删除设备会立即移除卡片（Android 目前留到重启）；新设备不把全局参数复制成每设备快照（解析时回退）；
- BLE 用 `CBPeripheral.identifier` 连接（不用 MAC）；不 requestMtu，不存在 `MTU_TOO_SMALL`；
  后台不注册 BGTask，进入后台停止 180 s 定时器并在回前台时补读；0xA1 无响应写只记“已发送”；
- 读数已按守护门控入库/展示并接入报警；未收到仍显示 `--`，不显示“离线”、光照值或上报原因；
- 后台/锁屏/勿扰不保证循环音与震动；无 critical alert entitlement；已投递通知不可撤回；
- 真机受控报警/音频/震动/通知动作尚未执行（本增量无受控读数入口，待 fixture 增量后复测）；
- “不同意即退出”用 `exit(0)` 实现，属产品要求与平台惯例的冲突点，存在审核风险；
- 账号、参数编辑、报告生成等入口仍为后续增量；可见但未接线处均有明确说明，
  不提供假的成功路径，也不写入伪造状态。
- 模拟器 UI 自检曾发现 SwiftUI 根手势导致页签/导航不可点，已改为窗口级手势并复跑通过。

### 7.4 报警与静音增量（`alarm-silence/v1`，2026-12-04）

| 项目 | 结果 |
| --- | --- |
| Mac `swift test` | **228 / 0**（clean 重跑同；新增 53 个报警用例） |
| Debug 构建 / `clean build` | `** BUILD SUCCEEDED **` |
| 产物 | `alarm.wav` 44 144 B 已随包；Alarm 符号存在；CA 仍 1 512 B |
| 模拟器 UI 自检 | `testGatewayScanUnavailableStateIsVisible` → `TEST SUCCEEDED` |
| 真机签名/安装/启动 | 成功（加入报警模块后启动无崩溃） |
| 真机报警/静音受控检查 | **NOT EXECUTED**（无受控读数入口） |
| `IOS-MQTT-01` / `IOS-UPL-01` | **NOT EXECUTED (APPROVED_DEFERRED)** |
| 独立复验 D1–D5 修复 | 通知失败不再谎报成功、音频缺失降级、通知点击回首页、先静音再关守护、×10 半值舍入对齐 |

证据：`evidence/ios_alarm_silence_20261203/verification_note.md`（§9 独立复验 D1–D5 修复）。

### 7.5 界面与交互对等增量（`ui-parity/v1`，2026-12-07）

| 项目 | 结果 |
| --- | --- |
| Core `swift test` | **234 / 0**（新增 UI 规则/报告生成 6 项） |
| Debug 构建 / `clean build` | `** BUILD SUCCEEDED **` |
| 结构检查 | 86 个 Swift 文件，0 失败 |
| 模拟器 UI（浅色/深色） | 导航/空态用例 `TEST SUCCEEDED` |
| 真机 iPhone 13 UI | 导航/空态用例 `TEST SUCCEEDED`（截图见证据目录） |
| 有数据态/真实账户/扫码/真机深色 | **NOT EXECUTED**（无网关数据/测试账号/实物条件） |
| F-UI-01 同行按钮串扰 | 已修复（BorderlessButtonStyle + 扫码页关闭）；真机/模拟器隔离用例通过 |

证据：`evidence/ios_ui_parity_20261207/verification_note.md`、`screenshots/`。

### 7.6 早起报告与后台任务增量（`report-background/v1`，2026-12-13）

| 项目 | 结果 |
| --- | --- |
| Core `swift test` | **244 / 0**（ReportWindow 7 + 报告多设备/阈值/无样本 3） |
| Debug 构建 / `clean build` | `** BUILD SUCCEEDED **` |
| 模拟器手动生成/进度禁用 | `TEST SUCCEEDED` |
| 真机进度用例 | **NOT EXECUTED**（XCTest 自动化初始化超时，非产品断言） |
| 真机 BGTask 实际触发 | **NOT TRIGGERED**（观察窗口内未运行） |
| `IOS-MQTT-01` / `IOS-UPL-01` | **NOT EXECUTED (APPROVED_DEFERRED)** |

证据：`evidence/ios_report_background_20261213/verification_note.md`。

## 9. 敏感信息约束

AES 密钥、MQTT 口令与 CA 证书按 Android 现有值在实现源码中保留（本增量尚未写入这些值），
不进入文档、日志、截图或证据；日志只记录状态、长度、终态与设备标识后 4 位，不打印密文或凭据。
