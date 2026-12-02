# iOS 本地域与持久化（`dengbei14/ios/local-data/v1`）验证状态

日期：2026-12-02
负责角色：iOS 工程
范围：`ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Storage*`、`Upload/UploadOutbox.swift`、
`Domain/AlarmDomain.swift`（基线窗口）、`ios/AiShouHu/Platform/Storage/LocalDataStore.swift` 与
`AppState`/`HomeView`/`SensorListView`/`SettingsView`/`PreferencesStore` 的接线。

本记录只描述**实际执行过**的检查；未执行的项目单独列出。

## 1. Mac 实测（macOS 15.5 / Xcode 16.4 / iPhoneOS SDK 18.5 / Swift 6.1.2）

源码经 SFTP 同步到远端临时目录后，先逐文件 SHA-256 比对：43 个 Swift/Package.swift 文件与
`project.pbxproj` 与工作区一致（0 差异）。命令与原始输出见 `mac/` 下同名 `.log`。

| 检查 | 命令 | 结果 |
|---|---|---|
| `xcodebuild -list` | `xcodebuild -list -project AiShouHu.xcodeproj` | 退出 0；Targets `AiShouHu`；SPM 解析 CocoaMQTT 2.4.2 / Starscream 4.0.8 / MqttCocoaAsyncSocket 1.0.8 / AiShouHuCore(local) |
| 宿主测试 | `cd ios/Packages/AiShouHuCore && swift test` | 退出 0；`Executed 77 tests, with 0 failures`（21 基线 + 56 本次） |
| 宿主测试（干净） | `swift package clean && swift test` | 退出 0；`Executed 77 tests, with 0 failures` |
| App 构建 | `xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug -destination "generic/platform=iOS" -derivedDataPath /tmp/aishouhu_localdata_dd CODE_SIGNING_ALLOWED=NO build` | 退出 0；`** BUILD SUCCEEDED **`；0 error，1 条 AppIntents 元数据警告 |
| App 干净重建 | 删除 DerivedData 后同一命令 | 退出 0；`** BUILD SUCCEEDED **`；106 次 `SwiftCompile`；0 error |
| 产物身份（只读） | `plutil -p` / `codesign -dv` / `nm` / `strings` | Bundle ID `com.jinyuni.aishouhu`、1.9(10)、`MinimumOSVersion=14.0`；未签名（`CODE_SIGNING_ALLOWED=NO`，本轮不做签名）；Debug 构建的代码在 `AiShouHu.debug.dylib`：`LocalDataStore` 230、`SQLiteStore` 694、`DeviceBook` 146 条符号；`macid_name_map`、`bwtemperature_database1.sqlite` 字面量各 1 条 |

**一次实测缺陷（已修复）**：Mac 首跑 `swift test` 为 77/1 —— `GuardCountdownTests` 里
`parse("2026/12/02 22:00:00")` 断言“应拒绝”在 macOS 上失败：Foundation 的 `DateFormatter`
会宽容接受分隔符差异（Linux 的 ICU 拒绝）。这不是产品功能缺陷，但说明 `finish_guard_time`
解析在 macOS 上比 Android `SimpleDateFormat` 宽松。已把解析改为“固定 19 字符形状校验 +
规范化输出必须等于输入”，并补两条断言（不存在的日期、24 点不得被进位接受）。修复后
Mac 与 Linux 两边均 77/0；App 随后干净重建仍 `BUILD SUCCEEDED`。
首跑完整日志已被修复后重跑覆盖，原样失败行与根因说明保留在
`mac/swift_test_mac_first_run_failure_excerpt.log`。

## 2. 本机静态检查（Windows，无 Swift/Xcode）

| 检查 | 命令 | 结果 |
|---|---|---|
| Swift 语法树 | `python evidence/ios_local_data_20261202/check_swift_syntax.py .` | 22 个文件无 ERROR/MISSING；无 BOM/CRLF；56 个新增测试方法 |
| Xcode 工程/清单 | `python evidence/ios_local_data_20261202/check_project_and_manifest.py .` | 94 对括号；83 个对象 ID 唯一且引用完整；`LocalDataStore.swift` 四阶段登记齐全；Info.plist/entitlements/xcconfig 关键键未变；manifest 路径存在 |
| 清单行格式 | `python evidence/ios_local_data_20261202/check_manifest_lines.py .` | 3576 行，格式错误 0，缺失路径 0 |
| Linux 容器交叉复核 | `bash evidence/ios_local_data_20261202/run_core_tests_in_linux_container.sh` | Swift 5.10.1 + 系统 SQLite3：77/0；25 个 Swift 文件与仓库逐字节一致 |

## 3. 未执行（缺条件，不声明通过）

| 项目 | 状态 | 原因 |
|---|---|---|
| 真机安装/启动/重启/覆盖安装持久化（`IOS-RSTR-01`、`IOS-DEV-01` 真机部分） | NOT EXECUTED | iPhone 未连接；无签名身份（本轮 `CODE_SIGNING_ALLOWED=NO`） |
| 模拟器 UI 走动（新增/删除设备、守护倒计时显示） | NOT EXECUTED | 本轮只做宿主测试与 App 编译；模拟器操作属后续测试窗口 |
| 签名 / Archive / IPA / 分发 | NOT EXECUTED | 未提供 Team/证书/描述文件；属 `build-install/v1` 与发布能力范围 |
| 后台/锁屏行为 | NOT EXECUTED | 需真机与环境 |

## 4. 复现方式

```bash
# 一次性：把本机源码同步到 Mac 并执行全部检查（凭据只从环境变量读取）
MAC_SSH_PASSWORD=... python evidence/ios_local_data_20261202/run_mac_build_and_tests.py

# 或按既有脚本分开执行
bash scripts/ios/sync_to_mac.sh && bash scripts/ios/run_core_tests_on_mac.sh
```

预期：`Executed 77 tests, with 0 failures`；`** BUILD SUCCEEDED **`（Debug、`generic/platform=iOS`、
不签名）。任一失败按原始错误记录，不能只改文档宣称通过。

## 5. 边界

- App 构建为 Debug、未签名、未安装；`BUILD SUCCEEDED` 不等于真机功能通过，也不等于签名分发可用。
- 测试只覆盖本地域与持久化逻辑；读数写入/报警/上传/MQTT 由后续增量接入，本增量不产生任何读数。
- 沙箱实际路径与 `UserDefaults` 持久化的真机行为仍需真机重启/覆盖安装验证（本项未执行）。
- 未改动 Android/固件/网关/服务源码；未导入 Android 数据库；未写入任何占位读数。
