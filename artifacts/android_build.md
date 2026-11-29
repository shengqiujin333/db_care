# Android 构建产物（AB-004）

状态：候选构建（`CANDIDATE_READY`）；**仅供安装与独立测试**，不代表真实 BLE/平台链路或产品总验收通过。
责任角色：Android 工程
产物类型：Android 安装包（APK，debug 变体）
交付源码：Git `b56ead1bf90a5c81338c4f3cfe7c354af0bc00b0`；Android 产品源码仍为 `a12d12b570d541a9d348a1b6d6846275d871c7d4`（`git diff a12d12b..HEAD -- dengbei_care/app/src/main` 为空，本轮未改产品代码；`dengbei_care` 下自该提交起的差异只有测试侧用例与用户说明书）。

---

## 1. 候选身份（本次声明的交付对象）

| 项 | 值 |
|---|---|
| 包名 | `com.jinyuni.dengbei_care`（应用名“爱守护”） |
| 版本 | `versionCode 10` / `versionName 1.9` |
| 变体 | `debug`（可调试；支持测试 `run-as` 数据导出） |
| SDK | `minSdk 26` / `targetSdk 34` / `compileSdk 34` |
| 构建命令 | `cd D:\mypro\beiwo2\AIP\dengbei_care && ./gradlew clean :app:assembleDebug --offline` |
| 构建工具 | Gradle 8.4（wrapper）/ AGP 8.3.2 / Kotlin 1.9.0 / JDK 21.0.2（Windows amd64） |
| 产物路径 | `dengbei_care/app/build/outputs/apk/debug/app-debug.apk` |
| 大小 | 10,370,984 B |
| SHA-256 | `4390650919448b6a7ba4b5b546b69ecc582fc40fd06f87445a433499bdc9b689` |
| MD5 | `64fd6f74a66629ce7f1ff4280f9744c3` |
| 签名 | APK Signature Scheme v2 验证通过；`C=US, O=Android, CN=Android Debug`，证书 SHA-256 `773e4ef63f06b85b2a1d20fd65a8df6b8dfafce1a41fcb2adddfd513b08d9255`（项目既有 debug keystore） |
| 构建证据 | `evidence/android_build_20261129/build_evidence.md` |

**安装/验收必须以本表 SHA-256 为准**：构建输出可能被后续 Gradle 任务或 clean 覆盖；安装前重新计算 `app-debug.apk` 的 SHA-256，不一致即不是 AB-004。

## 2. 候选范围（明确）

包含本仓库当前 `debug` 变体的全部既有 Android 功能（与 AB-003 的产品源码相同）：
- 既有 AA-005 七项、D-AA005-1、D-01…D-04a、AA-006 N-1/N-2/N-3 修复；
- 既有 BLE 扫描/连接/读取终态、参数与阈值、守护、报警/停止、报告、入库与云端上传代码路径。

不包含 / 未验证（不得写成通过）：
- **产品源码未新增修改**：`artifacts/android_tasks.yaml` 中 D1/D3（取消报警）、D2（同值重复报警）、D4/D6（诊断）三项实现**不在本候选**，本候选不宣称这些缺陷已修复；
- 真实有效批次 `DATA_OK`、全占位 `GATEWAY_NO_DATA`、真实多设备/MTU 边界、9 台快照：受网关 `devCount=0` 等外部条件限制；
- 平台 `/upload_data` 写入/幂等/401/403/回读、API 31+ 权限分支、真实升温/超温/光强/功耗：外部条件/后续阶段；
- 真实绑定数据下的传感器列表与报告刷新、注册/登录、真实告警下发：外部数据；
- `release` 变体未产出；生产签名/上架未做（无生产 keystore）；
- 真机安装、启动与业务复测：由独立测试能力执行，本能力未安装、未操作 App。

## 3. 构建与自检（本能力实际执行）

| 检查 | 命令 | 结果 |
|---|---|---|
| 干净构建 | `./gradlew clean :app:assembleDebug --offline` | `BUILD SUCCESSFUL`（36 tasks executed，14 s） |
| 宿主机全量 | `./gradlew :app:testDebugUnitTest --offline` | `BUILD SUCCESSFUL`；**39 套件 / 300 项 / 0 失败 / 0 错误 / 0 跳过** |
| 包身份 | `aapt dump badging` | `com.jinyuni.dengbei_care`，`versionCode 10 / versionName 1.9`，`sdkVersion 26 / targetSdk 34`，`application-label:'爱守护'` |
| 签名 | `apksigner verify --print-certs --verbose` | `Verifies`；v2=true；单签名者 `Android Debug`（证书 SHA-256 同上） |
| 测试专用内容排除 | 解包全部 13 个 `classes*.dex` 检查 `androidTest` 标记与 `Item001/002/003VerificationTest` 类名 | **未命中**；测试源码只在 `test`/`androidTest` 源集，未进入候选 APK |
| ZIP 结构 | 解析 EOCD/中央目录与本地头顺序 | 无未被中央目录引用的孤立数据段；条目 1130，压缩数据合计 10,173,314 B，与文件大小差额仅为本地头/中央目录/签名块 |
| 编译告警 | 构建日志 | 仅 3 条 JDK 21 对 `source/target 8` 的既有过时选项警告及 2 条既有过时 API 备注；无新增错误 |

原始证据：`evidence/android_build_20261129/`（`build.log`、`unit_test.log`、`test_summary.txt`、`build_identity.txt`、`apk_badging.txt`、`apksigner_verify.txt`、`build_evidence.md`）。

### 3.1 构建过程事实（必须随候选一起阅读）

1. **先丢弃了一次增量构建产物**：在未 clean 的旧构建目录上执行 `:app:assembleDebug` 得到 14,332,356 B 的 APK，其 ZIP 中央目录与本地条目之间存在约 3.96 MB 未被引用的孤立数据段（`classes12.dex` 与 `classes2.dex` 之间），属旧构建目录残留造成的异常打包结果。该文件**未作为候选**，已用 `clean` 重建覆盖。
2. **debug 构建非逐字节可复现**：两次 `clean assembleDebug`（相同提交、相同离线依赖缓存）分别得到 10,370,964 B / SHA-256 `564009074d37df0e5e8a111c1367f5c75de0bb9effcf263858df2cd251f26c4f` 与 10,370,984 B / SHA-256 `4390650919448b6a7ba4b5b546b69ecc582fc40fd06f87445a433499bdc9b689`。交付对象是后者；可复现性限于“同一提交 + 固定命令可重建功能等价 debug 包”，不承诺字节一致。
3. 本构建使用 `--offline`，不依赖外网；本轮未重试 `assembleRelease`（release 变体仍缺 lint vital 依赖，且本候选按测试计划使用 debug）。

## 4. 安装/升级说明（交独立测试能力）

前置：Redmi 8A（`12f046690506`）在线；使用已登记 ADB / `android_test` 入口；本候选为 debug 签名。
当前设备上已安装的是 **AB-003 旧候选**（安装字节 SHA-256 `80232c50f5b132da8747d389fb11402e5110faaf0f740107da202ef8e7d3de4b`，本能力已只读拉取核对，未安装）；AB-004 与其源码相同但字节不同，旧验收结论**不转移**。

- **覆盖升级（保留数据，推荐）**：`adb -s 12f046690506 install -r <app-debug.apk>`（或测试工具 install）。同包名同 debug 签名、同 `versionCode 10`，允许 `-r`；应用数据与登录态保留。
- **全新安装**：`adb -s 12f046690506 install <app-debug.apk>`；首次启动需同意隐私政策，权限按需请求。
- **签名不一致**：若设备已有不同签名同包名应用，`-r` 会失败；只能卸载安装（**清除应用数据**），须由测试能力确认数据可丢并记录。
- **回退**：保留 AB-003 同签名 APK 可 `-r` 回退（版本相同，同样会改变安装字节）；不得把回退后的旧字节当作 AB-004。
- 安装后核对 `dumpsys package` 的 `versionCode=10/versionName=1.9` 与 `base.apk` SHA-256 `43906509…b689`；“安装成功”不等于业务验收。

## 5. 与既有候选及范围的关系

1. **AB-003（`80232c50…`）** 仍是独立测试已实际安装并出过限定 `TEST_PASS` 的旧候选；其证据见 `evidence/android_build_20261113/` 与 `evidence/aa006_software_test_20261113/ST-AA006.md`。本轮按移动端测试计划要求重建并重新绑定身份，AB-003 的通过结论仅适用其自身字节与已执行范围。
2. **人工决定**：`FW-LIGHT-DEF2-ENABLE` 为 `APPROVED_DEFERRED`/NOT EXECUTED，不重测、不作为返工依据；不属本 Android 候选范围。
3. **当前产品级状态**：最新产品级 `TEST_FAIL`（`EXTERNAL_CONDITION_UNEXECUTED`）仍有效；本候选的构建成功与新身份不改变任何未执行项状态，也不等于产品通过。
4. 已知观察 `O-AA006-1`…`O-AA006-4`（读取错误码映射、停止后状态条文本、进度极短、MIUI“不再询问”瞬时拉起）仍适用，不构成本次构建失败，也未在本轮修复。

## 6. 限制

1. 未执行真机安装/启动/业务操作（职责边界：安装与独立验收由测试能力承担）；`xcodebuild`/iOS 相关项不属本候选。
2. 构建输出目录可被后续任务 `clean`；候选身份以本文 SHA-256 与证据目录为准。交付/测试前应核对哈希，不可用旧 APK 冒充。
3. `release` 变体与生产签名未产出；本候选不发布商店、不面向最终用户分发。
4. 本轮未修改 Android/固件/网关/服务源码；`dengbei_care` 的产品源码与 AB-003 相同。
