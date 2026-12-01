# Android 实现测试证据：APP-CI 受控读数入口（A-TEST）

- 证据编号：`EV-ANDROID-CI-20261202`
- 工作项：`dengbei14/android/controlled-reading-input/v1`（AA-007 A-4 / D-53…D-56）
- 被测对象：`artifacts/android_implementation_controlled_reading_input.md` 对应源码（基线 `4b947f7` + 工作区补丁
  `31_source_changes.patch`，SHA-256 `1a2a856faf57e919389c06842ade1bb615e751defaeb418cb27c5e5e0a5493da`）
- 执行时间：2026-12-02 06:5x（设备本地 UTC+8）
- 执行环境：Windows 宿主机、JDK 21、Gradle 8.4 wrapper、Android SDK build-tools 34.0.0；**未连接手机**
- 结论：**宿主机验证 PASS**；真机安装/注入/A-FINAL 回装为 **NOT_EXECUTED（交软件测试）**，本证据不宣称真机通过

## 1. 本轮实际执行

| 命令 | 结果 | 证据 |
|---|---|---|
| `./gradlew clean :app:assembleDebug :app:assembleAtest :app:testDebugUnitTest :app:testAtestUnitTest --offline` | BUILD SUCCESSFUL in 21s，85 tasks | `10_clean_build_and_tests.log` |
| `./gradlew :app:assembleRelease -x lintVitalAnalyzeRelease -x lintVitalReportRelease -x lintVitalRelease --offline` | BUILD SUCCESSFUL in 9s，43 tasks（离线缺 lint 工件，沿用既有排除） | `13_release_build.log` |
| `python collect_apk_evidence.py` | 生成 APK 身份/清单/dex/签名/权限证据 | `20`–`25` 号文件 |
| `python collect_source_evidence.py` | 生成单测汇总、告警、源码静态核查 | `11`、`12`、`30` 号文件 |
| `python inspect_manifests.py` | 提取三个包的 receiver 明细 | `23d_manifest_components.txt` |
| `codegraph sync` + `codegraph query` | 2 文件/63 nodes 同步；入口符号可查 | `32_codegraph_sync.txt` |

## 2. 结果摘要

- `testDebugUnitTest`：47 套件 / 401 项 / 0 失败 / 0 错误 / 0 跳过。
- `testAtestUnitTest`：48 套件 / 422 项 / 0 失败 / 0 错误 / 0 跳过（含 `AtestFeedCommandTest` 21 项、`AtestExclusionVerificationTest` 4 项）。
- Kotlin 告警去重 10 条，全部在既有文件；新增 `src/atest`/`src/testAtest` 无告警。
- 源码静态核查全部 PASS（构建标记、main 隔离、生产调用点、上传门控、接收器边界、不下发 BLE/GatewayReadState 引用）。
- A-FINAL debug：10,399,808 B / `4b0154c1…c3e1` / 1.9 / 22 权限 / debug 证书；清单 receiver 9、atest 标记 0；dex 测试入口标记全 0。
- A-FINAL release：8,399,702 B / `699905f4…da2a` / 1.9；清单 receiver 9、atest 标记 0；dex 标记全 0。
- A-TEST：10,410,803 B / `5a7baa3f…bb04` / 1.9-atest / 同 applicationId / 同 debug 证书；清单 receiver 10 含
  `com.jinyuni.dengbei_care.atest.TestFeedReceiver`；dex 含 `AtestFeedCommand`/两个 action。

## 3. 验收项对照

| 验收项 | 状态 | 证据 |
|---|---|---|
| atest 独立构建、1.9-atest、同 applicationId、debug 签名 | PASS（宿主机） | `20_apk_identity.txt`、`21a_badging_atest.txt`、`25_apksigner_verify.txt` |
| A-FINAL 清单与 dex 无 atest 包/TestFeedReceiver/测试 action | PASS（构建产物字节） | `22_dex_markers.txt`、`23c_manifest_summary.txt`、`23d_manifest_components.txt`、`23_manifest_debug.txt`、`23b_manifest_release.txt` |
| 测试入口只在 `app/src/atest/`，main 无 TestFeed 引用 | PASS | `30_static_checks.txt`、单测 `AtestExclusionVerificationTest` |
| 默认关闭，ENABLE 后才可注入，进程/服务重建复位 | PASS（逻辑与静态）；真机复位 NOT_EXECUTED | `AtestFeedCommandTest`、`TestFeedReceiver.kt`；真机项交测试 |
| 校验 dev_id/范围/时间/绑定/服务，非法拒绝且无副作用/不崩溃 | PASS（矩阵 + 异常兜底）；真机拒绝日志 NOT_EXECUTED | `11_unit_test_summary.txt`、`30_static_checks.txt` |
| 合法注入复用 `processTemperatureHumidityData`，日志含 dev/值/时间/seq | PASS（接线静态）；真机 logcat NOT_EXECUTED | `30_static_checks.txt`；步骤见实现记录 §6 |
| `skipCloudUpload` 默认 false，BLE/MQTT 调用点未变，仅 atest 传 true | PASS | `30_static_checks.txt`、单测 `allProductionCallSitesUseDefaultSkipCloudUpload` |
| 驱动 SW-GRD-02/下降/超限/紧急，结论限 L1 | 执行步骤已交付；真机执行 NOT_EXECUTED（软件测试） | 实现记录 §6 |
| 宿主机矩阵/静态检查/全量用例/clean assembleDebug/告警/身份 | PASS | 本目录 `10`–`32` 号文件 |
| 真机安装 A-TEST、ATEST_ENABLE、seq/logcat、TD-MOB-001 §8 恢复与 A-FINAL 回装 | **NOT_EXECUTED** | 需软件测试在 `12f046690506` 执行；本能力未连接/安装设备 |

## 4. 未执行与边界

- 未连接手机、未安装 APK、未发送广播、未观察 logcat/数据库/通知；所有真机条目保持 NOT_EXECUTED。
- 未证明真实传感器采样、433/BLE 传输、网关判定或物理刺激；A-TEST 只证明 App 读取级路径。
- 未清理/修改设备数据与参数；测试数据处置按 TD-MOB-001 §8 与人工授权执行。
- 正式包用户可见行为、权限、BLE/上传契约、告警阈值/文案、SQLite v3、既有 Prefs 键未改动（见实现记录 §7）。

## 5. 文件索引

`10_clean_build_and_tests.log`、`11_unit_test_summary.txt`、`12_kotlin_warnings.txt`、`13_release_build.log`、
`20_apk_identity.txt`、`21_badging_debug.txt`、`21a_badging_atest.txt`、`21b_badging_release.txt`、
`22_dex_markers.txt`、`23_manifest_debug.txt`、`23a_manifest_atest.txt`、`23b_manifest_release.txt`、
`23c_manifest_summary.txt`、`23d_manifest_components.txt`、`24_permission_diff.txt`、`25_apksigner_verify.txt`、
`30_static_checks.txt`、`31_source_changes.txt`、`31_source_changes.patch`、`32_codegraph_sync.txt`、
`33_buildconfig_values.txt`、`collect_apk_evidence.py`、`collect_source_evidence.py`、`inspect_manifests.py`。
