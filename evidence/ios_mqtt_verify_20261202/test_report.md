# iOS MQTT 与云上传 独立验证报告（dengbei14/ios/mqtt-upload/v1）

- 结论：**TEST_PASS（修复复验 + 环境重建复测；范围见下）**。
- 轮次：第 1 轮 `7a7d7f9` → **TEST_FAIL / MEASURED_DEFECT（F1，`/a/s0` 守护动作未镜像 Android）**；
  第 2 轮 `6325f3c`（实现修复 F1）→ 原失败项复验通过，其余 App 自身行为回归通过；
  第 3 轮（同一 `6325f3c`，Mac `/private/tmp` 重置后重建工作区）→ 宿主、构建、Release 扫描、
  模拟器 MQTT 与全部 App 级 UI 用例复测通过。
- 第 3 轮地址核对：操作者提示 Mac SSH 为 `192.168.0.103`，但该地址是 Windows 运行机自身的 Wi-Fi 地址
  （`ipconfig`）且 22 端口拒绝；`192.168.0.100` 认证为 `MacdeMacBook-Pro.local`（macOS 15.5 / Xcode 16.4，
  `en0=192.168.0.100`）。因此使用经身份核对的 Mac `.100`，详见 `logs/mac_environment_retest3.log`。
- 人工确认延期（仍为 NOT EXECUTED，不写成 PASS）：**IOS-MQTT-01 真实平台联测（真实 TLS/CONNACK、
  发布/订阅、1010 入站与 `/a/s0` 状态帧）及其中 IOS-UPL-01 真实上传**；操作者已确认本轮跳过，
  `deferral_allowed=true`，交付状态 `APPROVED_DEFERRED`。
- 本 PASS 只证明当前版本在已执行范围内（宿主、独立用例、模拟器 App 行为、本地 HTTP 桩、真机网络探测、
  Release 产物扫描）通过；真实平台联测与真实上传未执行，不能由本 PASS 覆盖。
- 被验实现：Git `6325f3c`（`[role:ios_engineer] Update project work`，F1 修复），
  `artifacts/ios_implementation.md` 任务项 4 与第 28 节。
- 验证角色：software_tester / software_verification（独立测试包、独立 UI 桩用例、只读静态核对）。
- 验证日期：2026-12-03（第 1 轮 03:10–21:35；第 2 轮 22:23–23:05）、2026-12-04（第 3 轮 21:17–22:10 Mac 本地时间）。
- 证据目录：`evidence/ios_mqtt_verify_20261202/`。

---

## 1. 被测对象与环境

| 项 | 值 |
|---|---|
| 源提交 | 第 1 轮 `7a7d7f9`；第 2 轮 `6325f3c`。两轮工作区均只新增本证据目录/清单，产品源码未被测试侧改动 |
| 源一致性 | 第 1 轮 **114/114**（`logs/source_identity_match.log`）；第 2 轮 **114/114**（`logs/source_identity_match_reg2.log`） |
| Mac | `mac@192.168.0.100`（操作者既有授权；口令未写入仓库/日志） |
| macOS / Xcode | macOS 15.5 (24F74) / Xcode 16.4 (16F6)，iPhoneOS SDK 18.5 |
| 模拟器 | iPhone 16 Pro，iOS 18.6，`99E3934E-56AC-4B55-B468-EAD0E9ED2DA7` |
| 真机 | iPhone 13，`9933C55E-D770-55AD-8866-A02EFA325B3F`（devicectl），Xcode destination `00008110-001179523E53801E`；第 1 轮签名构建/安装成功，第 2 轮非交互会话无法解锁钥匙串（见 §2A） |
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

## 2A. 第 2 轮（`6325f3c`）修复复验与回归

源一致性：Mac 构建树与本仓库 `6325f3c` 的 `ios/` + `scripts/ios/` 逐文件 SHA-256 **114/114 一致**
（`logs/source_identity_match_reg2.log`）。

| # | 检查 | 结果 | 证据 |
|---|---|---|---|
| R1 | 产品宿主测试（`swift package clean` 后 `swift test`） | **175 tests, 0 failures** | `logs/mac_core_swift_test_175_pass.log` |
| R2 | 独立验证包（含新增 F1 断言） | **21 tests, 0 failures** | `logs/independent_cloud_tests_21_pass_reg2.log` |
| R3 | Debug 模拟器 / Debug 真机架构 / Release 构建 | 三者 **BUILD SUCCEEDED** | `logs/mac_simulator_build_6325f3c.log`、`logs/mac_debug_build_6325f3c.log`、`logs/mac_release_build_6325f3c.log` |
| R4 | Release 产物测试开关排除 | 整包与二进制 `IOS-UPLOAD-BASE-URL`/fixture/本地桩地址均为 **0**；Debug 仅 DEBUG 分支 1 处 | `logs/release_binary_scan_reg2.log` |
| R5 | F1 初值/动作常量（独立于实现自测） | `initialGuardAction="0"`；`guardAction(true)="1.0"`；`guardAction(false)="0.0"`；状态载荷首字段 `0,`/`0.0,` | `logs/independent_cloud_tests_21_pass_reg2.log` |
| R6 | App 级手动启动→上传→停止→门控关闭 | `启动` 后发生 1 次 `HTTP 受理`；`停止` 后门控 `守护未启动`；待发箱 0 | `logs/upload_reg2_manual_guard_*.log`、`screenshots/upload_reg2_manual_guard_UG4_*.png` |
| R7 | App 级守护到期→门控关闭 | 到期前 1 次受理、待发 0；前台到期后 `未启动` 与 `守护未启动` | `logs/upload_reg2_gate_expiry_*.log`、`screenshots/upload_reg2_gate_expiry_UG3_*.png` |
| R8 | 上传回归：2xx / 401 / 手动重试 | 2xx 删除待发并显示 `HTTP 受理`；401 park（attempts=20, next=0）并可重试；重试产生第 2 次 POST 并再次 park | `logs/upload_reg2_200_*.log`、`logs/upload_reg2_401_pass_*.log`、`logs/upload_reg2_retry_*.log` |
| R9 | 门控回归：守护停止 / 缺手机号 | 两者均 0 次请求、待发 1、`attempts=0`；停止时门控 `守护未启动` | `logs/upload_reg2_gate_stopped_*.log`、`logs/upload_reg2_gate_no_phone_*.log` |
| R10 | 1010 分支回归 | 首页显示 `仅 MQTT 订阅，不启动 BLE 轮询`；MQTT 终态 `认证失败`（合成身份）；桩 0 请求 | `logs/upload_reg2_code1010_*.log` |
| R11 | 模拟器 TLS/CONNACK 回归（真实 broker，占位身份） | 未配置 → **认证失败**（`CONNACK notAuthorized`，阶段 `connack`，证明 TLS 完成）→ 清除后未配置 | `logs/simulator_mqtt_run_reg2.log`、`logs/sim_reg2_*.txt`、`screenshots/sim_reg2_M1..M3_*.png` |

**F1 修复核对（源码 + 独立用例 + App 级行为）**：

- 初值：`MqttCloudClient.swift:28` 改为 `MqttRouting.initialGuardAction`；`CloudConfig.swift` 新增
  `initialGuardAction="0"` 与 `guardAction(running:)`（1.0/0.0）。
- 到期/停止：`LocalDataStore.refreshGuardStatus()` 在 `wasRunning` 时调用 `onGuardStateChanged?(false)`；
  `startGuard`/`stopGuard` 在更新 `guardStatus` 后回调；`AppState` 接线到
  `guardStateChanged` → `mqtt.noteGuardAction(...)` 与上传触发；`HomeView` 删除重复的直接调用。
- App 级行为：R6 证明启动回调会打开门控并触发一次上传、停止回调不再上传；R7 证明到期走同一停止路径
  并使门控显示 `守护未启动`。真实 `/a/s0` 帧字节仍属人工延期项，未在订阅链路上观察。

**F2 更正（撤回）**：CocoaMQTT 2.4.2 的 `publish(...)` 返回 **`Int`**，文档与实现明确 `-1` 表示队列满/
非法 topic（`logs/cocoamqtt_publish_signature.log`）。第 1 轮“`messageId < 0` 对 UInt16 恒假”的判断错误；
原检查有效，`6325f3c` 的 `guard messageId >= 0` 行为等价。F2 不是产品缺陷，已从失败项撤回。

**测试侧修复（第 2 轮）**：首次 401 回归因本地桩重复绑定 18080 的 TIME_WAIT 失败（`STUB` 未监听 →
App 得到网络类错误，`attempts=1`），属测试夹具问题；已给夹具加 `allow_reuse_address=True` 并在启动后
轮询端口就绪，原 401 用例复跑通过（失败的第一次尝试日志保留为
`logs/upload_reg2_401_attempt1_run.log`）。

**本轮未重做**：`6325f3c` 的签名真机构建/安装未重做——当前非交互 SSH 会话无法解锁登录钥匙串
（`security: User interaction is not allowed`）；已用**未签名真机架构 Debug 构建成功**证明编译/链接，
且变更不涉及签名配置或 Info.plist。真实设备联测属已批准延期项，本报告不把它写成通过。

**仓库卫生观察（非功能缺陷，交实现清理）**：`6325f3c` 在仓库根新增了 0 字节文件 `=`（`git show --stat`
可见，`file_manifest.txt` 第 4 行以通用描述登记）。该文件内容为空，不被工程/构建/测试引用，建议实现删除并
同步移除清单行；测试侧未删除他人提交的文件。

## 2B. 第 3 轮（同一 `6325f3c`，Mac 环境重建）复测

Mac `/private/tmp` 被系统重置，原工作区与 DerivedData 不存在。本轮从仓库工作树重新部署到
`192.168.0.100`（身份核对见 `logs/mac_environment_retest3.log`），重新解析 SPM 缓存依赖并重建：

- 地址核对：`192.168.0.103` 是 Windows 运行机的 Wi-Fi 地址（`ipconfig`），22 端口拒绝；
  `192.168.0.100` 认证为 `MacdeMacBook-Pro.local`（macOS 15.5 / Xcode 16.4，`en0=192.168.0.100`）。
- 源一致性：**114/114 SHA-256 MATCH**（`logs/source_identity_match_retest3.log`）。
- SPM：GitHub 更新报 HTTP2 错误，使用 `GIT_CONFIG_* http.version=HTTP/1.1` +
  `-onlyUsePackageVersionsFromResolvedFile` 从本机缓存解析；CocoaMQTT 2.4.2 / Starscream 4.0.8 /
  MqttCocoaAsyncSocket 1.0.8（`logs/mac_spm_resolve_retest3.log`）。
- 真机：iPhone 13 在 devicectl 中为 `unavailable`；登录钥匙串非交互不可解锁。未执行新的真机安装/运行；
  已批准的真实平台联测仍为 NOT EXECUTED。

| # | 检查 | 结果 | 证据 |
|---|---|---|---|
| T1 | 产品宿主测试（clean 后） | **175 tests, 0 failures** | `logs/mac_core_swift_test_175_retest3.log` |
| T2 | 独立验证包 | **21 tests, 0 failures** | `logs/independent_cloud_tests_21_pass_retest3.log` |
| T3 | 模拟器 / Debug 真机架构 / Release 构建 | 三者 **BUILD SUCCEEDED** | `logs/mac_simulator_build_retest3.log`、`logs/mac_debug_build_retest3.log`、`logs/mac_release_build_retest3.log` |
| T4 | Release 产物测试开关排除 | Release 整包/二进制全部 **0**；Debug 仅 DEBUG 分支 1 处 | `logs/release_binary_scan_retest3.log` |
| T5 | 模拟器 TLS/CONNACK（真实 broker，占位身份） | 未配置 → **认证失败**（`CONNACK notAuthorized`，阶段 `connack`）→ 清除后未配置 | `logs/simulator_mqtt_run_retest3.log`、`logs/sim_r3_*`、`screenshots/sim_r3_M1..M3_*.png` |
| T6 | 上传 2xx | `HTTP 受理`；1 次 POST；待发 0 | `logs/upload_r3_200_*`、`screenshots/upload_r3_200_U200_*.png` |
| T7 | 上传 401 park | `已被拒绝（认证/权限）`、HTTP 401、待发 1、`attempts=20`、`next=0` | `logs/upload_r3_401_*`、`screenshots/upload_r3_401_U401_*.png` |
| T8 | 手动重试 | 第 2 次 POST；再次 park；待发 1、`attempts=20` | `logs/upload_r3_retry_*`、`screenshots/upload_r3_retry_*.png` |
| T9 | 门控：守护停止 / 缺手机号 | 均 0 次请求、待发 1、`attempts=0`；停止时 `守护未启动` | `logs/upload_r3_stop_*`、`logs/upload_r3_nophone_*` |
| T10 | 守护到期→门控关闭 | 到期前 1 次受理、待发 0；到期后 `未启动`、`守护未启动` | `logs/upload_r3_expiry_*`、`screenshots/upload_r3_expiry_*.png` |
| T11 | 1010 分支 | `仅 MQTT 订阅，不启动 BLE 轮询`；MQTT `认证失败`；桩 0 请求 | `logs/upload_r3_1010_*`、`screenshots/upload_r3_1010_*.png` |
| T12 | 手动启动→上传→停止→门控关闭 | 启动后 1 次受理；停止后 `守护未启动`；待发 0 | `logs/upload_r3_manual_*`、`screenshots/upload_r3_manual_*.png` |

复测结论：同一 `6325f3c` 在重建的 Mac 环境中结果与第 2 轮一致，未发现新失败；F1 修复保持有效，
F2 维持撤回。第 3 轮不改变已批准延期的 NOT EXECUTED 结论。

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
第 2 轮 `6325f3c` 同项复跑结果相同（R11，`logs/simulator_mqtt_run_reg2.log`、`logs/sim_reg2_*`）。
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

## 7. 第 1 轮失败项与修复复验：`/a/s0` 状态帧守护动作（F1）

第 1 轮（`7a7d7f9`）结论：TEST_FAIL / MEASURED_DEFECT。第 2 轮（`6325f3c`）已修复并通过源级、
独立用例与 App 级行为复验（§2A、R5–R7）；本节保留原始失败证据。

**当前版本（第 1 轮失败版本）**：`7a7d7f9`。**测试项**：`IOS-MQTT-01` 中的 App 自身状态帧逻辑。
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

### F2. 已撤回：`publish` 返回类型核对

CocoaMQTT 2.4.2 的 `publish(...)` 返回 **`Int`**：`0`=QoS0、`1..65535`=QoS1/2、`-1`=队列满或非法 topic
（源码签名与文档见 `logs/cocoamqtt_publish_signature.log`）。第 1 轮“对 UInt16 恒假”的判断**错误**；
原 `messageId < 0` 检查有效，`6325f3c` 改为 `guard messageId >= 0` 行为等价。F2 不是产品缺陷，已撤回。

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

- 被验提交只涉及 iOS 实现与其自检证据；两轮均未修改任何产品源码、权限或既有服务。
- 第 2 轮只修复测试夹具（本地桩端口复用与就绪检查），未改产品代码或断言预期。
- 未新增 Authorization/token/签名头；未关闭或放宽证书校验；ATS 仅为既有服务且与批准架构一致。
- 证据/日志未包含 MQTT 口令、固定后缀、CA 私钥、AES 密钥或真实用户手机号；上传桩手机号为合成全零测试值；
  1010 测试使用合成编码 `1010AABBCCDD` 与合成网关标识，不代表真实网关。
- 未直连既有服务数据库；未向既有服务写入任何测试数据。
- 测试用 `IOS-UPLOAD-BASE-URL` 仅在 DEBUG 产物中存在，Release 产物扫描为 0 次。
- `IOS-MQTT-01`（含其中 `IOS-UPL-01` 真实上传）经操作者确认本轮跳过（`APPROVED_DEFERRED`），
  在 §6 与交付中明确列为“未执行”，未写成通过；该延期不覆盖本报告已复验的 F1 修复项与其余 App 自身行为。
- `6325f3c` 未重做签名真机安装：非交互 SSH 会话无法解锁登录钥匙串；已用未签名真机架构构建证明编译/链接，
  且变更不涉及签名/Info.plist。该限制不改变已批准的真实平台延期结论。
- 第 3 轮操作者提示的 Mac 地址 `192.168.0.103` 经核对是 Windows 运行机自身（`ipconfig`，22 端口拒绝）；
  实际使用经身份认证的 Mac `192.168.0.100`。只读环境核查见 `logs/mac_environment_retest3.log`。
- 第 3 轮只更新测试脚本中的 DerivedData 路径并重新部署工作区，未改产品源码、断言或验收判据。
- `file_manifest.txt` 一致性（只读核对）：**4139 条，0 缺失、0 重复、0 未登记**；
  当前证据目录 217 个文件全部登记（`evidence/ios_mqtt_verify_20261202/verify_manifest_consistency.py`）。

## 10. 复现命令

```
# Mac 源树（与本地 114 文件 SHA-256 一致）
cd ios/Packages/AiShouHuCore && swift package clean && swift test
cd evidence/ios_mqtt_verify_20261202/independent_tests && swift test

# 第 3 轮新 DerivedData：先用本机缓存解析固定版本，再离线构建
cd ios
GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.version GIT_CONFIG_VALUE_0=HTTP/1.1 \
  xcodebuild -resolvePackageDependencies -project AiShouHu.xcodeproj -scheme AiShouHu \
  -derivedDataPath /tmp/aishouhu_retest3_dd -onlyUsePackageVersionsFromResolvedFile
xcodebuild -project ios/AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath /tmp/aishouhu_retest3_dd \
  -disableAutomaticPackageResolution CODE_SIGNING_ALLOWED=NO build
xcodebuild -project ios/AiShouHu.xcodeproj -scheme AiShouHu -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath /tmp/aishouhu_retest3_dd \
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
SEED_MODE=stopped TAG=manualguard bash evidence/ios_mqtt_verify_20261202/uitest_harness_tester/run_upload_stub.sh 200 testManualGuardStartTriggersUploadAndStopClosesGate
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
# 第 2 轮修复复验（6325f3c）
logs/mac_core_swift_test_175_pass.log              # 175/0（clean 后）
logs/independent_cloud_tests_21_pass_reg2.log      # 21/0（含 F1 初值/动作断言）
logs/mac_simulator_build_6325f3c.log / mac_debug_build_6325f3c.log / mac_release_build_6325f3c.log
logs/release_binary_scan_reg2.log / source_identity_match_reg2.log
logs/cocoamqtt_publish_signature.log               # F2 撤回依据： publish() -> Int
logs/upload_reg2_200_*.log                         # 2xx 回归
logs/upload_reg2_401_attempt1_*.log                # 夹具端口竞争首次失败（留存）
logs/upload_reg2_401_pass_*.log                    # 夹具修复后 401 复跑通过
logs/upload_reg2_retry_*.log                       # 手动重试回归
logs/upload_reg2_gate_stopped_*.log / upload_reg2_gate_no_phone_*.log
logs/upload_reg2_gate_expiry_*.log                 # 到期→门控关闭
logs/upload_reg2_code1010_*.log                    # 1010 回归
logs/upload_reg2_manual_guard_*.log                # 手动启动→上传→停止→门控关闭
logs/simulator_mqtt_run_reg2.log / simulator_mqtt_uitest_reg2.log
logs/sim_reg2_summary_values.txt / sim_reg2_hierarchy_mqtt_initial|terminal|after_clear.txt
screenshots/upload_reg2_*.png
screenshots/sim_reg2_M1..M3_*.png
# 第 3 轮环境重建复测（同一 6325f3c）
logs/mac_environment_retest3.log                  # .103 为 Windows 主机；Mac 实测 .100 并核对身份
logs/source_identity_match_retest3.log            # 114/114 MATCH
logs/mac_spm_resolve_retest3.log                  # HTTP/1.1 + resolved 固定版本，缓存解析
logs/mac_core_swift_test_175_retest3.log          # 175/0
logs/independent_cloud_tests_21_pass_retest3.log  # 21/0
logs/mac_simulator_build_retest3.log / mac_debug_build_retest3.log / mac_release_build_retest3.log
logs/release_binary_scan_retest3.log
logs/simulator_mqtt_run_retest3.log / simulator_mqtt_uitest_retest3.log
logs/sim_r3_summary_values.txt / sim_r3_hierarchy_mqtt_initial|terminal|after_clear.txt
screenshots/sim_r3_M1..M3_*.png
logs/upload_r3_200_*.log / upload_r3_401_*.log / upload_r3_retry_*.log
logs/upload_r3_stop_*.log / upload_r3_nophone_*.log / upload_r3_expiry_*.log
logs/upload_r3_1010_*.log / upload_r3_manual_*.log
logs/upload_r3_*.txt
screenshots/upload_r3_*.png
uitest_harness_tester/                            # 独立 UI 测试工程与运行脚本
independent_tests/                                # 独立 SPM 测试包（21 项）
```
