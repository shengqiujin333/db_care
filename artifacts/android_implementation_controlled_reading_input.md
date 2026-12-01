# Android 实现记录：测试专用受控读数入口（APP-CI / 仅 A-TEST）

- 工作项：`dengbei14/android/controlled-reading-input/v1`（`scope: android_implementation`）
- 关联：AA-007 A-4 / D-53 / D-54 / D-55 / D-56；TD-MOB-001 v1.5 §4.3.2 / §4.4 `APP-CI` / §6 `SW-ALM`、`SW-GRD-02`
- 上游依据：`artifacts/android_architecture.md` rev 7.0 §3 A-4、§4 D-53…D-57；`artifacts/android_tasks.yaml` 本项 objective/acceptance；
  `artifacts/software_test_design_mobile.md` §4.3.2（`ATEST_ENABLE` / `TEST_FEED_READING` 契约、R11/R12 归因）
- 实现日期：2026-12-02
- 结果：**IMPLEMENTED**（A-TEST 受控入口已交付并通过宿主机验证；真机安装/注入由软件测试在同一工作项执行，本能力未连接手机）

## 1. 交付范围

本项交付的是**只存在于 A-TEST 构建**的测试专用受控读数入口，用于在没有真实保温刺激/固件注入的条件下，
让 M06 下降/超限/紧急、A-2 新 episode 与 `SW-GRD-02` 的“守护关闭期新值 `y≠x` → 重启守护后消费 `y`”可在真机被区分验证。
该入口不是产品功能：A-FINAL（`assembleDebug` / `release`）不含其组件、类或 action；A-TEST 结论只到 **App 读取级**
（AA-007 记 `L1`，TD-MOB-001 记 `L2a`），不证明 BLE/GATT/433/网关/传感器判定。

实现基线为已提交的 `bd85c96`（A-4 首版），本轮在本工作项下**复核并对两处边界做加固**，重新完整构建并取证：

| 文件 | 变更 | 说明 |
|---|---|---|
| `dengbei_care/app/build.gradle.kts` | 既有（`bd85c96`） | `defaultConfig` 增 `buildConfigField("boolean","ATEST_INGEST","false")`；`buildTypes.create("atest"){ initWith(debug); versionNameSuffix="-atest"; isDebuggable=true; ATEST_INGEST=true }`；`buildFeatures.buildConfig=true`；`applicationId` 仍只在 `defaultConfig` 出现一次（A-TEST 同包名），`dependencies` 未改 |
| `dengbei_care/app/src/atest/AndroidManifest.xml` | 既有 | 唯一条目：`.atest.TestFeedReceiver`，`enabled=true`、`exported=true`；只在 atest 构建合并 |
| `dengbei_care/app/src/atest/java/com/jinyuni/dengbei_care/atest/AtestFeedCommand.kt` | 既有 | 无 Android 依赖的纯逻辑：action/extras、值域、时间窗、非递减、`dev_id` 规范化、固定拒绝原因 |
| `dengbei_care/app/src/atest/java/com/jinyuni/dengbei_care/atest/TestFeedReceiver.kt` | **本轮修改** | ①`onReceive` 整体兜底 `try/catch`，并对 `--es t_x10 abc` 这类 extras 类型不匹配单独拒绝（`reason=bad_extra_type`），保证非法输入不崩溃；②非递减记录改用 `AtestFeedCommand.normalizeDevId()` 后的键，修掉“带空白/小写的同一 `dev_id` 可绕过非递减校验”的漏洞 |
| `dengbei_care/app/src/main/java/com/jinyuni/dengbei_care/MqtttService.kt` | 既有（正式包语义不变） | ①`processTemperatureHumidityData(..., skipCloudUpload: Boolean = false)`，只在云上传入队处加 `&& !skipCloudUpload`；②只读 `companion fun current(): MqtttService?`（`WeakReference`，`onCreate` 注册、`onDestroy` 清空） |
| `dengbei_care/app/src/test/java/com/jinyuni/dengbei_care/verification/AtestExclusionVerificationTest.kt` | 既有 | 4 项源集/构建标记隔离自检（debug、atest 两变体各跑一次） |
| `dengbei_care/app/src/testAtest/java/com/jinyuni/dengbei_care/atest/AtestFeedCommandTest.kt` | **本轮修改** | 原 20 项校验矩阵；新增 `allProductionCallSitesUseDefaultSkipCloudUpload`，静态提取 `MqtttService` 中全部 `processTemperatureHumidityData(...)` 调用并断言生产调用点不传 `skipCloudUpload`（共 21 项） |

> `main` 源集没有任何 `TestFeed*`/`AtestFeedCommand`/`atest` action/`ATEST_INGEST` 引用（见 `30_static_checks.txt`）。
> `skipCloudUpload` 只新增在既有函数签名末尾且带默认值；BLE（`receiveTime`）与 MQTT（`batch.timeSeconds`）两个调用点保持 4 参数、语义不变。

## 2. 受控入口契约（A-TEST 实际行为）

组件：`com.jinyuni.dengbei_care/.atest.TestFeedReceiver`（仅 A-TEST 清单导出）；使用显式组件广播，无 intent-filter。

| 逻辑入口 | 实际 action | 参数 | 行为 |
|---|---|---|---|
| `ATEST_ENABLE` | `com.jinyuni.dengbei_care.atest.ENABLE` | 无 | 置**进程内存**开关 `feedEnabled=true`（默认 false）；记录当前服务实例；清空注入时间记录；日志 `ATEST_ENABLE ok ingest=true` |
| `TEST_FEED_READING` | `com.jinyuni.dengbei_care.atest.FEED` | `dev_id`、`t_x10`、`h_x10`、可选 `time_sec`、可选 `seq` | 校验通过→日志 `ATEST_FEED accept dev=… t=… h=… time=… seq=… layer=reading`→`processTemperatureHumidityData(devId, tX10/10.0, hX10/10.0, timeSec, skipCloudUpload=true)`；失败→`ATEST_FEED reject reason=<原因>`，无副作用 |

校验顺序与拒绝原因（固定字符串，便于逐项核对）：
`not_enabled` → `service_not_running` → `bad_dev_id`（非 8 位 HEX）→ `unbound`（不在 `MacIdBook`）→
`missing_t` / `missing_h` → `t_out_of_range`（<−400 或 >1000）/ `h_out_of_range`（<0 或 >1000）→
`time_out_of_window`（不在 `[now−3600, now]`）→ `time_decreasing`（同设备严格递减；同秒重放合法）。
`dev_id` 允许小写/前后空白输入但规范化为 8 位大写后校验与落库，与非递减键一致。
服务重建/销毁后开关自动复位：检测到 `MqtttService.current()` 变为 null 或实例变化时 `reason=not_enabled detail=service_gone|service_recreated`，需重新 `ATEST_ENABLE`。
`onReceive` 与执行体均有异常兜底；错误只落日志（`reason=internal_error` / `bad_extra_type`），不崩溃。

处理链边界：注入发生在 BLE 解密/守卫/解码**之后**，直接进入与 BLE 相同的 `processTemperatureHumidityData`，
因此参数加载、`AlarmEvaluator`、A-2 episode、`alarm_events`、本地库（受 `storeflag` 门控）、卡片/详情、铃声/振动/通知副作用一致；
不产生 BLE/GATT/433 流量、不修改 `GatewayReadState`、不写网关缓存、不伪造帧。
`time_sec` 只作为读数时间（默认 now），不改变系统时钟；下降判定的 floor/副作用时间仍取系统时间，与生产一致。

## 3. 宿主机验证（本轮实际执行）

命令（`dengbei_care/`）：

```bash
./gradlew clean :app:assembleDebug :app:assembleAtest :app:testDebugUnitTest :app:testAtestUnitTest --offline
./gradlew :app:assembleRelease -x lintVitalAnalyzeRelease -x lintVitalReportRelease -x lintVitalRelease --offline
```

| 项 | 结果 | 证据 |
|---|---|---|
| clean 构建（debug + atest + 两套单测） | **BUILD SUCCESSFUL in 21s**，85 tasks executed | `evidence/android_controlled_reading_input_20261202/10_clean_build_and_tests.log` |
| `testDebugUnitTest`（A-FINAL 变体） | **47 套件 / 401 项 / 0 失败 / 0 错误 / 0 跳过** | `11_unit_test_summary.txt` |
| `testAtestUnitTest`（A-TEST 变体，含 `src/test` + `src/testAtest`） | **48 套件 / 422 项 / 0 失败 / 0 错误 / 0 跳过** | 同上 |
| 新增/既有 A-4 用例 | `AtestFeedCommandTest` **21 项**（含新增生产调用点静态核查）、`AtestExclusionVerificationTest` **4 项**均通过 | 同上 |
| Kotlin 告警 | 去重 **10 条**，全部位于既有文件；`src/atest`、`src/testAtest` **0 条**，与上一基线同一批 | `12_kotlin_warnings.txt` |
| 源码静态核查 | 全部 PASS：构建标记分布、main 无 atest 引用、测试入口只在 `src/atest`、生产调用点 2 处且都不传 `skipCloudUpload`、上传门控/服务访问器/接收器边界 | `30_static_checks.txt` |
| release 构建 | **BUILD SUCCESSFUL in 9s**，43 tasks；仅离线缓存缺 lint 工件而排除 lint-vital（既有环境限制，与改动无关） | `13_release_build.log` |
| CodeGraph | `codegraph sync` → 2 个修改文件、63 nodes；定向查询命中 `TestFeedReceiver`/`onReceive`/`handleFeed`、`AtestFeedCommand.validate`/`normalizeDevId` | `32_codegraph_sync.txt` |

校验矩阵覆盖（`AtestFeedCommandTest`）：未启用、服务未运行（且未启用优先）、`dev_id` 缺失/长度/非 HEX/未绑定/大小写规范化、
`t_x10/h_x10` 缺失、四个边界与越界、时间默认 now、`now−3600`/`now`/超窗、同秒重放合法、严格递减拒绝、量化、`seq` 可选与截断，
以及“守护关闭期注入新值 + 重启守护后再注入”两条时间线。

## 4. 两个包的身份（本轮同一 clean 构建产物，分别记录）

| 项 | A-FINAL（交付包，debug） | A-FINAL（正式构建，release） | A-TEST（仅受控输入） |
|---|---|---|---|
| 变体 | `debug` | `release` | `atest`（`initWith(debug)` + `ATEST_INGEST=true`） |
| 路径 | `dengbei_care/app/build/outputs/apk/debug/app-debug.apk` | `.../apk/release/app-release.apk` | `.../apk/atest/app-atest.apk` |
| 大小 | **10,399,808 B** | **8,399,702 B** | **10,410,803 B** |
| SHA-256 | **`4b0154c186ae3e3a33f4c0326e2dbe9452829b7479fb5bd5197955064297c3e1`** | **`699905f4f21f1354e7d11ecad264b25c2d4de23162e6e4d366f0a3a54a2ada2a`** | **`5a7baa3f918d2d85336945e5628be60217abe4fb98cdf2247c4739407e73bb04`** |
| applicationId / 版本 | `com.jinyuni.dengbei_care` / code 10、name **1.9** | 同 ID / code 10、name **1.9** | 同 ID / code 10、name **1.9-atest** |
| minSdk / targetSdk / compileSdk | 26 / 34 / 34 | 同左 | 同左 |
| 签名 | Android Debug 证书 SHA-256 `773e4ef63f06b85b2a1d20fd65a8df6b8dfafce1a41fcb2adddfd513b08d9255` | 同一 debug 证书 | 同一 debug 证书（可覆盖安装、回装不冲突） |
| 权限 | 22 项 | 22 项，与 debug 差异为空 | 22 项，与 debug 差异为空 |
| 依赖 | `dependencies` 块未改、无新增/升级 | 同左 | 同左 |

证据：`20_apk_identity.txt`、`21_badging_debug.txt`、`21a_badging_atest.txt`、`21b_badging_release.txt`、
`24_permission_diff.txt`、`25_apksigner_verify.txt`、`33_buildconfig_values.txt`。源码基线 `4b947f7`；本轮工作区补丁
`31_source_changes.patch`（SHA-256 `1a2a856faf57e919389c06842ade1bb615e751defaeb418cb27c5e5e0a5493da`）。
本能力不自行 `git commit`；Runtime 接收结果后生成的能力提交即本项新源码提交，复验须以该提交 + 本节 APK 摘要为准。

## 5. A-FINAL 排除验证（以实际包字节为证据）

| 检查 | 方法 | debug | release | atest |
|---|---|---|---|---|
| 清单组件 | `aapt dump xmltree … AndroidManifest.xml` | receiver 9 个，`atest` 出现 **0**、`TestFeedReceiver` **0** | receiver 9 个，`atest` **0**、`TestFeedReceiver` **0** | receiver **10**，含 `com.jinyuni.dengbei_care.atest.TestFeedReceiver`（exported=true） |
| dex 包/类/action | 解包 `classes*.dex` 按字节扫描 | `com/jinyuni/dengbei_care/atest`=0、`com.jinyuni.dengbei_care.atest`=0、`TestFeedReceiver`=0、`AtestFeedCommand`=0、`…atest.ENABLE`=0、`…atest.FEED`=0、`TEST_FEED_READING`=0、`ATEST_ENABLE`=0、`ATEST_FEED`=0 | 全部 **0** | 28 / 2 / 24 / 20 / 1 / 1 / 0 / 1 / 8 |
| 编译标记 | `BuildConfig` 字段名扫描 + 生成源码 | `ATEST_INGEST`=1（字段名；值 **false**，`DEBUG=true`） | 同左（值 **false**，`DEBUG=false`） | `ATEST_INGEST`=1（值 **true**，`DEBUG=true`） |
| 源码隔离 | 单测 + 静态脚本 | `src/main` 无 atest 引用/组件；入口只在 `src/atest` | 同左 | 同左 |

说明：`ATEST_INGEST` 是任务要求的 buildConfig 开关**字段名**，A-FINAL 中恒为 `false` 且 `main` 无引用，
不属于测试入口/action；测试入口相关字符串在 A-FINAL 均为 0。
`versionName=1.9-atest` 只出现在 A-TEST 清单（`23d_manifest_components.txt`），A-FINAL 无 `atest` 组件。

限制与如实声明：本轮**未连接手机、未安装、未运行真机用例**（真机验收由软件测试执行）。
因此“A-FINAL 安装后也无测试入口”只能由软件测试按 §6 步骤 9 重新回读确认；本记录只证明**构建产物字节**层面已排除。

## 6. 交给软件测试：用 A-TEST 驱动 TD-MOB-001 v1.3 场景（结论限 L1 / L2a）

前提：Redmi 8A（`12f046690506`）在线；网关已绑定（`dev_id` 为 8 位 HEX，如 `6A002C00`）；A-TEST 安装后先启动 App 与服务。
命令模板（`SEQ` 每次唯一，`NOW=$(date +%s)` 由执行者替换）：

```bash
adb -s 12f046690506 shell am broadcast -n com.jinyuni.dengbei_care/.atest.TestFeedReceiver \
  -a com.jinyuni.dengbei_care.atest.ENABLE
adb -s 12f046690506 shell am broadcast -n com.jinyuni.dengbei_care/.atest.TestFeedReceiver \
  -a com.jinyuni.dengbei_care.atest.FEED \
  --es dev_id 6A002C00 --ei t_x10 217 --ei h_x10 352 --el time_sec <unix> --es seq <SEQ>
```

| 目标 | 注入序列（每条都用唯一 `seq`） | 期望 |
|---|---|---|
| `SW-GRD-02` 新值恢复 | 1) 守护开启时真实读数或注入 `x`（如 `t=217,h=352`）作为基线；2) UI「停止」守护；3) 关闭期间注入 `y≠x`（如 `t=195,h=400`，`time_sec=now`）；4) 等 floor（900 s）；5) UI「启动」守护；6) 再次注入 `y`（`time_sec≥` 上一条） | 3) `ATEST_FEED accept` + `AlarmEpisode … GUARD_OFF fire=false`，无震/铃/通知；6) `reason=FIRE fire=true` 一次，随后同 key 再注入 → `EPISODE_ALREADY_ALARMED`；只把与 `seq` 对应的行计入 trial |
| 下降（`SW-ALM-02`） | 先注入基准 `time_sec=now−360`（高值），再注入当前低值（`time_sec=now`），两者满足 5/10/15 分钟窗与阈值参数 | `AlarmEvaluator` 命中 `DROP`，`alarm_events` 新增 `drop` 行，卡片/详情与铃震/通知副作用与生产一致 |
| 超限（`SW-ALM-01`） | 注入超出 `tempmin/tempmax/hummin/hummax` 的值 | `THRESHOLD` 判定与文案、`alarm_events` `threshold` 行一致 |
| 紧急（`SW-ALM-03`） | 注入 `t_x10>650`（如 `700`） | 每次读取都提醒（不受普通 episode/900 s 限制），`EMERGENCY` 文案与 `alarm_events` `emergency` 行一致 |
| 异常/边界（`SW-CI-02`） | 未 `ENABLE`、服务停止、未绑定 `dev_id`、非 8 位 HEX、`t=−401/1001`、`h=−1/1001`、`time_sec=now−3601/now+1`、递减 `time_sec`、`--es t_x10 abc` | 逐项 `ATEST_FEED reject reason=…`；无入库、无报警、无崩溃 |

执行注意（与 TD-MOB-001 §4.3.2.1 / R12 一致）：
- 注入调用本身不产生 BLE/GATT/433 流量、不改 `GatewayReadState`，也不进入待发箱/不触发 `/upload_data`；窗口内的自然轮询、
  旧待发重试与外部 RF 不算注入副作用，须按 `seq`/`dev_id`/`time_sec` 归因。
- `time_sec` 只允许 `[now−3600, now]` 且同设备注入非递减；同秒重放合法，递减被拒。构造下降必须先注入历史基准再注入当前值。
- 每次 `ATEST_ENABLE` 会清空注入时间记录（注入会话边界）；进程死亡或服务重建后必须重新 `ENABLE`，否则 `not_enabled`。
- A-TEST 结论只标 **App 读取级（L1 / L2a）**，不得写成传感器/433/BLE/真实链路通过。
- 测试结束按 TD-MOB-001 §8 处理 A-TEST 数据/参数（含 `alarm_episode_<devId>`/`alarm_events` 的保留或清理需按授权与人工确认），
  重装 A-FINAL（`4b0154c1…c3e1`），回读 `base.apk` 摘要与 `versionName=1.9`，并复核清单/dex 无测试入口。

## 7. 兼容面与未改动项

- 未改：正式包用户可见行为/权限（22 项，0 差异）、BLE 帧布局/AES/GATT、`gateway_ble_addr`/`mac_addr`、topic 与
  `time:temps:humis`、`/upload_data` 契约、告警阈值/文案/优先级、紧急 >65 ℃ 每次提醒语义、SQLite v3 与
  `alarm_events` 类型、既有 `MyPrefs` 键、`alarm_episode_<devId>` 格式、180 s 节拍、守护门控、版本号 10/1.9、签名配置。
- 正式包新增仅为：`BuildConfig.ATEST_INGEST=false` 字段、`MqtttService.current()` 只读访问器、
  `skipCloudUpload` 默认 false 的末尾参数（生产调用点未变）。
- 未新增/升级依赖；`testAtest` 源集只编译单测，不进入任何 APK。

## 8. 已知限制 / 未执行

- 真机安装、`ATEST_ENABLE`、注入 `seq`/logcat、A-FINAL 回装均由软件测试执行；本记录不宣称真机行为通过。
- 注入读数**不证明**真实传感器采样、433/BLE 传输或网关判定；证据层级固定为 App 读取级。
- 测试数据写入本地库/`alarm_events` 后的清理/卸载需按 TD-MOB-001 §8 与人工授权执行，本能力未操作设备数据。
