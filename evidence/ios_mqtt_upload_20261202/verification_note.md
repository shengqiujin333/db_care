# iOS MQTT 与云上传（`dengbei14/ios/mqtt-upload/v1`）实现证据

日期：2026-12-03（Mac/设备本地时间）
角色：iOS 工程（实现侧自检；不替代软件测试的独立验收）

## 1. 范围与实现

- Core（`AiShouHuCore/Cloud/`）：
  - `CloudConfig`：`ssl://8.140.23.253:8883`、`http://8.140.23.253:5000`、`/upload_data`、keepalive 20、CA 资源名；
  - `MqttRouting`：平台编码 → 分支（空=`unconfigured` 不连接；`1010` 前缀=`subscribe` 且不启动 BLE 轮询；否则 `publishBle`）、
    `/<mac>/a/r0`、`/<mac>/a/r1`、`/<mac>/a/s0`、随机 clientId、用户名/密码规则（口令不写日志）、状态/校准载荷
    `<guardaction>,<epoch_ms>,3.1,...,1`；
  - `ReadingAttribution`：入站 `<epoch>:<temps>:<humis>` 严格归因（三段、正 epoch、有限数值、数量等于绑定数、拒整批）；
  - `UploadPayload`：`phone/mac/readings[devId,time,temperature,humidity]`，单位不再二次缩放，无 token/Authorization；
  - `UploadStatus` + `KeyValueUploadStatusStore`：与 Android 同名键 `upload_blocked_reason/at`、`upload_last_status`、`upload_pending_count`；
  - `UploadCoordinator`：门控（守护中 + registerphone）→ 幂等入队 → 取批（≤50、attempts<20）→ 2xx 删除 /
    408/429/5xx/网络退避（60→1800）→ 401/403/其他 4xx park + 全局暂停 → 手动重试恢复；
  - `BundledCA`：PEM/DER 解析（修复 CRLF 的 Swift Character 陷阱：CRLF 是一个 grapheme，按 `"\n"` 拆分无效）。
- App：
  - `Platform/MQTT/MqttCloudClient.swift`：CocoaMQTT 3.1.1（2.4.2），TLS 1.2 + `trustedServerCertificates`
    （随包 CA，`usesSystemTrustStore=false`，不关闭校验）；keepalive 20、QoS1、cleanSession、随机 clientId、自动重连；
    发布/订阅二选一；离线仅保留最近 1 批；入站同 epoch 去重；状态发布镜像 Android；
    CocoaMQTT 回调统一切回主线程（否则 `@Published` 不刷新）；
  - `Platform/Cloud/UploadService.swift` + `UrlSessionUploadTransport`：URLSession POST，按 HTTP 状态分类；
    DEBUG 下支持 `IOS-UPLOAD-BASE-URL` 指向本机桩（Release 不包含）；
  - `Platform/Reading/ReadingPipeline.swift`：BLE 与 MQTT 共用的读数管线（报警钩子 → 按守护写库 → 上传入队 → 展示）；
  - `AppState`：组合 `localData/readings/upload/gateway/mqtt`，前台激活、隐私同意后启动；转发嵌套 `objectWillChange`；
  - `GatewaySettingsView`：网关编码（12 位，保存/清除）、MQTT 状态（含 CONNACK/失败阶段）、上传待发/阻塞/重试；
  - `ProfileView`：网关编码与 MQTT 状态行；
  - 资源：`jd-ca.crt` 原样复制（1512 B，MD5 `f1a8212e…`），加入 Resources。

## 2. 宿主测试（Mac，同一份源码）

- `swift test`：**174 tests, 0 failures**（含 `swift package clean` 重跑）。
  本次新增 41 项：`MqttRoutingTests`(8)、`ReadingAttributionTests`(9)、`UploadPayloadTests`(5)、`UploadStatusTests`(3)、
  `UploadCoordinatorTests`(13)、`BundledCATests`(3) 等。
- App Debug 构建与 `clean build`：两次 `** BUILD SUCCEEDED **`（0 error；干净重建 124 次 SwiftCompile）。
- 产物核对：`MqttCloudClient`/`UploadService`/`ReadingPipeline` 符号存在；`8.140.23.253` 字面量存在；
  `AiShouHu.app/jd-ca.crt` 1512 B。

原始输出：`evidence/ios_local_data_20261202/mac/`（`swift_test_mac*.log`、`xcodebuild_app_debug*.log`、
`built_app_inspection.log`）。

## 3. MQTT TLS / CONNACK 实测

条件：iPhone 13（iOS 17.6.1）已配对、开发 Team 签名安装成功；平台编码使用**无业务含义的占位值**
`000000000001`（不声称业务认证成功）。测试为新增的 `testMqttTlsAndConnAckNegative`（测试工程副本，
`harness/`，只读复制自软件测试者工程后追加）。

| 环境 | 结果 | 说明 |
|---|---|---|
| iPhone 13 真机 | **断网**（`NSPOSIXErrorDomain 65` = EHOSTUNREACH） | 手机当前网络无法到达 `8.140.23.253:8883`；这是外部网络条件，不是 TLS/证书失败，界面已正确归为“断网”而非“TLS 失败” |
| iPhone 16 Pro 模拟器（Mac 网络） | **认证失败** | TLS 握手使用随包 CA 成功完成（若证书校验失败会是“TLS 失败”），CONNACK 拒绝占位用户名/密码 → `authFailed`；证明 TLS 与 CONNACK 分离记录 |
| Mac 网络连通性 | `nc 8.140.23.253 8883` / `5000` 均通，HTTP `/` 返回 404 | 服务器在线，非实现侧网络问题 |
| 协议版本 | 模拟器实测协商 **TLS 1.3**（服务器同时支持 1.2/1.3） | 设计最低要求 TLS 1.2；更高版本不是降级，未关闭/放宽校验 |

**未验证**：真实网关平台编码下的 CONNACK `accept`、发布/订阅业务、真实 0xA1 联动（`ble-link/v1` 已单独验证）、
真机 TLS（受手机网络限制）。

## 4. 云上传实测

- 门控：守护中 + `registerphone` 非空。当前 App 尚无账户/登录 UI（账户属后续增量），设备上 `registerphone` 为空，
  因此**真实 `/upload_data` 未执行**（不能为测试伪造登录或直接写偏好）。
- 已验证（宿主）：载荷字段/单位、2xx/401/403/4xx/408/429/5xx/网络分类、60→1800/20 次退避、
  park/全局暂停/手动重置、门控、幂等、批量 50、阻塞跨实例保持、busy 防并发；`upload_*` 键与 Android 同名。
- 界面：待发条数、最近结果（“HTTP 受理/等待重试/被拒”）、被拒时间、重试上传、门控状态可见。

## 5. 未执行（如实保留）

| 项 | 状态 | 原因 |
|---|---|---|
| 真实平台编码 MQTT 连接/发布/订阅 | NOT EXECUTED | 未提供网关平台编码与可用身份；不用猜测值冒充业务成功 |
| 真机 TLS/CONNACK（`IOS-MQTT-01`） | NOT EXECUTED（真机网络不可达） | 手机到 8883 `EHOSTUNREACH`；模拟器已完成 TLS+CONNACK 分类 |
| 真实 `/upload_data` 2xx/401 等（`IOS-UPL-01`） | NOT EXECUTED | `registerphone` 无入口（账户增量未交付）；未获授权向生产写测试数据 |
| 真实上传状态回读/服务端持久化 | NOT EXECUTED | 2xx 仅代表 HTTP 受理；无回读授权 |

## 6. 复现

```bash
# 宿主测试 + 构建（凭据仅从环境变量读取）
MAC_SSH_PASSWORD=... python evidence/ios_local_data_20261202/run_mac_build_and_tests.py
# 真机签名构建/安装/启动
MAC_SSH_PASSWORD=... MAC_DEV_TEAM=M72X5MLWSN python evidence/ios_ble_device_20261202/run_mac_device_smoke.py
# 真机/模拟器 MQTT 状态自检（测试工程副本见 harness/）
MAC_SSH_PASSWORD=... KEEP_APP_DATA=1 \
  HARNESS_DIR=$PWD/evidence/ios_mqtt_upload_20261202/harness \
  UITEST_NAME=TesterUITests/TesterShellUITests/testMqttTlsAndConnAckNegative \
  python evidence/ios_ble_device_20261202/run_device_uitest.py
MAC_SSH_PASSWORD=... HARNESS_DIR=$PWD/evidence/ios_mqtt_upload_20261202/harness \
  UITEST_NAME=TesterUITests/TesterShellUITests/testMqttTlsAndConnAckNegative \
  python evidence/ios_local_data_20261202/run_ble_uitest.py
```

## 7. 安全

- 未在日志/证据/文档输出 MQTT 口令、AES 密钥、CA 私钥或完整手机号；日志只含 topic/字节数/状态与错误域/码。
- 未关闭/放宽证书校验；CA 缺失或解析失败时拒绝连接（界面“TLS 失败”），不降级系统信任。
- 未改 Android/固件/网关/服务源码；未向生产服务写入测试数据。

## 8. 独立复验缺陷修复（2026-12-03，F1 / F2）

被验版本：`7a7d7f9`；复验报告：`evidence/ios_mqtt_verify_20261202/test_report.md`（TEST_FAIL/MEASURED_DEFECT）。
人工已确认 `IOS-MQTT-01` 与 `IOS-UPL-01` 的真实平台联测本轮跳过（APPROVED_DEFERRED，NOT EXECUTED）；
本节只修源级可证实的 F1，并核对 F2。

### F1 /a/s0 状态帧 guardaction（已修复）

- 初值：`MqttRouting.initialGuardAction = "0"`（对齐 Android `publish_start_data="0"`）；
  `MqttCloudClient.guardAction` 用它初始化，不再以空串开头。
- 动作值：新增 `MqttRouting.guardAction(running:)` → `"1.0"`/`"0.0"`；`AppState.guardStateChanged`
  使用该函数。
- 到期/停止：`LocalDataStore` 新增 `onGuardStateChanged`，在启动成功、停止、倒计时到期（仅当本进程此前为运行中）
  与非法结束时间（同上）时通知；`AppState` 接线到 MQTT 守护动作与上传门控；`HomeView` 不再重复通知。
  冷启动恢复为运行中时保持 `"0"`（与 Android 进程内初值一致），到期才变 `"0.0"`。
- 宿主用例：`MqttRoutingTests.testGuardActionMatchesAndroidInitialAndToggleValues`（初值 0、1.0/0.0 与载荷首字段）。

### F2 publish 返回值判断（复核为无效反馈，非缺陷）

`CocoaMQTT` 2.4.2 源码注释与签名（`cocoamqtt_publish_contract.txt`）：
`publish(_:withString:qos:retained:) -> Int`，QoS0 返回 0、QoS1/2 返回 1...65535、队列满返回 -1。
原实现 `messageId < 0` 有效；为消除歧义改为 `guard messageId >= 0` 并附源码注释，行为不变。

### 修复后回归

| 检查 | 结果 |
|---|---|
| Mac `swift test`（含 clean） | **175 tests, 0 failures** |
| App Debug 构建 + `clean build` | 两次 `BUILD SUCCEEDED` |
| 模拟器 MQTT 占位编码自检（复跑） | TEST SUCCEEDED；TLS 完成、CONNACK 认证失败 |
| 软件测试者上传桩 200（复跑） | TEST SUCCEEDED；`HTTP 受理`、待发 0、桩 1 次 POST、无 Authorization |
| 软件测试者守护到期门控（复跑） | TEST SUCCEEDED；到期前受理、到期后 `未启动/守护未启动` |

日志：`logs/recheck_upload_200.log`、`logs/recheck_guard_expiry.log`。

### 仍未执行（含人工批准的延期，保持 NOT EXECUTED）

- `IOS-MQTT-01` 真实平台联测：真实 TLS/CONNACK（accept）、`/a/r0` 发布/离线补发、1010 入站归因与
  `/a/s0` 状态帧真实下发——**NOT EXECUTED（APPROVED_DEFERRED）**；状态帧字节级复核待条件具备。
- `IOS-UPL-01` 真实 `/upload_data` 响应与持久化——**NOT EXECUTED（APPROVED_DEFERRED）**。
