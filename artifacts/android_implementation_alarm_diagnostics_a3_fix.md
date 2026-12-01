# Android 实现记录：AA-007 A-3 诊断修复（BleCycleSummary 成功周期终态）

- 工作项：`dengbei14/android/alarm-diagnostics/v1`（AA-007 A-3 / D-49；D4、D6-a、D6-b）
- 轮次性质：**TEST_FAIL 修复**（上一轮实现记录 `artifacts/android_implementation_alarm_diagnostics_a3.md`，被测提交 `e9319f9`）
- 失败证据：`evidence/sw_alarm_diagnostics_a3_20261202/test_report.md`（EV-SW-ALM-DIAG-20261202，`failure_cause=MEASURED_DEFECT`）
- 修复日期：2026-12-02
- 基线提交：`fe76fc77fd907521f2a0187f340060ded91e2e51`（工作区改动，Runtime 生成新的交接提交）
- 修复补丁摘要：`af2c70083819ea8edb72e43902e271d64ea9639f37c00545d10b05d0c3267c52`
  （`evidence/android_alarm_diagnostics_a3fix_20261202/15_source_changes.patch`）
- 结果：**IMPLEMENTED**（仅修 A-3 诊断汇总的终态接线与可见性；D4/D6 根因仍未定性，真机复验由软件测试执行）

> 本记录不宣称 D4（开关被改为 0）、D6-b（MIUI 移除通知）或 D6-a 的业务侧读取成功率已被修复。
> 本轮修复对象只有上一轮被实测出来的**诊断缺陷**：成功读取周期的 `BleCycleSummary` 输出 `final=CONNECTING`。

---

## 1. 失败项逐条对照（不删除、不掩盖）

| 失败证据中的判定 | 事实核查结果 | 本轮处理 |
|---|---|---|
| §5.1/§5.2：读取成功周期 `BleCycleSummary ... final=CONNECTING`，期望 `DATA_OK` | **成立**。同周期 `link_state=DATA_OK`、`BLE batch ... valid=1 valueSize=160 mtu=240`，汇总却是中间态 | **已修复**（§2.1/§2.2） |
| §5.2：`processBleSamples()` 走 `setLinkStatus` 而不写 `BleCycleTracker`，全占位 `GATEWAY_NO_DATA` 同样丢失 | **成立** | **已修复**（成功 + 全占位两条分支都写 tracker） |
| §5.2 线程备注：GATT 回调线程写、读取协程读，需可见性保证 | **成立**（`processBleSamples` 在 `onCharacteristicRead` 内执行） | **已修复**（累加器字段 `@Volatile`） |
| §8.3：需要“接线级”用例，不能只测 `BleCycleTracker` 纯逻辑 | **成立**（上一轮宿主机用例确实未覆盖生产接线） | **已补**（2 条静态接线断言 + 3 条累加器语义/可见性用例） |
| §3.3：D4 根因未定；§4.4：D6-b 系统侧移除 | 与本轮修复无关，未被改动 | 保持“未定”，不重写结论 |
| §7 未执行项（四条写入路径真机、通知禁用/渠道缺失/异常真机、占位/截断样本） | 仍需真机窗口 | 交软件测试在同一节点复验（§5） |

---

## 2. 修改内容（4 个文件，均为最小接线，不改业务行为）

### 2.1 `dengbei_care/app/src/main/java/com/jinyuni/dengbei_care/MqtttService.kt`（+20/−9 行内）

| 位置 | 修改 | 行为影响 |
|---|---|---|
| `onCharacteristicRead` 成功分支（:955） | `processBleSamples(parsed, size)` → `processBleSamples(parsed, size, cycle)` | 只多传本周期 tracker 引用 |
| `processBleSamples` 签名（:1013-1017） | 新增 `cycle: BleCycleTracker` 参数 | 同上 |
| `processBleSamples` 全占位分支（:1051） | `setLinkStatus(...)` → `setCycleStatus(cycle, ...)`（`GATEWAY_NO_DATA`） | `setCycleStatus` 内部仍调用 `setLinkStatus`，首页链路条文案与刷新时机不变 |
| `processBleSamples` 成功分支（:1059） | `setLinkStatus(...)` → `setCycleStatus(cycle, ...)`（`DATA_OK`） | 同上 |
| 解密/解析异常 catch（:963） | 只对 tracker 记 `READ_INVALID`（不改链路条） | 该路径不再留下“无终态”的周期；UI/控制流不变 |

控制流、重试次数、超时、MTU 请求、门控判定顺序、入库与上传**一字未改**（主机用例 + `16_static_coverage.txt` 逐项复核）。

### 2.2 `dengbei_care/app/src/main/java/com/jinyuni/dengbei_care/diag/BleCycleSummary.kt`

- 新增 `TRANSIENT_STATES = setOf("CONNECTING")` 与 `isTerminalState(state)`：中间态**永不**成为 `final`；
- `BleCycleTracker.onLinkState` 改为只接受终态码（空串/中间态忽略），保留“最后一次终态生效”语义；
- `attempts/finalState/mtu/valueSize/devCount` 加 `@Volatile`：GATT 回调线程写入、读取协程 `finally` 汇总读取；
- 汇总行格式、字段名、`na` 兜底、`emit` 的 `try/catch(Throwable)` 全部不变。

### 2.3 宿主机用例

| 文件 | 新增 | 断言 |
|---|---|---|
| `app/src/test/java/com/jinyuni/dengbei_care/diag/BleCycleSummaryTest.kt` | 3 项 | `CONNECTING` 不被当作终态、成功周期终态为 `DATA_OK`；同周期“先成功后失败”取最后终态；跨线程写入后汇总可见 |
| `app/src/test/java/com/jinyuni/dengbei_care/verification/AlarmDiagnosticsItem003VerificationTest.kt` | 2 项 | `processBleSamples` 必须接收 tracker、`DATA_OK` 与 `GATEWAY_NO_DATA` 两条分支都用 `setCycleStatus`、函数体内不得出现 `setLinkStatus(`、唯一生产调用点传 `cycle`、异常路径有终态；累加器必须过滤中间态且字段 `@Volatile` |

上一轮 38 项诊断用例与全部既有用例保持通过（未删除、未弱化任何断言）。

---

## 3. 宿主机验证（本次实际执行）

```bash
cd dengbei_care
./gradlew clean :app:assembleDebug :app:assembleAtest :app:testDebugUnitTest :app:testAtestUnitTest --offline
```

| 项 | 结果 | 证据 |
|---|---|---|
| clean 构建 + 两套单测 | **BUILD SUCCESSFUL in 19s**，85 tasks executed | `evidence/android_alarm_diagnostics_a3fix_20261202/10_clean_build_and_tests.log` |
| `testDebugUnitTest` | **47 套件 / 401 项 / 0 失败 / 0 错误 / 0 跳过**（上轮 396，+5） | `11_unit_test_summary.txt` |
| `testAtestUnitTest` | **48 套件 / 421 项 / 0 失败 / 0 错误 / 0 跳过**（上轮 416，+5） | 同上 |
| Kotlin 告警 | 去重 **10 条**，与上一轮基线同一批文件（MacIdBox / MqtttService / TemperatureDatabaseHelper / 3 个 UI Fragment）；`diag/*` 与新增用例 0 条 | `12_kotlin_warnings.txt` |
| BLE 汇总调用点 | `connectToBluetoothDevice()` `finally` 每周期一次，全源集仅 1 处 `BleCycleSummary.emit(` | `16_static_coverage.txt` |
| 成功/全占位接线 | `processBleSamples` 内 2 处 `setCycleStatus`、0 处 `setLinkStatus`；唯一调用点 `processBleSamples(parsed, size, cycle)` | 同上 + 主机用例 |
| 四条开关写入路径 | `MainActivity.kt:169`、`DashboardFragment.kt:256/280`、`DeviceParamsBook.kt:93` 仍带 `PrefsAudit`（本轮未改） | 同上 §6 |
| 通知投递审计 | `sendAlarmNotification` 的 preflight/skip/notify/post/error 路径仍在（本轮未改） | 同上 §7 |
| 线程可见性 | tracker 5 个字段 `@Volatile`；跨线程用例通过 | `16_static_coverage.txt` §3 |

### 3.1 APK 身份（本机实际产物）

| 变体 | 文件 | 大小 | SHA-256 | 签名 |
|---|---|---|---|---|
| A-FINAL（debug） | `app/build/outputs/apk/debug/app-debug.apk` | 10,399,828 B | `fa8a8f31b2e36768f484bcbe1f5819c6417ddda0e8eacb91d3281e6ea511a630` | Android Debug `773e4ef6…9255` |
| A-TEST（atest） | `app/build/outputs/apk/atest/app-atest.apk` | 10,410,623 B | `47539f0a1c8cb01e18b604e7bfd55e12404f700fc4b2614dee6fd0fda1c4e04f` | 同一 debug 证书 |

- 权限 **22 项**（与基线 0 差异）、versionCode 10 / versionName 1.9 / atest 为 1.9-atest；
- debug 包 badging 无 `TestFeedReceiver`、无 atest 标记；本轮未改 `AndroidManifest.xml` / `app/src/atest/` / `app/build.gradle.kts`
  （`15_source_changes.txt` 的 diff 只含 4 个 Kotlin 文件），A-4 隔离结论沿用上一轮并保持一致。
- 打包非确定性：同源 clean 构建的 SHA-256 与上一轮不同属正常，真机以**实际安装字节**为准。
- 证据：`20_apk_identity.txt`、`21_badging_debug.txt`、`25_identity_and_permission_summary.txt`。

### 3.2 CodeGraph 索引同步

改动覆盖到既有索引（`projectPath = D:\mypro\beiwo2\AIP\dengbei_care`，`.codegraph/` 现存 131 文件）。
最后一次修改后执行 `codegraph sync .`：**Synced 4 changed files / Modified: 4 — 304 nodes**，随后定向查询确认：

- `BleCycleTracker` 位于 `diag/BleCycleSummary.kt:80`，方法行号已更新；
- `callers processBleSamples` → 1 个生产调用者 `onCharacteristicRead`（`MqtttService.kt:902`）；
- `callees processBleSamples` → 包含 `setCycleStatus`（`MqtttService.kt:589`），说明新接线已进入调用图。

证据：`evidence/android_alarm_diagnostics_a3fix_20261202/40_codegraph_sync_and_query.txt`。

---

## 4. 预期日志契约（与上一轮一致，仅 `final` 取值被修正）

```text
BleCycleSummary attempts=<n> final=DATA_OK|GATEWAY_NO_DATA|GATEWAY_NO_DEVICE|READ_INCOMPLETE|READ_INVALID|CONNECT_FAILED|GATEWAY_UNSET|BINDING_CAPACITY_EXCEEDED|<权限原因码> elapsedMs=<ms> mtu=<n|na> valueSize=<n|na> devCount=<n|na>
```

- 成功读取周期：`final=DATA_OK`（本轮修复目标）；
- 全占位快照：`final=GATEWAY_NO_DATA`；
- `final` 不再可能是 `CONNECTING`；若出现 `final=UNKNOWN`（兜底），表示该周期确实没有任何终态被设置，属待查事实而非成功。
- `PrefsAudit` / `NotificationAudit` 行格式、字段与触发路径与上一轮完全相同（未改动）。

---

## 5. 交软件测试（同一工作项、同一测试节点）复验步骤

1. 安装本记录 §3.1 的 A-FINAL 字节（或由干净目录重建后记录回读 SHA-256），核对 `versionName=1.9`、`versionCode=10`。
   只读核查（`30_device_readonly_state.txt`）：Redmi 8A / API 29 目前仍装着上一轮被测字节
   `4ce3f012…fc86`，**不含**本次修复，必须安装新字节后再判读 `BleCycleSummary`。
2. 连续 `adb logcat -v threadtime` 落盘；保持两开关与用户参数不变，**不执行保存动作**（D4 稳定窗口，同上一轮）。
3. BLE 读取：至少观测 2 个周期；成功周期必须 `final=DATA_OK` 且与本周期 `link_state=DATA_OK` / `BLE batch ... valueSize` 一致；
   失败周期终态必须为 `CONNECT_FAILED`/`READ_*`；保存 `BleCycleSummary` 原文与完整 logcat。
4. 通知：沿用上一轮 A-TEST L1 受控输入（`ATEST_FEED ... layer=reading`）触发 `sendAlarmNotification`，保存
   `NotificationAudit`（preflight/post/error）+ `dumpsys notification` + 渠道/权限状态；通知可见性结论仍按系统侧证据写（可写“未定”）。
5. 保存 `PrefsAudit` 原文，并在保存前后读 prefs 两键。
6. 同窗口复核 BLE 扫描/连接/读取终态、占位/截断拒绝与数据接收路径未因 A-1/A-2/A-3 改变；发现回归按实测现象交回实现。
7. 结论必须与证据一致：`final=DATA_OK` 只证明**诊断汇总**正确，不等于 D6-a 业务成功率或 D4 根因已修复。

---

## 6. 未执行 / 剩余风险（如实保留）

- 本轮**未在真机执行**任何安装、保存、报警触发或 BLE 周期（本能力本轮无设备测试工具授权；真机由软件测试在同一节点执行）。
  仅做了只读身份核查（`30_device_readonly_state.txt`：设备在线、当前安装仍为上一轮被测字节 `4ce3f012…`）。
  §3.1 的 SHA-256 是宿主机产物摘要，尚未经设备回读核对。
- 真实 BLE 成功周期是否输出 `final=DATA_OK` 仍需真机窗口确认；宿主机只证明接线与语义。
- 全占位 `GATEWAY_NO_DATA`、`READ_INCOMPLETE`、`READ_INVALID`、解密异常等真机样本依赖现场数据，本轮未采集。
- D4 根因、D6-b 系统侧移除通知的机制仍“未定”；本轮不改开关默认值、不改通知策略、不重置用户参数。
- 四条写入路径中的 `first_run_defaults`/`dashboard_device_save`/`device_init_from_global` 仍只有静态 + 宿主机证据。
