# 手机 App 真机测试环境搭建方案（Android / iOS）

状态：测试环境搭建计划（`ENVIRONMENT_PLAN_READY`）。本文件只规划环境、准备顺序、就绪判据、替代方式与恢复，不执行安装、构建、烧录、串口采集、设备业务操作或服务写入；实际搭建与测试由后续获准能力执行。**R13 修订（2026-12-01）**：AB-003/AB-004 仅作历史对照；正式安装/回装门槛改为**当次实现交付的 A-FINAL/A-TEST 身份**，并同步 A-1/A-2/A-3/A-4 四项交付、`ATEST_ENABLE`/服务重建复位/绑定/服务状态与测试后回装步骤。本修订不要求现在搭建环境或构建产品。
负责角色：软件测试
计划日期：2026-12-01（Asia/Shanghai）；本轮限时只读检查窗口 2026-12-01T12:05Z ~ 12:10Z；修订日期：2026-12-01（R13）
计划依据：Project Goal；`runtime/environment.yaml`、`runtime/permissions.yaml`；`artifacts/software_test_design_mobile.md`（TD-MOB-001 v1.5）；`artifacts/test_design_review_mobile.md`（R13）；`artifacts/system_analysis_mobile_current.md`；`artifacts/android_architecture.md`（AA-007 rev 7.0 A-4）；`artifacts/android_tasks.yaml`；`artifacts/ios_implementation.md`；`artifacts/ios_scaffold_fix.md`；`evidence/ios_scaffold_20261129/test_report.md`；`evidence/ios_scaffold_failure_analysis_20261129/triage.md`；`artifacts/ios_tasks.yaml`；`服务器迁移记录.md`；`docs/` 产品文档。
原始检查记录：`evidence/test_env_plan_20261201/checks.txt`（以下 §2 的历史实测原文只对 2026-12-01 检查窗口有效）。

---

## 0. 结论摘要

1. **Android 具备开始真机验证的主要条件**：Redmi 8A（`12f046690506`）本轮在线，Android 10 / API 29；2026-12-01 检查窗口内构建目录的 AB-004 APK SHA-256 `4390650919448b6a7ba4b5b546b69ecc582fc40fd06f87445a433499bdc9b689` 与 `artifacts/android_build.md` 一致，JDK 21.0.2、SDK 平台 29/30/31/34、Gradle wrapper、ADB 均在位。**但该窗口设备上仍是 AB-003 旧候选**（`base.apk` SHA-256 `80232c50f5b132da8747d389fb11402e5110faaf0f740107da202ef8e7d3de4b`），AB-004 未安装。**自 R13 起，AB-003/AB-004 只作历史对照与回退参照**；正式执行不要求新修复包匹配任一旧摘要，以当次实现交付清单的 A-FINAL/A-TEST 身份为准（P3/§6.1）。
2. **Android 当次交付须包含四项已批准的新实现**：`alarm-stop-cancel/v1`（D1/D3 取消报警）、`alarm-episode-dedup/v1`（D2 同值重复报警）、`alarm-diagnostics/v1`（A-3 诊断）、`controlled-reading-input/v1`（A-4 测试专用受控读数入口）尚未进入任何已交付 APK。对应用例在实现交付前不能开始；不得把 AB-003/AB-004 的旧行为写成这些缺陷已修复或设施可用。
3. **iOS 侧“工程与 Mac 工具链”已实测过，但当前不可用且 App 尚未构建成功**：2026-11-29 在 Mac 上实测 macOS 15.5、Xcode 16.4、iPhoneOS SDK 18.5、Swift 6.1.2，`xcodebuild -list` 通过、`swift test` 21/21 通过、SPM 依赖解析一致；同次 App target 构建因 `IOS-SCAFFOLD-D01`（`LegalDocumentView.swift` 的 Binding 投影误用）失败。修复已写入源码（当前为 `$loadFailed`），**但尚未在 Mac 上重新构建**。本轮 `192.168.0.103:22` 返回连接被拒绝（11-29 为 OPEN），原因未判定；iPhone、签名、描述文件、UDID 均未确认。
4. **iOS 功能实现仅完成脚手架**：仓库现有 iOS 工程基线（三页签壳、隐私同意、Core 包、常量与纯逻辑），`ios_tasks.yaml` 中本地数据、BLE 链路、MQTT/上传、报警静音、UI 对等、报告/后台、受控测试夹具、真机构建安装等 8 个增量尚未交付。iOS 功能测试环境须随实现增量逐项搭建，不能仅凭脚手架声称功能验证条件具备。
5. **真实物理刺激不可得且不可自行构造**：现场有光、不能调温、不能改变光强、不能测功耗（用户明确决定）。当前发布固件 `LIGHT_DARK_THRESHOLD_CODE=0`，室温环境不会自然触发“升温 >0.9 ℃ 且无光”；对应 Alarm/GRD 分支必须依赖受控输入，相关结论保持 `NOT_EXECUTED` 或按替代层级限定。
6. **受控输入与链路设施尚未交付**：Android A-4 的 `atest`/`ATEST_ENABLE`/`TEST_FEED_READING` 已由 AA-007 rev 7.0 批准为实现契约但**尚未构建/安装**；iOS `TestFixture`/I-TEST、固件 `INJ-S/INJ-L/INJ-F` 构建、上传响应桩均未见交付记录。TD-MOB-001 §4.4 将 Android/iOS 读取级受控输入列为报警触发与守护恢复的可测性依赖；Android A-4 未交付 ⇒ `F-IMPL` 交付缺项，iOS 未交付 ⇒ 对应子项 `NOT_EXECUTED`，阶段按“验证未完成”记录，不判为产品功能缺陷。
7. **既有服务入口本轮可达**：`8.140.23.253` 的 5000/8883/18083 端口 OPEN；但业务响应、TLS 证书链、MQTT CONNACK、上传受理与持久化均未核验；平台字段级回读仍按用户既有决定不执行。
8. **可复用条件**：Android 真机与构建工具链、AB-003/AB-004 历史对照产物、COM43/DAPLink 硬件、既有服务入口、既有测试设计与证据规范、iOS 工程与 Mac 历史实测记录、`swift test` 基线。
9. **主要新增/持续缺口**：iOS App 修复后重建、Mac 当前不可达、iPhone 与签名资产、iOS 功能增量、Android 四项实现、受控输入设施、隔离测试身份与 MQTT 凭据、传感器/网关在线身份、FX2 当次连接串、API 31+ 设备与多设备容量。
10. **本计划状态**：计划可交付；环境整体**未就绪**。计划中的待办是否采纳由人决定，不代表 Android 或 iOS 任一端功能通过。

---

## 1. 范围与边界

### 1.1 本轮测试对象

- 交付对象：Android App 与原生 iOS App 两款手机应用，分别使用本轮源码构建的安装包在真机上独立验证。
- 测试链路：传感器（CW32L010 + GXHT40 + 光照分压 + UM2005C 433）→ 433 MHz → 网关（CH592/beiwov2）→ BLE → 手机 App；App 另有 HTTP `/upload_data` 与 MQTT 8883 平台路径。
- 传感器、网关、既有服务只作为测试链路和被测外部条件，不作为本轮手机 App 实现对象。

### 1.2 明确不纳入

- 不调节温度、不改变光强、不做功耗测量、不修改硬件；不安排调温/调光/功耗实验。
- 不烧录或修改既有网关，不寻找未授权的网关管理入口。
- 不重新部署既有服务，不直连数据库，不调用未授权的写入/回读接口。
- 不安装/卸载手机应用、不清空应用数据、不烧录/复位目标，除非由获准的测试执行能力在对应阶段按已批准步骤执行。
- 不以模拟器、宿主单元测试、App 注入或缓存复读代替真机/真实链路验收；替代方式只在其声明的证明范围内成立。
- 不把尚未交付的实现项（Android 四项、iOS 功能增量、受控输入设施）写成环境已具备或功能已通过。

---

## 2. 本轮限时检查结果（只读）

> 详细命令与原始输出见 `evidence/test_env_plan_20261201/checks.txt`。结果只说明“在位/可达/可读/身份一致”，不说明业务通过。

| 对象 | 检查结果 | 分类 |
|---|---|---|
| Android 真机 | `adb devices -l`：`12f046690506 device product:olivelite model:Redmi_8A`；Android 10 / API 29 | **已核实本轮在线**（不证明业务） |
| 设备已安装 App | `com.jinyuni.dengbei_care`，`versionCode 10 / versionName 1.9`；`base.apk` SHA-256 `80232c50…de4b`；`firstInstallTime=lastUpdateTime=2026-11-26 23:39:36` | **已核实为 AB-003 旧候选**（不是本轮构建） |
| 本轮 Android APK（历史对照） | `dengbei_care/app/build/outputs/apk/debug/app-debug.apk`，10,370,984 B，SHA-256 `43906509…b689`，与 AB-004 记录一致 | **2026-12-01 窗口产物在位且身份一致（仅历史对照，非当次安装门槛）**，未安装 |
| Android 构建工具 | JDK 21.0.2；SDK 平台 29/30/31/34；Gradle wrapper 在位 | **配置在位**，本轮未构建 |
| 手机无线/权限 | `bluetooth_on=1`；`location_mode=3`；FINE/COARSE 定位 granted；BLUETOOTH/BLUETOOTH_ADMIN、INTERNET、VIBRATE、WAKE_LOCK granted；CAMERA denied | **已核实状态**（通知渠道/音量/勿扰未查） |
| 传感器串口 | `COM43 = Prolific USB-to-Serial (067B:2303) LOCATION=1-9.4.2` | **适配器在位**；板上电/UART1/镜像未核验 |
| 调试器串口 | `COM26 = C251:F001` CDC | **调试器附带接口在位**；按约束不是传感器调试串口 |
| 既有服务网络 | `8.140.23.253` 的 5000/8883/18083 TCP OPEN | **入口可达**；业务/认证/TLS 未核验 |
| Mac 主机 | `192.168.0.103:22` 本轮 **Connection refused**；BatchMode 同样被拒 | **缺少当前可用条件**（11-29 为 OPEN，原因未判定） |
| iOS 工程源码 | `ios/` 下 Xcode 工程、App、Core 包、Config、脚本均在位；`LegalDocumentView.swift` 已含 `$loadFailed` 修复 | **源码在位**；修复后未重建 |
| iOS 构建/运行 | 修复前 App target `BUILD FAILED`（IOS-SCAFFOLD-D01）；无修复后成功构建日志；无 `artifacts/ios_build.md` | **缺少本轮构建与运行条件** |
| iOS 历史实测（11-29） | macOS 15.5 / Xcode 16.4 / SDK 18.5 / Swift 6.1.2；`xcodebuild -list` PASS；`swift test` 21/21；SPM 解析一致；Info.plist/entitlements PASS；部署目标 14.0 兼容 | **当次实测有效**；本轮未复核，不代表当前可复用 |
| iPhone/签名 | 未连接、未检查 UDID/型号/OS/Team/证书/描述文件 | **缺少条件** |
| FX2 逻辑分析仪 | 本轮未运行 sigrok；配置 `conn=2.32`，11-29 实测枚举为 `2.11` | **配置存在待核实**，不得沿用旧地址 |
| 传感器/网关在线 | 未上电检查、未扫描 BLE、未读 `GwID`/`devCount` | **配置存在待核实** |
| 物理刺激 | 现场有光，不可调温/调光 | **真实条件缺失**（用户既有决定） |

---

## 3. 三类环境状态

### 3.1 已核实可用（限于本轮检查项）

1. **Android 真机在线**：Redmi 8A / `12f046690506` / Android 10 / API 29；ADB 可读写身份与包信息。
2. **AB-003 安装身份**：包名 `com.jinyuni.dengbei_care`、`vC10/vN1.9`、`base.apk` SHA-256 `80232c50…de4b`、安装时间 2026-11-26 23:39:36；可作为覆盖升级/回退对照，但不得当作本轮构建。
3. **AB-004 产物身份（历史对照）**：`app-debug.apk` 10,370,984 B、SHA-256 `43906509…b689`，与 `artifacts/android_build.md` 声明一致；该记录只对 2026-12-01 检查窗口有效，**不再作为当次安装/回装门槛**（R13）。
4. **Android 构建工具链在位**：JDK 21.0.2、SDK 平台 29/30/31/34、Gradle wrapper；历史记录显示 Gradle 8.4 缓存、离线构建可用（本轮未复跑）。
5. **COM43 串口适配器在位**；**COM26 调试器 CDC 在位**。
6. **既有服务端口可达**：5000/8883/18083 TCP OPEN；EMQX Dashboard 与注册服务历史有 HTTP 响应（本轮未复测业务）。
7. **手机基础无线状态**：蓝牙开启、定位高精度、定位权限已授予。
8. **iOS 源码树在位**：Xcode 工程、App 代码、Core 包、配置与脚本均在仓库；IOS-SCAFFOLD-D01 修复已在源码中。
9. **iOS 历史实测基线**（2026-11-29，限当次窗口）：Mac 主机身份、Xcode/SDK/Swift 版本、`xcodebuild -list`、`swift test` 21/21、SPM 固定版本、Info.plist/entitlements、iOS 14 部署目标均已实际验证。重新执行前仍需复核，不能把 11-29 的输出当作当前窗口结果。

### 3.2 配置存在、待实际核验

| 条件 | 配置/历史依据 | 待核验内容 |
|---|---|---|
| 当次 A-FINAL 安装与启动 | 当次实现交付清单（源码提交/构建命令/APK SHA-256/大小/签名）；AB-003/AB-004 仅历史对照 | 安装（优先 `install -r` 保留数据）、安装后 `base.apk` 哈希与**当次 A-FINAL**一致（不要求匹配 AB-004）、启动无崩溃/ANR、版本身份与构建产物绑定 |
| Android 四项实现 | `artifacts/android_tasks.yaml` | `alarm-stop-cancel/v1`、`alarm-episode-dedup/v1`、`alarm-diagnostics/v1`、`controlled-reading-input/v1` 是否交付；未交付则对应用例不能执行 |
| 传感器板 + UART1 | `COM43/9600 8N1`；`docs/03_传感器调试串口手册.md`；历史 BOOT/S/G/P 行 | 板上电、接线、波特率、板上镜像（发布 `FD-002r8` 或测试构建）、`BOOT uid`、周期 `S/G/P` 实际输出 |
| CW-DAPLink + Keil | 工程 `MDK/Project.uvprojx`、工程保存调试器/Flash 算法 | Keil 能否识别目标、编译/下载/Verify OK；不得另选芯片或固件；仅传感器工程 |
| 网关 | 既有设备；App 发现/配对流程 | 供电、433 接收、BLE 名称/地址、`GwID`、`devCount`、`valueSize`、MTU、缓存复读 |
| 逻辑分析仪接线 | D0=SCL、D1=SDA、共地；4 MHz、D1 falling 触发 | 当次枚举连接串（不得用 2.32/2.19）、通道映射、共地、电平兼容、原始 `.sr` |
| 既有服务业务 | EMQX、注册服务、MySQL（历史资料） | 当前运行版本、`POST /login` 响应、MQTT TLS 与 CONNACK、`/upload_data` 受理；不直连 DB |
| 手机网络 | 历史默认网络与服务器可达 | 当前 SSID、默认路由、DNS、代理、能否访问 `8.140.23.253` |
| 通知/震动/后台 | Android MIUI / iOS 平台规则 | 通知渠道、音量、勿扰、锁屏/后台/强退下的通知与振铃表现 |
| iOS Mac 条件 | 11-29 实测 Mac `mac@192.168.0.103` | 当前 SSH 可达性与认证、macOS/Xcode/SDK、磁盘/工作路径；本轮 22 端口被拒 |
| iOS 构建与签名 | 11-29 构建环境；`Base.xcconfig`、`Signing.example.xcconfig` | 修复后 App target 重建、`codesign`、Team/证书/描述文件/Bundle ID 匹配 |
| iPhone 真机 | 无当前记录 | 型号/OS/UDID、配对信任、开发者模式、iOS 14 兼容性、安装与启动 |
| 受控输入设施 | TD-MOB-001 §4.4 | Android A-4 `atest`/`ATEST_ENABLE`/`TEST_FEED_READING`、iOS I-TEST/`TestFixture`、上传桩是否交付；默认关闭、正式包排除 |

### 3.3 缺少条件

1. **iOS 修复后构建未执行**：源码已修，但 Mac 本轮不可达，无 `BUILD SUCCEEDED` 与 `.app` 产物；AVD/模拟器不能替代。
2. **iPhone 与签名资产未知**：无 UDID、型号、OS、Team、证书、描述文件；真机安装验证无法开始。
3. **iOS 功能实现仅脚手架**：`ios_tasks.yaml` 的 8 个增量中，本地数据、BLE、MQTT/上传、报警静音、UI 对等、报告/后台、受控夹具、真机构建安装尚未交付；功能测试环境须随增量逐项建立。
4. **Android 四项已批准实现未交付**：D1/D3、D2、A-3、A-4；对应缺陷/诊断/受控输入用例在交付前不能执行，也不能用旧候选结论外推。
5. **读取级受控输入未交付**：无法在当前物理条件下驱动“升温 >0.9 ℃ 且无光”、下降/紧急、守护新读数恢复等分支；相关子项 `NOT_EXECUTED`。
6. **固件注入构建与上传桩未交付**：`INJ-S/INJ-L/INJ-F` 属跨链路补充条件（不是手机 App 交付义务）；`UPLOAD-STUB` 属可选补充。缺失只缩小证明范围。
7. **物理刺激缺失**：有光、不可调温/调光；发布固件阈值 0。相关真实物理用例按用户决定 `NOT_EXECUTED`/`APPROVED_DEFERRED`。
8. **隔离测试身份与平台凭据未准备**：可接收短信的测试手机号/账号、已确认网关 `mac_addr`、MQTT 业务凭据、测试 `dev_id` 与测试数据。
9. **传感器/网关身份与链路未核验**：板上电、UART1 输出、镜像版本、网关供电/BLE/433。
10. **FX2 连接串变化**：配置 2.32，历史实测 2.11；必须按当次枚举使用，不猜地址。
11. **平台字段级回读未授权**：按用户既有决定“不用回读，传上去就行”，持久化/幂等回读不执行；2xx 只写受理。
12. **API 31+ 真机、双手机并发、9 台真实快照缺失**：不作为本阶段必需退出项。

---

## 4. 真实设备、服务、刺激与观察入口

| 对象 | 真实设备/服务 | 刺激/触发入口 | 观察入口 | 证据 |
|---|---|---|---|---|
| Android App | Redmi 8A `12f046690506`；当次 A-FINAL（受控输入用例用 A-TEST） | 安装/升级、启动、UI 操作、网关扫描/连接、守护开关、参数修改、报警/停止 | `adb`（install/logcat/dumpsys/ui dump/screencap/screenrecord）、`uiautomator2`、`run-as` prefs、`run-as` 复制 DB | 原始 logcat、UI XML、截图/录屏、包身份与哈希、prefs、DB 副本 |
| iOS App | 用户 iPhone（经 Mac）；修复后构建的 I-FINAL/I-TEST | Xcode 构建/签名/安装、XCUITest 或人工 UI 操作、BLE 扫描/连接、通知/声音/震动、后台/锁屏 | Xcode Devices、`xcrun devicectl`、设备控制台/`log stream`、XCUITest、屏幕录制、容器文件只读复制 | 构建日志、`codesign`、安装身份、设备日志、测试结果、截图/录屏 |
| 传感器 | CW32L010 + GXHT40 + 光敏 + UM2005C | 上电/复位；必要时下载测试注入构建；不调温/不调光 | COM43 9600 8N1 原始串口；逻辑分析仪 D0/D1 | 原始串口字节+时间戳、`BOOT uid`、`S/G/P/y`、`.sr` 与采样参数 |
| 网关 | CH592/beiwov2 既有网关 | 供电；由手机 App 正常发现/配对/绑定；不改固件、不刷写 | App BLE 日志/读取终态；平台 MQTT 客户端观察；无独立管理入口 | App logcat/Console、`GwID`/`devCount`/`valueSize`/MTU、缓存值、读取时刻 |
| 逻辑分析仪 | Cypress FX2（当次枚举连接串） | 被动采样，SDA 下降沿触发；不主动驱动总线 | sigrok 原始 `.sr`，离线解码 | `.sr`、采样率/样点数、通道映射、接线说明 |
| 既有服务 | `8.140.23.253`：5000/8883/18083 | App 正常网络请求/MQTT；必要时隔离测试身份 | HTTP 状态/响应、App 日志、EMQX 服务端日志（只读）、只读 SSH 状态；不直连 DB | HTTP 响应（脱敏）、服务状态/端口/日志、只读 SSH 输出 |
| Mac 构建主机 | `mac@192.168.0.103`（当前 22 被拒） | 源码同步、`xcodebuild`、`codesign`、`devicectl` | SSH 会话、构建日志、`xcodebuild -showBuildSettings`、`swift test` | 主机/工具版本、构建日志、签名与安装输出 |
| Web/API（辅助） | 服务 HTTP 页面/API | Playwright + Edge 独立上下文，限时访问已确认入口 | 页面、网络响应、截图 | 脚本、响应、截图、控制台日志 |

### 4.1 观察入口的具体要求

- **Android**：UI 自动化优先 `uiautomator2`；原始日志 `adb logcat -v threadtime`；状态 `dumpsys package/notification/vibrator/audio/activity`；prefs `run-as com.jinyuni.dengbei_care cat shared_prefs/MyPrefs.xml`；数据库 `run-as` 复制后主机只读查询（含 `-wal/-shm`）。
- **iOS**：真机 UI 优先 XCUITest；工程当前无 UI 测试 target 时用人工操作 + 屏幕录制，并同时保留设备日志；构建/安装身份用 `xcodebuild` 日志、`codesign -dv --verify`、`xcrun devicectl` 输出；不得只写“安装成功”。
- **传感器**：先开串口/逻辑分析仪再复位或触发；串口原始字节与时间戳同时保存；逻辑分析仪保存原始 `.sr` 后再解码，采样率与样点数写入证据。
- **网关**：不假定可直连管理；身份通过 App 发现/配对结果和 BLE 读取日志确认。
- **服务**：只读检查优先；任何写接口/回读按已明确授权执行；证据脱敏，不回显口令、密钥、完整手机号。

---

## 5. 准备顺序（执行角色按此搭建）

> 原则：先冻结版本与权限，再准备主机工具，再准备设备/链路，最后才触发；接收端观测先就绪，刺激后置。任何一步失败记录实际原因，不跳过就绪判据直接做业务断言。

### P0 版本、范围与授权冻结

1. 读取 `file_manifest.txt`、`git status`、`git log`；记录 HEAD、工作区状态、本轮变更提交。
2. 确认当次 Android 实现交付：源码提交、构建命令、**A-FINAL** APK SHA-256/大小/签名/versionCode/Name，以及 **A-TEST**（`atest`，`1.9-atest`）身份；AB-003/AB-004 只作历史对照。确认 iOS 源码树版本与 IOS-SCAFFOLD-D01 修复提交；iOS 功能增量未交付时明确列出。
3. 确认测试对象是当次构建（A-FINAL/A-TEST、I-FINAL/I-TEST 分别记录），不得复用 AB-003/AB-004 或旧证据；列出本轮必须覆盖的功能矩阵与不在范围的项（TD-MOB-001 v1.5）。
4. 确认设备使用授权：Android 真机、传感器/网关、逻辑分析仪、既有服务只读入口、Mac/iPhone；确认无未授权的写/部署/DB 操作。
5. 形成本轮测试身份与数据策略：隔离手机号/账号、测试网关 MAC、测试 `dev_id`、测试温湿度；真实用户数据禁用。

**产物**：`evidence/test_env_<UTC>/00_scope_versions.txt`。

### P1 主机与工具

1. Android：确认 `java -version`、SDK 路径、Gradle wrapper、ADB；检查磁盘空间与离线依赖。
2. Keil/CW-DAPLink：确认工程文件、调试器枚举、目标芯片可识别；不更换芯片/Flash 算法。
3. sigrok：确认可执行文件、驱动、**当次** FX2 连接串；不沿用 2.32/2.19。
4. Mac：先做限时 SSH 可达性/认证检查；登录后记录 macOS/Xcode/SDK/命令行工具/签名身份/可用磁盘；确认 iPhone 已连接并信任。
5. 服务：确认 Windows 到 `8.140.23.253` 的 5000/8883/18083 可达；按授权取得只读 SSH 入口或记录不可用原因。

**产物**：`01_host_tools.txt`、`02_usb_serial_sigrok.txt`、`03_mac_xcode.txt`、`04_service_reachability.txt`。

### P2 设备与链路

1. Android：确认设备在线、型号/OS/serial、蓝牙/定位/权限、当前安装身份。
2. 传感器：确认供电与调试串口接线；先开 COM43 采集，再上电/复位，取得 `BOOT` 行；确认板上镜像身份。
3. 调试器：确认 Keil 能连接目标；仅在需要测试构建时编译/下载，下载后 `Verify OK`。
4. 逻辑分析仪：确认 D0=SCL、D1=SDA、共地；记录当次 `conn`、采样率、触发；先做一次被动采样检查线序（不驱动总线）。
5. 网关：确认供电；用 App 正常发现/配对流程确认 BLE 名称/地址；记录 `GwID`、`devCount`、`valueSize`、MTU、缓存值。
6. iPhone：确认 USB 连接、配对信任、开发者模式、可用开发者证书与描述文件。

**产物**：`10_android_device.txt`、`11_sensor_boot.txt`、`12_sigrok_probe.txt`、`13_gateway_identity.txt`、`14_iphone_state.txt`。

### P3 构建、签名与安装（按当次交付身份，R13）

1. **选择当次交付**：从当次实现交付清单读取 **A-FINAL**（官方构建入口产物）与 **A-TEST**（`atest`）的源码提交、构建命令、APK SHA-256/大小/签名/versionCode/Name；AB-003/AB-004 **不作为安装门槛**。若需重建，记录源码提交、构建命令/日志、`aapt dump badging`、`apksigner verify --print-certs`。
2. **A-FINAL 安装**：优先 `adb -s 12f046690506 install -r <A-FINAL.apk>` 保留数据；若签名/版本冲突，必须由测试执行能力确认数据可丢并记录后才允许卸载安装。安装后拉取 `base.apk` 复算 SHA-256，确认与**当次 A-FINAL**一致；**不要求匹配 AB-004 `43906509…`**。
3. **A-TEST 安装（仅受控输入用例）**：同 applicationId 覆盖安装 A-TEST（`versionName=1.9-atest`），记录安装身份；优先保留数据；A-TEST 不是交付对象。
4. **A-4 就绪检查**：确认 `atest` 接收器组件存在；每次进程启动/服务重建后发送 `ATEST_ENABLE` 并取得 `ATEST_ENABLE ok`；确认 `MqtttService.current()!=null`、目标 `dev_id` 已绑定、服务在线；发送一条合法 `TEST_FEED_READING` 取得 `ATEST_FEED accept`（详见 TD-MOB-001 §4.3.2/§6.1）。未重新启用即注入应被拒（`not_enabled`）。
5. **iOS**：在 Mac 上以修复后源码和实际工程构建；记录 `xcodebuild` 日志、`codesign` 输出、Bundle ID、版本、构建号；通过 `xcrun devicectl` 安装到已连接 iPhone；I-FINAL/I-TEST 分别记录。
6. **安装后身份绑定**：再次读取设备上的包身份/签名/哈希（Android `base.apk`；iOS 安装应用标识与版本），与当次构建产物绑定；记录 A-FINAL/A-TEST 安装/回退前后状态。
7. **测试后回装**：按 P6/§8 处理测试数据，重装**当次 A-FINAL**（不是 AB-004），回读身份并确认无 `atest` 测试入口。

**产物**：`20_android_build.txt`（A-FINAL/A-TEST 分别）、`21_android_install.txt`、`21b_android_atest_ready.txt`、`22_ios_build_sign.txt`、`23_ios_install.txt`、`24_android_restore.txt`。

### P4 服务、网络与测试身份

1. 手机连接可用网络，记录 SSID/默认路由/能否访问服务；不使用未确认的代理。
2. 使用隔离测试身份经 App 既有注册/登录路径建立 `registerphone`；经 App 既有保存路径设置已确认网关 MAC；记录来源。
3. 确认服务当前版本/端口/只读状态；确认 MQTT 业务认证是否可用（真实已注册 MAC；合成 MAC 预计 `not_authorized`）。
4. 若验证上传：确认 `/upload_data` 的写入授权与用户已明确回读策略；不直连 DB。

**产物**：`30_phone_network.txt`、`31_test_identity.txt`、`32_service_readonly.txt`、`33_mqtt_auth.txt`。

### P5 观测就绪（先于刺激）

1. 启动 Android logcat、UI 自动化会话、屏幕录制；准备 prefs/DB 快照。
2. 启动 iOS 设备日志/屏幕录制（真机 UI 测试或人工操作会话）。
3. 先打开 COM43 串口采集并保存原始字节；再准备复位/触发。
4. 确认逻辑分析仪采样参数与通道映射；需要时开始被动采样。
5. 确认手机端接收/读取就绪（网关已连接、`DATA_OK` 或明确终态）。

**产物**：`40_observation_ready.txt` + 原始日志/串口/`.sr`。

### P6 刺激、记录与恢复

1. 按 TD-MOB-001 v1.5 执行正常/异常/报警/取消/守护/重启等用例；每例记录刺激、时刻、版本、设备、参数、观察结果。A-TEST 注入按 TD-MOB-001 §4.3.2/§6.1 记录 `seq` 与来源区分。
2. 测试注入构建仅用于测试；测试结束恢复发布固件并 `Verify OK`，确认无 `TINJ`。
3. 恢复临时参数、权限、绑定、网络、App 版本/数据；记录保留或清理的测试数据。
4. 归档证据，更新 manifest 中的正式产物。

**产物**：`evidence/sw_mobile_<UTC>/` 全套 + 恢复记录 `90_restore.txt`。

---

## 6. 就绪判据

> “配置存在”不等于“就绪”。以下判据必须逐项有实际输出或明确失败原因。

### 6.1 Android 真机与安装

- `adb devices -l` 中目标 serial 状态为 `device`（非 `unauthorized/offline`）。
- 型号/OS/API 与配置一致：Redmi 8A、Android 10、API 29、serial `12f046690506`。
- **当次 A-FINAL** 的 SHA-256/versionCode/versionName/签名已记录；设备 `base.apk` 哈希与**当次 A-FINAL**一致（R13：不以 AB-004 `43906509…b689` 作为门槛）。
- **A-TEST**（使用受控输入时）的 `1.9-atest`/SHA-256/签名单独记录，且与 A-FINAL 可区分；A-TEST 安装不改变正式交付身份。
- **A-4 就绪**：`ATEST_ENABLE` 返回/日志 `ok`；服务运行、`dev_id` 已绑定；一次合法 `TEST_FEED_READING` 得到 `ATEST_FEED accept`；重启/服务重建后未重新启用被拒（`not_enabled`）。
- App 可启动，无启动崩溃/ANR；首页、设备列表、设置页可达。
- 蓝牙、定位权限实际授予；蓝牙开启；能发起扫描并得到可判定的结果（成功或明确失败原因）。
- 通知渠道/音量/勿扰/MIUI 省电白名单状态已记录；测试期间观测不被系统清理打断（若发生如实记录）。
- logcat、UI dump、prefs、DB 读取通道均可用；证据能关联到同一时间窗。
- Android 四项新增实现（D1/D3、D2、A-3、A-4）如未交付，对应用例标记 `NOT_EXECUTED`/`F-IMPL` 并注明实现交付缺项。

### 6.2 iOS 真机与签名

- Mac SSH 可达且认证成功（本轮 22 端口被拒，须先恢复）；主机身份与用户授权账号一致；写入工作目录可用。
- `xcodebuild -version`、`xcrun --sdk iphoneos --show-sdk-version`、`xcode-select -p` 已记录；Xcode 许可/命令行工具可用。
- 修复后 App target 在真机目标（非模拟器）上构建成功；记录完整命令、scheme、configuration、SDK、退出码与日志。
- 实际工程可签名到真机；签名错误为 0；`codesign -dv --verify` 与 Team/Bundle ID 已记录；描述文件与 Bundle ID 匹配。
- `xcrun devicectl list devices` 显示目标 iPhone 已配对且可用；iPhone 已信任电脑、开发者模式已开启。
- 安装成功；应用 Bundle ID/版本/构建号与构建产物一致；App 可启动，无立即崩溃。
- 设备日志/屏幕录制/XCUITest（或人工操作）通道可用；通知权限实际授予。
- 若实际 iPhone OS 与最低 iOS 14 冲突，记录具体限制并提交产品决定；不得默默提高最低版本。
- 功能增量（本地数据、BLE、MQTT/上传、报警静音、UI 对等、报告/后台、夹具）未交付时，相关功能用例 `NOT_EXECUTED`，不得用脚手架静态检查代替运行时结论。

### 6.3 传感器与串口

- COM43 可打开（9600 8N1，8 数据位、无校验、1 停止位）。
- 上电/复位后取得 `BOOT` 行，`uid` 8 位十六进制可读；随后有 `VDD/IOTEST/IOSIG/BUS` 与周期 `S/G/P` 行。
- 板上镜像身份（发布 `FD-002r8` 或测试构建）明确；测试构建含可区分 `TINJ`，发布构建不含 `TINJ`。
- 串口原始字节、打开时刻、复位时刻、采样窗口均已保存；不以解析后的文本替代原始记录。
- 若需逻辑分析仪：D0/D1 与 SCL/SDA 对应、共地、实际 `conn`、采样率、样点数、触发条件已记录；原始 `.sr` 可离线解码。

### 6.4 网关与 BLE

- 网关供电正常；手机 App 能按正常发现流程识别到预期网关（名称/地址与当次记录一致）。
- 读取终态可判定：`DATA_OK`，或明确的 `GATEWAY_NO_DATA/GATEWAY_NO_DEVICE/READ_INCOMPLETE/READ_INVALID/CONNECT_FAILED`。
- `GwID`、`devCount`、`valueSize`、MTU、返回长度/占位情况与当次读取一致；不把 N=0 或占位当成有效数据。
- 网关绑定/传感器 ID 映射与测试身份一致；不使用未确认的蓝牙地址替代传感器 ID。
- 双手机/多设备并发若未验证，明确记为未验证，不承诺容量。

### 6.5 既有服务与网络

- Windows/手机到 `8.140.23.253` 的 5000/8883/18083 可达；手机默认网络与 DNS 正常。
- `POST /login` 有可解释的 HTTP 响应；注册/登录路径使用的测试身份来源明确。
- MQTT 8883：TLS 证书链/主机名无错误；CONNACK 结果如实记录。`rc=0` 才可继续业务；`rc=5` 记为认证层缺口，不写成 TLS 失败。
- `/upload_data`：仅在明确授权下调用；记录请求时刻、响应状态、响应体摘要（脱敏）；HTTP 2xx 仅代表受理，不自动等于持久化/幂等通过。
- 只读 SSH 入口若可用，记录服务/端口/近期日志；若无认证，记录“未执行及原因”，不以此判服务失败。

### 6.6 证据完整性

- 每项结果绑定：源码/构建摘要、安装身份、设备、时间窗、输入/刺激、参数、原始证据路径。
- 未执行项写 `NOT EXECUTED` 及具体缺项；不得用旧 APK、旧版本、旧时间窗证据外推。
- 报告与原始证据一致；摘要不替代原始日志/截图/串口/`.sr`。

---

## 7. 受控替代方式与证明范围

> 依据 TD-MOB-001 v1.5 §4.1–§4.4。真实条件不足时选择最低必要层级，证据中注明层级；任何替代都不得写成“真实链路通过”或“真机验收通过”。
>
> **层级字典对照（N1）**：本表 L0–L9 是**本环境计划的“替代方式编号”**，与 TD-MOB-001 §4.1 的证据层级（L0/L1a/L1b/L2a/L2b/L3–L8）及 AA-007 A-4 的 `L1` 不是同一字典。对应关系：本表 **L1 读取级受控输入 = TD-MOB-001 `L2a` = AA-007 `L1`**；本表 L2 固件注入对应 TD 的 `L1a`/`L1b`；本表 L3 帧级对应 TD 的 `L2b`。证据中必须同时写出替代方式、`reading/cipher/plain`、包身份与证明范围，不得把读取级（L2a）与固件采样注入（L1a）混用。

| 层级 | 方式 | 使用条件 | 能证明 | 不能证明 |
|---|---|---|---|---|
| L0 真实网关缓存复读 | 使用网关已缓存的有效块，App 按 180 s 读取；先记录 `C_old` 再读取 | 网关已有缓存；记录缓存值与读取时刻 | App 读取、解析、显示、入库、报警节流与取消 | 无采样代次/序号，不能证明是新采样；不能证明实时性 |
| L1 读取级受控输入（APP-CI；=TD `L2a`；AA-007 `L1`） | Android `TEST_FEED_READING`/A-TEST；iOS `TestFixture`/I-TEST；默认关闭、正式包排除 | 实现已交付受控读数入口；记录注入层与开关 | 报警触发/取消、下降/紧急、守护新读数恢复等 App 用户可见行为 | 不证明 BLE/433/网关/传感器自然判定；不得作为 I-FINAL/A-FINAL 交付对象 |
| L2 固件注入（FW-INJ-S/L/F） | 传感器测试构建注入判定前采样/判定后强制发送/光照分类 | 测试构建已交付、烧录、`TINJ` 可观测；测试后恢复发布镜像 | 真实判定/组帧/CRC/Feistel/433/网关/BLE/App 的链路转发与显示 | 注入值不是物理量；不证明传感器对物理刺激的响应；缺构建时相关链路用例 `NOT_EXECUTED` |
| L3 帧级受控输入（APP-FRAME） | Android `TEST_FEED_FRAME cipher/plain`；iOS `IOS-H-FRAME` | 仅测试版；正式候选排除 | App 解密/守卫/解码/分流/无效帧拒绝的真机集成 | 不证明 BLE 传输、433、网关；非退出必需；可只由宿主测试覆盖纯逻辑分支 |
| L4 上传响应桩（UPLOAD-STUB） | Android `TEST_UPLOAD_BASE_URL`；iOS `IOS-UPLOAD-BASE-URL` | 不改既有服务；仅测试版 | 401/403/4xx/408/429/5xx/网络错误分类与重试保留 | 不证明真实服务受理/持久化/认证 |
| L5 宿主测试 | Gradle 单测、Android 静态/布局核查、iOS `swift test` | 主机依赖可用 | 纯逻辑、结构、回归 | 不证明真机权限、BLE、通知、后台、振动/声音 |
| L6 模拟器/AVD | Android AVD API 34；iOS Simulator | 仅作 UI/逻辑对照 | 页面结构、部分权限流程、UI 回归 | 不证明真实 BLE、真实通知/声音/震动、后台保活、系统回收 |
| L7 Web/API 脚本 | Playwright + Edge 访问既有服务页面/API | 已确认测试入口 | Web/API 响应、页面状态 | 不证明手机 App |
| L8 本地服务桩 | 本地桩复跑请求格式/错误分类 | 仅隔离网络/契约问题 | 请求结构、错误处理 | 不证明真实服务受理/持久化/认证 |
| L9 合成测试身份 | 合成手机号/MAC/dev_id | 只用于隔离测试数据 | 流程可达性、错误分类 | 不证明真实用户/真实网关身份；合成 MAC 不通过 EMQX 认证 |

**统一规则**：
- 读取级受控输入（本表 L1 = TD `L2a` = AA-007 `L1`）是报警/守护分支的可测性依赖；缺失时对应子项 `NOT_EXECUTED`，阶段按“验证未完成”记录，不判为产品功能缺陷，但也不得自行豁免。
- 固件注入（L2）、帧级输入（L3）、上传桩（L4）缺失只缩小证明范围；不得把新请求升级为产品缺陷，也不得从必需目标中删除 App 自身可见行为。
- 固件注入构建不得留在交付板件上；App 注入测试版不得作为本轮交付 APK/IPA；正式包必须无测试入口或夹具符号。
- 物理刺激（真实升温、真实无光）未取得测量证据时，相关整例保持 `NOT_EXECUTED` 或按替代层级限定结论。

---

## 8. 临时测试条件与恢复方式

| 临时条件 | 准备/记录 | 恢复方式 | 证据 |
|---|---|---|---|
| 测试用 APK/版本 | 构建摘要、安装字节、`firstInstallTime/lastUpdateTime` | 重新安装上一版同签名 APK（`-r` 保留数据）；若必须卸载，先确认数据可丢并记录 | 安装/回退前后 `dumpsys package`、哈希 |
| App prefs（参数、守护、绑定、`registerphone`、`mac_addr`、`gateway_ble_addr`、`macid_name_map`） | 测试前 `run-as` 导出快照；只记录必要字段，凭据脱敏 | 测试后按快照恢复原值；测试专用值逐项列出 | `prefs_before/after.xml`、差异说明 |
| App 本地数据库 | 测试前只读复制 DB 或记录行数/时间范围 | 测试后保留或按授权清理；不得无授权清空 | DB 副本、行数/时间范围 |
| 手机权限/蓝牙/定位/勿扰/音量 | 记录测试前状态 | 恢复原授权/开关状态；不强制关闭用户功能 | `settings`/`dumpsys` 前后快照 |
| 网关绑定/设备映射 | 记录 `macid_name_map`、BLE 地址、`GwID`、`devCount` | 删除测试绑定/恢复原映射；不刷写网关 | prefs、App 日志、读取结果 |
| 传感器测试注入构建 | 记录镜像/哈希、`TINJ` 模式、烧录时刻 | 恢复发布镜像 `fw_release/fw_sensor_FD-002r8.zip`，`Verify OK`，确认无 `TINJ`，重读 `BOOT uid` | 下载日志、Verify 输出、串口 BOOT |
| 串口/逻辑分析仪接线 | 拍照/记录 D0/D1/GND、连接串、采样参数 | 断电后拆除临时接线，恢复原状；不终止无关进程 | 接线记录、采集参数 |
| 手机网络/代理 | 记录 SSID、路由、DNS、代理状态 | 恢复默认网络；不改路由器/网关配置 | `ip route`、Wi-Fi/dumpsys |
| 服务测试数据 | 记录请求时刻、身份、dev_id、time、响应（脱敏） | 按用户决定保留或清理；无 DB 直连授权时只披露 | HTTP 响应、服务日志（只读） |
| A-TEST 注入测试包 | 构建类型/测试开关/源码提交/APK SHA-256/大小/签名 | 重装 A-FINAL 并回读其身份；不保留为交付对象 | 构建日志、APK 摘要、安装/回退前后 `dumpsys package` |
| A-FINAL 交付包 | 官方构建入口产物、源码提交、APK SHA-256/大小/签名、versionCode/Name、安装身份 | 作为交付对象保留 | 构建日志、badging、签名、无测试入口扫描、设备 `base.apk` 摘要 |
| I-TEST / I-FINAL | TestFixture 开关、Bundle ID/版本/构建号/签名、安装 UDID | I-FINAL 作为交付对象；I-TEST 可移除或覆盖安装 | 构建日志、`codesign`、`devicectl`、无夹具符号扫描 |
| iOS 测试构建/描述文件 | Bundle ID、版本、Team、安装时刻 | 重新安装上一版或移除测试版；不撤销开发者账号/证书 | `devicectl`/Xcode 日志、设备应用信息 |
| 临时脚本/测试夹具 | 放 `scripts/` 或测试目录，记录用途 | 测试后保留供复现或按规则清理；不修改产品源码 | 脚本、运行日志 |

---

## 9. 可复用条件与新增缺口

### 9.1 可复用

1. Android 真机 Redmi 8A 与 ADB；JDK 21、SDK 平台、Gradle wrapper、离线依赖缓存。
2. AB-004/AB-003 历史身份（`43906509…b689` / `80232c50…`）可用于对照/回退分析，但**不得作为当次构建或安装/回装门槛**（R13）。
3. COM43 适配器、CW-DAPLink（COM26 CDC）、FX2 硬件与 sigrok 工具；串口/逻辑分析仪证据规范。
4. 既有服务入口 `8.140.23.253` 与历史 HTTP/MQTT 记录；只读检查方法。
5. 既有 Android 测试资产：`evidence/aa005_android_check/`、`evidence/aa006_software_test_20261113/`、`evidence/sw_alarm_chain_20261126/`、`evidence/e2e_joint_p0_platform_20261126/`。
6. 既有测试设计：TD-MOB-001 v1.5、TD-SW-ALM-001、TD-EMB-ALM-001、E2E-SW-ALM-001、TD-002、TD-E2E-SW-006；本计划不重复其用例，只准备环境。
7. iOS 工程源码、`AiShouHuCore`、`scripts/ios/*` 与 11-29 的 Mac 实测记录（Mac/Xcode/SDK/Swift、`xcodebuild -list`、`swift test` 21/21、SPM 解析、Info.plist/entitlements、iOS 14 部署目标）。
8. iOS 历史需求与资料：`iOS版功能需求文档.md`、`iOS开发所需资料清单.md`、`iOS开发资料/`；只作需求参考。
9. 发布固件 `fw_release/fw_sensor_FD-002r8.zip` 与烧录/Verify 流程，可用于测试注入后的恢复。

### 9.2 新增/持续缺口

1. **iOS 修复后未重建**：Mac 本轮不可达，App target 无成功构建产物；运行时、签名、安装全部未验证。
2. **iOS 功能增量未交付**：本地数据、BLE、MQTT/上传、报警静音、UI 对等、报告/后台、受控夹具、真机构建安装共 8 项尚待实现，功能测试环境需随增量逐项建立。
3. **Android 四项已批准实现未交付**：D1/D3、D2、A-3、A-4；对应用例不能执行，不得以旧候选结论外推（A-4 未交付 ⇒ `F-IMPL`）。
4. **受控输入设施未交付**：Android A-4 `atest`/`ATEST_ENABLE`/`TEST_FEED_READING`、iOS I-TEST/`TestFixture`；无它们且无固件注入时，报警/守护分支 `NOT_EXECUTED`。
5. **iPhone/签名条件未知**：型号、OS、UDID、配对信任、开发者模式、Team/证书/描述文件。
6. **Mac 当前不可达**：`192.168.0.103:22` 连接被拒；原因未判定，需操作者恢复主机/网络/SSH。
7. **FX2 实际连接串与配置不一致**（2.32 vs 历史 2.11）；必须按当次枚举使用并更新证据，不猜地址。
8. **传感器板上电/UART1/镜像、CW-DAPLink 目标连接、网关供电/BLE/433 未核验**。
9. **物理刺激不可得**；发布固件阈值 0，室温不会自然触发“升温 >0.9 ℃ 且无光”。
10. **隔离测试身份、已确认网关 MAC、MQTT 业务认证、平台字段级回读授权未落实**。
11. **API 31+ 真机缺失；双手机/多设备并发容量未知**。
12. **上传响应桩、固件注入构建未交付**（属可选/链路补充条件，缺失只缩小证明范围）。
13. **Android instrumented 测试的 Gradle UTP 依赖缺失/无外网**（历史记录）；真机验证以 ADB/UIAutomator 为主，记录该限制。

---

## 10. 证据路径与记录规范

### 10.1 本次规划

- `evidence/test_env_plan_20261201/checks.txt`：本轮只读检查的命令、结果与边界。

### 10.2 后续搭建与执行建议

- 搭建：`evidence/test_env_<UTC>/`
  - `00_scope_versions.txt`
  - `01_host_tools.txt`
  - `02_usb_serial_sigrok.txt`
  - `03_mac_xcode.txt`
  - `04_service_reachability.txt`
  - `10_android_device.txt`
  - `11_sensor_boot.txt`
  - `12_sigrok_probe.txt`
  - `13_gateway_identity.txt`
  - `14_iphone_state.txt`
  - `20_android_build.txt`、`21_android_install.txt`
  - `22_ios_build_sign.txt`、`23_ios_install.txt`
  - `30_phone_network.txt`、`31_test_identity.txt`、`32_service_readonly.txt`、`33_mqtt_auth.txt`
  - `40_observation_ready.txt`
  - `90_restore.txt`
- 用例执行：`evidence/sw_mobile_<UTC>/`
  - 原始 logcat / 设备日志、UI XML/截图/录屏、prefs/DB 副本、串口原始字节+时间戳、`.sr`、HTTP 响应（脱敏）、服务只读输出、恢复前后快照。
- 正式报告与计划：`artifacts/`，并在 `file_manifest.txt` 登记。
- 原始证据按仓库规则保留；不在报告正文回显口令、密钥、完整手机号或未脱敏的凭据。

### 10.3 关联规则

- 每条用例结果必须能关联到：源码/构建摘要 + 安装身份 + 设备 + 时间窗 + 输入/刺激 + 参数 + 原始证据。
- 旧版本/旧时间窗证据不得复用为本轮结论。
- `HTTP 200`、`安装成功`、`端口开放`、`设备枚举`、`工程存在`均不能单独作为功能通过依据。

---

## 11. 安全、权限与禁止事项

1. 不回显、不写入仓库：服务器口令、SSH 私钥、AES 密钥、MQTT 口令、完整手机号、AccessKey、Mac 登录凭据。
2. 不使用真实用户数据；测试身份/网关 MAC/`dev_id` 与生产隔离，保留或清理必须披露。
3. 不修改权限文件、不自行重装驱动或系统、不改变网络/网关配置。
4. 不递归删除项目或备份；清空数据库等不可逆操作需人工明确确认。
5. 不终止无关进程；串口/逻辑分析仪被占用时说明具体占用，不强行关闭。
6. 不烧录既有网关；传感器仅使用指定 Keil 工程与保存的 Flash 算法。
7. 不直连 MySQL、不调用未授权写接口、不重新部署或重启服务。
8. 不把配置存在、模拟器、宿主单测、注入、缓存或 Web/API 脚本写成真实链路通过。
9. TLS 与 MQTT 认证分别判定；不得关闭证书校验来解决连接失败。
10. iOS 构建签名使用操作者提供的现有账号/证书；不在用户机器上创建或撤销签名资产，不安装未授权工具。

---

## 12. 待人工/其他角色提供的事项

| 事项 | 责任/来源 | 影响 | 对应条件 |
|---|---|---|---|
| 恢复 Mac 主机可达与 SSH 认证 | 操作者 | iOS 同步、构建、签名、安装均无法开始（本轮 22 被拒） | `EXT-01` |
| iPhone 实体与可用开发者签名（Team/证书/描述文件/UDID） | 操作者/Apple 账号持有者 | iOS 真机安装与验证 | `EXT-02` |
| iOS 功能增量交付（本地数据、BLE、MQTT/上传、报警静音、UI 对等、报告/后台、夹具、构建安装） | iOS 实现 | iOS 功能测试的前置产物 | `F-IMPL` |
| iOS 修复后重新构建并给出构建身份 | iOS 实现/构建能力 | 关闭 `IOS-SCAFFOLD-D01` 并产生可安装 App | `EXT-01` |
| Android 四项已批准实现（D1/D3、D2、A-3、A-4） | Android 实现 | 对应缺陷/诊断/受控输入用例无法执行 | `F-IMPL` / `APP-DIAG` / `APP-CI-AND` |
| 读取级受控输入（Android A-4 `ATEST_ENABLE`/`TEST_FEED_READING`；iOS I-TEST/`TestFixture`） | Android/iOS 实现 | 无物理刺激时报警/守护分支无法驱动 | `APP-CI-AND` / `APP-CI-IOS` |
| 固件注入构建（INJ-S/L/F，默认关闭、可恢复） | 固件/嵌入式 | 跨链路新事件/光照分类验证；非 App 交付义务 | `C-CHAIN` |
| 隔离测试手机号/账号（可接收短信） | 操作者/产品 | 注册/登录/上传/MQTT 身份 | `EXT-03` |
| 已确认的网关 MAC、绑定关系、MQTT 业务凭据 | 操作者/网关资料 | MQTT 业务认证与上传归属 | `EXT-04` |
| Android A-3 真机诊断稳定窗口 | 操作者/测试执行 | A-3 诊断证据与通知观察 | `EXT-09` |
| 平台 `/upload_data` 写入与字段级回读授权 | 用户/平台负责方 | 上传受理、幂等、持久化验证；按既有决定暂不执行回读 | `EXT-05` |
| 测试数据保留/清理决定 | 用户 | 服务测试行、App 数据、绑定关系的处置 | — |
| 是否接受“真实物理刺激未执行”的限定结论 | 用户/验收方 | 本轮整体验收范围与结论表述 | `EXT-06` |
| 最低 iOS 版本（需求 v1.0 为 14，资料建议 16） | 产品决定 | 构建目标、API 与图表/通知能力；11-29 实测 Xcode 16.4 接受 14.0 | — |

---

## 13. 本计划状态

- **计划交付：就绪**（本文件）。计划包含真实设备/服务入口、刺激与观察方式、准备顺序、逐项就绪判据、证据路径、恢复方式、替代方案与证明边界。
- **环境整体：未就绪**。
  - Android：真机与工具链在位；当次 A-FINAL/A-TEST 交付前，相关用例不能执行（AB-003/AB-004 仅历史对照）；四项新实现交付后先按 P3/§6.1 核验当次身份与 A-4 就绪，再开始功能用例。
  - iOS：源码与历史 Mac 工具链记录在位，但本轮 Mac 不可达、修复后未重建；iPhone/签名与功能增量未就绪，iOS 真机功能测试不能开始。
  - 传感器/网关/服务业务链路与物理刺激仍需按第 12 节补齐；链路结论不得由端口开放或设备枚举推出。
- **后续动作**：由实际负责的测试执行能力按本计划搭建并逐项记录；发现条件变化时先更新版本/身份与证据，不沿用旧结论。计划中的待办是否采纳由人决定。

---

## 14. 修订记录

### 14.1 R13 修订（2026-12-01）

> 依据 `artifacts/test_design_review_mobile.md` R13。AB-003/AB-004 是本文件 2026-12-01 只读检查窗口的历史实测记录，**不是当次修复包的安装/回装门槛**。

| 修订点 | 原表述/位置 | 现规则/位置 |
|---|---|---|
| 构建/安装身份 | P3 要求安装后哈希与 AB-004 `43906509…` 一致；§6.1 以 AB-004 为门槛 | 从当次实现交付清单选择 **A-FINAL/A-TEST**，安装后与**当次 A-FINAL** 一致；AB-003/AB-004 仅历史对照（P3、§6.1、§2 表注、§9.1、§13） |
| 交付项数量 | 只列 A-1/A-2/A-3 三项 | 四项：`alarm-stop-cancel/v1`、`alarm-episode-dedup/v1`、`alarm-diagnostics/v1`、`controlled-reading-input/v1`（§0.2、§3、§9.2、§12、§13） |
| A-4 就绪检查 | 无 | P3 新增 `ATEST_ENABLE`/服务重建复位/`dev_id` 绑定/服务在线/一次合法 `TEST_FEED_READING`；§6.1 新增 A-4 就绪判据 |
| 测试后回装 | 未明确恢复目标 | P3 第 7 步：重装**当次 A-FINAL**（不是 AB-004）并回读身份、确认无测试入口 |
| 文档版本 | TD-MOB-001 v1.3 | TD-MOB-001 v1.5 |

- 本修订未修改产品源码、构建、烧录、安装或服务；未连接设备/Mac；不要求现在搭建环境；历史 §2 实测原文保留并标注检查窗口。
