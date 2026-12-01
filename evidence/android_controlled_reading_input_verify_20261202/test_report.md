# 软件验证 TestEvidence：APP-CI 测试专用受控读数入口（A-TEST / A-FINAL 排除）

- 证据编号：`EV-ANDROID-CI-VERIFY-20261202`
- 工作项：`dengbei14/android/controlled-reading-input/v1`（`scope: android_implementation`）
- 被测对象（subject）：`artifacts/android_implementation_controlled_reading_input.md` 对应源码提交
  **`7d2943e8dce7b0e950afa0a229be08f0bc333202`**（`[role:android_engineer] Update project work`，工作区起始干净）
- 验证日期：2026-12-02 07:20–07:34（设备本地 UTC+8）
- 环境：Windows 宿主机、JDK 21、Gradle 8.4 wrapper、Android SDK build-tools 34.0.0；
  真机 Redmi 8A `olivelite`，序列号 `12f046690506`，Android 10 / API 29（MIUI）
- 结论：**TEST_PASS（本工作项、当前源码提交与本次证据范围；真机结论只到 App 读取级 L1 / L2a）**
  —— 附 §7 的局限、偏差披露与未执行子项；不证明传感器/433/BLE/真实链路。

> 本报告独立复跑构建与宿主机用例，并在真机实际安装 A-TEST、启用受控入口、逐项注入、读取 logcat/本地库/UI，
> 之后重装 A-FINAL 并回读设备实际 APK 字节。未改动产品源码。

---

## 1. 版本与身份（实际构建 / 实际安装）

| 项 | A-FINAL（debug） | A-FINAL（release） | A-TEST |
|---|---|---|---|
| 源码提交 | `7d2943e8dce7b0e950afa0a229be08f0bc333202`（同一提交） | 同左 | 同左 |
| 构建 | `:app:assembleDebug` | `:app:assembleRelease`（排除离线 lint-vital） | `:app:assembleAtest` |
| 宿主机 APK 大小 | 10,399,836 B | 8,399,702 B | 10,410,775 B |
| 宿主机 SHA-256 | `cd8c1d4946efd2160042ded88cfb56fdb351a0d80cac1c64cd961060221c7213` | `d016e14ea211e947d93e9bb8bbf524559300b622e0bf74e75ce2131214ec5f2d` | `8f94aa71da90094afdee4f7eb346117d395214ca9987f160316e1896af2d49bf` |
| applicationId / 版本 | `com.jinyuni.dengbei_care` / code 10、name **1.9** | 同 ID / 10 / **1.9** | 同 ID / 10 / **1.9-atest** |
| minSdk / targetSdk | 26 / 34 | 26 / 34 | 26 / 34 |
| 签名 | Debug 证书 SHA-256 `773e4ef6…9255` | 同一证书 | 同一证书 |
| 权限数 | 22 | 22（与 debug 差异为空） | 22（与 debug 差异为空） |
| 实际安装到手机 | **`cd8c1d49…7213`**（`android_test install` 回读 + 拉取 `base.apk` 实测同摘要） | 未安装 | **`8f94aa71…49bf`**（`android_test install` 回读） |

- 证据：`20_apk_identity.txt`、`21_badging_*.txt`、`24_permission_diff.txt`、`33_buildconfig_values.txt`、
  `43_install_identity_atest.json`、`44_install_identity_afinal_debug.json`、`50_package_after_afinal_install.txt`、`53_device_base_afinal.apk`。
- 宿主机重建的 APK 摘要与实现记录（`4b0154c1…` / `5a7baa3f…` / `699905f4…`）不同，属打包非确定性；
  **设备安装与回读以本次实际字节为准**（安装工具按本次 APK 摘要校验，且 A-FINAL 的 `base.apk` 已从设备拉回并复核）。

---

## 2. 宿主机验证（本次实际执行，非引用实现记录）

```bash
cd dengbei_care
./gradlew clean :app:assembleDebug :app:assembleAtest :app:testDebugUnitTest :app:testAtestUnitTest --offline
./gradlew :app:assembleRelease -x lintVitalAnalyzeRelease -x lintVitalReportRelease -x lintVitalRelease --offline
```

| 项 | 实际结果 | 证据 |
|---|---|---|
| clean 构建 | **BUILD SUCCESSFUL in 19s**，85 tasks executed | `10_host_clean_build.log` |
| `testDebugUnitTest`（A-FINAL 变体） | 47 套件 / **401 项 / 0 失败 / 0 错误 / 0 跳过** | `11_unit_test_summary.txt` |
| `testAtestUnitTest`（A-TEST 变体） | 48 套件 / **422 项 / 0 失败 / 0 错误 / 0 跳过**（含 `AtestFeedCommandTest`、`AtestExclusionVerificationTest`） | 同上 |
| Kotlin 告警 | 去重 **10 条**，全部在既有文件；`src/atest`、`src/testAtest` **0 条**（与上一基线同一批） | `12_kotlin_warnings.txt` |
| release 构建 | **BUILD SUCCESSFUL in 10s**，43 tasks（离线缺 lint 工件，沿用既有排除） | `13_release_build.log` |
| 源码静态核查 | 全部 PASS：入口只在 `src/atest`、`main` 无 `TestFeed*/atest` 引用、`processTemperatureHumidityData` 生产调用点 2 处均不传 `skipCloudUpload`、上传门控、A-TEST 调用点传 `true`、atest 清单仅一个 receiver、buildType 配置 | `30_static_checks.txt` |
| BuildConfig 值 | debug/release `ATEST_INGEST=false`；atest `ATEST_INGEST=true`、`VERSION_NAME=1.9-atest` | `33_buildconfig_values.txt` |

### 2.1 A-FINAL 排除（构建产物字节 + 设备实际 APK）

| 检查 | debug | release | 设备拉回的 A-FINAL `base.apk` | atest |
|---|---|---|---|---|
| 清单 receiver | 9，`atest` 命中 0 | 9，0 | 9，0 | 10，含 `com.jinyuni.dengbei_care.atest.TestFeedReceiver`（exported=true） |
| dex `com/jinyuni/dengbei_care/atest` | 0 | 0 | 0 | 28 |
| dex `TestFeedReceiver` / `AtestFeedCommand` | 0 / 0 | 0 / 0 | 0 / 0 | 24 / 20 |
| dex `…atest.ENABLE` / `…atest.FEED` | 0 / 0 | 0 / 0 | 0 / 0 | 1 / 1 |
| `ATEST_FEED` / `ATEST_ENABLE` 字面量 | 0 / 0 | 0 / 0 | 0 / 0 | 8 / 1 |
| `ATEST_INGEST` 字段名 | 1（值 false） | 1（值 false） | 1（值 false） | 1（值 true） |

- 证据：`22_dex_markers.txt`、`23_manifest_summary.txt`、`23x_manifest_receivers_detail.txt`、`54_device_afinal_apk_scan.txt`。
- 说明：TD 中的逻辑名 `TEST_FEED_READING` 在实现中对应 action `com.jinyuni.dengbei_care.atest.FEED`；
  两种包都**不含**该字面量，A-FINAL 对两个实际 action 串与入口类均为 0。
- A-FINAL 的 `ATEST_INGEST` 只有 buildConfig **字段名**（恒 false，`main` 无引用）；不构成测试入口。

---

## 3. 真机安装与受控入口启用（A-TEST `8f94aa71…`）

| 步骤 | 实际观察 | 证据 |
|---|---|---|
| 覆盖安装 A-TEST | `versionName=1.9-atest`、code 10、同 applicationId、同 debug 签名；数据保留 | `43_install_identity_atest.json` |
| 启动 App / 服务 | pid `18888`，`MqtttService` 前台运行 | `24_services_before_functional.txt` |
| 未 `ATEST_ENABLE` 前注入 | `ATEST_FEED reject reason=not_enabled seq=ne01` | `20_l_not_enabled.txt` |
| `ATEST_ENABLE` | `ATEST_ENABLE ok ingest=true` | `21_A_enable_logcat.txt` |
| 服务未运行 | 进程在、`dumpsys activity services` 为 `(nothing)` 时注入 → `reason=service_not_running` | `23_l_feed_service_not_running.txt` |
| 进程死亡后 | `force-stop` + 重启 App 后未重新 ENABLE → `reason=not_enabled`；重新 ENABLE 后恢复接受 | `22_P1/P2/P3_*` |

---

## 4. 输入校验矩阵（真机逐项注入）

每次注入单独清空并保存 logcat；`seq` 见下表。完整原命令与回执见 `21_validation_matrix_summary.txt` 与 `21_*_*.txt`。

| # | 输入 | 期望 | 实际日志 | 结论 |
|---|---|---|---|---|
| 1 | 缺 `dev_id` | bad_dev_id | `reject reason=bad_dev_id seq=bad1` | PASS |
| 2 | `dev_id=6A002C0`（7 位） | bad_dev_id | `reason=bad_dev_id seq=bad2` | PASS |
| 3 | `dev_id=6A002C0G`（非 HEX） | bad_dev_id | `reason=bad_dev_id seq=bad3` | PASS |
| 4 | `dev_id=12345678`（未绑定） | unbound | `reason=unbound seq=unb1` | PASS |
| 5 | 缺 `t_x10` | missing_t | `reason=missing_t seq=mt1` | PASS |
| 6 | 缺 `h_x10` | missing_h | `reason=missing_h seq=mh1` | PASS |
| 7 | `t_x10=-401` | t_out_of_range | `reason=t_out_of_range seq=tl1` | PASS |
| 8 | `t_x10=1001` | t_out_of_range | `reason=t_out_of_range seq=th1` | PASS |
| 9 | `h_x10=-1` | h_out_of_range | `reason=h_out_of_range seq=hl1` | PASS |
| 10 | `h_x10=1001` | h_out_of_range | `reason=h_out_of_range seq=hh1` | PASS |
| 11 | `time_sec=now-3601` | time_out_of_window | `reason=time_out_of_window seq=tw1` | PASS |
| 12 | `time_sec=now+60` | time_out_of_window | `reason=time_out_of_window seq=fut60` | PASS |
| 13 | 合法 `t=300 h=500 time=now`（守护关） | accept | `accept dev=6A002C00 … seq=mvalid` | PASS |
| 14 | 同一设备时间递减（`now-10`） | time_decreasing | `reason=time_decreasing seq=mdec` | PASS |
| 15 | 边界 `t=-400 h=0` | accept | `accept … t=-400 h=0 seq=bndlo` | PASS |
| 16 | 边界 `t=1000 h=1000` | accept | `accept … t=1000 h=1000 seq=bndhi` | PASS |
| 17 | `--es t_x10 abc`（类型错误） | 拒绝、不崩溃 | `reason=t_out_of_range seq=mtype`（见 §7.2） | PASS（拒绝） |
| 18 | 未知 action | 拒绝、不崩溃 | `reason=unknown_action action=…atest.UNKNOWN` | PASS |
| 19 | 窗口内边界 `time=now-3595` | accept | `accept … time=1796164050 seq=edge1` | PASS |

- 全部拒绝项在对应 logcat 中**没有** `AlarmEpisode`/`DataProcessor` 处理行；矩阵期间 `FATAL EXCEPTION`/`ANR in` 均为 0；
  最终本地库中不存在这些被拒时刻的读数或报警行（见 §5.1 DB 证据）。未启用/未运行/未绑定/格式/范围/时间错误均逐项给出原因。
- 说明（时序复核）：首轮用 `time_sec=now+1` 时，因广播处理晚于取值约 1 s，校验时已不晚于 `now`，被接受（`seq=tw2`）；
  随后以 `now+60` 重测，正确拒绝（§4 #12）。这是测试取值时序问题，不是产品缺陷，已如实保留两份证据。

---

## 5. 合法注入的生产处理链与副作用（真机，L1/L2a）

守护通过首页「启动」按钮开启（`measure_state=stopping`，`startData=1`），期间不修改任何阈值/开关。

### 5.1 下降 / 超限 / 紧急

| 场景 | 注入（time_sec, t_x10, h_x10） | 实际判定/副作用 | 本地库 `alarm_events` | UI |
|---|---|---|---|---|
| 下降基准 | `now-360, 345, 600` | `reason=NO_ALARM`，读数入库 | — | 同一 `updateDeviceReading` 路径；未逐次截图 |
| 下降当前 | `now, 310, 550` | `DROP`；`AlarmEpisode key=DROP\|310\|550 reason=FIRE fire=true fired=false suppressed=switches_off` | `drop / 温度湿度下降报警` @1796167775 | 同一路径；最终卡片 37.0°C/60% |
| 超限 | `now, 360, 550` | `THRESHOLD`；`AlarmEpisode …THRESHOLD\|360\|550 … reason=FIRE` | `threshold / 温湿度超限报警` @1796167798 | 同一路径；最终卡片 37.0°C/60% |
| 紧急 | `now, 700, 500` | `EMERGENCY`（>65 ℃）；紧急块调用 `VibrationPlayer`/`RingtonePlayer.startAlarm`、`NotificationAudit preflight/post result=ok` | `emergency / 紧急报警，温度超过65度，谨防火灾` @1796167809 | 详情页 `最新读数：70.0°C / 50%（刚刚） · 高温` |

证据：`31_*`（下降）、`32_*`（超限）、`33_*`（紧急）、`34_ui_after_emergency.xml`、`40_db_after_all_query.txt`、`41_ui_home_after_y.xml`。
`40_db_after_all_query.txt` 显示与注入时刻一一对应的读数行（34.5/60、31.0/55、36.0/55、70.0/50、37.0/60）与
`drop/threshold/emergency` 报警行；守护关闭期间的 `y` 未写入读数（符合 `storeflag` 门控），但报警事件按既有语义记录。

紧急副作用随后通过点击页面触发既有 `AlarmSilencer`：
`silence source=activity_touch ringtoneStopped=true vibrationCancelAttempted=true elapsedMs=84`（`33b_l_after_tap_silence.txt`）。

### 5.2 SW-GRD-02：`x → 停止 → y≠x → floor → 启动 → 消费 y`

| 步骤 | 操作 | 实际观察 | 证据 |
|---|---|---|---|
| x | 守护开，注入 `t=360 h=550` | `THRESHOLD`，`reason=FIRE fire=true` | `32_l_threshold.txt` |
| 停止 | 首页「停止」 | `measure_state=starting`，episode key 清空（`v1\|\|0\|<lastSideEffectAt>\|…`），`lastSideEffectAt` 保留 | `35_prefs_guard_off.txt` |
| y≠x | 守护关，注入 `t=370 h=600` | `key=THRESHOLD\|370\|600 reason=GUARD_OFF fire=false`，无副作用、无读数入库 | `36_l_y_guard_off.txt`、`36_prefs_after_y_off.txt` |
| floor | 计算 `now - lastSideEffectAt` | `7,506,042 ms ≥ 900,000 ms`（floor 已满足） | `36_floor_check.txt` |
| 启动 | 首页「启动」 | episode key 再次清空；`measure_state=stopping` | `37_prefs_guard_on_again.txt` |
| 消费 y | 注入 `t=370 h=600`（`time_sec` 递增） | `reason=FIRE fire=true`（`fired=false suppressed=switches_off`） | `38_l_y_guard_on.txt` |
| 同 key 再注入 | 注入同值 `y` | 仍为 `reason=FIRE`（未消耗，因用户开关 0/0；见 §7.4） | `39_l_y_again.txt` |

结论：`x→停止→y≠x→floor→启动→消费 y` 序列在真机可完整驱动并被 App 读取级观察到（**L1/L2a**）；
未使用参数变化或同缓存复读替代新值。

### 5.3 上传与链路隔离

| 检查 | 实际结果 | 证据 |
|---|---|---|
| 注入读数进入待发箱 | `pending_uploads` 计数注入前后均为 **0**；注入的 `(dev,time)` 不在其中 | `40_db_after_all_query.txt` |
| `/upload_data` 请求 | 注入窗口内无 App 侧 `enqueue`/`CloudUpload`/`upload_data` 日志 | `3*_l_*.txt` 检索为空 |
| BLE/GATT/433 流量 | 注入窗口内无本 App（pid 18888/18785/18283）的 GATT/读取/扫描日志；系统蓝牙扫描来自 `com.xiaomi.bluetooth` | 同上 |
| GatewayReadState | `GatewayReadState` 为纯逻辑 object，注入路径不引用；静态核查确认 `processTemperatureHumidityData` 无该引用 | `30_static_checks.txt` |
| 生产调用点 | 仅 BLE `:1036` 与 MQTT `:1836` 两处，均使用默认 `skipCloudUpload=false`；上传门控 `humistartflag == 1 && !skipCloudUpload` | `30_static_checks.txt` |

---

## 6. A-FINAL 恢复与设备回读

| 步骤 | 实际观察 | 证据 |
|---|---|---|
| 恢复守护为测试前状态 | `measure_state=starting`（停止）；`finish_guard_time` 由测试前 05:26:15 变为 07:32:12（应用正常写入） | `42_prefs_after_tests.txt` |
| 重装 A-FINAL（debug） | `versionName=1.9`、code 10、SHA-256 **`cd8c1d49…7213`**，与宿主机 APK 一致 | `44_install_identity_afinal_debug.json` |
| 设备实际 `base.apk` 拉回 | 10,399,836 B，SHA-256 `cd8c1d49…7213`；清单 receiver 9、`atest` 命中 0；dex 测试入口标记全 0 | `53_device_base_afinal.apk`、`54_device_afinal_apk_scan.txt` |
| 设备包状态 | `versionName=1.9`、`lastUpdateTime 07:32:28`；`dumpsys package` 中 `TestFeedReceiver` 命中 0 | `50_package_after_afinal_install.txt` |
| A-FINAL 入口不可用 | 对 `…/.atest.TestFeedReceiver` 发送 ENABLE/FEED 后无任何 `AtestFeed` 日志、应用无崩溃 | `51_*` |
| A-FINAL 正常启动 | pid 存在、`MqtttService` 前台服务运行；`FATAL EXCEPTION`=0、`ANR in`=0 | `55_*` |

---

## 7. 局限、偏差与未执行（如实披露）

1. **服务实例重建复位未直接触发**：`MqtttService` 未导出，ADB（shell）`am stopservice`/`am startservice` 分别返回
   `Error stopping service` 与 `Requires permission not exported`；`run-as` 调 `am stopservice` 被 MIUI
   `INTERACT_ACROSS_USERS_FULL` 拒绝（`56_*`）。因此“进程存活、仅服务实例重建”的复位分支 **NOT EXECUTED**，
   仅有代码静态核查（`WeakReference` 实例变化检测）。**进程死亡后复位已实测**（§3），这是本应用实际可达的重启路径。
2. **extras 类型错误的实际原因串**：`--es t_x10 abc` 时 `Intent.getIntExtra` 返回默认值 `Int.MIN_VALUE`，
   实际日志为 `t_out_of_range` 而非实现记录设想的 `bad_extra_type`。行为仍是“拒绝 + 记录原因 + 不崩溃 + 无副作用”，
   但原因串与实现记录不一致，已按实际记录。
3. **`dev_id` 大小写**：契约文字为“8 位 HEX 大写”。实现接受小写/前后空白并规范化为大写后再校验与落库；
   实测 `6a002c00` → `accept dev=6A002C00`（`21_B15_lowercase_dev_logcat.txt`）。这是宽松解析，不改变绑定身份与
   非递减键；但与字面“大写”要求存在偏差，供设计与实现评估（未据此判失败）。
4. **普通报警副作用被用户开关 0/0 抑制**：`zhendongalarm=0`、`xianglingalarm=0`（测试前既有）。
   普通 `DROP/THRESHOLD` 的 episode 决策为 `FIRE`，但按生产语义 `fired=false suppressed=switches_off`，
   因此不产生铃声/振动/通知，也**不消耗** episode，同 key 再注入仍为 `FIRE` 而非 `EPISODE_ALREADY_ALARMED`。
   这与 BLE 生产路径行为一致；`EPISODE_ALREADY_ALARMED` 分支由宿主机单测覆盖，真机未构造（未修改用户开关）。
5. **边界测试的意外副作用**：`t_x10=1000`（100 ℃）是合法范围边界但 >65 ℃，在边界接受测试中触发了紧急铃声/振动/通知；
   已通过页面点击触发 `AlarmSilencer` 停止（§5.1）。同批 `t_x10=-400`（-40 ℃）触发 `THRESHOLD`。两次读数当时守护关闭，
   未写入温度表，但按既有语义各自写入 `alarm_events`（threshold/emergency @1796167645）。
6. **测试数据未清理**：按 TD-MOB-001 §3.5/§8 与“卸载/清理需授权”，本次只读记录、未清空：
   本地库新增 6 条注入读数（1796167415、1796167775、1796167798、1796167809、1796167873、1796167881）与
   对应 `alarm_events`；`alarm_episode_6A002C00` 的 key 被测试会话清空（`lastSideEffectAt` 保留）。
   清理/保留需人工授权；测试参数（阈值、开关、绑定）未修改。
7. **A-TEST 结论不跨字节移交**：测试后已重装 A-FINAL 并从设备实际 `base.apk` 回读摘要与排除结果；
   本报告不把 A-TEST 的注入结果当作 A-FINAL 或真实链路通过。
8. **非确定打包**：同一源码提交重建的 APK 摘要与实现记录不同；已以设备实际安装/回读字节为准。

---

## 8. 验收项对照

| 验收项 | 结果 | 证据 |
|---|---|---|
| atest 独立构建、1.9-atest、同 applicationId、debug 签名；A-FINAL 清单/dex 无测试入口 | **PASS**（宿主机 + 设备实际 APK） | §1、§2.1、§6 |
| 入口只在 `src/atest`；main 无引用；默认关闭；进程启动须 ENABLE；进程死亡复位 | **PASS**（服务实例重建分支未直接触发，见 §7.1） | §2、§3、`30_static_checks.txt` |
| 校验 dev_id/范围/时间/绑定/服务；非法逐项拒绝、不崩溃、无副作用 | **PASS** | §4 |
| 合法注入同一 `processTemperatureHumidityData` 路径；日志含 dev/值/时间/seq；无 BLE/GATT/433、不改 GatewayReadState | **PASS（App 读取级）** | §5 |
| `skipCloudUpload` 默认 false；BLE/MQTT 调用点不变；仅 atest 传 true；不入待发箱、不访问 `/upload_data` | **PASS** | §2、§5.3 |
| 驱动 SW-GRD-02 / 下降 / 超限 / 紧急；结论只标 L1 | **PASS（L1/L2a；普通副作用受用户开关抑制，见 §7.4）** | §5.1、§5.2 |
| 宿主机校验矩阵/静态检查/全部用例/clean assembleDebug/无新增告警/提交与 APK 身份 | **PASS** | §1、§2 |
| 真机安装 A-TEST、记录身份/ENABLE/seq/logcat；恢复并重装 A-FINAL 回读身份 | **PASS**（测试数据保留待授权清理） | §3、§6、§7.6 |
| 不改变正式包行为/权限/BLE/上传契约/阈值文案/SQLite v3/既有 Prefs 键 | **PASS**（权限差异空、未见行为变化；测试写入的守护状态已恢复） | §1、§2、§6、§7.6 |

---

## 9. 证据索引（`evidence/android_controlled_reading_input_verify_20261202/`）

| 文件 | 内容 |
|---|---|
| `00_baseline.txt` | 起始提交 `7d2943e` 与工作区状态 |
| `01_device_sdk.txt` | API 29 / Redmi 8A |
| `02_package_before_install.txt`、`03_prefs_before_install.txt`、`04_process_before.txt`、`05_db_before.sqlite` | 安装前设备状态与 prefs/DB 快照 |
| `10_host_clean_build.log`、`11_unit_test_summary.txt`、`12_kotlin_warnings.txt`、`13_release_build.log` | 宿主机构建、单测、告警、release |
| `20_apk_identity.txt`、`21_badging_*.txt`、`22_dex_markers.txt`、`23_manifest_summary.txt`、`23x_manifest_receivers_detail.txt`、`24_permission_diff.txt`、`30_static_checks.txt`、`33_buildconfig_values.txt` | 三包身份与 A-FINAL 排除 |
| `21_validation_matrix_summary.txt`、`21_*_broadcast.txt`、`21_*_logcat.txt` | 真机输入校验矩阵 |
| `22_reset_and_boundaries_summary.txt`、`22_*` | 时间/范围边界、进程/服务复位尝试 |
| `23_*` | 服务未运行拒绝 |
| `24_*`、`25_*`、`26_*` | 功能测试前状态与 ENABLE / 守护开启 |
| `31_*`（drop）、`32_*`（threshold）、`33_*`（emergency）、`33b_*`（静音）、`34_ui_after_emergency.xml` | 三类报警真机证据 |
| `35_*`–`39_*` | SW-GRD-02 序列与 floor / 同 key 复注入 |
| `40_db_after_all.sqlite`、`40_db_after_all_query.txt`、`41_ui_home_after_y.xml` | 本地库与首页卡片最终状态 |
| `42_prefs_after_tests.txt` | 测试后 prefs（守护已恢复停止） |
| `43_*`、`44_*` | A-TEST / A-FINAL 安装身份回读 |
| `50_*`、`51_*` | A-FINAL 包身份与测试入口不可用 |
| `53_device_base_afinal.apk`、`54_device_afinal_apk_scan.txt` | 设备实际 A-FINAL APK 复核 |
| `55_*` | A-FINAL 启动与无崩溃 |
| `56_*` | 服务停止尝试被平台拒绝的原始错误 |
| `collect_host_evidence.py`、`run_validation_matrix.sh`、`run_reset_boundary_checks.sh`、`query_db.py`、`scan_pulled_afinal.py` | 本次可复跑测试脚本 |

---

## 10. 结论

- **TEST_PASS**：本工作项要求的 A-TEST 受控读数入口在当前源码提交与当前构建上可独立构建、默认关闭、
  校验/拒绝与合法注入路径均按契约工作；合法读数复用 `processTemperatureHumidityData` 并跳过云上传；
  SW-GRD-02、下降、超限、紧急均被 App 读取级实际观察；A-FINAL（debug/release）与设备实际安装包均无测试入口。
- 结论层级固定为 **App 读取级（AA-007 的 L1；TD-MOB-001 的 L2a）**：不证明传感器采样、433/BLE/GATT 传输、
  网关判定或真实保温刺激；A-TEST 结论不跨字节移交给 A-FINAL。
- 未直接触发“仅服务实例重建”的复位分支（平台限制，见 §7.1）；普通报警的响铃/振动/通知副作用受用户既有开关 0/0 抑制
  （与生产语义一致，见 §7.4）；测试数据清理需授权（§7.6）。
