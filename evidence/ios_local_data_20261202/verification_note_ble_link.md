# iOS BLE 网关链路（`dengbei14/ios/ble-link/v1`）验证状态

日期：2026-12-02
负责角色：iOS 工程
范围：
- Core：`Protocol/AES128ECB.swift`（AES-128/ECB/NoPadding）、`Protocol/GatewayReadEvaluator.swift`
  （state_order 终态、占位/合法 0、actual/expected、诊断行）、`BLE/GatewayCandidate.swift`
  （候选去重排序/扫描阶段）、`BLE/GatewayBindList.swift`（0xA1 单包/容量/写长度）、
  `BLE/GatewayReadScheduler.swift`（180 s 节拍与立即触发）、`Telemetry/GatewayBatchForwarding.swift`
  （整批转发归因）。
- App：`Platform/BLE/BleGatewayClient.swift`（CoreBluetooth 扫描/连接/读 FFE2/写 FFE3）、
  `Platform/BLE/GatewayCoordinator.swift`（保存/清除外设身份、前台节拍、触发）、
  `AppState`/`AiShouHuApp`/`HomeView`/`GatewaySettingsView` 的接线与页面销毁释放。

本记录只描述**实际执行过**的检查。

## 1. Mac 实测（macOS 15.5 / Xcode 16.4 / iPhoneOS SDK 18.5 / Swift 6.1.2）

源码经 SFTP 同步并逐文件 SHA-256 比对（56 个 Swift/Package.swift + `project.pbxproj`，0 差异）。

| 检查 | 命令 | 结果 |
|---|---|---|
| 宿主测试 | `cd ios/Packages/AiShouHuCore && swift test` | 退出 0；`Executed 126 tests, with 0 failures`（77 既有 + 49 本次） |
| 宿主测试（干净） | `swift package clean && swift test` | 退出 0；仍 126/0 |
| App 构建 | `xcodebuild ... -destination "generic/platform=iOS" -derivedDataPath /tmp/aishouhu_localdata_dd CODE_SIGNING_ALLOWED=NO build` | 退出 0；`** BUILD SUCCEEDED **`；0 error |
| App 干净重建 | 删除 DerivedData 后同一命令 | 退出 0；`** BUILD SUCCEEDED **`；114 次 `SwiftCompile`；0 error |
| 产物符号 | `nm` / `strings`（只读） | `BleGatewayClient` 388、`GatewayCoordinator` 424、`GatewayReadEvaluator` 73、`AES128ECB` 131 条符号；`0000FFE0`/`0000FFE2` 各 1 条；仍未签名（本轮不做签名） |

本次新增测试套件（均 0 失败）：`AES128ECBTests` 5（FIPS-197 向量/多块/非法密钥/非对齐）、
`GatewayReadEvaluatorTests` 18（F02/F03/F04/F05/F06/F07/F08/F09/F10/F11/F12/F13/F19 + 尾块 + 诊断行）、
`GatewayBindListTests` 6（0xA1 格式/9-10 台/非法 ID/去重/写长度）、
`GatewayDiscoveryTests` 9（FFE0 优先/RSSI/去重/后缀/扫描阶段/180 s 与立即触发/超时参数）、
`GatewayBatchForwardingTests` 11（数量/未知/重复/顺序/全占位/格式）。

**过程失败（已修复）**：编译期两次失败（`GatewayBindList.Failure` 未 conform `Error`、测试内
`Array(repeating:)` 被推断为 `[Int]`），以及一次 clean 构建因远端 SPM 拉取失败（`Could not resolve
package dependencies`）——重跑成功；这些是实现侧问题，不是产品缺陷。

## 2. 验收覆盖（宿主侧）

| 验收点 | 证据 |
|---|---|
| AES 与 Android 同密钥、ECB/NoPadding、只缩放一次、负温/大端 | `AES128ECBTests`（FIPS-197 C.1/B）、`GatewayReadEvaluatorTests`（-5.0 ℃、0x7FFF/0x8000） |
| state_order 顺序与终态 | 读回调空密文→READ_INVALID、非对齐→READ_INCOMPLETE、直接解密非对齐→READ_INVALID(CIPHERTEXT_NOT_ALIGNED)、解密失败→READ_INVALID(DECRYPT_FAILED)、短头→READ_INVALID(FRAME_TOO_SHORT)、N=0→GATEWAY_NO_DEVICE、长度不足→READ_INCOMPLETE(LENGTH_MISMATCH)、尾块只消费 N、全占位→GATEWAY_NO_DATA、有效→DATA_OK |
| 占位与合法 0.0 | 8 B 全零跳过；`01020304` 的 0.0/0.0 为有效读数 |
| 容量与 0xA1 | 9 台编码 38 B、10 台拒绝（BINDING_CAPACITY_EXCEEDED）、`[0xA1,count,ids…]`、写长度按 `maximumWriteValueLength` 判定 |
| 未知 ID | 保留在快照中（不归因）；整批转发拒绝 `UNKNOWN_ID` |
| 调度 | 180 s 周期；进入前台/保存/启动守护/手动立即触发；停止守护不停止读取（循环与守护解耦） |
| 诊断行 | `link_state=… bytes=… expected=… devCount=… placeholder=… reason=… elapsedMs=… id=<后4位>`，不含密钥/密文 |

## 3. 未执行（缺条件，不声明通过）

| 项目 | 状态 | 原因 |
|---|---|---|
| 真实网关真机读取（IOS-RD-F01、IOS-GW-01 真实扫描/连接、IOS-RD-F16/F18） | NOT EXECUTED | iPhone 未连接；无签名身份；网关供电/蓝牙配对未验证 |
| 0xA1 真机写入确认 | NOT EXECUTED | 同上；withoutResponse 路径只记“已发送”，不作成功断言 |
| 后台/锁屏读取节拍 | NOT EXECUTED | 本增量未注册 BGTask；进入后台即停止 180 s 定时器，回前台立即补读（差异记录） |
| 真实 UI 扫描/保存/清除操作（模拟器无蓝牙硬件） | NOT EXECUTED | 需真机蓝牙；本轮仅验证编译与宿主逻辑 |

## 4. 已知差异/限制（记录，不改 Android）

- iOS 不 `requestMtu`，不产生 `MTU_TOO_SMALL`；读长度只按实际 `characteristic.value` 判定。
- 连接身份是 `CBPeripheral.identifier`（大写 UUID），不使用 MAC；清除后不回退任何默认地址。
- 后台：本增量不注册 BGAppRefresh，不承诺后台 180 s；`bluetooth-central` 用于前台会话与系统事件，
  后续 `report-background/v1` 再评估后台调度。进入后台会取消本轮读取并保留最后终态。
- 解码后的整批读数通过 `GatewayCoordinator.onReadings` 交付，**本增量不入库/不报警/不上报**；
  读数管线由 `mqtt-upload/v1` 与 `alarm-silence/v1` 接入（避免在这里写一半的管线）。
- 0xA1 写入与 Android 一样是单包；`withoutResponse` 无回调，界面显示“已发送（无响应确认）”，
  不伪造网关确认。

## 5. 复现

```bash
# 编译 + 宿主测试 + 干净重建 + 产物符号核对（凭据仅从环境变量读取）
MAC_SSH_PASSWORD=... python evidence/ios_local_data_20261202/run_mac_build_and_tests.py
```

预期：`Executed 133 tests, with 0 failures`；两次 `** BUILD SUCCEEDED **`；产物含 BLE 符号与 FFE0/FFE2 常量。

## 6. 复验缺陷修复（2026-12-02，软件测试 `evidence/ios_ble_verify_20261202/test_report.md` D1/D2）

### D1：视图未观察 `GatewayCoordinator`（扫描/链路状态不刷新）

- 根因：`AppState` 把 `localData`/`gateway` 作为普通 `let` 持有，视图通过 `@EnvironmentObject appState`
  读取它们的 `@Published` 属性，但 `AppState` 未转发嵌套对象的 `objectWillChange`。
- 修复：`AppState.init` 订阅 `localData.objectWillChange` 与 `gateway.objectWillChange`，转发到
  `AppState.objectWillChange`；字段初始化顺序已调整（避免 self 未初始化即捕获）。同一修复同时覆盖
  `LocalDataStore`（前次报告提到的范围外观察缺口）。
- 验证：在 iPhone 16 Pro / iOS 18.6 模拟器上复跑软件测试者既有用例
  `TesterUITests/TesterShellUITests/testGatewayScanUnavailableStateIsVisible`（只读使用其测试工程，未改测试代码），
  **`TEST SUCCEEDED`**；点击“开始扫描”后界面离开“尚未开始扫描”，显示“蓝牙未开启：请打开系统蓝牙后重试”
  （模拟器无蓝牙硬件的降级分支）。截图 `mac_uitest/attachments/B1_gateway_settings_before_scan.png`（331630 B）与
  `B2_scan_state_reflected.png`（336949 B）字节数不同，证明发生了重绘。
  原始日志：`mac_uitest/uitest_scan_state.log`、`simulator_build.log`、`simulator_install.log`。

### D2：合法未知 ID 无本地展示（读数无消费者）

- 修复：新增 Core `GatewayReadingDisplayStore`（内存展示缓存，占位已由解码层跳过、合法未知 ID 保留、
  同设备后到覆盖、不按值去重、可按绑定顺序取用、可分离未知 ID、删除设备时清理）；
  `GatewayCoordinator` 在每轮 `DATA_OK` 后写入并发布 `readingsByDevice`；`HomeView` 卡片按
  “温度一位小数 / 湿度整数 / 最近接收 HH:mm:ss”展示，未收到仍显示 `--`；未绑定但上报过的 ID 单独展示为
  “未绑定设备（仅本地展示）”，注明不参与整批转发、不归因；详情页同步显示最新读数。
- 边界：展示缓存是内存态，**本增量仍不写 SQLite、不报警、不上报**（读数管线由后续增量接入）；
  真机上的未知 ID 显示需要真实网关数据，当前 **NOT EXECUTED**（无 iPhone/网关）。
- 宿主验证：`GatewayReadingDisplayStoreTests` 7 项（覆盖写、0.0 保留、未知 ID 分离、绑定顺序、
  删除、空快照、文本格式），Mac `swift test` **133 tests, 0 failures**。

### 复验后的构建/测试状态

- Mac `swift test`：133/0（含 `swift package clean` 重跑）。
- App Debug 构建与 `clean build`（保留已解析 SPM 检出，`-disableAutomaticPackageResolution`）：
  两次 `** BUILD SUCCEEDED **`，115 次 `SwiftCompile`、0 error。
- 产物符号：`BleGatewayClient` 398、`GatewayCoordinator` 478（含展示缓存）、`GatewayReadEvaluator` 73、
  `AES128ECB` 131；FFE0/FFE2 常量仍在。
- 此前以“删除整个 DerivedData 后重建”作为干净重建，本次因远端 SPM 拉取偶发失败改为
  `xcodebuild clean build`（保留已解析依赖检出），仍清除全部构建产物；旧日志
  `mac/xcodebuild_clean_deriveddata.log` 已删除，避免与当前方法混淆。
