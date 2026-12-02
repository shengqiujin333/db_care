# iOS 工程基线独立复验报告（IOS-SCAFFOLD-D01 复验）

- 工作项：`dengbei14/ios/project-scaffold/v1`
- 被测对象：`artifacts/ios_implementation.md` 所述 iOS 工程（Git HEAD `1af3ce3`）
- 负责角色：软件测试（独立验证）
- 执行时间：2026-12-02 12:51–13:11（Asia/Shanghai）
- 结论：**TEST_PASS**（本工作项与本次版本的已测范围内）
- 结果判据：iOS 工程在 Mac 上完成源码同步、`xcodebuild -list`、原失败命令重建、`swift test`、SPM 实际解析、plist/构建设置核对，并在 iOS 模拟器上独立执行 5 个运行时用例，全部通过；未发现需交回实现的缺陷。

> 与历史记录的关系：`interim_verification_20261202.md` 记录的是“等待 Mac 凭据”阶段，其中 NOT EXECUTED 结论已被本报告取代。
> 本次所有结论来自测试侧在 Mac 上的实际执行，不采用实现侧 `evidence/ios_scaffold_recheck_20261202/` 的日志作为通过依据（仅用于确认源码身份）。

## 1. 环境与被测源身份

| 项 | 实测值 |
|---|---|
| Mac 主机 | `MacdeMacBook-Pro.local`，macOS 15.5（24F74），x86_64 |
| Xcode | 16.4（16F6），`/Applications/Xcode.app/Contents/Developer` |
| Swift | Apple Swift 6.1.2（swiftlang-6.1.2.1.2 clang-1700.0.13.5） |
| iPhoneOS SDK | 18.5（22F76） |
| 模拟器 | iPhone 16 Pro，iOS 18.6（22G86），UDID `99E3934E-56AC-4B55-B468-EAD0E9ED2DA7` |
| 源码同步目录 | Mac `/tmp/aishouhu_tester_20261202` |
| 源同步一致性 | `ios/` 65 个文件 + `scripts/ios/` 3 个文件，**68/68 逐文件 SHA-256 与 Windows 工作树一致**（`mac_source_sync_check.py`） |
| 关键文件哈希 | `LegalDocumentView.swift` `b7bb9dfd…9891`（D01 修复在位）、`project.pbxproj` `25375e75…86cc`、`Info.plist` `b5ebaf68…6510`、`Package.swift` `fe325ddd…85aa2`、`Package.resolved` `e66f19c2…1fab4`、`Base.xcconfig` `1373441e…2801a`、`AiShouHu.entitlements` `b5ffd45f…bdbee` |

## 2. 验收项逐条结论

| # | 验收项 | 结果 | 实际执行与证据 |
|---|---|---|---|
| 1 | 复核 `ios/AiShouHu.xcodeproj`、`ios/AiShouHu/`、`ios/Packages/AiShouHuCore`、`ios/Config`、`scripts/ios` 与设计一致；`xcodebuild -list` 仍列出 app/core scheme | PASS | `xcodebuild -list` 退出码 0：Targets `AiShouHu`；Schemes `AiShouHu`、`AiShouHuCore`；Configurations Debug/Release。静态结构 49/49、配置 42/42（见第 4 节） |
| 2 | Mac 上以原失败命令重建 App target，记录完整命令、退出码、日志；暴露新错误则修复重跑 | PASS | 原命令（清空 `/tmp/aishouhu_dd` 后执行）退出码 **0**，`** BUILD SUCCEEDED **`；完整日志 `logs/mac_xcodebuild_app_debug.log`（174,643 字节） |
| 3 | AiShouHuCore `swift test` 通过并记录实际用例数；Package.swift 平台 iOS 14/macOS 11，除 CocoaMQTT 外无第三方依赖 | PASS | `swift test` 退出码 0：**21 tests / 0 failures**（`logs/mac_swift_test.log`）。`Package.swift` 为 `.iOS(.v14)`/`.macOS(.v11)`、`dependencies: []`（CocoaMQTT 仅由 App target 引入） |
| 4 | CocoaMQTT 2.4.2 + Starscream 4.0.8 + MqttCocoaAsyncSocket 1.0.8 的 SPM 解析与 `Package.resolved` 一致 | PASS | `xcodebuild -resolvePackageDependencies` 退出码 0，解析为 2.4.2 / 4.0.8 / 1.0.8；解析后 `Package.resolved` 哈希仍为 `e66f19c2…1fab4`（未被改写）， DerivedData `workspace-state.json` 修订号一致（`logs/mac_spm_resolve.log`） |
| 5 | Info.plist 键位、entitlements 为空、部署目标 14.0 | PASS | `plutil -lint` 两项 OK；`-showBuildSettings`：`IPHONEOS_DEPLOYMENT_TARGET=14.0`、Bundle ID `com.jinyuni.aishouhu`、`MARKETING_VERSION=1.9`、`CURRENT_PROJECT_VERSION=10`、`INFOPLIST_FILE`/`CODE_SIGN_ENTITLEMENTS` 经 xcconfig 注入、`DEVELOPMENT_TEAM` 未设置。构建产物 Info.plist 实测见 `logs/mac_built_app_info_plist.txt` |
| 6 | 首次启动隐私/条款、不同意退出、同意后才请求通知/蓝牙；拒绝后可见降级且不反复弹窗；三页签/主题/空态导航可达；未收到数据不显示伪造读数 | PASS（模拟器范围） | 独立 XCUITest 5/5 通过（第 3 节）；截图已人工核对（`screenshots/`） |
| 7 | 未修改 Android/固件/网关/服务源码；`file_manifest.txt` 与实际一致；未把工程存在/模拟器/11-29 历史写成当前通过 | PASS | `git status` 仅 `file_manifest.txt` 与本证据目录；本报告只陈述本次实测。清单一致性见第 5 节 |
| 8 | 源码无 Team/证书/口令；AES/MQTT 口令/CA 私钥不进入文档、日志、证据 | PASS | `DEVELOPMENT_TEAM` 为空；`Signing.example.xcconfig` 仅 `XXXXXXXXXX` 占位；证据目录检索无口令/私钥/`sshpass` 片段；连接口令仅通过环境变量传入，未落盘 |

## 3. 运行时验证（iOS 18.6 模拟器，独立测试工程）

使用测试侧自建的独立 UI 测试工程 `uitest_harness_tester/`（不进入产品工程；产品 `xcodebuild -list` 仍只有 `AiShouHu` 一个 target）。
每个用例前均 `simctl uninstall` + `simctl install` 当前构建，保证首次启动状态；D 用例额外写入测试夹具偏好。

| 用例 | 关键断言 | 结果 |
|---|---|---|
| A `testA_FirstLaunchConsentThenShell` | 首次启动出现同意页与两个法律入口；**同意前无任何系统弹窗**；点“同意并继续”后出现通知权限弹窗并点“允许”；进入三页签；空态显示“还没有传感器”；首页无任何 `℃`/`%RH` 读数；设定/我的页可达；空态“去添加”可进入传感器列表 | PASS |
| B `testB_DeniedNotificationDegradesAndDoesNotRepeat` | 同意后通知弹窗点“不允许”；首页出现“通知权限未授予…”；模拟器蓝牙不可用显示“蓝牙已关闭…”；终止并重启后直接进入主界面、**6 秒内无重复系统弹窗**、降级提示仍在 | PASS |
| C `testC_DeclineExitsWithoutRequestingPermissions` | 首次启动点“不同意”，出现红色提示；无任何系统权限弹窗；进程退出（`wait(for:.notRunning)`） | PASS |
| D `testD_SeededDeviceShowsPlaceholderDashes` | 夹具设备“测试传感器”卡片显示 `--` `℃` / `--` `%RH`；无“0℃”“0 %RH”；显示“尚未收到读数…” | PASS |
| E `testE_LegalDocumentsOpen` | 同意页可打开《隐私政策》《服务条款》；导航标题正确；未落入“无法打开…”失败态；WebView 渲染，隐私政策正文“我们如何收集和使用您的个人信息”可见 | PASS |

结果汇总：`TOTAL_FAILED_TESTS=0`（`logs/mac_uitest_run.log`）；各用例原始日志 `logs/mac_uitest_test*.log`；12 张截图见 `screenshots/`（已逐张目视核对：同意页、首页三页签与空态、设定、我的、传感器列表、拒绝降级与重启、不同意提示、设备卡片 `--`、隐私政策、服务条款）。
系统弹窗处理有原始记录：A 用例日志在点同意后出现 Alert 并 Tap “允许”；B 用例出现 Alert 并 Tap “不允许”，重启后 6 秒内无 Alert。

模拟器能力边界（不影响本工作项判据，如实记录）：模拟器无蓝牙硬件，CoreBluetooth 状态为 unsupported，因此实测到的是“蓝牙已关闭”降级分支，**未执行真机蓝牙授权弹窗与真实 BLE 读取**；本工作项 `device_dependency` 明确为“无（工程与宿主测试），不需要 iPhone”，操作者也说明 iPhone 暂未连接。通知权限弹窗为真实系统弹窗。

## 4. 静态与构建配置核对

- 独立静态结构校验：复用 `evidence/ios_scaffold_20261129/verify_ios_scaffold.py`，**49/49 通过**（`static_structure_check_output.txt`）。
- 独立配置/依赖/身份校验：`static_config_check.py`，本报告生成时复跑 **42/42 通过**（`static_config_check_output.txt`），覆盖：
  - Info.plist 含 `NSBluetoothAlwaysUsageDescription`、`NSCameraUsageDescription`、`UIBackgroundModes` 四项、2 个由 Bundle ID 推导的 `BGTaskSchedulerPermittedIdentifiers`、`NSAppTransportSecurity.NSAllowsArbitraryLoads=true`；不含位置/健康/麦克风/通讯录/运动键；仅竖屏；
  - entitlements 为空字典；
  - `Package.swift` iOS 14/macOS 11、无外部依赖；
  - `Package.resolved` 仅 3 个 pin 且版本/修订号符合验收；
  - `Base.xcconfig` 部署目标/Bundle ID/版本/构建号/Swift 版本/Team 空/路径注入；
  - `LegalDocumentView.swift` 为 `let binding = $loadFailed`，旧错误形式不存在，Coordinator 持有 `Binding<Bool>`；
  - pbxproj 单一 App target、本地 Core 包、远程 CocoaMQTT 2.4.2（exactVersion）、共享 scheme。
- 构建产物 Info.plist 实测：`MinimumOSVersion=14.0`、`CFBundleIdentifier=com.jinyuni.aishouhu`、`CFBundleShortVersionString=1.9`、`CFBundleVersion=10`、四种后台模式、BGTask 标识已展开为 `com.jinyuni.aishouhu.report.refresh|processing`、ATS 允许任意加载、仅蓝牙/相机用途描述；无位置/健康/麦克风/通讯录键。
- 构建以 `CODE_SIGNING_ALLOWED=NO` 执行；`-showBuildSettings` 中工程默认值为 YES，但命令行覆盖生效，产物未签名；`DEVELOPMENT_TEAM` 保持为空，未产生真实 Team/证书信息。

## 5. 范围、负面核对与清单

- `git status --short`：仅 `M file_manifest.txt` 与新增 `evidence/ios_verify_20261202/`；**未修改** Android、固件、网关、服务源码，也未修改产品 iOS 源码（本能力只写测试/证据）。
- 测试工具仅位于 `evidence/ios_verify_20261202/` 与 Mac `/tmp`，未进入产品 target/产物；`xcodebuild -list` 证明产品工程仍为单 target `AiShouHu`。
- `file_manifest.txt`：已为本次新增的证据文件（报告、日志、截图、测试脚本/工程）补登，并复核磁盘存在；`ios/` 65 个文件全部有条目。检查方式：`static_config_check.py` 的清单覆盖检查 + 本报告提交前的逐项复核。
- 敏感信息：报告、日志、脚本、截图中不含登录口令、AES 密钥、MQTT 口令、CA 私钥、真实 Team/证书；Mac 登录口令只经环境变量传入，未写入仓库或证据。

## 6. 复现命令（Mac）

```bash
# 源码同步后进入工程目录
cd /tmp/aishouhu_tester_20261202/ios

# 1) scheme 列表
xcodebuild -list -project AiShouHu.xcodeproj

# 2) 原失败命令重建（本次退出码 0，BUILD SUCCEEDED）
xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination "generic/platform=iOS" -derivedDataPath /tmp/aishouhu_dd \
  CODE_SIGNING_ALLOWED=NO build

# 3) Core 宿主测试（本次 21 tests / 0 failures）
cd Packages/AiShouHuCore && swift test

# 4) SPM 解析与 plist/构建设置
cd /tmp/aishouhu_tester_20261202/ios
xcodebuild -resolvePackageDependencies -project AiShouHu.xcodeproj -scheme AiShouHu
plutil -lint AiShouHu/Resources/Info.plist AiShouHu/Resources/AiShouHu.entitlements
xcodebuild -showBuildSettings -project AiShouHu.xcodeproj -scheme AiShouHu \
  -configuration Debug -destination "generic/platform=iOS"

# 5) 模拟器运行时（独立测试工程）
bash /tmp/tester_uitest_harness/run_tester_uitests.sh
```

## 7. 证据索引

| 文件 | 内容 |
|---|---|
| `logs/mac_xcodebuild_app_debug.log` | 原失败命令完整构建日志（BUILD SUCCEEDED） |
| `logs/mac_swift_test.log` | AiShouHuCore `swift test`（21/0） |
| `logs/mac_spm_resolve.log` | SPM 解析结果与版本 |
| `logs/mac_show_build_settings.log` | `-showBuildSettings` 原始输出 |
| `logs/mac_built_app_info_plist.txt` | 构建产物 Info.plist |
| `logs/mac_simulator_build.log` | 模拟器 Debug 构建日志 |
| `logs/mac_uitest_run.log` | 5 个 UI 用例执行汇总（TOTAL_FAILED_TESTS=0） |
| `logs/mac_uitest_test*.log` | 各 UI 用例原始执行日志（含系统弹窗点击记录） |
| `screenshots/*.png` | 12 张运行时截图 |
| `uitest_harness_tester/` | 测试侧独立 UI 测试工程与运行脚本（不含产品代码） |
| `static_config_check.py` / `static_config_check_output.txt` | 独立配置校验脚本与 42/42 输出 |
| `static_structure_check_output.txt` | 结构校验 49/49 输出 |
| `mac_source_sync_check.py` | 本地与 Mac 源文件逐字节哈希比对脚本 |
| `interim_verification_20261202.md` | 等待凭据阶段的历史中间记录（结论已被本报告取代） |

## 8. 未执行项（如实记录，不属于本工作项失败）

- 真机 iPhone 安装、真机蓝牙授权弹窗与真实 BLE 读取：本工作项不需要 iPhone，操作者说明暂未连接；本次只覆盖工程构建、宿主测试与模拟器可观察行为。
- 正式签名/分发/Team 注入：不属本脚手架工作项；本次以 `CODE_SIGNING_ALLOWED=NO` 验证编译基线。
- BLE/MQTT/报警/报告等功能增量：按任务明确不在本项范围，未验证、未实现。
