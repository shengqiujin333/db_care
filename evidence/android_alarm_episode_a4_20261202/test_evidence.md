# Android 实现测试证据：AA-007 A-4 受控读数入口（A-TEST）与 D2 复测前置条件

- 工作项：`dengbei14/android/alarm-episode-dedup/v1`
- 被测对象：本轮工作区源码（基线提交 `6cdacf3`）构建的两个包：
  - A-FINAL `dengbei_care/app/build/outputs/apk/debug/app-debug.apk`，`0ff8c00f2293950caeda09ca17c1b477d2a6789821f3cccb10641e8c20bc0d15`，10,381,944 B，`1.9`
  - A-TEST `dengbei_care/app/build/outputs/apk/atest/app-atest.apk`，`9820de5daa3766cf03051785a04c3b8c6892599bd4cb985a009efe61fa0dc690`，10,392,719 B，`1.9-atest`
- 执行时间：2026-12-02（Asia/Shanghai）
- 结论：宿主机与构建范围 **PASS**；真机 `SW-GRD-02` 新值子项**未在本能力执行**（交软件测试，用 A-TEST）。

## 1. 构建与身份

| 项 | 命令/方法 | 结果 | 证据 |
|---|---|---|---|
| clean 构建 + 两套单测 | `./gradlew clean :app:assembleDebug :app:assembleAtest :app:testDebugUnitTest :app:testAtestUnitTest --offline` | BUILD SUCCESSFUL（85 tasks） | `10_clean_build_and_tests.log` |
| A-FINAL 摘要/大小 | `sha256sum` / `stat` | 见上 | `20_sha256.txt` |
| A-TEST 摘要/大小 | 同上 | 见上 | `20_sha256.txt` |
| 包身份 | `aapt dump badging` | `1.9` / `1.9-atest`，versionCode 10，minSdk 26，targetSdk 34 | `21_apk_badging.txt` |
| 签名 | `apksigner verify --print-certs` | 两包均 Android Debug 证书 `773e4e…9255` | `25_apksigner_verify.txt` |
| 权限面 | badging 权限集合对比 | 各 22 项，差异为空 | `24_identity_and_permission_diff.txt` |

## 2. 正式包排除（A-FINAL 不含测试入口）

| 检查 | 结果 |
|---|---|
| 清单 `atest/TestFeed` 标记 | A-FINAL **0**；A-TEST 6（含 `com.jinyuni.dengbei_care.atest.TestFeedReceiver`） |
| `receiver` 数量 | A-FINAL 9；A-TEST 10（+1 测试接收器） |
| dex 符号 | A-FINAL：`atest` 包 0、`TestFeedReceiver` 0、`AtestFeedCommand` 0、`atest.ENABLE` 0、`atest.FEED` 0；A-TEST：28 / 23 / 20 / 1 / 1 |
| 编译标记与类存在性 | 单测两变体各一次：debug `ATEST_INGEST=false` 且类不存在；atest `true` 且类存在 |
| `main` 源集/主清单 | 无 `atest` 包、`TestFeedReceiver`、`AtestFeedCommand`、测试 action |
| `release` 构建（正式构建类型） | `:app:assembleRelease` 产物 `0a4b0e1c…9136`（8,388,650 B）：清单 receiver 9 / atest 标记 0，dex 中测试入口标记均为 0（见 `28*`） |

证据：`22_dex_markers.txt`、`23_manifest_components.txt`、`23a_manifest_debug.txt`、`23b_manifest_atest.txt`、`11_unit_test_summary.txt`、`28_release_dex_markers.txt`、`28b_release_manifest_check.txt`。

## 3. 宿主机用例

| 套件 | 结果 |
|---|---|
| `testDebugUnitTest`（43 套件） | 358 项 / 0 失败 / 0 错误 / 0 跳过 |
| `testAtestUnitTest`（44 套件，含 `src/test`+`src/testAtest`） | 378 项 / 0 失败 / 0 错误 / 0 跳过 |
| 新增 `AtestFeedCommandTest` | 20 项全通过 |
| 新增 `AtestExclusionVerificationTest` | 4 项全通过（两变体各 4 项） |
| A-2 既有 `AlarmEpisodeTrackerTest` / `AlarmEpisodeDedupItem002VerificationTest` | 35 / 12 项仍全通过 |

Kotlin 告警：去重后 10 条，全部既有文件（`12_kotlin_warnings.txt`），新增文件无告警。

## 4. D2 实现保持（未回归）

dex 扫描：`lastAlarmTime`=0（旧时间节流已移除）；`alarm_episode_`=1、`AlarmEpisodeStore`=15、
`EPISODE_ALREADY_ALARMED`=1、`FLOOR_NOT_ELAPSED`=1（`26_dex_d2_markers.txt`）。
源码 diff：本轮只改 `build.gradle.kts` 与 `MqtttService.kt` 的 A-4 接口面；`AlarmEpisodeTracker.kt`/`AlarmEpisodeStore.kt`
未改（`27_source_changes.txt`）。

## 5. 未执行项（如实记录）

| 项 | 状态 | 原因 |
|---|---|---|
| A-TEST 真机安装、`ATEST_ENABLE`/`TEST_FEED_READING` 广播 | **NOT EXECUTED** | 本能力只做源码/构建/宿主机验证；设备安装与真机用例由软件测试按 `android_app_testing` 入口执行 |
| `SW-GRD-02` 新值子项、`SW-REP-01`/`SW-REP-03` 真机复测 | **交软件测试** | 需 A-TEST 安装 + 真实网关/绑定设备；步骤见交付记录 §6 |
| 紧急 >65 ℃、开关全 0、损坏/过期 prefs 真机注入 | NOT EXECUTED | 沿用 A-2 宿主矩阵证据，未在真机改写用户数据 |
| 固件注入（INJ-S/INJ-L/INJ-F） | NOT EXECUTED | 不属本能力 |
| MIUI 通知送达、BLE 读取成功率 | 环境事实 | 沿用上一轮真机报告，不作为本项判据 |

## 6. 证据清单（本目录）

> 清单核查：仓库内无 `scripts/check_file_manifest.py`（该路径不存在，无法按原命令运行），改用本目录
> `check_manifest_entries.py` 对本次新增的 31 个清单条目做“路径真实存在 + 已列入 manifest”核对：结果 `checked=31 missing=0`。

- `10_clean_build_and_tests.log`（clean 构建 + 两变体单测原始输出）
- `11_unit_test_summary.txt`、`12_kotlin_warnings.txt`
- `20_sha256.txt`、`21_apk_badging.txt`、`22_dex_markers.txt`、`23_manifest_components.txt`、`23a_manifest_debug.txt`、`23b_manifest_atest.txt`、`24_identity_and_permission_diff.txt`、`25_apksigner_verify.txt`、`26_dex_d2_markers.txt`、`27_source_changes.txt`
- `28_release_dex_markers.txt`、`28a_manifest_release.txt`、`28b_release_manifest_check.txt`（release 构建排除核查）
- 只读脚本：`scan_apk_markers.py`（测试入口 dex 标记）、`scan_d2_markers.py`（D2 标记）、`diff_badging.py`（身份/权限对比）、`gen_test_summary.py`、`gen_source_changes.py`、`check_manifest_entries.py`、`check_release_manifest.py`
  > 以上脚本仅用于宿主机只读核查，不进入任何 APK；与正式包隔离，保留在仓库以便复验。
