# 手机 App 真机测试环境搭建方案（Android / iOS）

状态：测试环境搭建计划（`ENVIRONMENT_PLAN_READY`）。本文件只规划环境与就绪判据，不执行安装、构建、烧录、串口采集、设备业务操作或服务写入。
负责角色：软件测试
检查日期：2026-11-29（Asia/Shanghai）；限时只读检查窗口 2026-11-29T03:37Z ~ 03:42Z
计划依据：Project Goal；`runtime/environment.yaml`、`runtime/permissions.yaml`；`artifacts/system_analysis_mobile_current.md`；`artifacts/android_build.md`；`artifacts/software_test_design_alarm_chain.md`；`artifacts/embedded_test_design_alarm_chain.md`；`dengbei_care/iOS版功能需求文档.md`；`dengbei_care/iOS开发所需资料清单.md`；`服务器迁移记录.md`。
原始检查记录：`evidence/test_env_plan_20261129/checks.txt`。

---

## 0. 结论摘要

1. **Android 侧具备继续搭建的主要条件**：Redmi 8A 真机在线，当前安装的 `com.jinyuni.dengbei_care` 版本 `versionCode 10 / versionName 1.9`，`base.apk` SHA-256 与本轮仓库记录的 AB-003 候选一致；JDK 21、Android SDK（platform 29/30/31/34、build-tools 34.0.0）、Gradle 8.4 缓存、ADB、CW-DAPLink、COM43、FX2 逻辑分析仪均在位。**但本轮 APK 尚未产出**（`app/build/outputs/apk/debug/` 为空），必须重新构建并重新绑定构建、安装和证据身份。
2. **测试链路尚未验证**：COM43 只是 Prolific 适配器在位；传感器板上电、UART1 输出、板上镜像、CW-DAPLink 对目标芯片的下载连接、网关供电/433/BLE、逻辑分析仪接线和采集均未核验。不能由“端口/设备在位”推出链路可用。
3. **iOS 侧尚不具备搭建条件**：本机仓内未发现 Swift/Objective-C/`project.pbxproj` 工程；用户授权的 Mac `mac@192.168.0.103:22` 网络可达，但本次无可用 SSH 认证；iPhone 型号/OS/UDID、配对信任、开发者模式、Team/证书/描述文件均未确认。
4. **真实物理刺激缺失且不可自行构造**：现场有光、不能调温、不能改变光强，当前发布固件判据下室温不会自然触发上报。需要由实现侧提供测试专用注入构建，或在 App 输入边界使用受控注入；两者证明范围不同，均不得写成真实物理/完整链路通过。
5. **可复用的既有条件**：Android 真机与工具链、COM43/调试器/逻辑分析仪硬件、既有服务入口、历史 APK 与真机测试资产、既有测试设计和证据目录规范。
6. **新增/持续缺项**：iOS 源码与 Mac 认证、iPhone 签名安装、FX2 实际连接串变化（配置 2.32，实测 2.11）、传感器与网关在线身份、隔离测试身份、MQTT 业务认证、API 31+ 真机、多设备/双手机并发、平台字段级回读授权。
7. **本计划状态**：计划可交付，计划内待办由人决定是否采纳；**环境整体未就绪**，不表示 Android 或 iOS 任一端功能通过。

---

## 1. 范围与边界

### 1.1 本轮测试对象

- 交付对象：Android App 与原生 iOS App 两款手机应用，分别使用本轮源码构建的安装包在真机上独立验证。
- 测试链路：传感器（CW32L010 + GXHT40 + 光照 + 433 发射）→ 433MHz → 网关（CH592/beiwov2）→ BLE → 手机 App；App 另有 HTTP `/upload_data` 与 MQTT 8883 平台路径。
- 传感器、网关、既有服务只作为测试链路和被测外部条件，不作为本轮改造对象。

### 1.2 明确不纳入

- 不调节温度、不改变光强、不做功耗测量、不修改硬件。
- 不烧录或修改既有网关，不寻找未授权的网关管理入口。
- 不重新部署既有服务，不直连数据库，不调用未授权的写入/回读接口。
- 不安装/卸载手机应用、不清空应用数据、不烧录/复位目标，除非由获准的测试执行角色在对应阶段按已批准步骤执行。
- 不以模拟器、AVD、单元测试、App 注入或缓存放行代替真机/真实链路验收。

---

## 2. 本轮限时检查结果（只读）

> 详细命令与原始输出见 `evidence/test_env_plan_20261129/checks.txt`。结果只说明“在位/可达/可读”，不说明业务通过。

| 对象 | 检查结果 | 分类 |
|---|---|---|
| Android 真机 | `adb devices -l`：`12f046690506 device product:olivelite model:Redmi_8A`；Android 10 / API 29 / Xiaomi | **已核实在线**（不证明业务） |
| 当前安装 App | `versionCode=10`、`versionName=1.9`；`base.apk` SHA-256 `80232c50…de4b`，MD5 `a97ed9be…ce69`，与 AB-003 一致 | **已核实安装身份**（旧候选，不等于本轮构建） |
| 手机权限/无线 | FINE/COARSE 定位 granted；BLUETOOTH/ADMIN granted；CAMERA denied；蓝牙 ON；location_mode=3 | **已核实状态** |
| Android 构建工具 | JDK 21.0.2；SDK 位于 `D:\mylearn\android_jdk`，含 platform 29/30/31/34、build-tools 34.0.0；Gradle 8.4 已缓存 | **配置在位**，本轮未构建 |
| 本轮 APK | `dengbei_care/app/build/outputs/apk/debug/` 无 APK | **缺少本轮产物**，需重建 |
| 传感器串口 | `COM43 = Prolific VID:PID 067B:2303`（LOCATION 1-9.4.2） | **适配器在位**，板上电/输出未核验 |
| 调试器 | `USB VID_C251&PID_F001` 复合设备（含 COM26 CDC 与 HID） | **USB 在位**，目标连接/下载未核验 |
| 逻辑分析仪 | `fx2lafw:conn=2.11`，Cypress FX2 16 通道 | **设备枚举在位**，接线/采集未核验；**与配置 2.32 不一致** |
| 既有服务网络 | `8.140.23.253` 的 5000/8883/18083 TCP OPEN；`GET /`→404、`POST /login`→415、`GET 18083/`→200 | **入口可达**，业务/认证未核验 |
| 既有服务 SSH | 22 开放；BatchMode 无可用公钥/口令，认证被拒 | **配置存在，认证未建立**（需按资料口令或操作者提供方式） |
| Mac / SSH | `192.168.0.103:22` OPEN；`mac@…` BatchMode 认证被拒 | **网络可达，认证缺失**（需操作者提供） |
| 本地 iOS 工程 | Glob `**/*.{swift,pbxproj,m,mm}` 无结果 | **缺少条件**（实现产物未交付） |
| 传感器物理刺激 | 有光、不可调温/调光；发布固件光判据 `LIGHT_DARK_THRESHOLD_CODE=0` | **真实条件缺失**，需受控替代 |

---

## 3. 三类环境状态

### 3.1 已核实可用（本轮观察到，含义受限于检查项）

1. Android 真机在线：Redmi 8A / `12f046690506` / Android 10 / API 29；ADB 可读。
2. 手机已安装旧候选 App：包名 `com.jinyuni.dengbei_care`、`vC10/vN1.9`，安装字节 SHA-256 `80232c50…de4b`，`firstInstallTime=2026-11-26 23:39:36`。
3. Android 构建工具链在位：JDK 21.0.2、SDK 平台与 build-tools、Gradle 8.4 缓存、工程 wrapper。
4. COM43 串口适配器在位；CW-DAPLink USB 复合设备在位；FX2 逻辑分析仪可被 sigrok 枚举。
5. 既有服务网络入口可达：5000/8883/18083 端口开放，EMQX Dashboard 根路径 HTTP 200，注册服务对空请求有 HTTP 响应。
6. Mac SSH 端口可达，说明主机与网络路径存在（但认证未建立）。
7. 手机蓝牙已开启、定位高精度已开启、定位权限已授予。

### 3.2 配置存在、待实际核验

| 条件 | 配置/历史依据 | 待核验内容 |
|---|---|---|
| 传感器板 + UART1 | COM43/9600 8N1；`docs/03_传感器调试串口手册.md`；历史 BOOT/S/G/P 行 | 板上电、UART1 接线、波特率、板上镜像版本、`BOOT uid`、S/G/P 实际输出 |
| CW-DAPLink + Keil | 工程 `MDK/Project.uvprojx`、工程保存调试器/Flash 算法 | Keil 能否识别目标、编译/下载/Verify OK；不得另选芯片或固件 |
| 网关 | 既有设备；App 发现/配对流程 | 供电、433 接收、BLE 名称/地址、`GwID`、`devCount`、`DATA_OK`、缓存复读 |
| 逻辑分析仪接线 | D0=SCL、D1=SDA、共地；4 MHz、D1 falling 触发 | 实际连接串（本次 2.11）、通道映射、共地、电平兼容、原始 `.sr` 采集 |
| 既有服务业务 | EMQX 5.8.0、`abr.py`、MySQL；历史 HTTP 200 | 当前运行版本、`/login` 业务响应、MQTT CONNACK、`/upload_data` 受理/幂等/持久化 |
| 手机 Wi-Fi/网络 | 历史默认网络 `ZTE_607157`、`192.168.0.103/24` | 当前 SSID、默认路由、能否访问 `8.140.23.253`、代理/私网限制 |
| 测试身份 | 历史运行态合成身份 `registerphone=14000000001`、`mac_addr=0200000000A1` | 是否仍存在、是否隔离、是否可接收短信、是否与真实用户数据分离；合成 MAC 在 EMQX 无账号 |
| 通知/震动/后台 | Android MIUI 与 iOS 平台规则 | 权限实际授予、锁屏/后台/强退/勿扰下的通知与震铃表现 |
| iOS 构建条件 | 用户授权 `mac@192.168.0.103` | macOS/Xcode/SDK、命令行工具、签名身份、描述文件、iPhone 配对/开发者模式 |

### 3.3 缺少条件

1. **本轮 Android APK 未产出**：构建目录为空；必须由 Android 实现交付本轮构建，并记录源码提交、构建命令、新 APK SHA-256/versionCode/签名。
2. **本地 iOS 原生工程不存在**：仓内无 Swift/ObjC/`pbxproj`；iOS 测试环境必须在 iOS 实现交付实际工程后才能搭建。
3. **Mac SSH 认证不可用（本次）**：无可用公钥/口令；需操作者在执行阶段提供已有凭据或建立认证。凭据不得写入仓库或证据。
4. **iPhone 条件未知**：型号、iOS 版本、UDID、配对信任、开发者模式、Team/证书/描述文件、Bundle ID、可用磁盘/路径均未确认。
5. **传感器真实上报条件缺失**：现场有光、不可调温/调光；发布固件在 `LIGHT_DARK_THRESHOLD_CODE=0` 下只会因 `>35 °C` 上报，室温不会自然触发。需要实现侧提供测试注入构建，或在 App 输入边界注入；不得把物理环境写成已满足。
6. **网关身份与容量未确认**：BLE 地址、`GwID`、绑定关系、供电、433 链路；双手机/多设备同时连接的容量未知。
7. **隔离测试身份未准备**：注册/登录需要可接收短信的手机号或既有测试账号；`/upload_data` 与 MQTT 需与真实用户隔离的身份和已确认网关 MAC。
8. **平台字段级回读未授权**：历史人工决定“不用回读，传上去就行了”；若本轮要验证持久化/幂等，需明确只读回读授权；不得直连数据库。
9. **API 31+ 真机缺失**：现有真机为 API 29，无法覆盖 `BLUETOOTH_SCAN`/`POST_NOTIFICATIONS` 等新权限分支的真机行为。
10. **多设备/多传感器源缺失**：真实多设备分流、多手机并发、完整 9 设备容量边界无现成条件。

---

## 4. 真实设备、服务、刺激与观察入口

| 对象 | 真实设备/服务 | 刺激/触发入口 | 观察入口 | 证据 |
|---|---|---|---|---|
| Android App | Redmi 8A `12f046690506`；本轮 APK | 安装/升级、启动、UI 操作、网关扫描/连接、守护开关、阈值与参数、报警/停止 | `adb`（install/logcat/dumpsys/ui dump/screencap/screenrecord）、`android_test` UI 自动化、`run-as` prefs、`run-as`/DB 副本 | 原始 logcat、UI XML、截图/录屏、包身份、prefs、DB 副本 |
| iOS App | 用户 iPhone（经 Mac） | Xcode 构建/签名/安装、XCUITest 或人工 UI 操作、BLE 扫描/连接、通知/声音/震动、后台/锁屏 | Xcode Devices、`xcrun devicectl`、设备控制台/`log stream`、XCUITest、屏幕录制 | 构建日志、签名校验、安装身份、设备日志、测试结果包、截图/录屏 |
| 传感器 | CW32L010 + GXHT40 + 光敏 + UM2005C | 上电/复位；必要时下载测试注入构建；不调温/不调光 | COM43 9600 8N1 原始串口；逻辑分析仪 D0/D1 | 原始串口字节+时间戳、`.sr`、采样参数、BOOT/S/G/P/TINJ 解析 |
| 网关 | CH592/beiwov2 既有网关 | 供电；由手机 App 正常发现/配对/绑定；不改固件、不刷写 | App BLE 日志/读取终态、平台 MQTT 客户端观察；无独立管理入口 | App logcat/Console、`GwID`/`devCount`/缓存值、平台连接日志 |
| 逻辑分析仪 | Cypress FX2（本次 `conn=2.11`） | 被动采样，SDA 下降沿触发；不主动驱动总线 | sigrok 原始 `.sr`，离线解码 | `.sr`、采样率/样点数、通道映射、接线照片/说明 |
| 既有服务 | `8.140.23.253`：EMQX 8883/1883/18083、`abr.py` 5000、MySQL 3306 | App 正常网络请求/MQTT；必要时用隔离测试身份 | HTTP 状态/响应、App 日志、EMQX 服务端日志、只读 SSH 状态；不直连 DB | HTTP 响应（脱敏）、服务状态/端口/日志、只读 SSH 输出 |
| Web/API（辅助） | 服务 HTTP 页面/API | Playwright + Edge 独立上下文，限时访问已确认入口 | 页面、网络响应、截图 | 脚本、响应、截图、控制台日志 |

### 4.1 观察入口的具体要求

- **Android**：UI 自动化优先 `uiautomator2`（`android_test`）；原始日志用 `adb logcat -v threadtime`；状态用 `dumpsys package/notification/vibrator/audio/activity`；prefs 用 `run-as com.jinyuni.dengbei_care cat shared_prefs/MyPrefs.xml`；数据库用 `run-as` 复制后主机只读。
- **iOS**：真机 UI 优先 XCUITest；无 UI 测试目标时用人工操作 + 屏幕录制，并同时保留设备日志。构建/安装身份用 `xcodebuild` 日志、`codesign -dv`、`xcrun devicectl` 输出；不得只写“安装成功”。
- **传感器**：先开串口/逻辑分析仪再复位或触发；串口原始字节与时间戳同时保存；逻辑分析仪保存原始 `.sr` 后再解码，采样率与样点数写入证据。
- **网关**：不假定可直连管理；身份通过 App 发现/配对结果和 BLE 读取日志确认。
- **服务**：只读检查优先；任何写接口/回读按已明确授权执行；证据脱敏，不回显口令、密钥、完整手机号。

---

## 5. 准备顺序（执行角色按此搭建）

> 原则：先冻结版本与权限，再准备主机工具，再准备设备/链路，最后才触发；接收端观测先就绪，刺激后置。任何一步失败记录实际原因，不跳过就绪判据直接做业务断言。

### P0 版本、范围与授权冻结

1. 读取 `file_manifest.txt`、`git status`、`git log`；记录 HEAD、工作区状态。
2. 确认本轮 Android 源码提交与 iOS 工程提交（iOS 工程尚不存在时记录“未交付”，不虚构）。
3. 确认测试对象是本轮构建，不得复用旧 APK/旧证据；列出本轮必须覆盖的功能矩阵与不在范围的项。
4. 确认设备使用授权：Android 真机、传感器/网关、逻辑分析仪、既有服务只读入口、Mac/iPhone；确认无未授权的写/部署/DB 操作。
5. 形成本轮测试身份与数据策略：隔离手机号/账号、测试网关 MAC、测试 `dev_id`、测试温湿度；真实用户数据禁用。

**产物**：`evidence/test_env_<UTC>/00_scope_versions.txt`。

### P1 主机与工具

1. Android：确认 `java -version`、SDK 路径、Gradle wrapper、ADB；检查磁盘空间与离线依赖。
2. Keil/CW-DAPLink：确认工程文件、调试器枚举、目标芯片可识别；不更换芯片/Flash 算法。
3. sigrok：确认可执行文件、驱动、**当次** FX2 连接串；不沿用 2.32/2.19。
4. Mac：通过操作者提供的认证登录；记录 macOS/Xcode/SDK/命令行工具/签名身份/可用磁盘；确认 iPhone 已连接并信任。
5. 服务：确认 Windows 到 `8.140.23.253` 的 5000/8883/18083 可达；按授权取得只读 SSH 入口或记录不可用原因。

**产物**：`01_host_tools.txt`、`02_usb_serial_sigrok.txt`、`03_mac_xcode.txt`、`04_service_reachability.txt`。

### P2 设备与链路

1. Android：确认设备在线、型号/OS/serial、蓝牙/定位/权限、当前安装身份。
2. 传感器：确认供电与调试串口接线；先开 COM43 采集，再上电/复位，取得 BOOT 行；确认板上镜像身份。
3. 调试器：确认 Keil 能连接目标；仅在需要测试构建时编译/下载，下载后 `Verify OK`。
4. 逻辑分析仪：确认 D0=SCL、D1=SDA、共地；记录当次 `conn`、采样率、触发；先做一次被动采样检查线序（不驱动总线）。
5. 网关：确认供电；用 App 正常发现/配对流程确认 BLE 名称/地址；记录 `GwID`、`devCount`、读取终态。
6. iPhone：确认 USB 连接、配对信任、开发者模式、可用开发者证书与描述文件。

**产物**：`10_android_device.txt`、`11_sensor_boot.txt`、`12_sigrok_probe.txt`、`13_gateway_identity.txt`、`14_iphone_state.txt`。

### P3 构建、签名与安装

1. Android：`cd dengbei_care && ./gradlew :app:assembleDebug --offline`；记录构建日志、APK 路径、SHA-256/MD5、`aapt dump badging`、`apksigner verify --print-certs`。
2. Android 安装：优先 `adb -s 12f046690506 install -r <apk>` 保留数据；若签名/版本冲突，必须由测试执行角色确认数据可丢并记录后才允许卸载安装。
3. iOS：在 Mac 上使用实际工程与 Team/描述文件构建；记录 `xcodebuild` 日志、`codesign` 输出、Bundle ID、版本、构建号；通过 `xcrun devicectl` 安装到已连接 iPhone。
4. 安装后再次读取设备上的包身份/签名/哈希（Android `base.apk`；iOS 安装应用标识与版本），与构建产物绑定。

**产物**：`20_android_build.txt`、`21_android_install.txt`、`22_ios_build_sign.txt`、`23_ios_install.txt`。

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

1. 按测试设计执行正常/异常/报警/取消/守护/重启等用例；每例记录刺激、时刻、版本、设备、参数、观察结果。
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
- 本轮 APK 的 SHA-256/versionCode/versionName/签名已记录；设备 `base.apk` 哈希与之一致。
- App 可启动，无启动崩溃/ANR；首页、设备列表、设置页可达。
- 蓝牙、定位权限实际授予；蓝牙开启；能发起扫描并得到可判定的结果（成功或明确失败原因）。
- logcat、UI dump、prefs、DB 读取通道均可用；证据能关联到同一时间窗。

### 6.2 iOS 真机与签名

- Mac SSH 认证成功；主机身份与用户授权账号一致；写入工作目录可用。
- `xcodebuild -version`、`xcrun --sdk iphoneos --show-sdk-version`、`xcode-select -p` 已记录；Xcode 许可/命令行工具可用。
- 实际工程可构建到真机；签名错误为 0；`codesign -dv` 与 Team/Bundle ID 已记录。
- `xcrun devicectl list devices` 显示目标 iPhone 已配对且可用；iPhone 已信任电脑、开发者模式已开启。
- 安装成功；应用 Bundle ID/版本/构建号与构建产物一致；App 可启动，无立即崩溃。
- 设备日志/屏幕录制/XCUITest（或人工操作）通道可用；通知权限实际授予。
- 若最低 OS/实际 iPhone OS/Xcode 与需求 v1.0 的 iOS 14 冲突，记录具体限制并提交产品决定；不得默默提高最低版本。

### 6.3 传感器与串口

- COM43 可打开（9600 8N1，8 数据位、无校验、1 停止位）。
- 上电/复位后取得 `BOOT` 行，`uid` 8 位十六进制可读；随后有 `VDD/IOTEST/IOSIG/BUS` 与周期 `S/G/P` 行。
- 板上镜像身份（发布 `FD-002r8` 或测试构建）明确；测试构建含可区分 `TINJ`，发布构建不含 `TINJ`。
- 串口原始字节、打开时刻、复位时刻、采样窗口均已保存；不以解析后的文本替代原始记录。
- 若需逻辑分析仪：D0/D1 与 SCL/SDA 对应、共地、实际 `conn`、采样率、样点数、触发条件已记录；原始 `.sr` 可离线解码。

### 6.4 网关与 BLE

- 网关供电正常；手机 App 能按正常发现流程识别到预期网关（名称/地址与当次记录一致）。
- 读取终态可判定：`DATA_OK`，或明确的 `GATEWAY_NO_DATA/GATEWAY_NO_DEVICE/READ_INCOMPLETE/READ_INVALID/CONNECT_FAILED`。
- `GwID`、`devCount`、返回长度/占位情况与当次读取一致；不把 N=0 或占位当成有效数据。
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

| 层级 | 方式 | 使用条件 | 能证明 | 不能证明 |
|---|---|---|---|---|
| L1 真实链路 + 固件测试注入 | 由固件实现提供默认关闭的注入/强制上报构建；注入固定 `NORM/THR/DROP/EMG` 值，走真实判定/组帧/CRC/Feistel/433/网关/BLE/App | 测试构建已交付、烧录、`TINJ` 可观测；测试后恢复发布固件 | 真实链路各段的转发、显示、入库、报警、停止、守护 | 注入值不是物理量；不证明传感器对物理刺激的响应 |
| L2 App 输入边界注入 | Android 实现提供测试版，在 BLE FFE2 读取后/解密前注入受控 160 B 密文帧 | 固件测试构建不可用、需隔离 App 缺陷；仅测试版，正式候选必须移除 | App 既有解密/守卫/解码/入库/UI/报警路径 | 不证明 BLE 传输、433、网关；不能替代 L1 |
| L3 网关缓存复读 | 使用网关已缓存的有效块，App 按 180 s 读取 | 网关已有缓存；记录缓存值与读取时刻 | App 读取、解析、显示、入库、报警节流与取消 | 无采样代次/序号，不能证明是新采样；不能证明实时性 |
| L4 宿主机测试 | Gradle 单测、Android 静态/布局核查、iOS 单元测试 | 主机依赖可用 | 纯逻辑、结构、回归 | 不证明真机权限、BLE、通知、后台、振动/声音 |
| L5 模拟器/AVD | Android AVD API 34；iOS Simulator | 仅作 UI/逻辑对照 | 页面结构、部分权限流程、UI 回归 | 不证明真实 BLE、真实通知/声音/震动、后台保活、系统回收 |
| L6 Web/API 脚本 | Playwright + Edge 访问既有服务页面/API | 已确认测试入口 | Web/API 响应、页面状态 | 不证明手机 App |
| L7 服务桩/本地 API | 本地桩复跑请求格式/错误分类 | 仅隔离网络/契约问题 | 请求结构、错误处理 | 不证明真实服务受理/持久化/认证 |
| L8 合成测试身份 | 合成手机号/MAC/dev_id | 只用于隔离测试数据 | 流程可达性、错误分类 | 不证明真实用户/真实网关身份；合成 MAC 不通过 EMQX 认证 |

**统一规则**：
- 真实条件不足时，按上表选择最低必要替代，并在证据中写明层级。
- 任何替代方式都不得在报告中写成“真实链路通过”或“真机验收通过”。
- 固件注入构建不得留在交付板件上；App 注入测试版不得作为本轮交付 APK。
- 物理刺激（真实升温、真实无光）未取得测量证据时，相关整例保持 `NOT EXECUTED` 或按替代层级限定结论。

---

## 8. 临时测试条件与恢复方式

| 临时条件 | 准备/记录 | 恢复方式 | 证据 |
|---|---|---|---|
| 测试用 APK/版本 | 记录构建摘要、安装字节、`firstInstallTime/lastUpdateTime` | 重新安装上一版同签名 APK（`-r` 保留数据）；若必须卸载，先确认数据可丢并记录 | 安装/回退前后 `dumpsys package`、哈希 |
| App prefs（参数、守护、绑定、`registerphone`、`mac_addr`、`gateway_ble_addr`） | 测试前 `run-as` 导出快照；只记录必要字段，凭据脱敏 | 测试后按快照恢复原值；测试专用值逐项列出 | `prefs_before/after.xml`、差异说明 |
| App 本地数据库 | 测试前只读复制 DB 或记录行数/时间范围 | 测试后保留或按授权清理；不得无授权清空 | DB 副本、行数/时间范围 |
| 手机权限/蓝牙/定位/勿扰 | 记录测试前状态 | 恢复原授权/开关状态；不强制关闭用户功能 | `settings`/`dumpsys` 前后快照 |
| 网关绑定/设备映射 | 记录 `macid_name_map`、BLE 地址、`GwID`、`devCount` | 删除测试绑定/恢复原映射；不刷写网关 | prefs、App 日志、读取结果 |
| 传感器测试注入构建 | 记录镜像/哈希、`TINJ` 模式、烧录时刻 | 恢复发布镜像 `fw_sensor_FD-002r8.zip`，`Verify OK`，确认无 `TINJ`，重新读取 `BOOT uid` | 下载日志、Verify 输出、串口 BOOT |
| 串口/逻辑分析仪接线 | 拍照/记录 D0/D1/GND、连接串、采样参数 | 断电后拆除临时接线，恢复原状；不终止无关进程 | 接线记录、采集参数 |
| 手机网络/代理 | 记录 SSID、路由、DNS、代理状态 | 恢复默认网络；不改路由器/网关配置 | `ip route`、Wi-Fi/dumpsys |
| 服务测试数据 | 记录请求时刻、身份、dev_id、time、响应（脱敏） | 按用户决定保留或清理；无 DB 直连授权时只披露 | HTTP 响应、服务日志（只读） |
| iOS 测试构建/描述文件 | 记录 Bundle ID、版本、Team、安装时刻 | 重新安装上一版或移除测试版；不撤销开发者账号/证书 | `devicectl`/Xcode 日志、设备应用信息 |
| 临时脚本/测试夹具 | 放 `scripts/` 或测试目录，记录用途 | 测试后保留供复现或按规则清理；不修改产品源码 | 脚本、运行日志 |

---

## 9. 可复用条件与新增缺口

### 9.1 可复用

1. Android 真机 Redmi 8A 与 ADB；JDK 21、SDK、Gradle 缓存、工程 wrapper。
2. 旧候选 APK 身份 `80232c50…`、`vC10/vN1.9`，可用于安装/回退对照，但**不得作为本轮构建**。
3. COM43 适配器、CW-DAPLink、FX2 硬件与 sigrok 工具；串口/逻辑分析仪证据规范。
4. 既有服务入口 `8.140.23.253` 与历史 HTTP/MQTT 记录；只读检查方法。
5. 既有 Android 测试资产：`evidence/aa005_android_check/`、`evidence/aa006_software_test_20261113/`、`evidence/sw_alarm_chain_20261126/`、`evidence/e2e_joint_p0_platform_20261126/`。
6. 既有测试设计：TD-SW-ALM-001、TD-EMB-ALM-001、E2E-SW-ALM-001、TD-002、TD-E2E-SW-006；本计划不重复其用例，只准备环境。
7. iOS 历史需求与资料：`iOS版功能需求文档.md`、`iOS开发所需资料清单.md`、`iOS开发资料/`；只作需求参考，不是实现。

### 9.2 新增/持续缺口

1. 本轮 Android APK 未构建；构建成功与新身份未知。
2. iOS 原生工程未交付；Mac 认证、Xcode、签名、iPhone 安装均未建立。
3. FX2 实际 `conn=2.11` 与配置 `2.32` 不一致；必须按当次枚举使用并更新证据，不猜地址。
4. 传感器板上电/UART1/镜像、CW-DAPLink 目标连接、网关供电/BLE/433 未核验。
5. 物理刺激不可得；需固件注入构建或 App 输入边界注入，且证明范围受限。
6. 隔离测试身份、已确认网关 MAC、MQTT 业务认证、平台字段级回读授权未落实。
7. API 31+ 真机缺失；双手机/多设备并发容量未知。
8. Android instrumented 测试的 Gradle UTP 依赖缺失/无外网（历史记录）；真机验证以 ADB/UIAutomator 为主，记录该限制。
9. iOS 平台后台/通知/蓝牙能力需按实际 iPhone/OS 验证，不能用 Android 结论替代。

---

## 10. 证据路径与记录规范

### 10.1 本次规划

- `evidence/test_env_plan_20261129/checks.txt`：本轮只读检查的命令、结果与边界。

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
- `HTTP 200`、`安装成功`、`端口开放`、`设备枚举`均不能单独作为功能通过依据。

---

## 11. 安全、权限与禁止事项

1. 不回显、不写入仓库：服务器口令、SSH 私钥、AES 密钥、MQTT 口令、完整手机号、AccessKey。
2. 不使用真实用户数据；测试身份/网关 MAC/`dev_id` 与生产隔离，保留或清理必须披露。
3. 不修改权限文件、不自行重装驱动或系统、不改变网络/网关配置。
4. 不递归删除项目或备份；清空数据库等不可逆操作需人工明确确认。
5. 不终止无关进程；串口/逻辑分析仪被占用时说明具体占用，不强行关闭。
6. 不烧录既有网关；传感器仅使用指定 Keil 工程与保存的 Flash 算法。
7. 不直连 MySQL、不调用未授权写接口、不重新部署或重启服务。
8. 不把配置存在、模拟器、宿主单测、注入、缓存或 Web/API 脚本写成真实链路通过。
9. TLS 与 MQTT 认证分别判定；不得关闭证书校验来解决连接失败。
10. iOS 构建签名使用操作者提供的现有账号/证书；不在用户机器上创建或撤销签名资产。

---

## 12. 待人工/其他角色提供的事项

| 事项 | 责任/来源 | 影响 |
|---|---|---|
| Mac SSH 凭据或已建立的免密认证 | 操作者提供 | iOS 源码同步、构建、签名、安装均无法开始 |
| iPhone 实体与可用开发者签名（Team/证书/描述文件/UDID） | 操作者/Apple 账号持有者 | iOS 真机安装与验证 |
| iOS 原生工程（源码、工程文件、依赖说明、最低 OS） | iOS 实现 | iOS 测试环境的前置产物 |
| 本轮 Android APK（含源码提交、构建日志、签名与哈希） | Android 实现 | Android 本轮真机验证的安装对象 |
| 隔离测试手机号/账号（可接收短信） | 操作者/产品 | 注册/登录/上传/MQTT 身份 |
| 已确认的网关 MAC 与平台绑定关系 | 操作者/网关资料 | MQTT 业务认证与上传归属 |
| 固件测试注入构建（默认关闭、正式包排除、可恢复） | 固件实现 | 无物理刺激时验证真实链路报警/上报 |
| App 输入边界注入测试版（仅回退） | Android 实现 | 隔离 App 缺陷；不得作为交付候选 |
| 平台 `/upload_data` 写入与字段级回读授权 | 用户/平台负责方 | 上传受理、幂等、持久化验证 |
| 最低 iOS 版本决定（需求 v1.0 为 14，资料建议 16） | 产品决定 | 构建目标、API 与图表/通知能力 |
| 测试数据保留/清理决定 | 用户 | 服务测试行、App 数据、绑定关系的处置 |
| 是否接受“真实物理刺激未执行”的限定结论 | 用户/验收方 | 本轮整体验收范围与结论表述 |

---

## 13. 本计划状态

- **计划交付：就绪**（本文件）。计划包含真实设备/服务入口、刺激与观察方式、准备顺序、逐项就绪判据、证据路径、恢复方式、替代方案与证明边界。
- **环境整体：未就绪**。Android 端可先完成新一轮构建与部分真机准备；iOS 端在 Mac 认证和 iOS 工程交付前不能搭建；传感器/网关/服务业务链路与物理刺激仍需按第 12 节补齐。
- **后续动作**：由实际负责的测试执行角色按本计划搭建并逐项记录；发现条件变化时先更新版本/身份与证据，不沿用旧结论。计划中的待办是否采纳由人决定。
