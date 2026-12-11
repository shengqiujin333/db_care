# iOS 实现记录（IIMPL-001）

状态：iOS 实现（负责角色：iOS 工程），按 Runtime 逐个指派的任务项推进。
依据：`artifacts/ios_architecture.yaml`（IA-001）、`artifacts/ios_tasks.yaml`（8 项）、`artifacts/interface_contract.md`（IC-002）、
`artifacts/test_environment_plan_mobile.md`、`dengbei_care/app/src/main/AndroidManifest.xml`、
`dengbei_care/app/src/main/res/values/colors.xml`、`dimens.xml`、`strings.xml`。
范围：`dengbei14/ios/project-scaffold/v1`（工程基线）、`dengbei14/ios/local-data/v1`（本地域与持久化）、
`dengbei14/ios/ble-link/v1`（BLE 网关链路）与 `dengbei14/ios/mqtt-upload/v1`（MQTT 与云上传）；
报警/静音、完整 UI、早起报告与受控测试夹具未实现。
Mac 侧的工程重建、Core 宿主测试与模拟器 UI 自测已在 2026-12-02 实际执行（任务项 1 见第 9 节，任务项 2 见第 10–15 节，
任务项 3 见第 16–19 节）；真机安装与签名分发仍未执行。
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

---

# 任务项 2：`dengbei14/ios/local-data/v1`（2026-12-02）

目标：实现 iOS 本地域与持久化，与当前 Android 行为对等（设备簿、参数簿、SQLite v3、查询、上传待发箱、
守护倒计时与状态编码）。新装直接建 v3，不迁移 Android 数据；不写占位数据、不伪造 0 值、不用数据龄推断在线/离线。

## 10. 实际改动

### 10.1 新增（Core，可在宿主测试）

| 路径 | 内容 |
|---|---|
| `ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Storage/KeyValueStore.swift` | `KeyValueStore` 抽象（含 `contains` 语义）+ `UserDefaultsKeyValueStore` |
| `.../Storage/DeviceBook.swift` | 设备簿：ID/别称规则、重复拒绝、name→id 排序、9 台容量、`macid_name_map` JSON 持久化、损坏 JSON 降级；`DeviceRegistry` 删除时清理 `dev_<id>_` 参数并回调卡片移除 |
| `.../Storage/ParamsBook.swift` | `DeviceParameter`（与 Android 同名键）、三张默认值表、`dev_<id>_<param>` → 全局 → 代码默认、空值视作未设置、删除清理 |
| `.../Storage/GuardCountdown.swift` | `measure_state` 编码（starting=停止/stopping=运行）、`yyyy-MM-dd HH:mm:ss`、`remaining=finish-now`、到期/非法/跨日、启动/停止转换 |
| `.../Storage/SQLiteStore.swift` | SQLite v3（系统 libsqlite3，WAL）：三表 + 三索引 + `PRAGMA user_version=3`、幂等写入、最新/范围/基线/报警/日统计/sparkline、待发箱 SQL、结构自检、异常降级 |
| `.../Storage/SQLiteUploadOutboxStore.swift` | 待发箱 SQLite 适配器（失败返回 false/空批/0，不抛异常） |
| `.../Upload/UploadOutbox.swift` | 队列策略：幂等入队、到期取批（attempts<20）、失败退避、ack、park、手动 reset、pendingCount |
| `ios/AiShouHu/Platform/Storage/LocalDataStore.swift` | App 侧唯一本地域入口：设备/参数/SQLite/待发箱/守护状态；删除后立即刷新卡片；数据库异常可见 `storageNotice` |
| 测试 6 个文件（`TestSupport` + DeviceBook/ParamsBook/SQLiteStore/UploadOutbox/GuardCountdown） | 56 个新增用例 |

### 10.2 修改（未改 Android/固件/网关/服务）

| 路径 | 改动 |
|---|---|
| `.../Upload/UploadPolicyTypes.swift` | 新增 `backoffSeconds(afterAttempt:)`（60 s 起、指数、上限 1800 s），常量不改 |
| `.../Domain/AlarmDomain.swift` | 新增 `AlarmRules.baselineWindow(now:windowMinutes:)` = `[now-W-30min, now-W]`；既有阈值/文案/常量不改 |
| `ios/AiShouHu/Platform/Preferences/PreferencesStore.swift` | 键名改为引用 Core 常量；设备映射读取委托 `DeviceBook`（不再保留第二份解析）；移除 `DeviceSummary` |
| `ios/AiShouHu/App/AppState.swift` | 新增 `localData`（唯一本地写入入口） |
| `ios/AiShouHu/Features/Home/HomeView.swift` | 卡片来自 `LocalDataStore.devices`（删除即消失）；守护卡片显示真实状态/倒计时，到期落 stopped；显示存储降级提示 |
| `ios/AiShouHu/Features/Profile/SensorListView.swift` | 新增/左滑删除、校验与容量提示、删除清理参数 |
| `ios/AiShouHu/Features/Settings/SettingsView.swift` | 默认值来源统一为 `ParameterDefaults`（全局 → 代码默认），仍只读 |
| `ios/AiShouHu/Platform/Diagnostics/AppLog.swift` | 新增 `storage` 分类 |
| `ios/AiShouHu.xcodeproj/project.pbxproj` | 登记 `LocalDataStore.swift`（FileReference/BuildFile/group/Sources） |
| `file_manifest.txt` | 新增/更新条目 |

## 11. 与 Android 的差异（均为明确决定，不改 Android）

| # | 主题 | Android 现状 | iOS 实现 |
|---|---|---|---|
| D-1 | 删除设备后的卡片 | `removeDevice` 未接线，卡片留到重启 | 删除同时清 `dev_<id>_` 参数并立即刷新 `devices`，卡片/sparkline 立即消失 |
| D-2 | 新设备参数初始化 | `initFromGlobalIfAbsent` 把全局值复制成 `dev_<id>_` 快照 | 不写快照；解析时按 `dev_<id>_<param>` → 全局 → 代码默认 回退（用户可见行为等价，且不会冻结旧默认值） |
| D-3 | 守护恢复倒计时（P-09） | `calculateMinutesDifference(...) * 3600000` 把分钟当小时，放大约 60 倍 | `remaining = finishEpoch - nowEpoch` 秒，不乘 60；单测含回归守卫 |
| D-4 | 容量 | `MacIdBook.add` 本身不校验容量 | 第 10 台显式拒绝并给出容量提示（`最多支持 9 台设备…`） |
| D-5 | 数据库异常 | `SQLiteOpenHelper` 崩溃/回退策略分散 | 统一降级：读返回空、写返回 `.failed`、打开失败不崩溃并显示 `storageNotice` |
| D-6 | 新装 schema | v1→v2→v3 迁移 | 新装直接 v3；仅当磁盘 `user_version` < 3 时补待发箱表，不改既有列语义、不迁移 Android 数据 |

## 12. 默认值来源（三张表，互不替代）

| 表 | 用途 | 关键值 |
|---|---|---|
| `ParameterDefaults.firstRun` | 首装写入偏好（`isFirstRun` 守卫，来源 `MainActivity.setupDefaultPreferences`） | `humdrop=0.1`、`delayalarm=10`、`hummax=75`、`guardtime=8`、`report_time=07:00` 等 |
| `ParameterDefaults.codeDefaults` | 偏好/每设备都缺失时的代码兜底（来源 `DashboardFragment.loadCurrentValues`） | `humdrop=1`、`delayalarm=8` |
| `ParameterDefaults.formReset` | 设定页「恢复默认」按钮只重置输入（来源 `DashboardFragment.defaultButton`） | 1 / 4 / 35 / 29 / 70 / 40 / 8 / 5 |

## 13. 本轮验证（实际执行）

### 13.1 Mac 实测（macOS 15.5 / Xcode 16.4 / iPhoneOS SDK 18.5 / Swift 6.1.2）

源码经 SFTP 同步到远端临时目录，先逐文件 SHA-256 比对：43 个 Swift/`Package.swift` 与 `project.pbxproj`
与工作区一致（0 差异），再执行下列命令。原始日志：`evidence/ios_local_data_20261202/mac/`。

| 检查 | 命令 | 结果 |
|---|---|---|
| `xcodebuild -list` | `xcodebuild -list -project AiShouHu.xcodeproj` | 退出 0；Targets `AiShouHu`；SPM 解析 CocoaMQTT 2.4.2 / Starscream 4.0.8 / MqttCocoaAsyncSocket 1.0.8 |
| 宿主测试 | `cd ios/Packages/AiShouHuCore && swift test` | 退出 0；`Executed 77 tests, with 0 failures`（21 基线 + 56 本次） |
| 宿主测试（清空 `.build`） | `swift package clean && swift test` | 退出 0；仍 `Executed 77 tests, with 0 failures` |
| App 构建 | `xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug -destination "generic/platform=iOS" -derivedDataPath /tmp/aishouhu_localdata_dd CODE_SIGNING_ALLOWED=NO build` | 退出 0；`** BUILD SUCCEEDED **`；0 error，1 条 AppIntents 元数据警告 |
| App 干净重建 | 删除 DerivedData 后同一命令 | 退出 0；`** BUILD SUCCEEDED **`；106 次 `SwiftCompile`；0 error |
| 产物身份（只读） | `plutil -p` / `codesign -dv` / `nm` / `strings` | Bundle ID `com.jinyuni.aishouhu`、1.9(10)、`MinimumOSVersion=14.0`；未签名（本轮不做签名）；Debug 构建代码在 `AiShouHu.debug.dylib`：`LocalDataStore` 230、`SQLiteStore` 694、`DeviceBook` 146 条符号，`macid_name_map` 与 `bwtemperature_database1.sqlite` 字面量各 1 条 |

**实测发现并修复的问题**：Mac 首跑 `swift test` 为 77/1。`GuardCountdownTests` 中
`parse("2026/12/02 22:00:00")` 的“必须拒绝”断言在 macOS 上失败：Foundation `DateFormatter`
宽容接受分隔符差异（Linux ICU 拒绝）。由此确认 `finish_guard_time` 解析在 macOS 上比 Android
`SimpleDateFormat` 宽松，属行为差异而非单纯测试问题。修复：`GuardCountdown.parse` 先做固定
19 字符形状校验（`yyyy-MM-dd HH:mm:ss`），再要求“格式化回写 == 输入”，拒绝分隔符差异与
非法日期进位；同时补两条断言（不存在的日期、24 点）。修复后 Mac/ Linux 双方均 77/0，
App 干净重建仍 `BUILD SUCCEEDED`。首跑完整日志已被重跑覆盖，原样失败行与根因说明保留在
`evidence/ios_local_data_20261202/mac/swift_test_mac_first_run_failure_excerpt.log`。

### 13.2 本机与本项自检

| 检查 | 命令 | 结果 |
|---|---|---|
| Swift 语法树 | `python evidence/ios_local_data_20261202/check_swift_syntax.py .` | 22 文件无 ERROR/MISSING；无 BOM/CRLF；56 个新增测试方法 |
| 工程/清单 | `python evidence/ios_local_data_20261202/check_project_and_manifest.py .` | 94 对括号、83 个对象 ID 唯一且引用完整、`LocalDataStore.swift` 四阶段登记齐全、Info.plist/entitlements/xcconfig 关键键未变 |
| 清单行格式 | `python evidence/ios_local_data_20261202/check_manifest_lines.py .` | 3577 行，格式错误 0，缺失路径 0 |
| Linux 容器交叉复核 | `bash evidence/ios_local_data_20261202/run_core_tests_in_linux_container.sh` | Swift 5.10.1 + 系统 SQLite3：77/0；25 个 Swift 文件与仓库逐字节一致 |

### 13.3 未执行（缺条件，不声明通过）

| 项目 | 状态 | 原因 |
|---|---|---|
| 真机安装/启动/重启/覆盖安装持久化 | NOT EXECUTED | iPhone 未连接；本轮 `CODE_SIGNING_ALLOWED=NO`，无签名身份 |
| 模拟器 UI 走动（新增/删除设备、守护倒计时显示） | NOT EXECUTED | 本轮只做宿主测试与 App 编译；UI 验证属后续测试窗口 |
| 签名 / Archive / IPA / 分发 | NOT EXECUTED | 未提供 Team/证书/描述文件（`build-install/v1` 与发布能力范围） |
| 后台/锁屏行为 | NOT EXECUTED | 需真机与环境 |

`BUILD SUCCEEDED` 与 77/0 均不代表真机功能或签名分发通过。
原始输出见 `evidence/ios_local_data_20261202/checks.txt`、`verification_note.md`、`mac/`。

## 14. 索引同步

本次改动的源码全部位于 `ios/`（Swift/ObjC 工程）。`artifacts/codegraph_mobile_index.md` 已记录原生 iOS root 未被索引
（当时发现阶段无 Swift/SwiftPM/pbxproj），本仓库无 `.codegraph/` 目录，本会话也没有可调用的 `codegraph_explore` 工具；
按约束不新建索引。Android/固件/网关源码未改动，因此无已索引源的同步项。索引状态：**未覆盖本增量**（含 local-data/v1 与 ble-link/v1；与
`codegraph_mobile_index.md` 的 iOS 缺口一致）。

## 15. 交接

- 交软件测试：`IOS-DEV-01`（校验/重复/9 台容量/排序/删除清理/重启保留）、`IOS-PRM-01`（首装默认、三段回退、默认按钮、删除清理）、
  `IOS-GRD-03`（`remaining=finish-now`、到期、非法字符串、跨日）、`IOS-HOST-01`（Mac `swift test` 77/0，含清空 `.build` 重跑）。
  真机可先核对 `UserDefaults` 的 `macid_name_map` 与 `dev_<id>_` 参数键、应用沙箱内
  `Application Support/AiShouHu/bwtemperature_database1.sqlite` 的 `user_version=3` 与三表结构。
- 构建：Debug / `generic/platform=iOS` / 未签名的 App 构建与干净重建均 `BUILD SUCCEEDED`（Xcode 16.4、SDK 18.5）。
  真机安装、重启/覆盖安装持久化、模拟器 UI 走动与签名属于后续窗口（iPhone 本轮未连接，未签名）。
- 复现命令：`MAC_SSH_PASSWORD=... python evidence/ios_local_data_20261202/run_mac_build_and_tests.py`
  （仅从环境变量读凭据）；或 `scripts/ios/sync_to_mac.sh` + `scripts/ios/run_core_tests_on_mac.sh` + 第 13.1 节的 xcodebuild 命令。
- 后续增量：`ble-link/v1` 起才会写入读数/报警；本增量不产生任何读数、不写 `alarm_events`、不发送上传。

---

# 任务项 3：`dengbei14/ios/ble-link/v1`（2026-12-02）

目标：CoreBluetooth 有界发现、连接 FFE0、读 FFE2、AES-128/ECB 解密、按 IC-002 解码、严格 state_order 终态、
0xA1 绑定列表写入、180 s 前台节拍与立即触发；iOS 不 requestMtu、不使用 MAC、不自动连接。

## 16. 实际改动

### 16.1 Core（宿主可测）

| 路径 | 内容 |
|---|---|
| `Protocol/AES128ECB.swift` | AES-128/ECB/NoPadding 纯 Swift 解密（加密仅供测试构造），无第三方依赖；密钥只存在于二进制 |
| `Protocol/GatewayReadEvaluator.swift` | 读回调/直接解密/明文三个入口；state_order 顺序、reason 取值、actual/expected、占位跳过、合法 0、每轮一行 `GatewayReadDiagnostics` |
| `BLE/GatewayCandidate.swift` | 候选去重（同标识含 FFE0 优先→RSSI）、排序（FFE0→RSSI→标识）、展示名/后 4 位、扫描阶段与 10/12/8/5 s 超时参数 |
| `BLE/GatewayBindList.swift` | `[0xA1,count,4B×ids]` 单包、≤9 台、去重、非法 ID、写长度判定、超容量状态 |
| `BLE/GatewayReadScheduler.swift` | 180 s 前台节拍与立即触发；停止守护不影响读取 |
| `Telemetry/GatewayBatchForwarding.swift` | 整批转发拒绝矩阵（数量/未知/重复/顺序/全占位）与 `<epoch>:<temps>:<humis>` 格式 |

### 16.2 App

| 路径 | 内容 |
|---|---|
| `Platform/BLE/BleGatewayClient.swift` | CBCentralManager：10 s（可切换不过滤）扫描、连接超时 12 s、`discoverServices([FFE0])`、发现 FFE2/FFE3、读超时 8 s、写超时 5 s；读回调后无论终态都尝试一次 0xA1；withResponse 优先、仅 writeWithoutResponse 时降级并按 `maximumWriteValueLength(for:)` 检查；不 requestMtu |
| `Platform/BLE/GatewayCoordinator.swift` | 保存/清除 `CBPeripheral.identifier`、清除不回退；前台 180 s Timer + 立即触发（前台/保存/守护启动/手动）；发布扫描、链路、诊断与写结果；`CBCentralManager` 延迟到同意隐私后才创建 |
| `AppState` / `AiShouHuApp` | 注入 `gateway`；scenePhase active 且已同意才 `activate()`，后台 `deactivate()`；同意隐私时立即 `activate()` |
| `HomeView` | 链路卡片显示真实终态/详情/最近读取时间；启动守护后立即读一轮 |
| `GatewaySettingsView` | 外设保存/清除、扫描（含扩大搜索/停止）、候选（名称/RSSI/后 4 位/FFE0）、容量提示、链路诊断与绑定写入结果、页面销毁停扫描 |
| `AppLog` / `pbxproj` | 新增 `ble` 日志分类；登记 2 个新源文件与 `Platform/BLE` 分组 |

## 17. 与 Android/设计的差异（记录，不改 Android）

| # | 主题 | 说明 |
|---|---|---|
| D-7 | 连接身份 | iOS 用 `CBPeripheral.identifier`，不使用 MAC；候选排序以标识代替 MAC |
| D-8 | MTU | iOS 不 requestMtu、不预判，不存在 `MTU_TOO_SMALL`；只按实际返回字节判 READ_INCOMPLETE |
| D-9 | 后台 | 本增量未注册 BGAppRefresh：进入后台停 180 s 定时器并取消本轮，回前台立即补读；后台固定节拍**未承诺、未验证** |
| D-10 | 读数消费 | 解码后的整批读数经 `GatewayCoordinator.onReadings` 交付；入库/报警/上报由 `mqtt-upload/v1`、`alarm-silence/v1` 接入，本增量不写库 |
| D-11 | withoutResponse | 无回调：界面显示“已发送（无响应确认）”，不宣称网关确认 |

## 18. 本轮验证（实际执行）

| 检查 | 结果 |
|---|---|
| Mac `swift test`（含 `swift package clean` 重跑） | 两次均 `Executed 126 tests, with 0 failures`（77 既有 + 49 本次） |
| Mac App 构建（Debug / generic/platform=iOS / 未签名）与删除 DerivedData 的干净重建 | 两次均 `** BUILD SUCCEEDED **`；干净重建 114 次 `SwiftCompile`、0 error |
| 产物符号（只读） | `BleGatewayClient` 390、`GatewayCoordinator` 430、`GatewayReadEvaluator` 73、`AES128ECB` 131；`0000FFE0`/`0000FFE2` 字面量各 1 |
| 本机静态 | 35 个 Swift 文件无语法错误（105 个测试方法）；pbxproj 对象引用完整；清单格式/路径 0 失败 |

**过程失败（已修复）**：`GatewayBindList.Failure` 未 conform `Error`、测试中 `Array(repeating:)` 被推断为 `[Int]`；
一次干净构建因远端 SPM 拉取失败（重跑成功）。均为实现/环境问题，不是产品缺陷。

> 注：本节是任务项 3 首次交付时的证据（126 个测试、删除 DerivedData 的干净重建）。
> 复验后修复了 D1/D2，当前版本为 **133 个测试** 与 `clean build` 方法，见第 20 节。

**未执行**：真实网关真机读取（`IOS-RD-F01`）、真实扫描/保存/清除（`IOS-GW-01`）、`F16/F18`、0xA1 真机确认、
后台/锁屏节拍、模拟器 UI 操作。原因：iPhone 未连接、未签名、网关供电/配对未验证；模拟器无蓝牙硬件。

## 19. 交接

- 宿主侧已覆盖 `IOS-RD-F02`–`F14`、`F19` 的纯逻辑与 `F05/F09/F10`（含 N=2/32 B → `READ_INCOMPLETE`+
  `LENGTH_MISMATCH`，不出现 `MTU_TOO_SMALL`）；`IOS-RD-F15` 的容量拒绝已由设备簿 + 绑定列表覆盖。
- 真机需要：绑定真实网关后在网关设置页扫描/保存，观察每轮一行日志（终态/字节数/devCount/占位数/耗时/标识后 4 位）
  与 0xA1 写入结果；断连、蓝牙关闭、权限拒绝分别验证；真实 FFE2 返回长度须如实记录。
- 读数已实现**内存态本地展示**（卡片/详情/未绑定 ID 分区），但不写库/不报警/不上报；
  `IOS-RD-F01` 的“入库/显示”中，显示已在修复后可用（待真机数据验证），入库仍属读数管线增量。
- 复现：`MAC_SSH_PASSWORD=... python evidence/ios_local_data_20261202/run_mac_build_and_tests.py`；
  证据：`evidence/ios_local_data_20261202/verification_note_ble_link.md`、`mac/`。

## 20. 复验缺陷修复（2026-12-02，软件测试 D1/D2）

被验版本：任务项 3 首次交付。复验报告：`evidence/ios_ble_verify_20261202/test_report.md`
（`TEST_FAIL` / `MEASURED_DEFECT`）。本轮只修这两个缺陷，不扩展范围。

### 20.1 D1 视图未观察嵌套状态（阻断项）

- 根因：`AppState` 以普通 `let` 持有 `localData`/`gateway`，视图用 `@EnvironmentObject appState` 读取
  其 `@Published`，但未转发嵌套 `objectWillChange` → 扫描状态更新后界面不重绘（模拟器实测同一字节数截图）。
- 修复（`App/AppState.swift`）：订阅 `localData.objectWillChange` 与 `gateway.objectWillChange` 并转发到
  `AppState.objectWillChange`；将订阅移到 `isPrivacyAccepted/privacyConsent` 赋值之后（避免 self 未初始化）。
  该修复同时覆盖前次 local-data 页面观察缺口。
- 验证：模拟器复跑软件测试者用例 `testGatewayScanUnavailableStateIsVisible`（只读使用其测试工程）→
  **TEST SUCCEEDED**；界面由“尚未开始扫描”变为“蓝牙未开启：请打开系统蓝牙后重试”。截图字节数
  331630 → 336949（发生了重绘）。日志：`evidence/ios_local_data_20261202/mac_uitest/`。

### 20.2 D2 合法未知 ID 无本地展示

- 修复：Core 新增 `GatewayReadingDisplayStore`（内存展示，占位已跳过、未知 ID 保留、同设备覆盖、
  不按值去重、可按绑定顺序取用、可分离未知 ID、删除设备时清理）；`GatewayCoordinator` 每轮成功后
  发布 `readingsByDevice`；`HomeView` 卡片/详情显示温度（一位小数）、湿度（整数）与最近接收时间，
  未收到仍 `--`；未绑定 ID 单独展示并标注“仅本地展示、不参与整批转发、不归因”；
  `LocalDataStore.onDeviceRemoved` → 清理该设备展示读数。
- 未改变范围：仍不写 SQLite、不报警、不上传；真机未知 ID 显示 **NOT EXECUTED**（需要真实网关）。
- 宿主验证：`GatewayReadingDisplayStoreTests` 7 项；Mac `swift test` **133/0**。

### 20.3 复验后的证据（当前版本）

| 检查 | 结果 |
|---|---|
| Mac `swift test`（含 `swift package clean`） | 两次均 `Executed 133 tests, with 0 failures` |
| App Debug 构建 + `clean build`（保留已解析 SPM 检出） | 两次 `** BUILD SUCCEEDED **`；115 次 `SwiftCompile`、0 error |
| 模拟器 UI（软件测试者原用例） | `TEST SUCCEEDED`（20.95 s）；截图与日志已存证 |
| 产物符号 | `BleGatewayClient` 398、`GatewayCoordinator` 478、`GatewayReadEvaluator` 73、`AES128ECB` 131；FFE0/FFE2 仍在 |
| 未执行 | 真实网关扫描/读取/0xA1、真机 180 s、后台/锁屏、真机未知 ID 展示 |

干净重建方法说明：此前为“删除整个 DerivedData”，本次因远端 SPM 拉取偶发失败改为
`xcodebuild … clean build -disableAutomaticPackageResolution`（清除全部构建产物、复用已解析依赖检出）；
旧日志 `mac/xcodebuild_clean_deriveddata.log` 已删除。

交接：同一软件测试用例与同一任务项复验；真机项仍需 iPhone + 网关 + 签名条件。

## 21. 真机条件就绪后的实现侧自检（2026-12-02 21:30–22:00）

操作者回复“已准备好”后，先实际复核条件：iPhone 13 (iPhone14,5 / iOS 17.6.1) 已配对（`devicectl` State
`connected`）、开发者模式可用、1 个有效 Apple Development 身份、Xcode Personal Team `M72X5MLWSN`；
网关电源由操作者开启，蓝牙可达性未独立确认。

| 检查 | 结果 |
|---|---|
| 签名构建（Debug / generic iOS / DEVELOPMENT_TEAM / -allowProvisioningUpdates） | `** BUILD SUCCEEDED **`；自动生成并嵌入开发描述文件 |
| `codesign --verify --deep --strict` | `valid on disk`、`satisfies its Designated Requirement` |
| entitlements | `application-identifier=M72X5MLWSN.com.jinyuni.aishouhu`、`get-task-allow=true`（仅 Debug） |
| `devicectl install` / `process launch` | 均退出 0；App 列表中可见、进程运行中 |
| 真机 UI（软件测试者原用例，只读复用） | **TEST SUCCEEDED**；真实蓝牙扫描启动，页面显示“正在搜索附近网关（按 FFE0 过滤，最多 10 秒）…”；截图 344481 B → 350720 B |

**过程问题**：SSH 会话首次签名报 `errSecInternalComponent`（登录钥匙串未解锁）。处理：`security unlock-keychain`
后给 codesign 显式传 `--keychain`（`OTHER_CODE_SIGN_FLAGS`），构建/签名/安装通过；未改钥匙串内容，
口令与 Team 不写入仓库/证据。真机跑测试者用例时需临时覆盖测试工程的 `CODE_SIGNING_ALLOWED=YES`
（其工程默认 `NO`，仅用于无法签名的模拟器）；该覆盖不进入产品构建。

**仍未执行（交测试者/操作者，不能用本自检代替）**：真实网关候选与保存/清除、真实 FFE2 `DATA_OK` 与
actual/expected、0xA1 写入、180 s 与立即触发的真机观察、后台/锁屏行为、真实负温/多设备/未知 ID 展示。
本自检只证明“可签名、可安装启动、真实蓝牙扫描可启动且状态可见”。

证据：`evidence/ios_ble_device_20261202/`（`verification_note_device.md`、`signed_build.log`、
`signed_app_check.log`、`device_install.log`、`device_launch.log`、`device_uitest_scan_state.log`、`screenshots/`）。

## 22. 当前交接

- 实现：无新增代码变更（D1/D2 修复版本即为当前版本，见第 20 节）；本轮只补签名/安装/真机启动与真实扫描自检证据。
- 交软件测试：同一任务项 `IOS-RD-01-REAL-DEVICE`。设备/Team 已就绪，建议在 App 内按正常流程完成
  “扫描 → 保存网关 → 等待读取”，记录每轮一行诊断与最终终态（`DATA_OK` 或明确失败原因），再验证 0xA1 与 180 s。
- 构建身份：Debug、开发证书签名（个人 Team），**非**分发/IPA；正式发布签名与包检查不在本项。

## 23. 真机复验 D3 修复（2026-12-02 23:0x）

软件测试真机报告（`evidence/ios_ble_device_verify_20261202/test_report.md`）发现 D3：冷启动后首次 BLE 操作被
误报“蓝牙已关闭”，需手动或 180 s 后才恢复；首次过滤扫描也可能未启动。

**根因**：`CBCentralManager` 刚创建时为 `.unknown/.resetting`，旧代码把这些状态与 `.poweredOff` 一并映射为
`BLUETOOTH_OFF`；`poweredOn` 回调到达后不重试挂起动作。

**修复**（`Platform/BLE/BleGatewayClient.swift`）：

- 新增 `PendingAction`（scan/read）队列：中央设备未就绪时排队，显示“正在等待蓝牙就绪…/正在搜索…”，
  不再落错误的 `BLUETOOTH_OFF`；
- `.poweredOn` 时执行排队动作；`.poweredOff`/`.unauthorized` 分别落 `BLUETOOTH_OFF`/`PERMISSION_DENIED`；
  `.unsupported` 的扫描落 `scanFailed`（可区分），链接态保留“当前设备不支持蓝牙”；
- 排队 10 s 未就绪时读落 `READ_INCOMPLETE`、扫描落 `scanFailed`，不残留 `CONNECTING`；
- 后台/停止扫描清理排队。

**真机复测**（同一 iPhone 13，测试者原用例 `testRealGatewayScanToggleBindWriteAndColdLaunch`，只读复用）：

| 观察点 | 修复前 | 修复后 |
|---|---|---|
| 冷启动 4 s / 14 s 链路 | 蓝牙已关闭 / 蓝牙已关闭 | **已连接 / 已连接** |
| 已保存网关读取 | 手动或 180 s 后才 `DATA_OK` | 首轮 `DATA_OK`：`bytes=160 expected=32 devCount=1 elapsedMs=217` |
| 绑定写入 | 手动读取后成功 | 首轮 `已写入 6 B（有响应确认）` |

用例 `TEST SUCCEEDED`（89.6 s）。证据：`evidence/ios_ble_device_20261202/device_uitest_coldlaunch_after_fix.log`、
`screenshots_after_fix/`。回归：Mac 133/0、App 构建与 `clean build` 均成功、模拟器原用例仍通过。

**冷启动首次扫描（干净安装）**：测试者 `testRealGatewayScanSaveReadBindCadenceAndClear`（未展开搜索）→
`candidate_count=1`、`…AE13 · 含 FFE0 || RSSI -38 dBm`、`first_terminal=已连接`、
`first_diagnostics=DATA_OK bytes=160 expected=32 devCount=1`、无绑定 `未写入：没有绑定设备`、清除后 `未绑定网关`；
`TEST SUCCEEDED`（390 s）。证据：`device_uitest_coldstart_scan_after_fix.log`。

仍未验证（不变）：真实负温/多设备归因、真机权限拒绝/蓝牙关闭分支、9/10 容量、后台/锁屏、“扩大搜索”开关自动化。

---

# 任务项 4：`dengbei14/ios/mqtt-upload/v1`（2026-12-03）

## 24. 实际改动

### 24.1 Core（宿主可测）

| 路径 | 内容 |
|---|---|
| `Cloud/CloudConfig.swift` | 服务器常量（8883/5000/upload 路径/keepalive 20/CA 资源名）、`MqttRole`、主题、随机 clientId、状态载荷、连接状态与标题；用户名/密码规则（口令不回显） |
| `Cloud/ReadingAttribution.swift` | 入站 `<epoch>:<temps>:<humis>` 严格归因（三段/正 epoch/有限值/数量等于绑定数；拒绝不携带读数） |
| `Cloud/UploadPayload.swift` | `phone/mac/readings[devId,time,temperature,humidity]`、确定 JSON、HTTP 分类（2xx/401/403/其他 4xx/408/429/5xx/无状态） |
| `Cloud/UploadStatus.swift` | 与 Android 同名键的快照与偏好编解码；展示文案（HTTP 受理/等待重试/被拒） |
| `Cloud/UploadCoordinator.swift` | 门控、幂等入队、取批（≤50/attempts<20）、成功删除、退避、park+全局暂停、手动重试、待发数、busy 串行 |
| `Cloud/BundledCA.swift` | PEM/DER 解析；**修复 CRLF 的 Swift grapheme 陷阱**（CRLF 是一个 Character，按 `"\n"` 拆分无效） |
| 测试 6 个文件 | `MqttRoutingTests` 8、`ReadingAttributionTests` 9、`UploadPayloadTests` 5、`UploadStatusTests` 3、`UploadCoordinatorTests` 13、`BundledCATests` 3（含 CRLF 真实 CA fixture） |

### 24.2 App

| 路径 | 内容 |
|---|---|
| `Platform/MQTT/MqttCloudClient.swift` | CocoaMQTT 3.1.1（2.4.2）：TLS1.2 + 随包 CA 固定（`usesSystemTrustStore=false`，不关闭校验）、keepalive 20/QoS1/cleanSession/随机 clientId/自动重连；发布/订阅二选一；离线保留最近 1 批；同 epoch 去重；状态/校准发布镜像 Android；回调切主线程；网络错误与 TLS 失败分开归类 |
| `Platform/Cloud/UploadService.swift` | `UrlSessionUploadTransport`（POST、超时、无认证头、DEBUG 才有的 `IOS-UPLOAD-BASE-URL`）+ 门控/持久化接线与 `@Published` 快照 |
| `Platform/Reading/ReadingPipeline.swift` | BLE/MQTT 共用管线：报警钩子 → 按守护写 `temperature` → 上传入队 → 卡片展示；设备删除清理展示 |
| `AppState` | 组合 `readings/upload/gateway/mqtt`，同意隐私与前台激活后启动；转发嵌套 `objectWillChange`；守护状态同步 `guardaction` 与上传门控 |
| `GatewaySettingsView` / `ProfileView` | 网关编码（12 位）保存/清除、MQTT 状态/CONNACK/失败阶段、上传待发/阻塞/重试/门控；我的页显示 MQTT 状态 |
| `Resources/jd-ca.crt` + `pbxproj`/`Package.swift` | CA 原样复制（1512 B）并加入 Resources；3 个新源文件登记；测试包新增 `Fixtures` 资源 |

## 25. 验证与实际结果

| 检查 | 结果 |
|---|---|
| Mac `swift test`（含 `swift package clean`） | **174 tests, 0 failures** |
| App Debug 构建 + `clean build` | 两次 `** BUILD SUCCEEDED **`（0 error；干净重建 124 次 SwiftCompile） |
| 产物 | `MqttCloudClient`/`UploadService`/`ReadingPipeline` 符号、`8.140.23.253` 字面量、`jd-ca.crt` 1512 B 均在 |
| MQTT TLS/CONNACK（模拟器，Mac 网络，占位平台编码） | TLS 握手成功（随包 CA 固定）；CONNACK 拒绝占位凭据 → **认证失败**；用例 `TEST SUCCEEDED` |
| MQTT 真机 | 手机到 `8.140.23.253:8883` **EHOSTUNREACH** → 界面正确显示**断网**（不是 TLS 失败）；用例 `TEST SUCCEEDED` |
| 上传 | 宿主覆盖分类/退避/20 次/park/reset/门控/批量/幂等；真实 `/upload_data` **NOT EXECUTED**（无 `registerphone` 入口，未授权向生产写测试数据） |

## 26. 差异与限制（记录）

- 平台编码输入：当前在网关设置页提供 12 位输入（保存/清除），因为账户/绑定增量尚未交付；拿到码后 MQTT 才能连接。
  这是功能入口而非伪造登录；写入的是既有 `mac_addr` 键。
- `registerphone` 仍由账户增量写入；当前 App 无法开启上传门控，真实上传未验证。
- iOS 不使用系统信任库，只信任随包 CA；CA 缺失/解析失败时拒绝连接。
- MQTT 认证失败会停止自动重连（避免反复无效认证），前台重新激活或重新保存编码会重试。
- 手机网络无法到达服务器时显示“断网”（`NSPOSIXErrorDomain`），不冒充 TLS 失败。

## 27. 交接

- 交软件测试：`IOS-MQTT-01`（需真实平台编码与可用凭据；TLS 与 CONNACK 分开记录）、`IOS-UPL-01`（需`registerphone`
  的测试身份；2xx 仅写“HTTP 受理”）。宿主覆盖：分类/退避/20 次/park/reset/门控/批量/幂等。
- 证据：`evidence/ios_mqtt_upload_20261202/`（`verification_note.md`、`logs/`、`attachments/`、`harness/`）。
- 构建：Debug、开发 Team 签名，非分发 IPA；未改 Android/固件/网关/服务。

## 28. 独立复验修复（F1 / F2，2026-12-03）

复验报告：`evidence/ios_mqtt_verify_20261202/test_report.md`（TEST_FAIL / MEASURED_DEFECT）。

- **F1 已修复**：`MqttRouting.initialGuardAction="0"`（对齐 Android `publish_start_data` 初值）；
  新增 `MqttRouting.guardAction(running:)`（1.0/0.0）；`LocalDataStore.onGuardStateChanged` 在启动、停止、
  到期、非法结束时间（后两者仅当此前运行中）通知；`AppState` 接线到 MQTT 与上传门控；`HomeView` 去掉重复通知。
  冷启动恢复运行中仍保持 "0"，到期变为 "0.0"。新增宿主用例覆盖初值与载荷首字段。
- **F2 复核为无效反馈**：CocoaMQTT 2.4.2 `publish(...) -> Int`（QoS0=0、QoS1/2=1..65535、队列满=-1，源码注释见
  `evidence/ios_mqtt_upload_20261202/cocoamqtt_publish_contract.txt`）；原判断有效，改为 `guard messageId >= 0`
  消除歧义，行为不变。
- **回归**：Mac `swift test` **175/0**（含 clean）；Debug 构建与 `clean build` 成功；模拟器 MQTT 自检通过；
  软件测试者上传桩 200 与守护到期门控用例复跑均 `TEST SUCCEEDED`。
- **延期（人工批准，NOT EXECUTED）**：`IOS-MQTT-01` 真实平台联测（真实 TLS/CONNACK、发布/订阅、1010 入站与
  `/a/s0` 状态帧）与 `IOS-UPL-01` 真实上传；真实状态帧字节级复核待条件具备，不写成通过。

## 29. 报警与静音（`dengbei14/ios/alarm-silence/v1`，2026-12-04）

- **Core 新增**：`Alarm/AlarmEvaluator.swift`、`Alarm/AlarmEpisodeTracker.swift`、`Alarm/AlarmEpisodeStore.swift`、
  `Alarm/AlarmNotification.swift`、`Alarm/AlarmSilenceController.swift`、`Reading/ReadingProcessingPipeline.swift`。
  判定、episode 去重、持久化与管线顺序均为纯逻辑，可在宿主复现。
- **App 新增/改动**：`Platform/Alarm/AlarmController.swift`（循环音频 + 1.7 s 震动 + `alarm` 通知类别/“停止报警”动作）、
  `Platform/Alarm/WindowTapSilencer.swift`（窗口级单击静音，不吞按钮/导航/页签）、`Resources/alarm.wav`（自生成 44 144 B）；
  `ReadingPipeline` 改为实现 `AlarmPipelineEnvironment`，把 Core 管线接到 SQLite/参数簿/报警控制器；
  `LocalDataStore` 增加参数解析、基准查询、`alarm_events` 写入、episode 存取与守护边界清理、24 h 报警记录；
  `HomeView` 增加报警横幅/停止按钮、卡片严重级别与真实报警记录；`AppState` 接线并在守护停止/到期静音。
- **顺序**：基准 → 判定 → 卡片报警 → `alarm_events` → 守护门控入库 → 上传入队 → 卡片读数 → 普通副作用；
  紧急每次提醒，普通 episode 仅在至少一项副作用成功后消费（与 Android 的“先 `fired=true` 再尝试”有意不同）。
- **测试**：Mac `swift test` **228/0**（含 clean）；Debug 与 `clean build` 均 `BUILD SUCCEEDED`；
  69 个 Swift 文件 tree-sitter 检查 0 失败；模拟器 UI 用例复跑通过。
- **自检修复**：SwiftUI 根容器 `simultaneousGesture` 会破坏页签/导航点击 → 改为窗口级
  `UITapGestureRecognizer`（`cancelsTouchesInView=false`，允许同时识别）。
- **证据**：`evidence/ios_alarm_silence_20261203/verification_note.md`。
- **NOT EXECUTED**：真机受控报警/音频/震动/通知动作与锁屏矩阵（本增量无受控读数入口，待
  `integration-fixture/v1` 后复测）；`IOS-MQTT-01`/`IOS-UPL-01` 仍为人工批准的延期项，不写成通过。

## 30. 报警独立复验修复（D1–D5，2026-12-07）

复验报告 `evidence/ios_alarm_verify_20261204/test_report.md` 判定 TEST_FAIL，已按最小边界修复，保留既有判定/episode/管线语义：

- **D1**：`AlarmController.SystemAlarmSideEffectPort.postNotification` 不再无条件返回 true；先检查通知授权
  （仅 authorized/provisional/ephemeral），再等待 `add` 完成且无错误才返回 true；拒绝/未决定/超时/失败均返回 false，
  避免通知被拒时仍消费普通 episode。
- **D2**：`alarm.wav` 缺失时降级系统提示音 1005（每 1.2 s 重放，静音取消），并记录降级日志；正常随包资源路径不变。
- **D3**：`MainTabView` 使用 `selection` 绑定 `AppState.selectedTab`；通知点击/“停止报警”动作静音后切回首页/卡片墙。
- **D4**：`HomeView` 守护“停止”按钮先静音（`.stopButton`）再关守护；静音失败不阻断守护切换。
- **D5**：`AlarmEpisodeTracker.quantizeX10` 改为与 Kotlin `roundToInt` 一致的半值向 +∞（`floor(x+0.5)`），一位小数路径不变。

复跑：Mac `swift test` **228/0**（含 clean）；测试者独立包 **26/0**；Debug/clean build 成功；模拟器 UI 回归
`TEST SUCCEEDED`；真机签名/安装/启动成功。证据：`evidence/ios_alarm_silence_20261203/verification_note.md` §9、
`independent_alarm_tests_after_d1_d5.log`。真机受控报警/通知权限分支仍 **NOT EXECUTED**（无 I-TEST 受控输入）；
`IOS-MQTT-01`/`IOS-UPL-01` 保持 APPROVED_DEFERRED。

## 31. 界面与交互对等（`dengbei14/ios/ui-parity/v1`，2026-12-07）

- **首页**：卡片墙/空态、四态 chip、最新温湿度、30 点温度 sparkline、相对读取时间、当前报警文案、
  未绑定网关入口；启动时从 SQLite 恢复最新读数仅用于展示。
- **详情**：`DeviceDetailView` 最新读数（>35.0 ℃ 红色“· 高温”）、规则原文、自绘双轴图（-30..70 ℃/0..100 %RH、
  35 ℃ 虚线、HH:mm、末点数值）、≤24 h 范围校验、最近 24 h 报警列表/空态。
- **设定**：全局/每设备选择、8 个数值 + 4 开关、默认值只重置输入、0..100 两位小数校验、全局/独立保存提示。
- **我的/账户**：登录状态、12 位网关编码保存/扫码/未登录提示、传感器 8 位编码+别称注册/扫码/≤9、
  账户注册/登录/退出/注销/验证码倒计时/LOGIN_CNT/忘记密码/联系；`AccountService` 复用既有 HTTP 路径。
- **传感器列表**：计数、单项/多选批量删除、参数清理、空态。
- **报告**：Core `DailyReportGenerator` 使用真实 `dailyStats`/`alarm_events` 生成昨日报告并缓存；手动生成/重新生成、
  空态、生成中禁用；无设备不覆盖缓存。
- **扫码**：AVFoundation 二维码/条码，相机权限拒绝可见降级；深色模式 assets 已提供。
- **验证**：Core `swift test` **234/0**；86 个 Swift 文件结构检查 0 失败；Debug/clean build 成功；
  模拟器浅色/深色与真机 iPhone 13 的导航/空态 UI 用例均 `TEST SUCCEEDED`，截图见
  `evidence/ios_ui_parity_20261207/screenshots/`。
- **NOT EXECUTED**：真机有数据态/图表/报警列表、真机设定输入保存、真实账户/验证码、真机扫码、真机深色/多尺寸、
  真实昨日报告数据；无受控输入/账号/实物条件，未用占位数据替代。`IOS-MQTT-01`/`IOS-UPL-01` 仍为 APPROVED_DEFERRED。

## 32. 独立复验 F-UI-01 修复（2026-12-12）

- **缺陷**：`ProfileView` 同一 Form 行的「保存/扫码」「注册/扫码」共享行级点击，一次点击同时触发保存/校验与扫码，
  全屏相机页遮挡用户提示。
- **修复**：相关按钮改用 `BorderlessButtonStyle()` 隔离点击区域；`GatewaySettingsView` 扫描/停止同样处理；
  扫码页增加「关闭」入口。
- **验证**：新增 `testUIParityProfileRowButtonsIsolated`，真机 iPhone 13 与模拟器均 `TEST SUCCEEDED`；
  Mac `swift test` 234/0、Debug/clean build 成功。截图/日志见 `evidence/ios_ui_parity_20261207/`。
- **未执行**：真实 MQTT/上传（APPROVED_DEFERRED）、真实账号/验证码等，仍按原证据标注。

## 33. 早起报告与后台任务（`dengbei14/ios/report-background/v1`，2026-12-13）

- **Core**：`Report/ReportWindow.swift`（昨日本地窗口、日期键、HH:mm 解析、下次 07:00、补做条件）；
  `DailyReportGenerator` 文本/建议规则；统计窗口使用 `startOfDay`/日历加减，覆盖 DST/月末/闰日。
- **App**：`ReportCoordinator`（BGTaskScheduler refresh/processing 注册/取消/提交、启动/回前台补做、
  同日去重、缓存、通知、点击路由）；`AppDelegate` 启动期注册；`ReportView` 缓存/空态/生成进度/禁用。
  入口先打开报告页，无缓存时页面自动生成；正文不再重复标题。
- **验证**：Mac `swift test` **244/0**（ReportWindow 7 + 报告多设备/阈值/无样本 3）；Debug/clean build 成功；
  模拟器报告手动生成与进度/禁用用例 `TEST SUCCEEDED`；真机进度用例因 XCTest 自动化初始化超时
  **NOT EXECUTED**（已有真机手动生成/通知证据来自上轮独立验证）。
- **后台实际触发**：**NOT TRIGGERED**（真机 04:40 退后台、04:45 排队，至 04:59 未运行）。
- **NOT EXECUTED**：真机 BGTask 触发、自动通知投递/点击、通知拒绝自动生成、锁屏/勿扰矩阵；
  `IOS-MQTT-01`/`IOS-UPL-01` 仍为 APPROVED_DEFERRED。
