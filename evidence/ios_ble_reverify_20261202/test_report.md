# iOS BLE 网关链路 复验报告（修复后 + 真机条件核查）

- 结论：**TEST_FAIL**
- failure_cause：`EXTERNAL_CONDITION_UNEXECUTED`
- 被验实现：Git `c24e480`（修复提交；首次交付 `06cd7a5` 已于前轮 `TEST_FAIL/MEASURED_DEFECT`）
- 复验角色：software_tester / software_verification
- 复验日期：2026-12-02（Mac 本地时间 19:50–20:05；人工回复“已准备好”后重新核查条件）
- 证据目录：`evidence/ios_ble_reverify_20261202/`
- 前轮证据：`evidence/ios_ble_verify_20261202/test_report.md`（D1/D2 缺陷与复现）

---

## 1. 结论摘要

1. 前轮实测缺陷 **D1（视图不观察 `GatewayCoordinator`）** 已在 `c24e480` 修复并经同一模拟器用例复验通过。
2. 前轮缺陷 **D2（读数无本地展示消费者）** 已新增 `GatewayReadingDisplayStore` 并接入 `GatewayCoordinator/HomeView`；
   宿主与静态核对通过。真实数据下的界面展示仍需真机。
3. 操作者回复“已准备好”后，实际核查**未满足**真机测试条件：iPhone 仍未与 Mac 配对、无代码签名身份/描述文件、
   Xcode 无 Team 配置；安装尝试以配对错误失败。因此验收要求的真实网关扫描/FFE2 读取/0xA1 写入仍 **NOT EXECUTED**。
4. 本轮未测出新的产品缺陷；结论为外部条件未具备（非实现反馈项）。

## 2. 已执行并通过（当前版本 `c24e480`）

| # | 检查 | 命令/方法 | 结果 | 证据 |
|---|---|---|---|---|
| 1 | 源一致性 | SFTP 逐文件 SHA-256 | **107 文件一致**（ios 94 + scripts 3 + 证据测试 10） | `mac_source_sync_check.py` 输出 |
| 2 | 产品宿主测试（清空 `.build`） | `swift test` | **133 tests / 0 failures** | `logs/mac_core_swift_test_133_pass.log` |
| 3 | 独立验证包（BLE 22 + 展示 3） | `swift test` | **25 tests / 0 failures** | `logs/independent_final_pass_25.log` |
| 4 | App 目标构建 | `xcodebuild … generic/platform=iOS CODE_SIGNING_ALLOWED=NO build` | **BUILD SUCCEEDED** | `logs/mac_xcodebuild_app_debug.log` |
| 5 | 静态兼容/修复核对 | `python …/static_checks.py` | **24/24 通过** | `logs/static_checks_output.txt` |
| 6 | D1 原失败用例重跑 | 独立 XCUITest，iPhone 16 Pro / iOS 18.6 模拟器 | **TEST SUCCEEDED**；点击“开始扫描”后显示“蓝牙未开启：请打开系统蓝牙后重试” | `logs/uitest_scan_state_fixed_pass.log`、`screenshots/B1…png`、`screenshots/B2…png` |

### 2.1 D1 修复核对

- `AppState` 订阅并转发 `localData.objectWillChange` / `gateway.objectWillChange` 到 `AppState.objectWillChange`
  （静态检查通过）。
- 原失败用例 `testGatewayScanUnavailableStateIsVisible` 原样重跑通过；截图 B1 331963 B → B2 337393 B（发生重绘），
  页面显示可区分的蓝牙不可用状态，不再是“尚未开始扫描”。

### 2.2 D2 修复核对（宿主/静态层）

- `GatewayReadingDisplayStore`：同设备覆盖、不按值去重、绑定顺序取用、未知 ID 分离、删除清理；
  独立 3 项用例全部通过（负温 −5.0、0.0 合法值、湿度取整、未知 ID 保留）。
- `GatewayCoordinator.readingsByDevice` 发布；`HomeView` 卡片/详情读取并渲染，未绑定 ID 单独分区
  “未绑定设备（仅本地展示）”；`LocalDataStore.onDeviceRemoved` 清理该设备展示读数。
- 真实网关数据下的实际界面展示 **NOT EXECUTED**（需真机读取；不以模拟/夹具替代）。

## 3. 人工“已准备好”后的条件核查（未通过）

| 条件 | 实际观察 | 证据 |
|---|---|---|
| iPhone 连接 | 设备可见：`iPhone14,5` / iOS `17.6.1`，wired | `logs/iphone_readiness_after_ready.log` |
| iPhone 配对 | `pairingState: unpaired`、`ddiServicesAvailable: false`、`tunnelState: disconnected` | 同上 |
| 开发者安装 | `devicectl device install app …` 退出 1：`The device must be paired before it can be connected. (RemotePairingError error 2)` | 同上 |
| 代码签名 | `security find-identity -v -p codesigning` → **0 valid identities found** | 同上 |
| 签名构建 | `xcodebuild … -allowProvisioningUpdates build` 退出 65：`Signing for "AiShouHu" requires a development team. Select a development team in the Signing & Capabilities editor.` | `logs/mac_signed_build_attempt.log` |
| 描述文件 | `~/Library/MobileDevice/Provisioning Profiles` → **0** | 同上 |
| Xcode Team | `IDEProvisioningTeams` 配置长度 **0 B** | 同上 |
| 非交互配对 | 当前 `devicectl` 无 `pair` 子命令；配对需操作者在 Mac/iPhone 上确认信任与开发者模式 | 同上 |
| 网关 | 电源、无线链路、与 iPhone 的蓝牙可达性未确认；无法在未安装 App 前探测 | — |

因此以下验收项 **NOT EXECUTED**，不得以模拟器或 Android 记录替代：

- 真实扫描/保存/清除（FFE0 过滤与扩大搜索、候选名称/RSSI/标识后 4 位、identifier 持久化）；
- 连接 FFE0、read FFE2、真实 state_order 终态与 actual/expected、真实负温/多设备/未知 ID；
- 0xA1 写入（withResponse/withoutResponse、maximumWriteValueLength、每次读取后写入一次）；
- 180 s 前台节拍、前台/保存/守护立即触发、后台 bluetooth-central 行为；
- 真实读数下的卡片/详情/未绑定 ID 展示。

## 4. 判定

- 前轮 D1/D2 在宿主与模拟器可测范围内已修复并复验通过（`133/0`、独立 `25/0`、原失败用例 `TEST SUCCEEDED`）。
- 操作者声明的真机条件经实际核查不成立：设备未配对、无签名身份/描述文件、无 Xcode Team；无法安装当前构建。
- 本轮未测出新的产品缺陷；真机所需能力的真实入口未完成。按契约返回
  `TEST_FAIL` + `failure_cause=EXTERNAL_CONDITION_UNEXECUTED`，交 Runtime 处置，不将外部条件缺失误作实现缺陷。

## 5. 恢复测试所需操作（外部条件）

1. 在 Mac 上完成 iPhone 信任配对（Xcode → Window → Devices and Simulators，或在 iPhone 上确认“信任此电脑”），
   并启用 iPhone 设置 → 隐私与安全性 → 开发者模式。
2. 在 Xcode 登录 Apple ID 并配置可用的开发 Team/证书/描述文件（或提供已签名 IPA）；当前无任何签名身份。
3. 给网关供电并置于 iPhone 附近，确保可由 App 的 FFE0 扫描发现。
4. 完成后回复“已准备好”；将在同一 `IOS-RD-01-REAL-DEVICE` 项复测并保留证据。

## 6. 测试侧工具性失败

- 新增 `GatewayReadingDisplayIndependentTests` 首次编译因 `Optional<Double>` 与 `accuracy:` 不匹配失败；
  改为 `XCTUnwrap` 后复跑通过（`logs/independent_attempt1_compile_error.log`）。未修改产品源码或判据。

## 7. 范围与安全

- `c24e480` 只改 `ios/`、`artifacts/ios_implementation.md`、实现侧证据与 `file_manifest.txt`；
  **未改 Android/固件/网关/服务源码**。
- 证据与日志不含 AES 密钥、MQTT 口令、CA 私钥、完整账号或密文；密钥比较只输出 MATCH（前轮静态检查）。
- 本证据目录全部文件已登记 `file_manifest.txt`，只读一致性核对为 0 缺失/0 重复/0 未登记。
- 修正 1 条实现侧清单残留：`evidence/ios_local_data_20261202/mac/xcodebuild_clean_deriveddata.log`
  在 `c24e480` 已删除（实现记录亦注明），Git 未跟踪且磁盘不存在，但 `file_manifest.txt` 仍保留该行；
  本轮按“文件实际删除”移除该行，未改动任何产品源码或证据内容。

## 8. 证据索引

```
logs/mac_core_swift_test_133_pass.log            # 133/0
logs/independent_final_pass_25.log                # 25/0
logs/independent_attempt1_compile_error.log
logs/mac_xcodebuild_list.log
logs/mac_xcodebuild_app_debug.log                 # BUILD SUCCEEDED
logs/mac_simulator_build.log                      # BUILD SUCCEEDED
logs/static_checks_output.txt                     # 24/24
logs/uitest_scan_state_fixed_pass.log             # 原失败用例现通过
logs/iphone_device_details.log
logs/iphone_install_attempt_unpaired.log
logs/iphone_readiness_after_ready.log             # 人工 READY 后条件核查（未通过）
logs/mac_signed_build_attempt.log                 # 无 Team 的签名构建失败（外部条件）
screenshots/B1_gateway_settings_before_scan.png
screenshots/B2_scan_state_reflected.png           # 状态已显示（发生重绘）
```
