# iOS 工程脚手架复检与 IOS-SCAFFOLD-D01 重建尝试（2026-12-02）

- 工作项：`dengbei14/ios/project-scaffold/v1`
- 负责角色：iOS 工程
- 本次调用记录时间：2026-12-02 09:17 ~ 09:30（Asia/Shanghai）
- 被测基线：Git HEAD `1a2060d`；`ios/` 与 `scripts/ios/` 最后变更提交 `dd669bb`（2026-11-29 17:13）
- 原始失败证据：`evidence/ios_scaffold_20261129/test_report.md`、`xcodebuild_build_full.log`、`evidence/ios_scaffold_failure_analysis_20261129/triage.md`
- 源码修复记录：`artifacts/ios_scaffold_fix.md`

## 1. 本次结论（先说结果）

| 项 | 本次实际状态 |
|---|---|
| `LegalDocumentView.swift` 的 Binding 投影修复 | **在位**：文件 SHA-256 `b7bb9dfd…9891`，与修复记录一致；仍为 `let binding = $loadFailed` |
| Windows 宿主静态结构校验 | **已执行并全部通过**：49/49（复跑 `verify_ios_scaffold.py`） |
| `xcodebuild -list`（Mac） | **NOT EXECUTED** |
| 原失败命令重建（Mac） | **NOT EXECUTED**，退出码/日志无新增 |
| `swift test`（Mac，AiShouHuCore） | **NOT EXECUTED**（历史 21/21 只作对照） |
| Mac 上 SPM 解析复核 | **NOT EXECUTED**（本地 `Package.resolved` 未变） |
| 运行时隐私同意/权限降级/三页签 | **NOT EXECUTED**（无构建产物） |

**因此本次不声明 `BUILD SUCCEEDED`、不声明 Core 测试当前通过、不声明任何运行时验收通过。** 阻断原因是外部条件缺失（Mac SSH 认证），不是实现侧已知失败。

## 2. 阻断原因（实测）

| 检查 | 命令 | 结果 |
|---|---|---|
| 本机地址 | `ipconfig` / `Get-NetIPAddress` | 本 Windows 开发机当前 WLAN 地址为 `192.168.0.103`（即 11-29 记录里 Mac 的地址） |
| 旧地址 | `ssh -o BatchMode=yes mac@192.168.0.103` | `Connection refused`（exit 255）；该地址已不指向 Mac |
| 局域网唯一候选 | ARP 邻居 + `ping` | `192.168.0.100` 有真实 ARP 条目 `c4-0f-08-9f-a5-f1`，ping 1~37 ms（同网段真实主机） |
| SSH 服务 | 直连 `192.168.0.100:22` 读 banner | `SSH-2.0-OpenSSH_9.9`（macOS 现役版本范围，主机身份未经登录确认） |
| SSH 认证 | `ssh -o BatchMode=yes mac@192.168.0.100 "sw_vers; xcodebuild -version"` | `Permission denied (publickey,password,keyboard-interactive)`，exit 255 |
| 凭据 | 环境变量与用户密钥目录 | `MAC_SSH_PASSWORD`/`MAC_SSH_KEY` 均未设置；`C:/Users/kason/.ssh` 仅有 `known_hosts`（另有两个与既有服务器相关的 pem/ppk，未用于 Mac，也未尝试猜测口令） |
| 本机替代 | `command -v swift swiftc xcodebuild` | 三者均不存在；`xcodebuild` 只能运行在 macOS，本机无法替代 |
| 项目脚本 | `bash scripts/ios/sync_to_mac.sh` | 按设计在认证处退出码 3，未向远端写入任何文件 |

注：本机存在 TUN/代理网卡（`198.18.0.1`、`172.28.96.1`），其 fake-IP 会接受任意 TCP 连接，因此全 `/24` 端口扫描结果不可信，本次未把扫描结果当作证据，只用 ARP+ping 确认的主机做探测。原始输出见 `checks.txt`。

## 3. 已完成的静态复核（Windows 宿主，不等于构建通过）

复跑 `evidence/ios_scaffold_20261129/verify_ios_scaffold.py`：**49 checks, 49 passed, 0 failed**（原始输出见 `checks.txt` 与 `verify_ios_scaffold_output.txt`）。

关键文件摘要与 11-29 报告逐项一致（说明本轮没有悄悄改动工程基线）：

| 文件 | SHA-256 |
|---|---|
| `ios/AiShouHu.xcodeproj/project.pbxproj` | `25375e75…86cc`（与 11-29 相同） |
| `ios/AiShouHu.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` | `e66f19c2…1fab4`（与 11-29 相同） |
| `ios/Packages/AiShouHuCore/Package.swift` | `fe325ddd…85aa2`（与 11-29 相同） |
| `ios/AiShouHu/Resources/Info.plist` | `b5ebaf68…6510`（与 11-29 相同） |
| `ios/AiShouHu/Features/Legal/LegalDocumentView.swift` | `b7bb9dfd…9891`（修复后版本） |
| `ios/Config/Base.xcconfig` | `1373441e…2801a` |

逐项核对结果：

1. **工程与 scheme 文件在位**：`project.pbxproj`、共享 scheme `AiShouHu.xcscheme`（BuildableReference 指向 App target）、`project.xcworkspace`、本地包引用 `Packages/AiShouHuCore`、远程包 `CocoaMQTT`（`kind = exactVersion; version = 2.4.2`）。App 源文件全部进入 Sources 阶段（脚本检查项）。
2. **部署目标**：`Base.xcconfig` 中 `IPHONEOS_DEPLOYMENT_TARGET = 14.0`、`SDKROOT = iphoneos`、`TARGETED_DEVICE_FAMILY = 1`、`SUPPORTS_MACCATALYST = NO`；pbxproj 未覆盖该值。
3. **身份注入**：`PRODUCT_BUNDLE_IDENTIFIER = com.jinyuni.aishouhu`、`MARKETING_VERSION = 1.9`、`CURRENT_PROJECT_VERSION = 10` 均在 xcconfig；`DEVELOPMENT_TEAM =` 为空占位，Team 由未提交的 `Config/Signing.local.xcconfig` 或 Xcode 账号注入；示例文件仅含 `XXXXXXXXXX` 占位，仓库内无真实 Team/证书/口令。
4. **Info.plist**（`plistlib` 解析）：含 `NSBluetoothAlwaysUsageDescription`、`NSCameraUsageDescription`；`UIBackgroundModes = [bluetooth-central, audio, fetch, processing]`；`BGTaskSchedulerPermittedIdentifiers = [$(PRODUCT_BUNDLE_IDENTIFIER).report.refresh, .report.processing]`；`NSAppTransportSecurity.NSAllowsArbitraryLoads = true`；未出现位置/健康/麦克风/通讯录用途键。
5. **entitlements**：空字典（无推送/critical alerts/位置/健康/App Groups）。
6. **SPM**：`Package.swift` 平台 `.iOS(.v14)`、`.macOS(.v11)`，`dependencies: []`（CocoaMQTT 只由 App target 引入）；`Package.resolved` 固定 CocoaMQTT `2.4.2`、Starscream `4.0.8`、MqttCocoaAsyncSocket `1.0.8`，无其他第三方。实际解析一致性只能在 Mac 上确认，本次未执行。
7. **Core 测试源码**：4 个测试文件、21 个 `func test`（与 11-29 的 21 个用例基线数量一致），**但本轮未编译执行**。
8. **隐私/权限/三页签（静态）**：`AppState.acceptPrivacyPolicy()` 先持久化同意再 `permissionCoordinator.start()`；`declinePrivacyPolicy()` 不请求权限；`PrivacyConsentView` 不同意时给可见提示后 `exit(0)`；`PermissionSnapshot` 有通知/蓝牙拒绝与关闭状态并渲染可见降级提示；`MainTabView` 为首页/设定/我的三页签；`HomeView` 未收到数据显示 `--`/`--`（不显示 0 ℃/0 %RH），空态可导航到 `SensorListView`。以上均为源码结构核对，**不是运行结果**。
9. **iOS 15+ 专有 API 扫描**：`NavigationStack`/`foregroundStyle`/`AsyncImage`/`.task`/`refreshable` 等在 App 与 Core 源码中无命中（避免与 iOS 14 部署目标冲突）。

## 4. 本次实际改动（都在本能力范围内）

1. `scripts/ios/sync_to_mac.sh`、`run_core_tests_on_mac.sh`、`build_install_on_mac.sh`
   - 默认 `MAC_HOST` 由 `192.168.0.103` 改为**本轮实测开放 SSH 的 `192.168.0.100`**，并加注释说明该地址为 DHCP、主机变化时用 `MAC_HOST` 覆盖、旧地址已被 Windows 开发机占用。
   - 只改默认值与注释，认证方式、远端目录、命令序列、`BatchMode` 语义均未变。
   - 自测：`bash -n` 三个脚本语法 OK；实跑 `sync_to_mac.sh` 仍在认证处退出 3，未写远端。
2. `ios/README.md` 第 7 节：把“本轮实际验证状态”中 Mac 地址与失败原文更新为 2026-12-02 实测事实（`.103` 变成本机、`.100` SSH 开放但认证被拒），明确主机身份未确认。
3. 新增本目录证据（`attempt_log.md`、`checks.txt`、`verify_ios_scaffold_output.txt`）并补入 `file_manifest.txt`。

**未改动**：`LegalDocumentView.swift`（修复已到位，本轮无需再改）、`Info.plist`、entitlements、`Base.xcconfig`、部署目标、SPM 依赖与 `Package.resolved`、pbxproj、法律文本、UI 结构；未改 Android、固件、网关、服务源码；未新增任何测试入口或调试后门。

## 5. 仍未执行的项目（缺条件，不判定通过）

在 Mac 上以原失败命令重建，是本工作项验收的核心，本次**未执行**：

```
xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination "generic/platform=iOS" -derivedDataPath /tmp/aishouhu_dd \
  CODE_SIGNING_ALLOWED=NO build
```

同样未执行：`xcodebuild -list`、`xcodebuild -resolvePackageDependencies` + `Package.resolved` 实际比对、`swift test`（AiShouHuCore，需记录本次实际用例数）、`plutil -lint`、`-showBuildSettings` 有效值、以及依赖产物的运行时用例（首次启动隐私同意/不同意退出、拒绝通知/蓝牙后的可见降级、三页签/主题/空态导航）。

原因统一为下表一项：

| 缺项 | 事实 | 影响 |
|---|---|---|
| Mac SSH 认证 | `mac@192.168.0.100`（ARP+ping 确认的同网段主机，`SSH-2.0-OpenSSH_9.9`）返回 `Permission denied (publickey,password,keyboard-interactive)`；环境无 `MAC_SSH_PASSWORD`/`MAC_SSH_KEY`，用户密钥目录无可用私钥 | 无法同步源码、无法执行任何 `xcodebuild`/`swift test`，重建结论为空 |

## 6. 需要操作者提供的条件

1. 可用的 Mac SSH 认证：在当前会话环境设置 `MAC_SSH_PASSWORD`（或提供可用的 `MAC_SSH_KEY` 路径），或在 Mac 侧为本次会话配置免密公钥；口令不进仓库、不进证据。
2. 确认 Mac 当前地址与账号（默认 `mac@192.168.0.100`）；若地址变化，用 `MAC_HOST` 覆盖即可，不需要改脚本。
3. 确认 Xcode 版本/SDK 未变（11-29 为 macOS 15.5 / Xcode 16.4 / iPhoneOS SDK 18.5）；若已升级，构建结论按新版本记录。

条件到位后无需再改代码，直接按第 7 节执行即可。

## 7. 条件到位后的复测步骤（iOS 实现自测，供后续独立验证复用）

1. `bash scripts/ios/sync_to_mac.sh`（远端身份 + SHA-256 校验 pbxproj/Package.resolved）。
2. `xcodebuild -list -project AiShouHu.xcodeproj`：确认 Targets `AiShouHu`、Schemes `AiShouHu`/`AiShouHuCore`、Debug/Release。
3. `xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug -destination "generic/platform=iOS" -derivedDataPath /tmp/aishouhu_dd CODE_SIGNING_ALLOWED=NO build`：记录**完整命令、退出码、`BUILD SUCCEEDED/FAILED` 与完整日志**；若出现新编译错误，按同命令修复后重跑，不以文档宣称通过。
4. `bash scripts/ios/run_core_tests_on_mac.sh`：记录本次 `Executed N tests, with 0 failures` 实际数字（11-29 的 21/21 只作对照）。
5. `xcodebuild -resolvePackageDependencies` 后读取 `Package.resolved`，与仓库版本（2.4.2 / 4.0.8 / 1.0.8）比对；解析变化需记录并按设计评审，不静默换库。
6. `plutil -lint` + `-showBuildSettings`（`IPHONEOS_DEPLOYMENT_TARGET=14.0`、Bundle ID/版本/构建号、`CODE_SIGN_ENTITLEMENTS`、`INFOPLIST_FILE`）。
7. 运行时用例需可安装产物（模拟器或真机签名）：首次启动隐私政策/服务条款、不同意退出、同意后才请求通知/蓝牙、拒绝后的可见降级与不反复弹窗、三页签/主题/空态导航、无数据显示 `--`。模拟器与真机结果分开记录；真机签名安装属后续构建工作项。

## 8. 边界与索引

- 未修改 Android/固件/网关/服务源码；未调用服务写入接口；未安装/卸载手机应用。
- 未在源码、文档、日志中写入 Team/证书/口令/AES 密钥/MQTT 口令/CA 私钥；本记录只写“是否存在”。
- CodeGraph：`ios/` 原生工程与 `scripts/ios/` 不在已建立的 CodeGraph 索引覆盖范围内（见 `artifacts/codegraph_mobile_index.md`），本次只改这些未索引路径下的脚本/说明文件，故无索引同步动作；未新建索引（无用户授权）。

## 9. 2026-12-02 10:00 第二轮（操作者回复“已准备好”后复核）

操作者回复“Mac 的 SSH 登录已确认 / 已准备好”，要求先编译并运行单元测试。按“条件到位后先复核再执行”的要求，重新实测访问条件，结果如下（原始命令与输出：`access_check_20261202b.txt`）：

| 检查 | 结果 |
|---|---|
| 主机在线/身份 | `192.168.0.100:22` = `SSH-2.0-OpenSSH_9.9`；同时 5900 返回 `RFB 003.889`、3283 开放（macOS 屏幕共享/远程管理），主机确为 Mac |
| SSH 认证 | `mac@192.168.0.100` 仍为 `Permission denied (publickey,password,keyboard-interactive)`，exit 255 |
| 会话凭据 | `MAC_SSH_PASSWORD` / `MAC_SSH_KEY` 仍为空；`$HOME/.ssh` 只有 known_hosts；`C:/Users/kason/.ssh/ssh_use.pem` 受口令保护（`ssh-keygen -y -P ""` 报 incorrect passphrase），BatchMode 下无法使用；Windows ssh-agent 服务 STOPPED；仓库内无新增凭据文件 |
| 项目脚本 | `bash scripts/ios/sync_to_mac.sh` 仍在认证处退出 3，未写远端 |
| 静态复核 | 复跑 `verify_ios_scaffold.py` = 49/49 通过；`LegalDocumentView.swift` 仍为 `b7bb9dfd…9891`（`let binding = $loadFailed`），工程基线摘要与 11-29 一致 |

**结论**：操作者的交互式登录可用，但自动化进程拿不到任何可用的认证材料，因此本轮仍未执行 `xcodebuild -list`、原失败命令重建、`swift test` 与 SPM 实际解析，不声明任何通过。

**解除条件（任选其一，口令/私钥不进仓库、不进证据）**：

1. 把 Mac 登录口令写入仓库外的文件（例如 `C:\Users\kason\.mac_ssh_pass`，仅本人可读），由本能力通过 paramiko（已装 2.8.1）读取并只用于本次连接；
2. 为本次会话注入 `MAC_SSH_PASSWORD`（或可用私钥路径 `MAC_SSH_KEY` + 其口令），保持 `mac@192.168.0.100`；
3. 在 Mac 侧把一次性公钥加入 `mac` 用户的 `authorized_keys`（由本能力生成密钥对，公钥交操作者粘贴），随后用该私钥登录。

条件到位后的执行顺序不变（见本文件第 7 节）：同步 → `xcodebuild -list` → 原失败命令 build（记录完整命令/退出码/`BUILD SUCCEEDED|FAILED` 与日志）→ `swift test`（记录本次用例数）→ `-resolvePackageDependencies` 后比对 `Package.resolved` → `plutil -lint` + `-showBuildSettings`。任何一步失败都按真实输出记录并在本能力内修复后重跑。


## 10. 2026-12-02 11:20 起：操作者提供 Mac 访问条件后的实际执行（取代第 9 节结论）

操作者提供了 `mac@192.168.0.100` 的本次登录口令并说明 iPhone 暂未连接。本轮据此完成：

1. 逐文件 SFTP 同步（5 个文件有差异，63 个 `ios/` 文件 SHA-256 与 11-29 一致；未在 Mac 改源码）；
2. `xcodebuild -list`：Targets `AiShouHu`、Schemes `AiShouHu`/`AiShouHuCore`；
3. 原失败命令重建：`BUILD SUCCEEDED`（退出码 0），并另做清空 DerivedData 的干净重建同样成功；
4. `swift test`：21 tests / 0 failures，含清空 `.build` 的干净重跑；
5. SPM 实际解析与 `Package.resolved` 一致（2.4.2 / 4.0.8 / 1.0.8）；
6. `plutil -lint`、`-showBuildSettings`、产物 Info.plist 与空 entitlements 核对；
7. 模拟器 UI 自测 5 个 XCUITest 用例（同意/拒绝通知/不同意退出/设备占位/法律文本）全部通过。

`IOS-SCAFFOLD-D01` 在本能力范围内关闭。完整命令、退出码、日志与截图索引见
`verification_report_20261202.md`；其余原始输出在本目录。真机安装、真机权限、签名与分发仍未执行。
