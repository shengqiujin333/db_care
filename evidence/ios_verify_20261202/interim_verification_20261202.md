# iOS 工程基线复验 · 中间记录（等待 Mac 凭据）

> **本文件是等待凭据阶段的历史中间记录。** 2026-12-02 凭据到位后，测试侧已在 Mac 上独立完成
> `xcodebuild -list`、原失败命令重建、`swift test`、SPM 解析与模拟器运行时用例，结论见同目录
> `test_report.md`；本文件第 2、4 节中关于 “NOT EXECUTED” 的结论已被后者取代，保留仅作过程记录。

- 工作项：`dengbei14/ios/project-scaffold/v1`（IOS-SCAFFOLD-D01 复验）
- 负责角色：软件测试（独立验证）
- 记录时间：2026-12-02
- 当前源码身份：Git HEAD `1af3ce3`；本记录中 7 个关键文件 SHA-256 与 2026-12-02 Mac 构建记录
  （`evidence/ios_scaffold_recheck_20261202/final_source_hashes.log`）逐项一致，说明实现侧构建日志对应的
  源码就是当前仓库版本；但该日志由实现侧产生，**不能替代独立复跑**。

## 1. 本轮已独立执行（Windows 宿主，静态）

| 检查 | 命令/脚本 | 结果 |
|---|---|---|
| 工程结构静态校验（复用 2026-11-29 测试脚本） | `python evidence/ios_scaffold_20261129/verify_ios_scaffold.py` | 49/49 通过（`static_structure_check_output.txt`） |
| 配置/依赖/身份/清单独立校验 | `python evidence/ios_verify_20261202/static_config_check.py` | 42/42 通过（`static_config_check_output.txt`） |

已核对的实际内容（均从当前文件解析，不引用实现报告）：

- `Info.plist`：含 `NSBluetoothAlwaysUsageDescription`、`NSCameraUsageDescription`、
  `UIBackgroundModes` 四项（bluetooth-central/audio/fetch/processing）、2 个由
  `$(PRODUCT_BUNDLE_IDENTIFIER)` 推导的 BGTask 标识、`NSAllowsArbitraryLoads=true`；不含位置/健康/
  麦克风/通讯录/运动用途键；仅竖屏。
- `AiShouHu.entitlements`：空字典。
- `Package.swift`：`.iOS(.v14)` / `.macOS(.v11)`，`dependencies: []`。
- `Package.resolved`：仅 3 个 pin，CocoaMQTT 2.4.2、Starscream 4.0.8、MqttCocoaAsyncSocket 1.0.8，
  修订号与实现记录一致。
- `Base.xcconfig`：`IPHONEOS_DEPLOYMENT_TARGET=14.0`、`PRODUCT_BUNDLE_IDENTIFIER=com.jinyuni.aishouhu`、
  `MARKETING_VERSION=1.9`、`CURRENT_PROJECT_VERSION=10`、`SWIFT_VERSION=5.0`、`DEVELOPMENT_TEAM` 为空；
  Info.plist/entitlements 路径经 xcconfig 注入；`Signing.example.xcconfig` 仅占位。
- `LegalDocumentView.swift`：D01 修复在位（`let binding = $loadFailed`），旧误用形式不存在，
  Coordinator 持有 `Binding<Bool>`。
- `project.pbxproj`：objectVersion 56，单 app target `AiShouHu`，本地包 `Packages/AiShouHuCore` +
  远程 `CocoaMQTT` 依赖，baseConfiguration 为 `Base.xcconfig`；共享 scheme `AiShouHu` 存在。
- 源码行为（静态阅读）：隐私同意先落库再启动权限；不同意不请求权限并退出；通知仅在
  `.notDetermined` 时请求；蓝牙状态被读取并以提示条显示；三页签 首页/设定/我的；首页空态可进入
  传感器列表，未收到读数显示 `--`（不伪造 0℃/0%RH）。
- Git 范围：`b56ead1`、`dd669bb`、`1af3ce3` 三个相关提交只触及 `ios/`、`scripts/ios/`、`artifacts/`、
  `evidence/`、`file_manifest.txt`、`.gitignore`，未改 Android/固件/网关/服务源码。
- `ios/` 全部 65 个文件均有 `file_manifest.txt` 条目且磁盘存在。
- 敏感信息：`ios/` 内未发现口令/私钥/AES 密钥/真实 Team 模式；本项证据与 iOS 文档中无凭据值。
  （全仓库更大范围扫描在其他 Android 历史文档中发现既有 MQTT 凭据字面量，不属本工作项新增，
  未在本项复制或修改。）

## 2. 尚未执行的必需实测（被外部条件阻断）

| 验收项 | 状态 | 原因 |
|---|---|---|
| Mac `xcodebuild -list` 列出 app/core scheme | NOT EXECUTED | 本会话无可用 Mac SSH 认证 |
| 原失败命令重建 App target（记录退出码/完整日志） | NOT EXECUTED | 同上 |
| `AiShouHuCore` `swift test` 实际用例数 | NOT EXECUTED | 同上 |
| SPM 实际解析与 `Package.resolved` 比对 | NOT EXECUTED | 同上 |
| 首次启动隐私/权限/三页签/空态/无伪造读数的运行时观察 | NOT EXECUTED | 依赖 Mac 构建与模拟器/真机 |

访问条件实测（2026-12-02 本轮）：

- `192.168.0.100:22` OPEN，banner `SSH-2.0-OpenSSH_9.9`；5900（屏幕共享）OPEN。
- `MAC_SSH_PASSWORD` / `MAC_SSH_KEY` / `MAC_HOST` / `MAC_USER` 环境变量为空。
- `ssh -o BatchMode=yes mac@192.168.0.100` → `Permission denied (publickey,password,keyboard-interactive)`。
- Windows OpenSSH agent 未运行；`C:/Users/kason/.ssh/ssh_use.pem` 存在但受口令保护，本轮无口令。
- Windows 宿主无 `swift`/`swiftc`/`xcodebuild`，不能本机替代。

## 3. 实现侧 2026-12-02 证据的核验结论（仅作参考）

`evidence/ios_scaffold_recheck_20261202/` 中的原始日志显示：`xcodebuild -list` 退出码 0 且列出
`AiShouHu`/`AiShouHuCore`；原失败命令与清空 DerivedData 重建均 `BUILD SUCCEEDED`（退出码 0）；
`swift test` 21/0；SPM 解析为 2.4.2/4.0.8/1.0.8；并有模拟器 XCUITest 的隐私/权限/三页签/占位证据。
这些日志与当前源码哈希一致、内部自洽，但由实现能力产生；按本能力规则，**不作为本次 TEST_PASS 的独立证据**。

## 4. 下一步

需要操作者提供可用的 Mac 登录条件（口令，或已解锁的私钥/ssh-agent），随后在同一 Mac 上执行：

1. `xcodebuild -list -project ios/AiShouHu.xcodeproj`；
2. 原失败命令
   `xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug -destination "generic/platform=iOS" -derivedDataPath /tmp/aishouhu_dd CODE_SIGNING_ALLOWED=NO build`；
3. `cd ios/Packages/AiShouHuCore && swift test`；
4. 运行时可观察项（模拟器；真机非本项必需）。

在完成上述实测前，本工作项不判定为通过。
