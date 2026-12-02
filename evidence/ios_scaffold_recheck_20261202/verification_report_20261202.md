# iOS 工程基线复验报告（2026-12-02，Mac 实测）

- 工作项：`dengbei14/ios/project-scaffold/v1`（IOS-SCAFFOLD-D01 重建）
- 负责角色：iOS 工程
- 被测源码：Git HEAD `1a2060d`（`LegalDocumentView.swift` 的 Binding 修复已入库），
  Mac 侧工作副本 `/Users/mac/aishouhu/AIP`，本轮上传 5 个文件后逐文件 SHA-256 比对
- 前置失败证据：`evidence/ios_scaffold_20261129/xcodebuild_build_full.log`（`BUILD FAILED`，退出码 65）
- 本目录同期的上午尝试：`attempt_log.md`（当时无 SSH 认证，未执行构建，结论已被本报告取代）

## 1. 结论

| 验收项 | 结果 |
|---|---|
| `xcodebuild -list` 列出 app/core scheme | **PASS**（退出码 0） |
| 原失败命令重建 App target | **PASS**：`** BUILD SUCCEEDED **`（退出码 0） |
| 清空 DerivedData 干净重建 | **PASS**：`** BUILD SUCCEEDED **`（退出码 0） |
| AiShouHuCore `swift test` | **PASS**：21 tests / 0 failures（含清空 `.build` 的干净重跑） |
| SPM 解析 = `Package.resolved` 固定版本 | **PASS**：2.4.2 / 4.0.8 / 1.0.8，修订一致 |
| 部署目标 14.0 / 身份注入 / Info.plist / 空 entitlements | **PASS**（构建设置 + 产物 Info.plist 实测） |
| 隐私同意、拒绝降级、三页签、空态、无伪造读数、法律文本 | **PASS（模拟器）** |
| 真机安装/权限、签名与分发 | **NOT EXECUTED**（操作者说明 iPhone 暂未连接） |

因此 `IOS-SCAFFOLD-D01` 在本能力范围内关闭：同一命令在 Mac 上确认编译成功，且不再以文档代替构建结论。

## 2. 环境

| 项 | 值 |
|---|---|
| Mac | `mac@192.168.0.100`（本次口令由操作者提供，仅用于本次连接；不写入仓库、证据或日志） |
| OS / 架构 | macOS 15.5（24F74），x86_64 |
| Xcode / SDK | Xcode 16.4（16F6），iPhoneOS SDK 18.5（`DTSDKBuild 22F76`） |
| 模拟器 | iPhone 16 Pro，运行 iOS 18.6（22G86） |
| 远端目录 | `/Users/mac/aishouhu/AIP`（仅 `ios/` 与 `scripts/ios/`，非 Git 副本） |

同步方式：仅用现有 SSH/SFTP 工具上传有差异的文件，其余 63 个 `ios/` 文件 SHA-256 与 11-29 一致；
未在 Mac 上改源码、未建分支。

## 3. 构建与测试结果

### 3.1 `xcodebuild -list`（`xcodebuild_list.log`）

```
Targets: AiShouHu
Build Configurations: Debug, Release
Schemes: AiShouHu, AiShouHuCore
Resolved: CocoaMQTT 2.4.2 / AiShouHuCore(local) / Starscream 4.0.8 / MqttCocoaAsyncSocket 1.0.8
```

### 3.2 原失败命令（`xcodebuild_app_debug.log`）

```
xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination "generic/platform=iOS" -derivedDataPath /tmp/aishouhu_dd \
  CODE_SIGNING_ALLOWED=NO build
```

- 退出码 **0**，17.3 s，末尾 `** BUILD SUCCEEDED **`
- 日志第 87/89 行显示 `SwiftCompile … LegalDocumentView.swift` 实际参与本次编译（不是跳过）
- 0 个 `error:`；唯一 `warning:` 为 `appintentsmetadataprocessor: Metadata extraction skipped. No AppIntents.framework dependency found.`（工程未用 AppIntents，属正常）

### 3.3 干净重建（`xcodebuild_app_debug_clean.log`）

同一命令改为 `-derivedDataPath /tmp/aishouhu_dd_clean`，并先 `rm -rf` 该目录：

- 退出码 **0**，60.9 s，98 次 `SwiftCompile`，0 `error:`，1 条同样的 AppIntents warning
- 末尾 `** BUILD SUCCEEDED **`

### 3.4 Core 宿主测试（`swift_test.log`、`swift_test_clean.log`）

```
cd ios/Packages/AiShouHuCore && swift test
Executed 21 tests, with 0 failures (0 unexpected)
```

- 首跑为增量编译（Py 11-29 `.build` 缓存），随后 `swift package clean` + `rm -rf .build` 干净重跑：仍 **21/0**
- 用例分布：AlarmDomain 3、BleObservation 3、GatewayFrameLayout 7、GatewayIdentity 4、Scaffold 3、UploadPolicy 1
- 11-29 的 21/21 只作数量对照，本行是本次实际执行结果

### 3.5 依赖解析（`built_app_inspection.log`）

DerivedData `SourcePackages/workspace-state.json`：

| 包 | 版本 | 修订 |
|---|---|---|
| CocoaMQTT | 2.4.2 | `236ff0621ad93504ad2419222636a3340d6b6c7a` |
| Starscream | 4.0.8 | `c6bfd1af48efcc9a9ad203665db12375ba6b145a` |
| MqttCocoaAsyncSocket | 1.0.8 | `ce3e18607fd01079495f86ff6195d8a3ca469f73` |

仓库 `ios/AiShouHu.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`
SHA-256 = `e66f19c263626f12cbf01b1256bd2b01f30a40ddcb7661999d2f69b001f1fab4`，与 11-29 相同（未被解析改写）。
`Package.swift` 平台仍为 `.iOS(.v14)` / `.macOS(.v11)`，依赖为空；无新增第三方。

### 3.6 配置与产物（`plutil_lint.log`、`build_settings.log`、`built_app_inspection.log`）

- `plutil -lint`：Info.plist / AiShouHu.entitlements / project.pbxproj 全部 `OK`
- `-showBuildSettings`：`IPHONEOS_DEPLOYMENT_TARGET=14.0`、`PRODUCT_BUNDLE_IDENTIFIER=com.jinyuni.aishouhu`、
  `MARKETING_VERSION=1.9`、`CURRENT_PROJECT_VERSION=10`、`TARGETED_DEVICE_FAMILY=1`、`SUPPORTS_MACCATALYST=NO`、
  `CODE_SIGN_ENTITLEMENTS=AiShouHu/Resources/AiShouHu.entitlements`、`INFOPLIST_FILE=AiShouHu/Resources/Info.plist`、
  `SDKROOT=…/iPhoneOS18.5.sdk`、`SWIFT_VERSION=5.0`；`DEVELOPMENT_TEAM` 未下发（xcconfig 为空占位）
- 产物 `AiShouHu.app/Info.plist`：`CFBundleIdentifier=com.jinyuni.aishouhu`、`CFBundleShortVersionString=1.9`、
  `CFBundleVersion=10`、`MinimumOSVersion=14.0`、`UIDeviceFamily=[1]`、
  `NSBluetoothAlwaysUsageDescription`、`NSCameraUsageDescription`、
  `UIBackgroundModes=[bluetooth-central, audio, fetch, processing]`、
  `BGTaskSchedulerPermittedIdentifiers=[com.jinyuni.aishouhu.report.refresh, com.jinyuni.aishouhu.report.processing]`、
  `NSAppTransportSecurity.NSAllowsArbitraryLoads=true`；无位置/健康/麦克风/通讯录用途键
- 源 `AiShouHu.entitlements` 为空字典；本次构建未签名（`CODE_SIGNING_ALLOWED=NO`），故无签名态可核对
- 依赖为静态链接，产物内无 `Frameworks` 目录（`ls` 该路径返回非零，属预期，不是构建失败）

被构建源码与仓库逐字节一致（构建后在 Mac 侧重新取 SHA-256，见 `final_source_hashes.log`）：
`LegalDocumentView.swift` `b7bb9dfd…9891`、`project.pbxproj` `25375e75…86cc`、`Info.plist` `b5ebaf68…6510`、
`Package.swift` `fe325ddd…85aa2`、`Package.resolved` `e66f19c2…1fab4`、`Base.xcconfig` `1373441e…2801a`、
`AiShouHu.entitlements` `b5ffd45f…dbee`（本地仓库同名文件摘要相同）。

## 4. 运行时自测（模拟器）

第一层（`simulator_build_launch.log`）：`-destination 'platform=iOS Simulator,id=99E3934E-…'` 构建成功，
`simctl install/launch` 成功（pid 16836），首屏截图 `screenshots/…`/`sim_first_launch_privacy.png`，
OCR（`ocr_first_launch.log`）读出隐私同意页全部关键文案。

第二层：独立 XCUITest 工程（`/tmp/uitestharness`，源码/脚本见 `uitest_harness/`）驱动已安装 App：

| 用例 | 断言 | 结果 | 日志 |
|---|---|---|---|
| `testAcceptConsentAndShell` | 同意前无系统弹窗；同意后出现通知弹窗并可点“允许”；三页签可达；空态；无 `℃`/`%RH` 读数 | PASS 19.5 s | `uitest_A_consent_shell.log` |
| `testNotificationDeniedShowsDegradedAndDoesNotRepeat` | 拒绝通知 → “通知权限未授予”+“打开系统设置”；重启不再弹窗、提示仍在 | PASS 25.6 s | `uitest_B_denied_degraded.log` |
| `testDeclineExitsWithoutRequestingPermissions` | 不同意 → 可见提示、无系统弹窗、进程退出；测试后容器无同意键 | PASS 27.7 s | `uitest_C_decline_exit.log` |
| `testSeededDeviceCardShowsPlaceholderDashes` | 夹具设备簿 → `--℃ / --%RH`、无 0 值 | PASS 7.2 s | `uitest_D_device_placeholder.log` |
| `testLegalDocumentsOpenFromConsent` | 隐私政策/服务条款正文渲染，无“无法打开…” | PASS 20.2 s（首跑运行器崩溃，重跑通过，见 §6） | `uitest_E_legal_docs.log` |

截图与 OCR：`screenshots/`（12 张）与 `ocr_simulator_screens.log`、`ocr_legal_docs.log`。
其中 `A_02.png` 与 `A_03.png` 内容相同（截图在点击“允许”之后拍摄），通知弹窗的交互证据是测试日志里的
`Tap "允许" Button`（`com.apple.springboard`），不是截图。

## 5. 明确未验证的边界

| 项 | 状态 | 说明 |
|---|---|---|
| 真机安装/启动 | NOT EXECUTED | 操作者明确“iPhone 暂未连接”；`device_dependency` 本项为无，但真机流程不能由模拟器替代 |
| 真机通知/蓝牙权限与后台行为 | NOT EXECUTED | 模拟器无蓝牙硬件（`unsupported`），仅证明降级提示可渲染 |
| 签名、Team、Archive/IPA、`devicectl` 安装 | NOT EXECUTED | 构建显式 `CODE_SIGNING_ALLOWED=NO`；无证书/描述文件 |
| iOS 14 运行时 | NOT EXECUTED | 部署目标与 `MinimumOSVersion` 已实测为 14.0；Mac 仅装 iOS 18.6 运行时 |
| Release 配置 | NOT EXECUTED | 本项只要求 Debug |

## 6. 过程异常（如实记录，不掩盖）

- `testLegalDocumentsOpenFromConsent` 11:56 首跑：`UITestHarness-Runner` 在 bootstrap 阶段崩溃
  （`Early unexpected exit … Crash … Hash table corrupted`）；11:58 以同一 App、同一测试代码重跑通过。
  判定为测试运行器/模拟器偶发启动失败，非被测工程缺陷；首跑日志已被重跑覆盖，本文件保留该事实。
- 12-02 上午的两次尝试因无可用 SSH 认证未执行任何构建，结论保留在 `attempt_log.md`。

## 7. 复现方法（交给独立验证的最小步骤）

```bash
# 1) 有 Mac 访问条件时同步源码（本轮用等价的 SFTP 逐文件上传 + SHA-256 比对）
bash scripts/ios/sync_to_mac.sh

# 2) 工程可见性
xcodebuild -list -project ios/AiShouHu.xcodeproj

# 3) 原失败命令（预期 ** BUILD SUCCEEDED **）
xcodebuild -project ios/AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination "generic/platform=iOS" -derivedDataPath /tmp/aishouhu_dd \
  CODE_SIGNING_ALLOWED=NO build

# 4) Core 宿主测试（预期 Executed 21 tests, with 0 failures）
bash scripts/ios/run_core_tests_on_mac.sh

# 5) 模拟器 UI 自测（可选）：见 uitest_harness/run_A..E.sh
```

## 8. 索引与边界

- 本轮未改 `ios/` 下 Swift/plist/xcconfig/pbxproj/依赖与 `Package.resolved`；只改 `ios/README.md`
  与 `scripts/ios/*.sh` 的默认 Mac 地址与注释。仓库无根 CodeGraph（见 `artifacts/codegraph_mobile_index.md`），
  且本会话未挂载 `codegraph_explore` MCP，故无索引同步动作。
- 未改 Android/固件/网关/服务源码；未调用服务写入接口；未安装/卸载手机应用。
- 未在源码、文档、日志、截图中写入 Team/证书/口令/AES 密钥/MQTT 口令/CA 私钥；本报告只写“是否为空/是否存在”。
