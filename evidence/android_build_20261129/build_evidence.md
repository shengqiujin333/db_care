# Android 构建证据（BUILD-008）

状态：构建证据；仅证明本机构建、包身份与宿主机检查。**不证明真实链路、真机安装或产品总验收。**
交付对象：`artifacts/android_build.md`（AB-004）
交付源码：Git `b56ead1bf90a5c81338c4f3cfe7c354af0bc00b0`；Android 产品源码仍为 `a12d12b570d541a9d348a1b6d6846275d871c7d4`（`git diff a12d12b..HEAD -- dengbei_care/app/src/main` 为空）
环境：Windows 11 amd64 / Gradle 8.4（wrapper）/ AGP 8.3.2 / Kotlin 1.9.0 / JDK 21.0.2 / `--offline`

输入核对：本轮指派上下文描述的是 iOS 工程基线，但当前执行能力的交付契约为 Android 候选构建，且操作者指令为“网络已恢复，重试当前 Android 构建”。本轮只执行 Android 构建/自检，**未修改 Android 源码，也未改动 iOS 工程**。

---

## 1. 构建

```text
$ cd D:\mypro\beiwo2\AIP\dengbei_care
$ ./gradlew clean :app:assembleDebug --offline
BUILD SUCCESSFUL in 14s
36 actionable tasks: 36 executed
```

原始输出：`build.log`。

| 项 | 值 |
|---|---|
| 路径 | `dengbei_care/app/build/outputs/apk/debug/app-debug.apk` |
| 大小 | 10,370,984 B |
| SHA-256 | `4390650919448b6a7ba4b5b546b69ecc582fc40fd06f87445a433499bdc9b689` |
| MD5 | `64fd6f74a66629ce7f1ff4280f9744c3` |
| 版本 | `versionCode 10` / `versionName 1.9` |
| SDK | `minSdk 26` / `targetSdk 34` / `compileSdk 34` |
| 启动 Activity | `com.jinyuni.dengbei_care.MainActivity` |

原始：`build_identity.txt`、`apk_badging.txt`。

### 1.1 构建异常与处置（如实记录）

| 事件 | 原始事实 | 处置 |
|---|---|---|
| 旧构建目录增量打包异常 | 未 clean 时 `:app:assembleDebug` 产出 14,332,356 B APK；ZIP 中央目录与本地条目间存在约 3.96 MB 未被任何中央目录条目引用的数据段（`classes12.dex` 与 `classes2.dex` 之间），压缩条目合计仅 10,173,319 B | 判定为旧构建目录残留污染的异常产物，**未交付**；执行 `clean` 重建覆盖 |
| debug 非逐字节可复现 | 两次 `clean assembleDebug`（同提交、同离线缓存）分别得到 10,370,964 B / `564009074d37df0e5e8a111c1367f5c75de0bb9effcf263858df2cd251f26c4f` 与 10,370,984 B / `4390650919448b6a7ba4b5b546b69ecc582fc40fd06f87445a433499bdc9b689` | 以第二次（最终）产物为 AB-004；测试/交付必须按 SHA-256 绑定，不假设字节可复现 |
| ZIP 结构复核 | 最终 APK：1130 条目，压缩条目合计 10,173,314 B，文件 10,370,984 B；无孤立数据段；中央目录结束偏移与文件末尾一致 | 通过 |

## 2. 签名核查

```text
$ apksigner verify --print-certs --verbose app-debug.apk
Verifies
Verified using v1 scheme (JAR signing): false
Verified using v2 scheme (APK Signature Scheme v2): true
Verified using v3 scheme (APK Signature Scheme v3): false
Number of signers: 1
Signer #1 certificate DN: C=US, O=Android, CN=Android Debug
Signer #1 certificate SHA-256: 773e4ef63f06b85b2a1d20fd65a8df6b8dfafce1a41fcb2adddfd513b08d9255
```

原始：`apksigner_verify.txt`。项目既有 debug keystore；无生产签名，不上架。

## 3. 宿主机回归

```text
$ ./gradlew :app:testDebugUnitTest --offline
BUILD SUCCESSFUL in 8s
```

测试结果集解析（`app/build/test-results/testDebugUnitTest/*.xml`）：

```text
suites 39 tests 300 failures 0 errors 0 skipped 0
```

原始：`unit_test.log`、`test_summary.txt`。

说明：该结果覆盖仓库现有全部宿主机用例（含测试侧 AA-006 增量用例）；**不代表真机行为**。用例运行不改变 APK 字节（运行后复核 SHA-256 与第 1 节一致）。

## 4. 包内容与“测试专用入口”核查

- 解包最终 APK 的 13 个 `classes*.dex`，检查字节串 `androidTest`、`Item001VerificationTest`、`Item002VerificationTest`、`Item003VerificationTest`：**均未命中**。
- `aapt dump badging`：包名/版本/SDK 见第 1 节，`application-label:'爱守护'`，权限集与既有 `AndroidManifest.xml` 一致（INTERNET、定位、蓝牙、通知、相机、震动、前台服务、网络状态等）；未出现测试专用权限或组件。
- 本候选不含 D1/D3、D2、D4/D6 的新实现（`dengbei_care/app/src/main` 与 `a12d12b` 无差异），因此不得把这三项缺陷写成已修复或已验证。

## 5. 设备侧只读核对（未安装）

```text
$ adb -s 12f046690506 shell pm path com.jinyuni.dengbei_care
package:/data/app/com.jinyuni.dengbei_care-wVMh10UTzK1iYAZwLAHi5w==/base.apk
$ adb -s 12f046690506 pull <base.apk> <本机临时文件>
1 file pulled ... 10370964 bytes
$ sha256sum <本机临时文件>
80232c50f5b132da8747d389fb11402e5110faaf0f740107da202ef8e7d3de4b
```

结论：设备当前安装的是 **AB-003 旧候选**（`80232c50…`），与 AB-004 字节不同。本能力未安装、未启动、未清除数据、未卸载任何应用。

## 6. 未执行项（不得写成通过）

| 项目 | 状态 | 原因/条件 |
|---|---|---|
| AB-004 真机安装/覆盖升级 | NOT EXECUTED | 职责边界：安装与独立验收由测试能力执行 |
| 启动、隐私同意、权限、BLE 扫描/连接/读取、守护、报警/停止、报告、上传 | NOT EXECUTED | 同上；需真机与测试链路条件 |
| 真实有效批次 / 全占位 / 多设备 / MTU / 9 台快照 | NOT EXECUTED | 外部设备条件（既有记录：网关 `devCount=0`） |
| 平台 `/upload_data` 写入/幂等/401/403/回读、API 31+ 权限分支 | NOT EXECUTED | 外部条件/后续阶段 |
| D1/D3、D2、D4/D6 缺陷修复 | NOT IMPLEMENTED IN THIS BUILD | 产品源码未改；属后续实现项，不在本候选范围 |
| `release` 变体 / 生产签名 / 上架 | NOT EXECUTED | 测试计划使用 debug；无生产 keystore；release 的 lint vital 离线依赖仍缺 |
| iOS 工程与本轮 iOS 交付 | OUT OF SCOPE | 当前能力契约仅 Android 构建；本轮未触碰 `ios/` |

## 7. 交接与限制

- 可交付对象是第 1 节 SHA-256 对应的 APK；测试能力安装前必须复核哈希，并在设备侧核对 `base.apk` SHA-256 与 `versionCode/versionName`。
- 旧候选 AB-003 的历史 `TEST_PASS` 只对其自身字节与已执行范围有效，不得外推到 AB-004。
- 构建输出目录可被后续 `clean` 覆盖；本证据目录保留身份与命令原文。
- 未使用 `android_test` 的安装/UI 动作；未修改权限、网络、系统或设备配置。
