# iOS 实现记录（IIMPL-001）

状态：iOS 实现（负责角色：iOS 工程），按 Runtime 逐个指派的任务项推进。
依据：`artifacts/ios_architecture.yaml`（IA-001）、`artifacts/ios_tasks.yaml`（8 项）、`artifacts/interface_contract.md`（IC-002）、
`artifacts/test_environment_plan_mobile.md`、`dengbei_care/app/src/main/AndroidManifest.xml`、
`dengbei_care/app/src/main/res/values/colors.xml`、`dimens.xml`、`strings.xml`。
范围：仅当前指派项 `dengbei14/ios/project-scaffold/v1`；BLE 链路、MQTT/上传、报警/静音、完整 UI、
早起报告与受控测试夹具未在本轮实现。Mac 侧的工程重建、Core 宿主测试与模拟器 UI 自测已在
2026-12-02 的后续调用中实际执行，结果见第 9 节；真机安装与签名分发仍未执行。
兼容面：GATT UUID、AES/ECB、帧布局与 16 B 对齐、容量 9 台/160 B、0xA1 布局、MQTT topic 与载荷、
HTTP 字段、SQLite 三表语义、告警阈值/文案、偏好键名——本轮只写入类型与常量，未改动任何既有端，
也未修改 Android/固件/网关/服务源码。

---

# 任务项 1：`dengbei14/ios/project-scaffold/v1`（本轮）

目标：建立原生 iOS 工程与可独立测试的核心包基线，含品牌资源、三页签壳、首次隐私同意页、
权限说明/后台模式/ATS 例外，工程身份全部经 xcconfig 注入。

## 1. 实际改动（新增文件）

| 路径 | 内容 |
|---|---|
| `ios/AiShouHu.xcodeproj/project.pbxproj` | Xcode 工程：单 app target `AiShouHu`、objectVersion 56、共享 scheme、本地包 + CocoaMQTT 依赖、无第三方生成工具 |
| `ios/AiShouHu.xcodeproj/xcshareddata/xcschemes/AiShouHu.xcscheme` | 共享 scheme（Build/Launch/Profile/Archive），供 `xcodebuild -list` 读取 |
| `ios/AiShouHu.xcodeproj/project.xcworkspace/contents.xcworkspacedata` | 工程工作区入口 |
| `ios/AiShouHu.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` | CocoaMQTT 2.4.2 + 传递依赖 Starscream 4.0.8 / MqttCocoaAsyncSocket 1.0.8 的固定修订 |
| `ios/Config/Base.xcconfig` | Bundle ID/版本/构建号/部署目标/签名风格/Info.plist/entitlements/资源名等共享设置 |
| `ios/Config/Signing.example.xcconfig` | 占位签名样例（Team/Bundle ID/签名方式），不含真实凭据 |
| `ios/AiShouHu/Resources/Info.plist` | 权限说明、后台模式、BGTask 标识、ATS 例外、启动屏颜色、竖屏 |
| `ios/AiShouHu/Resources/AiShouHu.entitlements` | 空 entitlements（无推送、无 critical alert、无位置/健康/App Groups） |
| `ios/AiShouHu/Resources/Assets.xcassets/` | 品牌色（light/dark）、AccentColor、LaunchBackground、AppIcon（9 个尺寸 + 1024 营销图，不透明 RGB） |
| `ios/AiShouHu/Resources/Legal/privacy_policy.html`、`terms_of_service.html` | 与 Android assets 逐字节一致的法律文本副本 |
| `ios/AiShouHu/App/AiShouHuApp.swift` | `@main` 入口、根视图、前后台切换刷新权限 |
| `ios/AiShouHu/App/AppState.swift` | 隐私同意与权限状态的唯一入口；未同意不请求权限 |
| `ios/AiShouHu/App/PrivacyConsentView.swift` | 首次同意页（同意/不同意/协议入口/拒绝提示） |
| `ios/AiShouHu/App/MainTabView.swift` | 三页签：首页 / 设定 / 我的 |
| `ios/AiShouHu/Features/Components/BrandTheme.swift` | 品牌色板、4 dp 网格、12 pt 圆角、字号 24/18/14/12/28、状态 chip、降级提示条 |
| `ios/AiShouHu/Features/Home/HomeView.swift` | 首页壳：守护状态、链路状态、权限降级、卡片墙/空态（可进传感器列表）、详情壳；未收到显示 `--` |
| `ios/AiShouHu/Features/Settings/SettingsView.swift` | 设定壳：按 Android 同名键只读展示当前参数，不写入 |
| `ios/AiShouHu/Features/Profile/ProfileView.swift` | 我的壳：登录状态、网关编码/外设、传感器/报告/协议/反馈入口、版本号 |
| `ios/AiShouHu/Features/Profile/SensorListView.swift` | 传感器列表壳：name→id 排序、9 台容量说明、空态 |
| `ios/AiShouHu/Features/Profile/GatewaySettingsView.swift` | 网关与上传设置壳：身份、MQTT/待发状态、蓝牙降级提示 |
| `ios/AiShouHu/Features/Profile/ReportView.swift` | 报告页壳：缓存报告/空态 |
| `ios/AiShouHu/Features/Legal/LegalDocumentView.swift` | 本地 HTML 法律文本渲染（WKWebView，仅读随包目录） |
| `ios/AiShouHu/Platform/Preferences/PreferencesStore.swift` | 与 Android 同名偏好键、设备映射只读解析 |
| `ios/AiShouHu/Platform/Permissions/PermissionCoordinator.swift` | 通知授权 + 蓝牙授权/开关状态、主线程回调 |
| `ios/AiShouHu/Platform/Background/BackgroundTaskIdentifiers.swift` | BGTask 标识由 Bundle ID 推导 |
| `ios/AiShouHu/Platform/Diagnostics/AppLog.swift` | `os.Logger` 分类日志（不含凭据/密文） |
| `ios/Packages/AiShouHuCore/Package.swift` | 平台 iOS 14 / macOS 11，无外部依赖，library + test target |
| `ios/Packages/AiShouHuCore/Sources/AiShouHuCore/` | 分层基线：`Protocol/`（GATT/容量/终态、帧布局与 0xA1 编码、ID 规范化）、`Telemetry/`（设备块占位判定、观测模型）、`Domain/`（严重度/结果/文案/阈值常量）、`Report/`（DailyStats 与报告文案键）、`Upload/`（结果分类类型与策略常量） |
| `ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/` | 5 个 XCTest 文件：基线占位、帧布局边界、ID 规则、报警文案/占位/上传常量 |
| `ios/README.md` | 工程说明：结构、身份注入、依赖与固定版本、权限/后台/ATS 风险、构建命令、实际验证状态、已知差异 |
| `scripts/ios/sync_to_mac.sh` | 同步 `ios/` 与 `scripts/ios/` 到 Mac，校验 pbxproj/Package.resolved SHA-256 |
| `scripts/ios/run_core_tests_on_mac.sh` | 在 Mac 上 `swift test`（不需要模拟器） |
| `scripts/ios/build_install_on_mac.sh` | `xcodebuild -list` → 解析依赖 → 真机构建 → codesign 校验 → devicectl 安装/启动（缺 Team/UDID 时明确跳过） |

未修改：`dengbei_care/`（Android）、`CW32L010_...`（固件）、`CH592EVT/...beiwov2`（网关）、服务端资料。

索引同步：本轮只新增未被 CodeGraph 索引覆盖的 iOS 路径（`artifacts/codegraph_mobile_index.md` 已记录原生 iOS 工程缺口），
未修改任何已索引源码，因此无索引同步必需项；本轮亦未新增索引（无用户授权）。

## 2. 关键决策

| 决策 | 理由 |
|---|---|
| 工程文件直接入库、不使用 XcodeGen/Tuist | 按任务要求只使用 Mac 现有 Xcode，不安装未授权工具；objectVersion 56 兼容 Xcode 14+ |
| 身份/版本/部署目标全部进 `Base.xcconfig` | 实现“Bundle ID/版本/构建号/Team 通过 xcconfig 注入，不在源码散落”；Team 由可选 `Signing.local.xcconfig` 覆盖且不提交 |
| BGTask 标识用 `$(PRODUCT_BUNDLE_IDENTIFIER)` 推导 | 避免改 Bundle ID 后 Info.plist 与代码标识不一致（代码同规则推导） |
| entitlements 为空 | 只用本地通知与蓝牙后台读取，不需要 aps-environment/critical alerts；不虚报能力 |
| ATS 全局放行但限定用途 | 既有服务是明文 IP，无法用 `NSExceptionDomains` 表达；风险写入 README，依赖不扩散到其他域 |
| Core 包只放纯逻辑与常量 | 保证 `swift test` 可脱离模拟器运行，后续测试全部在此包 |
| 法律文本复制 Android assets | 两端口径一致，避免改写法律措辞；副本 MD5 与源一致 |
| 基线 UI 显示 `--` 与“未收到” | 不显示占位 0 ℃/0 %RH，不引入“离线”推断 |
| 未实现功能显示“后续增量接入”说明 | 不提供假的成功路径（假登录、假扫描、假报告、假守护状态） |

## 3. 实现要点

- **隐私门控**：`AppState` 从 `privacy_policy_accepted` 恢复；同意后才调用 `PermissionCoordinator.start()`，
  未同意路径不触碰 `UNUserNotificationCenter` 或 `CBCentralManager`。
- **权限降级**：通知 `denied`、蓝牙 `denied/restricted`、蓝牙关闭分别显示提示条；蓝牙状态由
  `CBCentralManager` 状态与 `CBManagerAuthorization` 读取，`getNotificationSettings` 只读刷新，不重复弹窗。
- **三页签与主题**：TabView + NavigationView（Stack 样式），品牌色/字号/圆角/间距与 Android
  `colors.xml`/`dimens.xml` 对应；深色模式由 colorset 的 luminosity 变体提供基础适配。
- **空态导航**：首页空态“去添加”与“我的→传感器列表”均进入 `SensorListView`；列表只读，容量上限 9。
- **核心包分层**：`GatewayFrameLayout` 只做尺寸/对齐/N 校验与 0xA1 编码；`BlePlaceholder` 区分
  “8 B 全零占位”与“合法 ID 的 0.0 读数”；`AlarmDomain` 固定严重度/文案/事件类型与 65.0/900/86400 常量；
  `UploadPolicy` 固定 50 行/60→1800 s/20 次与字段名，分类逻辑留待后续增量，避免两处定义。

## 4. 本轮验证（实现侧自检，已执行）

| 检查 | 命令/方法 | 结果 |
|---|---|---|
| 工程结构完整性 | 临时校验脚本（校验后删除） | 括号平衡；80 个对象、无重复 ID；80 个引用 ID 全部有定义；13 个 section 成对；16 个 Swift 文件全部在 Sources 阶段；源码树无遗漏文件 |
| 工程分组与文件路径 | 临时校验脚本解析 group 树并按 group 链拼接路径 | 19 个 group 只有 1 个根、无环、全部可达；24 个真实文件引用全部命中磁盘文件；唯一未命中为构建产物 `AiShouHu.app`（位于 `BUILT_PRODUCTS_DIR`，符合预期） |
| Swift 源码结构性检查 | 临时脚本（去注释/字符串后统计括号，检查编码与换行） | 29 个 Swift 文件（16 app + 8 core + 5 tests）括号配平、UTF-8 无 BOM、LF；`bash -n` 通过 3 个 `scripts/ios/*.sh` |
| Info.plist/entitlements/资源清单 | `plistlib`/`json`/XML 解析 | Info.plist 必备键齐全、无位置/健康/麦克风权限；entitlements 为空；14 个 colorset + 9 个图标 + Contents.json 均可解析且图标文件在位；scheme BlueprintIdentifier 与 target 一致；Package.resolved 三条 pin |
| 清单读回 | 逐条检查 `file_manifest.txt` 中新增路径是否存在 | 新增 42 条路径全部存在；`ios/` 下所有文件均被单独列出或被 `Assets.xcassets/` 目录条目覆盖 |
| 资源与图标 | 生成脚本 + PIL 读取 | 9 个 AppIcon PNG + 1024 营销图；1024 图为 RGB（无 alpha）；12 个 colorset（含深色变体）与 AccentColor/LaunchBackground |
| 法律文本一致性 | `md5sum` 对比 `dengbei_care/app/src/main/assets/privacy_policy.html` 与副本 | `74e3a1921d8dd877a92ab428aabe89fd` 一致 |
| 同步脚本可用性 | `bash scripts/ios/sync_to_mac.sh` | 按设计在 SSH 认证处退出码 3，原始错误：`mac@192.168.0.103: Permission denied (publickey,password,keyboard-interactive).`（2026-11-29 当场；地址其后变化，见第 8 节） |
| 清单校验脚本 | `scripts/check_file_manifest.py` | 该脚本在本仓库不存在（`scripts/` 只有 2 个证书脚本 + 本轮的 `ios/`），未能执行其正式检查；已用本地读回脚本核对新增路径均存在 |
| 敏感信息扫描 | 检查新增文件 | 未出现 AES 密钥、MQTT 口令、CA 私钥、真实 Team/证书；`Signing.example.xcconfig` 仅占位 |

## 5. 验证状态（当前有效状态见第 9 节）

11-29 首次交付里，Mac 侧命令只到同步脚本的认证失败；2026-12-02 拿到 Mac 访问条件后已实际执行
`xcodebuild -list`、原失败命令重建（含清空 DerivedData 的干净重建）、`swift test`、SPM 实际解析、
`plutil -lint`、`-showBuildSettings` 与模拟器 UI 自测，结果见第 9 节。下表只保留仍未执行的项目。

| 项目 | 状态 | 原因/条件 |
|---|---|---|
| 真机安装/启动、真机隐私与权限流程 | NOT EXECUTED | 操作者明确“iPhone 暂未连接”；无配对设备与签名身份，模拟器结果不计为真机验收 |
| 签名、Team、Archive/IPA 分发 | NOT EXECUTED | 本轮构建用 `CODE_SIGNING_ALLOWED=NO`；仓库无 Team/证书/描述文件，签名属后续 `build-install/v1` |
| iOS 14 运行时兼容 | NOT EXECUTED | 部署目标 14.0 已由构建设置与产物 `MinimumOSVersion` 证实；Mac 仅装 iOS 18.6 模拟器运行时，未在 iOS 14 系统上运行 |
| Release 配置构建 | NOT EXECUTED | 本项验收只要求 Debug；Release 未构建 |

Mac 侧执行命令与判据：`bash scripts/ios/sync_to_mac.sh` → `bash scripts/ios/run_core_tests_on_mac.sh`
→ `bash scripts/ios/build_install_on_mac.sh`；任一步失败按原始错误记录，不跳步宣称通过。

## 6. 已知差异/限制

- 基线不包含任何读数、告警、上传、报告生成；首页守护按钮与账号入口只是可见壳，界面明示“后续增量接入”。
- “不同意即退出”用 `exit(0)`，与 iOS 平台惯例冲突，属产品要求，风险保留在 README。
- iOS 无 MAC 直连、无前台服务、后台节拍与循环响铃不保证、倒计时不复刻 Android 60 倍缺陷——均按 IA-001 处理。
- 权限文案与法律文本为中文；未做本地化（与产品当前形态一致）。

## 7. 交接

- 交软件测试：本项可按“工程结构/scheme 可见性、Core 包 `swift test`、隐私与权限可达性、三页签与空态导航、
  Info.plist 键集合、xcconfig 注入、无占位 0 值”逐条核验；Mac 构建与真机安装的条件缺项见第 5 节。
- 后续增量：`local-data/v1`（设备簿/参数/SQLite/待发箱/倒计时）、`ble-link/v1`、`mqtt-upload/v1`、
  `alarm-silence/v1`、`ui-parity/v1`、`report-background/v1`、`integration-fixture/v1`、`build-install/v1`。

## 8. 2026-12-02 上午复检（IOS-SCAFFOLD-D01 重建尝试，当时被 SSH 认证阻断）

本节记录的是当天上午**未拿到 Mac 凭据时**的尝试，保留为历史；其结论已被第 9 节的实际执行取代。
详细原始输出：`evidence/ios_scaffold_recheck_20261202/attempt_log.md`、`checks.txt`。

| 项 | 结果 |
|---|---|
| 源码修复 | 仍在位：`LegalDocumentView.swift` SHA-256 `b7bb9dfd…9891`，`let binding = $loadFailed`；本轮无需再改 |
| 工程基线未被动过 | `project.pbxproj` / `Package.resolved` / `Package.swift` / `Info.plist` 摘要与 2026-11-29 完全一致 |
| 静态结构校验 | 复跑 49 项，49 通过（仅结构层，不代替构建） |
| 部署目标/xcconfig/Info.plist/entitlements/SPM 固定版本 | 逐项复核与设计一致（iOS 14.0、com.jinyuni.aishouhu、1.9/10、空 entitlements、CocoaMQTT 2.4.2 + Starscream 4.0.8 + MqttCocoaAsyncSocket 1.0.8） |
| `xcodebuild -list` / 原失败命令重建 / `swift test` / SPM 实际解析 | **NOT EXECUTED**：Mac SSH 认证不可用 |
| 运行时隐私/权限/三页签 | **NOT EXECUTED**：无构建产物 |

Mac 侧实测条件：原记录地址 `192.168.0.103` 现为本机 Windows 地址（`Connection refused`）；同网段 ARP+ping 确认的 `192.168.0.100:22` 开放（`SSH-2.0-OpenSSH_9.9`），但 `mac` 用户 `BatchMode` 登录为 `Permission denied (publickey,password,keyboard-interactive)`，环境无 `MAC_SSH_PASSWORD`/`MAC_SSH_KEY`。本机无 `swift`/`swiftc`/`xcodebuild`，无法本地替代。

因此本次**不声明** `BUILD SUCCEEDED`、不声明 Core 测试当前通过、不声明任何运行时验收通过；等待可用的 Mac SSH 认证后按 `attempt_log.md` 第 7 节原命令重跑。同时已将 `scripts/ios/*.sh` 的默认 `MAC_HOST` 从失效的 `192.168.0.103` 更正为实测的 `192.168.0.100`（仅默认值与注释，`bash -n` 通过，实跑仍在认证处退出 3）。


## 9. 2026-12-02 11:20–12:00 实际执行（Mac 已登录，IOS-SCAFFOLD-D01 关闭）

操作者提供 Mac 访问条件后，本能力在 Mac 上完成源码同步、构建、Core 宿主测试、SPM 解析核对与模拟器 UI 自测。
所有原始输出在 `evidence/ios_scaffold_recheck_20261202/`，汇总报告 `verification_report_20261202.md`。

**环境事实**：Mac `mac@192.168.0.100`（口令由操作者本次提供，只用于本次连接，未写入仓库/证据/日志）；
macOS 15.5（24F74）、Xcode 16.4（16F6）、iPhoneOS SDK 18.5、模拟器运行时 iOS 18.6。
远端工作目录 `/Users/mac/aishouhu/AIP`，本轮上传 5 个文件（`LegalDocumentView.swift`、`ios/README.md`、3 个 `scripts/ios/*.sh`），
其余 63 个 `ios/` 文件与 11-29 版本逐字节一致（SHA-256 比对）。

| 验收项 | 实际结果 | 证据 |
|---|---|---|
| `xcodebuild -list` | 退出码 0；Targets `AiShouHu`；Schemes `AiShouHu`、`AiShouHuCore`；解析出 CocoaMQTT 2.4.2 / AiShouHuCore(local) / Starscream 4.0.8 / MqttCocoaAsyncSocket 1.0.8 | `xcodebuild_list.log` |
| 原失败命令重建（保留 11-29 DerivedData） | 退出码 0，`** BUILD SUCCEEDED **`，17.3 s；日志中 `SwiftCompile … LegalDocumentView.swift` 实际执行，0 error，1 条 AppIntents 元数据跳过 warning | `xcodebuild_app_debug.log` |
| 同一命令 + 清空 DerivedData 干净重建 | 退出码 0，`** BUILD SUCCEEDED **`，60.9 s，98 次 `SwiftCompile`，0 error | `xcodebuild_app_debug_clean.log` |
| AiShouHuCore `swift test` | `Executed 21 tests, with 0 failures`（增量 7.1 s）；再执行 `swift package clean` + `rm -rf .build` 后干净重跑仍 21/0 | `swift_test.log`、`swift_test_clean.log` |
| SPM 实际解析与 `Package.resolved` | DerivedData `workspace-state.json` 修订 `236ff06…`(2.4.2)、`c6bfd1a…`(4.0.8)、`ce3e186…`(1.0.8)；仓库 `Package.resolved` SHA-256 与 11-29 相同，未被解析改写 | `built_app_inspection.log` |
| 部署目标/身份注入 | `IPHONEOS_DEPLOYMENT_TARGET=14.0`、`PRODUCT_BUNDLE_IDENTIFIER=com.jinyuni.aishouhu`、`MARKETING_VERSION=1.9`、`CURRENT_PROJECT_VERSION=10`、`TARGETED_DEVICE_FAMILY=1`、`SUPPORTS_MACCATALYST=NO`、`SDKROOT=iPhoneOS18.5`、`DEVELOPMENT_TEAM` 为空未下发 | `build_settings.log` |
| Info.plist / entitlements | `plutil -lint` 三项 OK；产物 Info.plist 含 `NSBluetoothAlwaysUsageDescription`、`NSCameraUsageDescription`、4 个 `UIBackgroundModes`、已展开的 2 个 BGTask 标识、`NSAllowsArbitraryLoads=true`、`MinimumOSVersion=14.0`、`CFBundleVersion=10`、`CFBundleShortVersionString=1.9`、`UIDeviceFamily=[1]`；无位置/健康/麦克风/通讯录键；entitlements 为空字典 | `plutil_lint.log`、`built_app_inspection.log` |
| 首次启动隐私页 | 模拟器构建安装启动；截图 OCR 得到隐私/服务条款入口、“同意并继续/不同意”与“不同意将退出应用，且不会请求任何系统权限” | `simulator_build_launch.log`、`screenshots/A_01.png`、`ocr_first_launch.log` |
| 同意后才请求权限 | XCUITest：同意前无系统弹窗；点“同意并继续”后出现系统通知弹窗并点到“允许”（`com.apple.springboard`），随后进入三页签 | `uitest_A_consent_shell.log` |
| 三页签/空态/无伪造读数 | 首页/设定/我的三页签均可达；空态“还没有传感器/去添加”；首页无任何 `℃`/`%RH` 读数（不出现伪造 0℃/0%RH） | `uitest_A_consent_shell.log`、`ocr_simulator_screens.log` |
| 拒绝通知后的降级与不重复弹窗 | 点“不允许”后首页出现“通知权限未授予…/打开系统设置”；重启后不再弹系统弹窗且降级提示仍在 | `uitest_B_denied_degraded.log`、`screenshots/B_07/B_08` |
| 不同意路径 | 截图记录可见提示“您需要同意隐私政策才能继续使用应用”；无任何系统弹窗；进程退出（`wait(.notRunning)` 通过）；测试后 app 容器无 `privacy_policy_accepted` 键、无残留进程 | `uitest_C_decline_exit.log`、`screenshots/C_09` |
| 设备卡片占位（夹具注入设备簿） | 预置 `macid_name_map` 夹具后设备卡片显示 `--℃ / --%RH` 与“尚未收到读数”，无 0℃/0%RH，三页签可见 | `uitest_D_device_placeholder.log`、`screenshots/D_10` |
| 法律文本（D01 视图）运行时可打开 | 隐私政策、服务条款均渲染出正文，未落入“无法打开…”错误态 | `uitest_E_legal_docs.log`、`screenshots/E_11/E_12` |

**运行时自测工具说明**：UI 自动化用独立测试工程（`/tmp/uitestharness`，源码与运行脚本保存在
`evidence/ios_scaffold_recheck_20261202/uitest_harness/`），通过 `XCUIApplication(bundleIdentifier:)` 驱动已安装的
App，**没有向产品工程添加测试 target、测试入口或调试开关**，因此正式 archive/IPA 无需排除任何测试专用代码
（排除配置不适用，因为没有新增）。该测试工程不属于产品源码，也未进入 IPA。

**模拟器与真机边界**：以上运行时结果全部来自 iPhone 16 Pro / iOS 18.6 模拟器。模拟器无蓝牙硬件，
`CBCentralManager` 状态为 `unsupported`，因此“蓝牙已关闭”提示是降级分支可渲染的证据，**不是**真机蓝牙拒绝/关闭验收；
通知弹窗是真实系统权限面板，但仅覆盖模拟器。真机安装、真机权限、签名/分发仍未执行。

**一次工具性失败（如实记录）**：`testLegalDocumentsOpenFromConsent` 首跑（11:56）在测试运行器启动阶段崩溃
（`UITestHarness-Runner … Early unexpected exit … Hash table corrupted`），同一二进制与代码在 11:58 重跑通过；
判定为 Xcode/模拟器测试运行器的偶发启动失败，不是被测 App 缺陷。首跑原始日志已被重跑覆盖，此处只保留结论。

**未修改**：Android/固件/网关/服务源码；`ios/` 下 Swift 源码、Info.plist、entitlements、`Base.xcconfig`、
部署目标、SPM 依赖与 `Package.resolved`、pbxproj、法律文本均未改动（本轮只上传既有内容 + 改 README 与脚本默认地址）。
