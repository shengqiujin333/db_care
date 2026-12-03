# iOS MQTT 与云上传 独立验证报告（dengbei14/ios/mqtt-upload/v1）

- 结论：**TEST_FAIL**。
- failure_cause：`MEASURED_DEFECT`（源级证实；真实订阅链路受人工延期限制，未在运行中观察下发帧）。
- 人工确认延期：**IOS-MQTT-01（含其中 IOS-UPL-01 真实上传）经操作者确认本轮跳过，记为“未执行”**
  （`deferral_allowed=true`，交付状态 `APPROVED_DEFERRED`）；其余 App 自身功能、宿主、模拟器、
  真机网络与本地桩范围已执行。
- 被验实现：Git `7a7d7f9`（`[role:ios_engineer] Update project work`），
  `artifacts/ios_implementation.md` 任务项 4。
- 验证角色：software_tester / software_verification（独立测试包、独立 UI 桩用例、只读静态核对）。
- 验证日期：2026-12-03（Mac 本地时间 03:10–21:35）。
- 证据目录：`evidence/ios_mqtt_verify_20261202/`。

---

## 1. 被测对象与环境

| 项 | 值 |
|---|---|
| 源提交 | `7a7d7f9`；工作区 `git status` 仅有未跟踪的本证据目录，产品源码无改动 |
| 源一致性 | 本地与 Mac 构建树逐文件 SHA-256：**114/114 一致，0 缺失、0 多出、0 差异**（`logs/source_identity_match.log`） |
| Mac | `mac@192.168.0.100`（操作者既有授权；口令未写入仓库/日志） |
| macOS / Xcode | macOS 15.5 (24F74) / Xcode 16.4 (16F6)，iPhoneOS SDK 18.5 |
| 模拟器 | iPhone 16 Pro，iOS 18.6，`99E3934E-56AC-4B55-B468-EAD0E9ED2DA7` |
| 真机 | iPhone 13，`9933C55E-D770-55AD-8866-A02EFA325B3F`（devicectl），Xcode destination `00008110-001179523E53801E`，Team 既有签名身份可用 |
| 被测服务 | 既有 EMQX `8.140.23.253:8883`（TLS）与 HTTP `8.140.23.253:5000`；Mac/模拟器网络可达，真机网络不可达（见 §4） |
| 上传桩 | 测试侧本地 `127.0.0.1:18080` 假 `/upload_data`，**不是生产服务，不产生任何生产写入** |

## 2. 已执行且通过的项目

| # | 检查 | 方法 | 结果 | 证据 |
|---|---|---|---|---|
| 1 | 产品宿主测试 | Mac `swift test`（AiShouHuCore） | **174 tests, 0 failures** | `logs/mac_core_swift_test_174_pass.log` |
| 2 | 独立验证包 | 独立 SPM 包仅路径依赖交付核 | **21 tests, 0 failures** | `logs/independent_cloud_tests_21_pass.log` |
| 3 | App Debug 构建 | `xcodebuild … generic/platform=iOS CODE_SIGNING_ALLOWED=NO build` | **BUILD SUCCEEDED** | `logs/mac_xcodebuild_app_debug.log` |
| 4 | 真机签名构建/校验/安装 | Team M72X5MLWSN、Apple Development、`codesign --verify --deep --strict` | 构建/签名/安装 exit 0 | `logs/device_signed_build.log`、`logs/device_codesign.log`、`logs/device_install.log` |
| 5 | Release 构建 | `-configuration Release -destination generic/platform=iOS` | **BUILD SUCCEEDED**（arm64；未签名，仅用于产物内容扫描，不是分发 IPA） | `logs/mac_release_build.log` |
| 6 | 正式产物测试开关排除 | Release App 二进制与整包字节扫描 | `IOS-UPLOAD-BASE-URL`/`IOS_TEST_FIXTURE`/`IOS-H-READING`/`IOS-H-FRAME`/`127.0.0.1:18080` **全部 0 次**；Debug 产物仅在 `AiShouHu.debug.dylib` 含 1 次 `IOS-UPLOAD-BASE-URL` | `logs/release_binary_scan.log` |
| 7 | 随包 CA 身份 | Release App 内 `jd-ca.crt` SHA-256 与 Android assets 比对 | **1512 B，SHA-256 相同**（`5c17cf74…aefe1e4`） | `logs/release_app_check.log` |
| 8 | 静态安全核对 | 只读检索（不打印口令/密钥） | 无 Authorization/token/签名头；TLS 固定（`trustedServerCertificates`、`usesSystemTrustStore=false`、`enableSSL=true`）；无关闭/放宽证书校验的开关；证据未出现 MQTT 口令或 CA 私钥 | `logs/static_checks.txt` |
| 9 | ATS 与批准设计一致 | Info.plist 与 `artifacts/ios_architecture.yaml` 对照 | `NSAllowsArbitraryLoads=true`、无 `NSExceptionDomains`，与批准架构 `ats.requirement` 一致（IP 明文无法用 NSExceptionDomains 表达，已在 README 记录风险） | `logs/release_app_check.log`、`logs/static_checks.txt` |
| 10 | App 门控：守护停止不上传 | 模拟器 + 本地桩；种子 `stopped`、已注册手机号、1 条到期待发 | 首页 `未启动`；门控 `守护未启动`；待发 1；桩 **0 次请求**；测试后待发箱 1 行、`attempts=0` | `logs/upload_gate_stopped_*.log`、`logs/upload_gate_stopped_*.txt`、`screenshots/upload_gate_stopped_UG1_*.png` |
| 11 | App 门控：缺 `registerphone` 不上传 | 模拟器 + 本地桩；种子 `no-phone`、守护运行、1 条到期待发 | 门控显示 `守护中`；待发 1；桩 **0 次请求**；测试后待发箱 1 行、`attempts=0`（手机号条件独立关闭门控） | `logs/upload_gate_no_phone_*.log`、`logs/upload_gate_no_phone_*.txt`、`screenshots/upload_gate_no_phone_UG2_*.png` |
| 12 | App 守护到期与门控联动 | 模拟器 + 本地桩；种子 `short-guard`（约 75 s 后到期）+ 1 条待发 | 到期前桩收到 1 次上传并 `HTTP 受理`、待发 0；前台到期后首页 `未启动`、门控 `守护未启动` | `logs/upload_gate_expiry_*.log`、`logs/upload_gate_expiry_*.txt`、`screenshots/upload_gate_expiry_UG3_*.png` |
| 13 | 1010 分支不启动 BLE 轮询 | 模拟器；种子合成 `mac_addr=1010AABBCCDD` 与合成网关标识；无真实网关 | 首页链路详情 `平台编码以 1010 开头：仅 MQTT 订阅，不启动 BLE 轮询`；MQTT 终态 `认证失败`（合成身份被 CONNACK 拒绝；订阅只在 CONNACK accept 后发生，故实际订阅未发生）；桩 0 次请求 | `logs/upload_code1010_*.log`、`logs/upload_code1010_*.txt`、`screenshots/upload_code1010_U1010_*.png` |

独立用例（21 项）覆盖：分支/角色、主题/随机 clientId、凭据规则（不回显后缀）、状态载荷/常量、连接状态可区分、
入站严格归因（合法/尾段/非法整批/绑定顺序不重排）、上传载荷字段与无认证头、HTTP 分类矩阵、退避边界与 20 次上限、
门控关闭、2xx 删除与语义、可重试退避、401 park+阻塞+手动重试、其他 4xx 阻塞、单批 50、忙时串行、
状态键/文案、真实 CA 的 CRLF/DER/垃圾输入、BLE 批次转发拒绝矩阵。

## 3. 真实入口（模拟器）MQTT TLS/CONNACK 结果

用例：`testMqttTlsAndConnAckPlaceholder`（占位 12 位编码 `000000000001`，不声明业务身份）。

| 观察 | 结果 |
|---|---|
| 初始（未配置） | **未配置** |
| 保存编码后终态 | **认证失败** |
| 详情 | `MQTT 认证失败（CONNACK notAuthorized）` |
| 失败阶段 | `connack`（不是 `tls`/`socket`） |
| 清除编码后 | **未配置** |

结论：在 Mac 网络路径上，**TLS 握手已完成**（使用了随包 CA；否则阶段应为 `tls` 或 `socket`），
broker 在 CONNACK 以 `notAuthorized` 拒绝占位身份。该结果只证明 TLS/CA 与状态展示，**不证明业务认证、发布或订阅通过**。
证据：`logs/simulator_mqtt_run_summary.log`、`logs/sim_summary_values.txt`、`logs/sim_hierarchy_mqtt_*.txt`、
`screenshots/sim_M1..M3_*.png`。

## 4. 真实入口（iPhone 13）MQTT 结果

| 观察 | 结果 |
|---|---|
| 初始（未配置） | **未配置** |
| 保存占位编码后 | 状态 `断网` |
| 详情 | `连接断开：NSPOSIXErrorDomain 65`（EHOSTUNREACH） |
| 失败阶段 | `socket` |
| CONNACK 行 | 无（未到达 CONNACK） |
| 清除编码后 | **未配置** |

结论：真机到 `8.140.23.253:8883` 的 TCP 连接不可达，**TLS 握手与 CONNACK 均未到达**。
同一时刻 Mac/模拟器路径可完成 TLS 并收到 CONNACK，说明不是证书/CA 或客户端 TLS 配置失败，而是该 iPhone 当前网络
路径不可达。该结果不能替代真机 TLS/CONNACK 验收，也**不能写成 TLS 成功**。
证据：`logs/device_mqtt_run_summary.log`、`logs/device_summary_values.txt`、`logs/device_hierarchy_mqtt_*.txt`、
`screenshots/device_M1..M3_*.png`。

## 5. 上传链路（App 级，本地假 HTTP 桩）

测试侧直接向模拟器 App 容器写入合成偏好（守护运行中、合成的全零测试手机号、未来结束时间）与一条 v3 待发行，
再以 DEBUG-only `IOS-UPLOAD-BASE-URL` 指向本地桩。**手机号为合成测试值，不是真实用户号码；桩不是生产服务。**

| 场景 | 用例 | 实际观察 | 证据 |
|---|---|---|---|
| 2xx 受理 | `testUploadStubAccepted200` | UI `HTTP 受理`、`最近 HTTP/状态 = OK`、`待发条数 = 0`、`门控 守护中`；桩收到 1 次 `POST /upload_data`，`Content-Type: application/json`，body 字段 `phone/mac/readings[devId,time,temperature,humidity]`，无 `Authorization`；测试后待发箱 0 行 | `logs/upload_stub_200_*.log`、`logs/upload_200_*.txt`、`screenshots/upload_200_U200_upload_accepted.png` |
| 401 拒绝 | `testUploadStubAuthRejected401` | UI `已被拒绝（认证/权限）`、`最近 HTTP/状态 = 401`、`被拒时间 = 12-03 21:00:22`、`待发条数 = 1`、`重试上传` 存在、`门控 守护中`；测试后 DB `1` 行、`attempts=20`、`next_attempt_at=0`；prefs `upload_blocked_reason=AUTH_REJECTED`、`upload_last_status=401`、`upload_pending_count=1` | `logs/upload_stub_401_*.log`、`logs/upload_401_*.txt`、`logs/sim_upload_401_outbox_and_prefs.log`、`screenshots/upload_401_U401_upload_auth_rejected.png` |
| 手动重试 | `testUploadManualRetryTriggersAnotherAttempt` | 点击 `重试上传` 后桩收到**第 2 次** `POST /upload_data`；UI 再次进入 401 被拒，`被拒时间 = 12-03 21:11:39`、`待发条数 = 1`、重试按钮仍在；DB `attempts=20`、`next_attempt_at=0` | `logs/upload_stub_retry401_*.log`、`logs/upload_retry401_*.txt`、`screenshots/upload_retry401_U401_after_manual_retry.png` |

上传桩请求体（两次 200/401 与重试均一致，脱敏字段为合成值）：

```json
{"mac":"","phone":"<合成全零测试号>","readings":[{"devId":"01020304","humidity":50,"temperature":23.100000000000001,"time":1700000000}]}
```

`mac` 为空是因为该模拟器场景未配置 `mac_addr`；AppState 的 `gatewayMac` 闭包读取 `mac_addr`（源核对），
真实上传时随配置取值。2xx 只在 UI 表述为 HTTP 受理，未声称服务端持久化。

## 6. 人工确认延期（NOT EXECUTED，不得写成 PASS）

操作者在本轮明确回复“无法准备，先跳过”：**本轮跳过 IOS-MQTT-01 及其中 IOS-UPL-01 的真实平台联测，
记录未执行**。`deferral_allowed=true`，交付状态 `APPROVED_DEFERRED`。该延期只覆盖下列具体项；
本报告不把任何延期项写成通过，后续复验也不重排同一延期项。

| 测试项 | 状态 | 原因与操作者 |
|---|---|---|
| `IOS-MQTT-01` iOS MQTT 真实 TLS/CONNACK、发布/订阅与 `/a/s0` 状态帧 | **NOT EXECUTED（经人工确认）** | 缺已确认平台编码/凭据、iPhone 到 `8.140.23.253:8883` 的可达网络与 1010 订阅端入站来源；操作者确认本轮跳过 |
| `IOS-UPL-01` 真实 `/upload_data` 服务响应与持久化 | **NOT EXECUTED（经人工确认）** | 未提供真实上传授权与可用测试手机号；操作者确认本轮跳过，未直连数据库 |

属于上述延期项、同样未执行的子项：真机 TLS/CONNACK 分别结果；真实 CONNACK accept 与 `/a/r0` 整批发布
及离线补发；1010 入站严格归因、同 epoch 去重与实际 `/a/s0` 状态帧下发；真实服务 2xx/401/403/4xx/408/429/5xx
响应与持久化。**这些不是本轮缺陷结论，也不写成通过。**

非延期范围的 App 自身行为已继续验证：上传门控（守护停止、缺手机号）、守护到期与门控联动、1010 不启动
BLE 轮询、2xx/401/手动重试桩、宿主与独立用例、Release 产物扫描等，见 §2 与 §5。

## 7. 失败项（交实现）：`/a/s0` 状态帧守护动作未完全镜像 Android（F1）

**当前版本**：`7a7d7f9`。**测试项**：`IOS-MQTT-01` 中的 App 自身状态帧逻辑。
**证据性质**：源级证实；真实 1010 订阅链路的下发帧属人工延期项，尚未在运行中观察。

**复现（源级）**：

1. 当前版本在本次进程内未手动开关守护时，`MqttCloudClient.swift:28` 的
   `private var guardAction = ""` 保持空串。
2. 订阅分支收到入站消息触发 `publishStatus`（`MqttCloudClient.swift:190-194`），
   调用 `MqttRouting.statusPayload(guardAction: "", …)`，载荷以 `",<epoch>,…"` 开头。
3. 守护到期：`LocalDataStore.refreshGuardStatus()`（`LocalDataStore.swift:91-109`）直接把状态落为
   `stopped`，**不调用** `guardStateChanged`/`noteGuardAction`；若本进程曾手动启动（`guardAction="1.0"`），
   到期后状态帧首字段仍为 `1.0`。
4. 更新点只有手动开关：`HomeView.toggleGuard()`（`HomeView.swift:135-148`）→
   `AppState.guardStateChanged`（`AppState.swift:173-179`）→ `noteGuardAction`（`MqttCloudClient.swift:77-79`）。

**预期（Android 既有可观察行为）**：`MqtttService.kt:245` 初值 `publish_start_data="0"`；
到期由 `HomeFragment.startCountDown().onFinish()` → `buttonToggle.callOnClick()`（`HomeFragment.kt:250-257`）
→ `toggleButton()` 发送 `guardaction=0.0`（`:164-179`）→ `MqtttService.kt:1426-1429` 更新。

**实际**：初值为空串（首字段缺失）；前台到期不更新 MQTT 守护动作（可能仍为 `1.0`）。
**影响**：`/<mac>/a/s0` 载荷首字段为空或过期，与验收条“topic 与载荷格式逐字一致”及
“守护状态/校准状态发布仅镜像现有 `/<mac>/a/s0` 行为”不符。

**建议修复边界（交实现）**：初值改为与 Android 一致的 `"0"`；在到期/恢复停止路径同步更新 MQTT 守护动作
（显式调用 `noteGuardAction("0.0")`，或在 `publishStatus` 处按当前守护状态派生），不改变主题、字段顺序、
时间单位或其余常量。修复后先做源级复核；待 `IOS-MQTT-01` 延期条件具备时，必须在真实 1010 订阅链路复验状态帧字节。

### F2. `publish` 的局部成功判断为无效比较（低风险，非本次失败主因）

`MqttCloudClient.swift:182-186` 对 `client.publish(...)` 的返回值做 `messageId < 0` 判断；CocoaMQTT 2.x 的
`publish` 返回 `UInt16`，该比较恒为假。离线保留逻辑实际依赖 `connState` 前置判断（`:181`），因此不影响
“离线仅保留最近 1 批”的当前实现；但该检查不能承担“本地拒绝”的语义，建议实现复核（例如按返回 0/异常约定判断）。

## 8. 测试侧修复与复跑记录（仅测试工具/夹具，未改产品源码）

| # | 现象 | 归属 | 修复 | 复跑 |
|---|---|---|---|---|
| 1 | `xcodebuild -list` 因 SPM 解析 GitHub 网络失败 exit 74 | 测试环境 | 加 `-disableAutomaticPackageResolution`（依赖已解析且 `Package.resolved` 固定） | exit 0 |
| 2 | 独立用例 CA 路径回溯层级错误，指向证据目录 | 测试脚本 | 修正为仓库根 + `ios/AiShouHu/Resources/jd-ca.crt` | 21/0 |
| 3 | 真机 UI 用例被键盘挡住，未观察到 MQTT 段 | 测试脚本 | 点击分区标题收起键盘，显式滚动到 `MQTT` 再断言/截图 | 真机结果已采集 |
| 4 | 清除编码后状态截图取到 `nil` | 测试脚本 | 清除前先滚到顶部 | 清除后 `未配置` |
| 5 | 首次上传桩运行种子状态未进入主界面（App 预启动覆盖 UserDefaults） | 测试夹具 | 不预启动 App，直接写容器内二进制 plist 与 v3 SQLite | 200/401/重试均通过 |
| 6 | 桩进程结束打印 `Terminated: 15` | 预期清理信息 | 无需修复 | — |

## 9. 范围与安全

- 被验提交只涉及 iOS 实现与其自检证据；本轮未修改任何产品源码、权限或既有服务。
- 未新增 Authorization/token/签名头；未关闭或放宽证书校验；ATS 仅为既有服务且与批准架构一致。
- 证据/日志未包含 MQTT 口令、固定后缀、CA 私钥、AES 密钥或真实用户手机号；上传桩手机号为合成全零测试值；
  1010 测试使用合成编码 `1010AABBCCDD` 与合成网关标识，不代表真实网关。
- 未直连既有服务数据库；未向既有服务写入任何测试数据。
- 测试用 `IOS-UPLOAD-BASE-URL` 仅在 DEBUG 产物中存在，Release 产物扫描为 0 次。
- `IOS-MQTT-01`（含其中 `IOS-UPL-01` 真实上传）经操作者确认本轮跳过（`APPROVED_DEFERRED`），
  在 §6 与交付中明确列为“未执行”，未写成通过；该延期不覆盖本报告的 F1 修复项与其余 App 自身行为。

## 10. 复现命令

```
# Mac 源树（与本地 114 文件 SHA-256 一致）
cd ios/Packages/AiShouHuCore && swift test
cd evidence/ios_mqtt_verify_20261202/independent_tests && swift test

xcodebuild -project ios/AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath /tmp/aishouhu_localdata_dd \
  -disableAutomaticPackageResolution CODE_SIGNING_ALLOWED=NO build
xcodebuild -project ios/AiShouHu.xcodeproj -scheme AiShouHu -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath /tmp/aishouhu_localdata_dd \
  -disableAutomaticPackageResolution CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
# 二进制扫描：IOS-UPLOAD-BASE-URL / IOS_TEST_FIXTURE / IOS-H-READING / IOS-H-FRAME

bash evidence/ios_mqtt_verify_20261202/uitest_harness_tester/run_mqtt_sim.sh      # 需模拟器
bash evidence/ios_mqtt_verify_20261202/uitest_harness_tester/run_mqtt_device.sh   # 需签名身份/真机
bash evidence/ios_mqtt_verify_20261202/uitest_harness_tester/run_upload_stub.sh 200 testUploadStubAccepted200
bash evidence/ios_mqtt_verify_20261202/uitest_harness_tester/run_upload_stub.sh 401 testUploadStubAuthRejected401
bash evidence/ios_mqtt_verify_20261202/uitest_harness_tester/run_upload_stub.sh 401 testUploadManualRetryTriggersAnotherAttempt
SEED_MODE=stopped TAG=gatestop bash evidence/ios_mqtt_verify_20261202/uitest_harness_tester/run_upload_stub.sh 200 testUploadGateClosedWhenGuardStopped
SEED_MODE=no-phone TAG=gatenophone bash evidence/ios_mqtt_verify_20261202/uitest_harness_tester/run_upload_stub.sh 200 testUploadGateClosedWithoutRegisterPhone
SEED_MODE=short-guard TAG=gateexpiry bash evidence/ios_mqtt_verify_20261202/uitest_harness_tester/run_upload_stub.sh 200 testGuardExpiryClosesUploadGate
SEED_MODE=1010 TAG=code1010 bash evidence/ios_mqtt_verify_20261202/uitest_harness_tester/run_upload_stub.sh 200 testSubscriptionOnlyCodeSkipsBlePolling
```

## 11. 证据索引

```
logs/mac_core_swift_test_174_pass.log             # 174/0
logs/independent_cloud_tests_21_pass.log          # 21/0
logs/mac_xcodebuild_app_debug.log                 # Debug BUILD SUCCEEDED
logs/mac_xcodebuild_list_offline.log              # 离线包解析/工程列表
logs/mac_simulator_build.log
logs/mac_release_build.log                        # Release BUILD SUCCEEDED
logs/release_binary_scan.log                      # Release 无测试开关/fixture
logs/release_app_check.log                        # Release CA 哈希 / ATS
logs/source_identity_match.log                    # 114/114 源一致
logs/static_checks.txt                            # 安全/静态核对
logs/simulator_mqtt_run_summary.log               # 模拟器 TLS→CONNACK notAuthorized
logs/sim_summary_values.txt
logs/sim_hierarchy_mqtt_initial|terminal|after_clear.txt
logs/device_signed_build.log / device_codesign.log / device_install.log
logs/device_mqtt_run_summary.log                  # 真机 socket EHOSTUNREACH
logs/device_summary_values.txt
logs/device_hierarchy_mqtt_initial|terminal|after_clear.txt
logs/upload_stub_200_request|uitest|run.log       # 2xx 受理
logs/upload_200_summary_values.txt / hierarchy_upload_accepted.txt
logs/upload_stub_401_request|uitest|run.log       # 401 park
logs/upload_401_summary_values.txt / hierarchy_upload_auth_rejected.txt
logs/sim_upload_401_outbox_and_prefs.log          # DB attempts=20/next=0；AUTH_REJECTED
logs/upload_stub_retry401_request|uitest|run.log  # 手动重试第二次 POST
logs/upload_retry401_summary_values.txt / hierarchy_upload_after_manual_retry.txt
logs/upload_gate_stopped_run|uitest.log           # 守护停止：0 请求，待发 1
logs/upload_gate_stopped_summary_values.txt / hierarchy_gate_closed_guard_stopped.txt
logs/upload_gate_no_phone_run|uitest.log          # 缺手机号：0 请求，待发 1
logs/upload_gate_no_phone_summary_values.txt / hierarchy_gate_closed_no_phone.txt
logs/upload_gate_expiry_run|uitest.log / upload_gate_expiry_request.log
logs/upload_gate_expiry_summary_values.txt / hierarchy_guard_expired_home.txt / hierarchy_guard_expired_upload_gate.txt
logs/upload_code1010_run|uitest.log               # 1010：跳过 BLE 轮询，订阅分支 CONNACK 拒绝
logs/upload_code1010_summary_values.txt / hierarchy_subscription_only_home.txt / hierarchy_subscription_only_mqtt.txt
screenshots/sim_M1..M3_*.png
screenshots/device_M1..M3_*.png
screenshots/upload_200_U200_upload_accepted.png
screenshots/upload_401_U401_upload_auth_rejected.png
screenshots/upload_retry401_U401_after_manual_retry.png
screenshots/upload_gate_stopped_UG1_gate_closed_guard_stopped.png
screenshots/upload_gate_no_phone_UG2_gate_closed_no_phone.png
screenshots/upload_gate_expiry_UG3_guard_expired_home.png
screenshots/upload_gate_expiry_UG3_guard_expired_upload_gate.png
screenshots/upload_code1010_U1010_subscription_only_home.png
screenshots/upload_code1010_U1010_subscription_only_mqtt.png
uitest_harness_tester/                            # 独立 UI 测试工程与运行脚本
independent_tests/                                # 独立 SPM 测试包（21 项）
```
