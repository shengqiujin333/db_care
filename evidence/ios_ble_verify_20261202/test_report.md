# iOS BLE 网关链路 独立复验报告（ios/ble-link/v1）

- 结论：**TEST_FAIL**
- failure_cause：`MEASURED_DEFECT`
- 被验实现：Git `06cd7a5`（role: ios_engineer），`artifacts/ios_implementation.md` 任务项 3
- 复验角色：software_tester / software_verification（独立脚本、独立用例、Mac 实机执行）
- 复验日期：2026-12-02（Mac 本地时间 18:25–18:44）
- 证据目录：`evidence/ios_ble_verify_20261202/`

---

## 1. 被测对象与环境

| 项 | 值 |
|---|---|
| 源提交 | `06cd7a5`（工作区与本证据一致；`git status` 仅含本证据目录） |
| Mac | `mac@192.168.0.100`（操作者既有授权；口令仅从环境变量读取，未写入仓库/日志） |
| macOS / Xcode | 15.5 (24F74) / Xcode 16.4 (16F6)，iPhoneOS SDK 18.5 |
| 模拟器 | iPhone 16 Pro，iOS 18.6 (22G86)，`99E3934E-56AC-4B55-B468-EAD0E9ED2DA7` |
| 源一致性 | 99 个文件（`ios/` 92 + `scripts/ios` 3 + 本证据测试 4）逐文件 SHA-256 与工作区一致，0 差异 |
| iPhone | **未连接**：`xcrun devicectl list devices` → `No devices found.`；`xctrace` 仅列出 Mac 与模拟器 |
| 签名 | **无**：`security find-identity -v -p codesigning` → `0 valid identities found` |

## 2. 已执行且通过的项目

| # | 检查 | 命令/方法 | 结果 | 证据 |
|---|---|---|---|---|
| 1 | 产品宿主测试（清空 `.build`） | `swift test` | **126 tests, 0 failures**（77 既有 + 49 本次） | `logs/mac_core_swift_test_126_pass.log` |
| 2 | 独立验证包（仅路径依赖 AiShouHuCore） | `swift test` | **22 tests, 0 failures** | `logs/independent_final_pass.log` |
| 3 | 工程列表 | `xcodebuild -list` | 退出 0；Schemes `AiShouHu`、`AiShouHuCore` | `logs/mac_xcodebuild_list.log` |
| 4 | App 目标构建 | `xcodebuild … generic/platform=iOS CODE_SIGNING_ALLOWED=NO build` | **BUILD SUCCEEDED** | `logs/mac_xcodebuild_app_debug.log` |
| 5 | 模拟器构建 | 同一工程 `platform=iOS Simulator`（复用已解析 SPM 检出） | **BUILD SUCCEEDED** | `logs/mac_simulator_build.log` |
| 6 | 静态兼容核对 | `python evidence/ios_ble_verify_20261202/static_checks.py` | **23/23 通过**（GATT/0xA1/超时/写类型/生命周期/无 MTU；见第 5 节） | `logs/static_checks_output.txt` |
| 7 | AES 密钥与 Android 同值 | 逐字节比对（**只输出 MATCH，不打印密钥**） | **MATCH，16 B** | 第 5 节 |
| 8 | 确定性解码 | 独立 OpenSSL 生成密文 + 公开 API 断言 | 负温、大端、占位、合法 0.0、尾块、N=0、F10 长度不足等全部通过 | `logs/independent_final_pass.log` |

独立用例覆盖（22 项，全部使用自建测试密钥，不触碰产品密钥）：

- state_order：空读回调 → READ_INVALID（无 reason）；读回调非对齐（1/15/17/20/31 B）→ READ_INCOMPLETE；
  直接解密非对齐 → READ_INVALID/CIPHERTEXT_NOT_ALIGNED；非法密钥 → READ_INVALID/DECRYPT_FAILED；
  短头 → READ_INVALID/FRAME_TOO_SHORT；N=0 → GATEWAY_NO_DEVICE；N=2 实际 32 B（16 对齐但不足 48 B）
  → READ_INCOMPLETE/LENGTH_MISMATCH 且不出现 MTU 终态；全占位 → GATEWAY_NO_DATA；单一/混合有效块 → DATA_OK。
- 解码：设备块 ID 4 B、RH u16be、T s16be、负温 −5.0 ℃、只除 10 一次；合法绑定 ID 的 0.0/0.0 保留；
  8 B 全零占位跳过；尾块按 N 忽略（48 B 只消费 1 块）；未知 ID 保留在快照。
- 0xA1：`[0xA1,count,4B×ids]`、去重保序、9 台 38 B、10 台拒绝、非法/空拒绝、写长度边界。
- 发现：FFE0 优先 → RSSI 降序 → 标识升序、同标识去重、名称/后 4 位展示、10 s 超时参数。
- 调度：首轮立即、180 s 周期边界（179→false，180→true）、立即触发来源、重置。
- 转发：合法载荷 `epoch:temps:humis`；无绑定/数量不符/未知 ID/重复/顺序不符/全占位分别拒绝。
- 诊断：终态、实际/期望字节、devCount、占位数、耗时、标识后 4 位；无密文/密钥。

## 3. 实测缺陷（阻断本项通过）

### D1. 视图未观察 `GatewayCoordinator`，扫描/链路状态在界面上不更新

**当前版本**：`06cd7a5`。**入口**：iPhone 16 Pro / iOS 18.6 模拟器，App `com.jinyuni.aishouhu`，页面“我的 → 网关与上传设置”。

**复现步骤**：

1. 全新安装并同意隐私；进入“我的 → 网关与上传设置”，界面显示“尚未开始扫描”。
2. 点击“开始扫描”（按钮事件已合成，见日志 `Tap "开始扫描" Button … Synthesize event`）。
3. 等待 3 秒。模型侧 `GatewayCoordinator.startScan` 必然把 `scan` 置为 `.scanningFiltered`
   或 `.bluetoothOff/.permissionDenied/.scanFailed` 之一（`BleGatewayClient.startScan` 同步分支/回调）。
4. 实际界面仍显示“尚未开始扫描”；点击前后两张截图为**同一字节数 332280**，层级树中仍只有
   `Button '开始扫描'` 与 `StaticText '尚未开始扫描'`，六种可区分状态文案均不存在。

**预期**：至少出现“正在搜索附近网关… / 蓝牙未开启… / 缺少蓝牙权限… / 扫描失败… / 扫描结束…”之一
（`GatewaySettingsView` 已实现这些文案与候选列表）。

**实际**：界面停留在初始值，未观察到任何 `GatewayCoordinator.@Published` 变化；候选名称/RSSI/后 4 位、
链路终态、最近读取诊断、绑定写入结果、容量提示同样依赖这些属性，均不会在本页刷新。

**根因证据（静态）**：

- `AppState` 中 `let gateway: GatewayCoordinator` 为普通属性，未转发 `objectWillChange`；
- `GatewaySettingsView`/`HomeView` 用 `@EnvironmentObject appState` 读取 `appState.gateway.*`，
  没有 `@ObservedObject/@StateObject` 观察 `GatewayCoordinator`；
- `static_checks.py` 对此三项逐一通过（即确认缺口存在），扫描行为另由模拟器实测确认。

**复现输入与原始证据**：

- 用例：`uitest_harness_tester/TesterUITests/TesterShellUITests.swift` 的
  `testGatewayScanUnavailableStateIsVisible`（断言“离开初始态并出现任一可区分状态”）。
- `logs/uitest_final_scan_state_not_reflected.log`（`XCTAssertFalse failed - 界面仍停留在“尚未开始扫描”`）。
- `logs/uitest_final_scan_state_not_reflected.log` 同次运行的层级树：
  `Button '开始扫描'`、`StaticText '尚未开始扫描'`。
- `screenshots/B1_gateway_settings_before_scan.png` 与 `B2_scan_state_not_reflected.png`（字节数相同）。

**建议修复边界（交实现）**：让页面真正观察网关状态，例如将 `GatewayCoordinator` 作为
`@ObservedObject/@StateObject` 注入，或在 `AppState` 中转发 `gateway.objectWillChange`
（`localData` 同样存在该问题，见前次 local-data 报告的范围外观察）。修复后重跑同一模拟器用例，
并补真机扫描/保存/读取复验。不得以“数据层已计算正确”替代界面可观察结果。

### D2. “合法未知 ID 本地展示”未落地（读数无消费者）

- 解码层已保留未知合法 ID（独立用例通过），整批转发拒绝未知 ID（独立用例通过）。
- 但 App 侧 `GatewayCoordinator.onReadings` **没有任何赋值消费者**（静态检查 `assignments=0`），
  读数既不展示也不入库；验收条“合法未知 ID 本地展示但不误归因”在当前版本无法观察。
- 实现记录自述“读数仍不进库/不展示（onReadings 目前无消费者）”。若产品将该展示归入后续读数管线，
  请由审批范围明确；按当前验收文本，本项不能据此判通过。

## 4. 未执行（条件缺失，不得用模拟替代）

| 验收项 | 状态 | 实际条件 |
|---|---|---|
| 真实网关扫描/保存/清除（IOS-GW-01） | NOT EXECUTED | iPhone 未连接、无签名身份；模拟器无蓝牙硬件 |
| 真实 FFE2 读取终态（IOS-RD-01/F01） | NOT EXECUTED | 同上；网关供电/无线链路未验证 |
| 真实 0xA1 写入与 withResponse/withoutResponse 分支 | NOT EXECUTED | 同上 |
| 180 s 前台节拍、前台/保存/守护立即触发的真机行为 | NOT EXECUTED | 需要真机 |
| 后台/锁屏 bluetooth-central 行为 | NOT EXECUTED | 需要真机与时间窗口；本增量未注册 BGAppRefresh（实现自述 D-9） |
| 真机负温/多设备/未知 ID | NOT EXECUTED | 需要真实网关数据；不得用 Android 记录替代 |

修复 D1 后，真实网关读取仍需操作者连接 iPhone、提供可用签名/Team 并使网关在线；本报告不把这些项目写成通过。

## 5. 静态兼容核对（`logs/static_checks_output.txt`，23/23）

- GATT UUID：`0000FFE0 / FFE2 / FFE3 -0000-1000-8000-00805F9B34FB` 与 Android `GatewayDiscovery.kt`/`MqtttService.kt` 一致。
- AES-128 密钥与 Android `APP_AES_KEY16` **逐字节相同（MATCH，16 B；密钥值未输出到任何证据/日志）**。
- 生产 Swift 无 `requestMtu(` 调用；`GatewayLinkState` 无 `MTU_TOO_SMALL`；共 11 个设计终态。
- 扫描 10 s、连接 12 s、读 8 s、写 5 s；0xA1 操作码 0xA1、上限 9、ID 4 B；单包 `[0xA1,count,ids…]`。
- `withResponse` 优先、仅 `writeWithoutResponse` 时降级；用 `maximumWriteValueLength(for:)` 检查；
  每次 FFE2 回调后写一次（成功/占位/拒绝），无绑定不写；发现不自动连接。
- 保存写 `gateway_peripheral_identifier`；清除同时删标识/名称且无默认回退；页面销毁 `onDisappear` 停扫描；
  前台/保存/守护启动/手动立即触发；180 s 前台定时器。
- 日志结构化字段齐全且不含密文/密钥（独立用例断言）。
- 观察缺口静态佐证：`GatewayCoordinator/LocalDataStore` 未被任何视图以 `@ObservedObject/@StateObject` 持有；
  `AppState.gateway` 为 `let` 且无 `objectWillChange` 转发；`onReadings` 无消费者。

## 6. 测试侧工具性失败与修复（均已复跑）

| # | 现象 | 归属 | 修复 |
|---|---|---|---|
| 1 | 独立测试在属性初始化器中调用实例函数 `hex`，编译失败 | 测试脚本 | 改为文件级 `hexToBytes` |
| 2 | `XCTAssertEqual(Optional<Double>, …, accuracy:)` 编译失败 | 测试脚本 | 先 `XCTUnwrap` 再比较 |
| 3 | 测试向量把 `-5`（x10）误标为 −5.0 ℃，实际应为 −0.5 ℃ | 测试数据 | 修正预期为 −0.5；产品解码正确 |
| 4 | 模拟器 UI 用例首版只断言“蓝牙未开启”文案，无法区分模拟器实际 CoreBluetooth 分支 | 测试鲁棒性 | 改为“离开初始态且出现任一可区分状态”，结果仍失败，缺陷与底层分支无关 |

只修改测试脚本/测试数据，未改产品源码、断言预期或验收判据。

## 7. 范围与安全

- `06cd7a5` 只改 `ios/`、`artifacts/ios_implementation.md`、`evidence/ios_local_data_20261202/` 与 `file_manifest.txt`；
  **未改 Android/固件/网关/服务源码**。
- 证据与日志未包含 AES 密钥、MQTT 口令、CA 私钥、完整账号或密文；密钥比较仅输出 MATCH。
- `file_manifest.txt` 已登记本证据目录全部文件；只读核对见 `verify_manifest_consistency.py`（0 缺失/0 重复/0 未登记）。

## 8. 复现命令

```
MAC_SSH_PASSWORD=… python evidence/ios_ble_verify_20261202/mac_source_sync_check.py
# Mac:
cd ios/Packages/AiShouHuCore && rm -rf .build && swift test
cd evidence/ios_ble_verify_20261202/independent_tests && rm -rf .build && swift test
xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath /tmp/aishouhu_localdata_dd \
  -disableAutomaticPackageResolution CODE_SIGNING_ALLOWED=NO build
python evidence/ios_ble_verify_20261202/static_checks.py
bash evidence/ios_ble_verify_20261202/uitest_harness_tester/run_ble_uitests.sh   # 需模拟器
```

## 9. 证据索引

```
logs/mac_core_swift_test_126_pass.log            # 126/0
logs/independent_final_pass.log                  # 22/0
logs/independent_attempt1_compile_error.log
logs/independent_attempt2_compile_error.log
logs/independent_attempt3_expectation_error.log
logs/mac_xcodebuild_list.log
logs/mac_xcodebuild_app_debug.log                # BUILD SUCCEEDED
logs/mac_simulator_build.log                     # BUILD SUCCEEDED
logs/static_checks_output.txt                    # 23/23
logs/uitest_attempt1_specific_message.log
logs/uitest_final_scan_state_not_reflected.log   # 缺陷复现
logs/gateway_settings_hierarchy_after_scan_tap.txt
screenshots/B1_gateway_settings_before_scan.png
screenshots/B2_scan_state_not_reflected.png      # 与 B1 字节数相同（无重绘）
```
