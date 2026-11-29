# iOS 工程脚手架基线 · 软件验证报告

- 工作项：`dengbei14/ios/project-scaffold/v1`
- 负责角色：软件测试（独立验证）
- 报告时间：2026-11-29
- 被测对象：仓库 `ios/` 原生 iOS 工程基线（Xcode 工程 + 本地 Swift Package `AiShouHuCore`）
- 版本身份：Git HEAD `51125e3c875e20f61f8218666b8e9bb878f1b5d4`；iOS 树与脚手架提交 `b56ead1` 一致，`b56ead1..HEAD -- ios scripts/ios` 无差异
- 关键文件 SHA-256（本地与 Mac 同步后一致）：
  - `ios/AiShouHu.xcodeproj/project.pbxproj` = `25375e755cb626b5211813f61747911b98c98faaa3a38626c364998feda986cc`
  - `ios/AiShouHu.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` = `e66f19c263626f12cbf01b1256bd2b01f30a40ddcb7661999d2f69b001f1fab4`
  - `ios/Packages/AiShouHuCore/Package.swift` = `fe325ddd42c511d3ee7fbb08ee1f2d03bad3d4ba6edad424e6e2d25498185aa2`
  - `ios/AiShouHu/Resources/Info.plist` = `b5ebaf68e9c39be677e5e1236a5fc0e0853c45fe72ba248355db2f0258296510`

## 1. 输入说明

本次调用解析到的 `subject` 为 `AndroidBuildArtifact: artifacts/android_build.md`，与当前任务（iOS 工程脚手架）不一致。本报告按当前任务与验收项执行，`subject` 绑定问题仅作输入观察，不据此复用在先 Android 构建结论。

## 2. 实测环境（Mac 主机）

| 项 | 实测值 |
|---|---|
| 主机 | `mac@192.168.0.103`（经操作者确认的 SSH 登录） |
| macOS | 15.5 |
| Xcode | 16.4（Build 16F6），`/Applications/Xcode.app/Contents/Developer` |
| iPhoneOS SDK | 18.5 |
| Swift | Apple Swift 6.1.2（swift-driver 1.120.5），host target x86_64-apple-macosx15.0 |
| 同步目录 | `/Users/mac/aishouhu/AIP`（tar 上传解包，4 个关键文件 SHA-256 与仓库一致） |

## 3. 逐项验证结果

| # | 验收项 | 结果 | 实际证据 |
|---|---|---|---|
| 1 | `xcodebuild -list` 在 Mac 读出 app scheme | **PASS** | 输出 Targets: `AiShouHu`；Schemes: `AiShouHu`、`AiShouHuCore`；Build Configurations: Debug/Release。见 `xcodebuild_list.txt` |
| 2 | `AiShouHuCore` 声明 iOS 14 / macOS 11 | **PASS** | `swift package dump-package`：platforms ios 14.0 / macos 11.0；toolsVersion 5.7.0；无外部 dependencies。verbose 编译命令为 `-target x86_64-apple-macosx11.0`。见 `plist_and_package.txt` |
| 3 | 宿主 `swift test` 可运行且有断言 | **PASS** | Build complete；`Executed 21 tests, with 0 failures`，覆盖 AlarmDomain/BleObservation/GatewayFrameLayout/GatewayIdentity/UploadPolicy/Scaffold 共 6 个测试套件；不依赖 iOS 模拟器。见 `swift_test.txt` |
| 4 | CocoaMQTT 固定版本经 SPM 引入；`Package.resolved` 与实际解析一致 | **PASS** | Xcode 实际解析：CocoaMQTT `2.4.2`（rev 236ff062…）、Starscream `4.0.8`（rev c6bfd1af…）、MqttCocoaAsyncSocket `1.0.8`（rev ce3e1860…，CocoaMQTT 的传递依赖）；本地 `Package.resolved` 同步后 SHA-256 未变，与解析结果一致。除 CocoaMQTT 及其两条传递依赖外无其他第三方 |
| 5 | 部署目标 14.0 与 Xcode/SDK 兼容 | **PASS** | `xcodebuild -showBuildSettings`：`IPHONEOS_DEPLOYMENT_TARGET=14.0`、`SDKROOT=…/iPhoneOS18.5.sdk`；实际编译命令为 `-target arm64-apple-ios14.0`；AppIntents 处理为 `--deployment-target 14.0`。Xcode 16.4/SDK 18.5 接受 iOS 14.0，未出现需提高最低版本的冲突 |
| 6 | Info.plist 权限/后台/ATS 键齐全，无未使用权限 | **PASS** | `plutil -lint` OK；含 `NSBluetoothAlwaysUsageDescription`、`NSCameraUsageDescription`、`UIBackgroundModes=[bluetooth-central, audio, fetch, processing]`、`BGTaskSchedulerPermittedIdentifiers=[$(PRODUCT_BUNDLE_IDENTIFIER).report.refresh, .report.processing]`、`NSAppTransportSecurity.NSAllowsArbitraryLoads=1`；无位置/健康/麦克风/通讯录键；仅竖屏。见 `plist_and_package.txt` |
| 7 | entitlements | **PASS** | `plutil -lint` OK，内容为空字典（无推送/critical alerts/位置/健康/App Groups）。见 `plist_and_package.txt` |
| 8 | Bundle ID / 版本 / 构建号 / Team 经 xcconfig 注入 | **PASS** | 有效构建设置：`PRODUCT_BUNDLE_IDENTIFIER=com.jinyuni.aishouhu`、`MARKETING_VERSION=1.9`、`CURRENT_PROJECT_VERSION=10`、`CODE_SIGN_ENTITLEMENTS=AiShouHu/Resources/AiShouHu.entitlements`、`INFOPLIST_FILE=AiShouHu/Resources/Info.plist`。见 `build_settings.txt`；源码/示例配置未出现真实 Team、证书或口令 |
| 9 | ATS 明文风险在工程说明中标注 | **PASS** | `ios/README.md` 第 4 节明确 `NSAllowsArbitraryLoads=true` 仅用于既有明文 IP 服务，并列出进程内任意明文可被加载的风险与后续迁移 HTTPS 的边界 |
| 10 | 三页签/主题/空态/无占位 0℃ 的源码结构 | **PASS（静态）** | 49 项静态检查全通过：首页/设定/我的三 tab、卡片圆角 12、品牌字号 24/18/14/12、14 个含深色变体的 colorset、空态导航至 `SensorListView`、未收到数据显示 `--` 而非 `0 ℃/0 %RH`。见 `verify_ios_scaffold_output.txt` |
| 11 | App target 在 Mac 上可编译 | **FAIL** | `xcodebuild ... -destination "generic/platform=iOS" CODE_SIGNING_ALLOWED=NO build` 返回 65，`** BUILD FAILED **`，编译错误见第 4 节；两次独立执行均复现。见 `xcodebuild_build_full.log` |
| 12 | 首次启动隐私同意 → 权限请求 → 主界面 | **NOT VERIFIED** | 源码结构检查通过（同意先持久化再启动权限、不同意不请求权限、含两份法律文本入口），但 App 无法编译，未产生可运行产物，未做任何运行时观察；不以源码推断通过 |
| 13 | 拒绝权限后的可见降级提示 | **NOT VERIFIED** | 同上，受第 11 项编译失败阻断 |
| 14 | 三页签/主题/空态的实际运行表现 | **NOT VERIFIED** | 同上，受第 11 项编译失败阻断 |
| 15 | 未修改 Android/固件/网关/服务源码 | **PASS** | 脚手架提交 `b56ead1` 变更仅 `.gitignore`、`artifacts/ios_implementation.md`、`file_manifest.txt`、`ios/`、`scripts/ios/`；本工作区改动仅 `file_manifest.txt` 与本证据目录 |
| 16 | `file_manifest.txt` 覆盖 ios 与证据文件 | **PASS（ios 树）** | 静态脚本：ios 下全部文件均有清单条目、清单 ios 路径均存在；本次新增证据文件已补入清单（见第 7 节） |

静态结构核对（Windows 宿主）：`verify_ios_scaffold.py` 复跑 **49 项检查，49 通过，0 失败**（`verify_ios_scaffold_output.txt`）。该结果仅代表文件/结构层面，不替代第 11 项的构建结论。

## 4. 实测缺陷（交回实现）

**IOS-SCAFFOLD-D01：App target 编译失败**

- 版本：HEAD `51125e3`，iOS 树 `b56ead1`
- 复现：
  1. 将仓库 `ios/` 同步到 Mac（`/Users/mac/aishouhu/AIP`）；
  2. 在 `ios/` 执行
     `xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug -destination "generic/platform=iOS" -derivedDataPath /tmp/aishouhu_dd CODE_SIGNING_ALLOWED=NO build`
- 实际：退出码 65，`** BUILD FAILED **`；编译器原文
  `ios/AiShouHu/Features/Legal/LegalDocumentView.swift:84:48: error: value of type 'Bool' has no member 'wrappedValue'`
  对应代码：`let binding = loadFailed` 后 `binding.wrappedValue = true`。`loadFailed` 声明为 `@Binding var loadFailed: Bool`，在 `makeUIView` 中读取 `loadFailed` 得到的是被包装的 `Bool`，不是 `Binding<Bool>`，故 `.wrappedValue` 不存在。
- 预期：App target 在 iOS 14 部署目标下无错误编译并产出 `.app`。
- 影响：App 无法生成可安装产物；隐私同意、权限降级、三页签/主题与空态等全部运行时验收项无法验证（第 12–14 项）。
- 建议修复边界（实现负责）：直接使用 `_loadFailed` / `$loadFailed` 投影，或在异步块中通过原始 `Binding` 赋值；修复后需在同一构建命令下重跑，并在真机安装后重做原运行时用例。测试侧不修改产品源码。
- 其他：该次构建已成功编译 Core 包与其余 15 个 App 源文件，错误在 Swift 前端阶段终止；修复后仍可能暴露后续编译问题，需以新版本整体复验。

## 5. 未执行项与边界

| 项 | 状态 | 原因 |
|---|---|---|
| App target 编译/产物 | FAIL（已执行） | 见第 4 节 |
| 隐私同意、权限降级、三页签/主题/空态的运行时验证 | NOT EXECUTED | 无可用 App 产物（编译失败），不以源码审阅替代 |
| 真机安装/签名/iPhone OS 版本兼容 | NOT EXECUTED | 属后续 `build-install` 工作项；本项 device_dependency 为无，未在本项声称通过 |
| Android/iOS 联合功能链路 | NOT EXECUTED | 不在本工作项范围 |

本次无经人工批准延期的测试项。

## 6. 与上一轮结果的关系

上一轮因缺少 Mac SSH 认证，`xcodebuild -list`、`swift test`、SPM 解析与 iOS 14 SDK 兼容性均未执行。本轮经操作者提供 Mac 登录后已实测：第 1–5 项由“未执行”转为 PASS；同时新增执行了 App target 编译，发现并复现 IOS-SCAFFOLD-D01。旧静态结论仅在其版本范围内有效。

## 7. 证据文件

| 文件 | 内容 |
|---|---|
| `verify_ios_scaffold.py` / `verify_ios_scaffold_output.txt` | 宿主静态结构核对脚本与 49 项原始输出 |
| `mac_ssh_run.py` / `mac_upload_tar.py` | 限时 SSH 执行与 tar 同步工具（口令仅从环境变量读取，不落盘） |
| `xcodebuild_list.txt` | Mac `xcodebuild -list` 原始输出（含 SPM 解析） |
| `swift_test.txt` | Mac `swift test` 原始输出（21 tests / 0 failures） |
| `build_settings.txt` | `xcodebuild -showBuildSettings` 有效值、`Package.resolved` 与解析后摘要 |
| `plist_and_package.txt` | `plutil` 校验/键值导出、entitlements、`swift package dump-package` |
| `xcodebuild_build_full.log` | App target 完整构建日志（含编译错误与退出码） |

## 8. 判定

- **TEST_FAIL**（`failure_cause=MEASURED_DEFECT`）：App target 在当前版本编译失败，运行时验收项无法执行。
- 已通过：工程树/方案可读、Core 包声明与 `swift test`、依赖固定与解析、iOS 14 部署目标兼容、Info.plist/entitlements、身份注入、ATS 风险标注、静态 UI 结构、清单覆盖。
- 未通过：Mac 上 App 编译（IOS-SCAFFOLD-D01）。
- 未执行：依赖构建产物的全部运行时行为；真机安装属后续工作项。
