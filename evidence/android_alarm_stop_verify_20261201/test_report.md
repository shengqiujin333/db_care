# 软件验证报告：AA-007 A-1（D1/D3）取消当前报警

- 工作项：`dengbei14/android/alarm-stop-cancel/v1`
- 被测对象：Android App `com.jinyuni.dengbei_care` 修复版（源码提交 `e7206c5`，[role:android_engineer] Update project work）
- 验收来源：`EV-SW-ALM-20261127 §4 D1/D3`、`TD-SW-ALM-001 SW-STP-01/02`、当前任务 acceptance
- 验证方式：真机（Redmi 8A / Android 10 / API 29 / serial `12f046690506`）实际安装并运行本轮 APK；宿主机独立复跑；源码静态核查
- 结论：**TEST_PASS（限本轮 APK 与下列已测范围）**。真实 >65 ℃ 紧急刺激与“进程重启后空缓存取消震动”的真机项未执行，详见 §8；其源码语义已核查。

---

## 1. 被测版本与设备身份

| 项 | 值 | 证据 |
|---|---|---|
| 源码提交 | `e7206c5`（`[role:android_engineer] Update project work`），相对 `244b999` 的交接修改 | `git show --stat e7206c5` |
| APK | `dengbei_care/app/build/outputs/apk/debug/app-debug.apk`（交接构建） | `190_tested_app-debug.apk`（测试前原样保存） |
| APK SHA-256 | `3220d5cc45bfde60e89c683fa358f54f7ebe8b14f12528b4850cacb28c497c21`（10,373,500 B） | `02_device_apk_sha.txt` |
| 设备侧 base.apk | `/data/app/com.jinyuni.dengbei_care-AYHePkbAYqdyq3PFdx-Qww==/base.apk`，SHA-256 与交付 APK **完全一致** | `01_pm_path.txt`、`02_device_apk_sha.txt` |
| versionCode/Name | 10 / 1.9 | `03_pkg_after_install.txt`、`140_aapt_badging.txt` |
| 签名 | Android Debug；cert SHA-256 `773e4ef63f06b85b2a1d20fd65a8df6b8dfafce1a41fcb2adddfd513b08d9255`；v2 通过 | `141_apksigner.txt` |
| 安装方式 | `install -r` 覆盖安装（保留应用数据），安装后工具核对包名/版本/SHA | 安装工具回执 |
| 设备 | Redmi 8A `olivelite`，Android 10 / API 29，720x1520 | `android_test ui_info` |

> 独立 clean 重建：`./gradlew clean :app:assembleDebug --offline` BUILD SUCCESSFUL（13 s，36 tasks），编译告警 10 条，与 AB-004 基线 10 条一致、无新增；重建产物 SHA-256 为 `d960db24…`（打包非位级可复现，与交接 APK 差 24 B）。**真机结论只引用设备上已核验的 `3220d5cc…`**，不把重建产物当作已测对象。日志：`191_independent_clean_assembleDebug.log`。

## 2. 环境与刺激

- 网关：`gateway_ble_addr=84:C2:E4:03:02:02`；App 日志 GwID `B1:17:9C:7A:4E:E0`，dev=1，valueSize=160，MTU=240。
- 真实缓存读数：`T=21.9 °C / H=35.1 %`（固定缓存值）；默认阈值 `tempmin=29 / hummin=40 / tempmax=35 / hummax=75`，因此普通“温湿度超限报警”（低于下限）真实触发，铃声为系统默认闹铃（MediaPlayer 循环），震动为 `Waveform{[0,500,1000], mRepeat=0}`。
- 报警开关：测试前通过“设定→报警方式”将 `zhendongalarm/xianglingalarm` 置 1（初始为 0），测试过程中保持 1；测试结束恢复 `guardtime=8`，守护关闭（`measure_state=starting`）。
- 触发读取：进入“我的→网关与上传设置→保存网关地址”，App 发送既有 `GATEWAY_CHANGED` 动作触发立即 BLE 读取；该动作会真实读网关并走产品报警链路，不是 mock。多次失败时重复触发/等待 180 s 自动节拍。
- 动作注入：停止按钮与空白区域使用 `adb shell input tap x y` 在**实际 UI dump 得到的控件/区域坐标**上产生真实触摸；停止按钮坐标 `[528,199][704,295]` 中心 `(616,247)`，点击前截图确认按钮文字为“停止”。
- 证据采集：`dumpsys vibrator`（`mCurrentVibration`）、`dumpsys audio`（活跃 players 中 App 的 MediaPlayer）、`uiautomator dump`、`screencap`、`run-as cat shared_prefs/MyPrefs.xml`、`logcat -v time`；动作并发采集点击前、点击后 +0/1/2/5/30 s。

> 说明：BLE 读取成功率受网关/无线环境影响，部分轮次 5 次连接均未收到 MTU 回调；这些轮次不作为功能结论，仅保留在日志与触发记录中。所有 PASS 结论均对应“报警实际进行中”的原始 `dumpsys`/音频/日志。

## 3. SW-STP-01：报警中点击“停止”

| 项 | 结果 | 证据 |
|---|---|---|
| 点击前报警进行中 | `mCurrentVibration=startTime 23:09:38, opPkg=com.jinyuni.dengbei_care`；`MediaPlayer ID:2159 state:started`；卡片“警告/温湿度超限报警”，按钮“停止” | `100_T1_pre_vibrator.txt`、`101_T1_pre_audio.txt`、`102_T1_pre_click.png` |
| 点击时刻 | 23:09:40.326（`activity_touch`）→ 23:09:40.402（`stop_button`）→ 23:09:40.434（`service_guard_stop`） | `117_T1_success_logcat.txt` |
| ≤2 s 静音 | 点击后立即 `mCurrentVibration=null`；+1 s 起 App MediaPlayer 已不在活跃列表 | `103_T1_t0_vibrator.txt`、`104_T1_t1_vibrator.txt`、`105_T1_t1_audio.txt`、`110_T1_t5_vibrator.txt`、`113_T1_t30_vibrator.txt` |
| 按钮/状态 | +30 s 按钮“启动”、`measure_state=starting`、`finish_guard_time=2026-12-01 23:09:40` | `115_T1_t30_ui.xml`、`116_T1_t30_prefs.xml` |
| 再次启动恢复守护 | 点“启动”后按钮“停止”、`measure_state=stopping`、`finish_guard_time=2026-12-02 07:12:50` | `124_T1_restart_guard_prefs.xml`、`125_T1_restart_guard_ui.xml` |
| 参数/开关 | `guardtime=8、tempmin=29、hummin=40、zhendongalarm=1、xianglingalarm=1` 未变 | `116_T1_t30_prefs.xml` |
| 崩溃/ANR | 无 FATAL/ANR | `117_T1_success_logcat.txt`、`230_crash_buffer.txt`（空） |

结论：**PASS**。`AlarmSilencer` 在该次点击由 `activity_touch`、`stop_button`、`service_guard_stop` 三个入口先后执行，铃声与震动均实际停止；停止后再次启动可恢复守护。

## 4. SW-STP-02：四类空白区域取消（守护保持）

四次测试均在新进程（`am force-stop` 后重启，重置进程内 900 s 节流）中取得真实报警；动作前最后一次触摸均在报警开始之前，报警开始后到本次点击之间无其他 `activity_touch`。

| 区域 | 坐标 | 报警/点击 | 点击后 | 守护/参数 | 证据 |
|---|---|---|---|---|---|
| 卡片下方空白 | (360,950) | 读取 23:40:17.990；点击 23:40:19.716（`activity_touch` elapsed 96 ms） | `mCurrentVibration=null`；+1 s 无 App MediaPlayer；停留首页 | `measure_state=stopping` 不变，`finish_guard_time` 不变 | `T2R_pre_vibrator.txt`、`T2R_logcat.txt`、`T2R_t0/t1/t30_vibrator.txt`、`T2R_t1_audio.txt`、`T2R_t2.png`、`T2R_t30_prefs.xml` |
| 标题栏空白 | (360,250) | 读取 23:50:06.012；点击 23:50:08.106（elapsed 289 ms） | 同上；停留首页 | 同上 | `T3_pre_vibrator.txt`、`T3_logcat.txt`、`T3_t0/t30_vibrator.txt`、`T3_t1_audio.txt`、`T3_t2.png`、`T3_t30_prefs.xml` |
| 内容顶部窄条（“网关已连接”状态条） | (360,350) | 读取 23:54:52.760；点击 23:54:55.056（elapsed 88 ms） | 同上；停留首页 | 同上 | `T4_pre_vibrator.txt`、`T4_logcat.txt`、`T4_t0/t30_vibrator.txt`、`T4_t1_audio.txt`、`T4_t2.png`、`T4_t30_prefs.xml` |
| 列表空白 | (360,1250) | 读取 23:57:48.555；点击 23:57:50.842（elapsed 89 ms） | 同上；停留首页 | 同上 | `T5_pre_vibrator.txt`、`T5_logcat.txt`、`T5_t0/t30_vibrator.txt`、`T5_t1_audio.txt`、`T5_t2.png`、`T5_t30_prefs.xml` |

补充：首轮按旧布局坐标 (360,900) 点击时，数据加载后卡片实际范围已扩展到 `[24,408][696,851+]` 附近，该点击命中卡片并进入详情页（见 `T2_t2.png`）；这作为“卡片点击仍进入详情”的正向回归证据保留，**不作为空白区域通过证据**，随后改用 (360,950) 重测通过。

结论：**PASS**。四类空白区域均在报警进行中实际静音，守护状态与参数未被改变，页面未误跳转。

## 5. 无报警时幂等与“停止/启动”原逻辑

| 操作 | 观察 | 证据 |
|---|---|---|
| 无报警点“停止” | `activity_touch`+`stop_button`+`service_guard_stop`，无异常；`measure_state=stopping→starting`，`finish_guard_time=23:44:22`，参数/开关不变 | `180/181_prefs`、`182_after_stop_ui.xml`（按钮“启动”）、`187_noalarm_logcat.txt` |
| 无报警点空白 (360,950) | 仅 `activity_touch`；`measure_state`/`finish_guard_time`/参数完全不变 | `183_after_blank_prefs.xml`、`184_after_blank_ui.xml`（按钮仍“启动”） |
| 再点“启动” | `measure_state=stopping`，`finish_guard_time=2026-12-02 07:44:32`，按钮“停止” | `185_guard_restart_prefs.xml` |
| 数据库 | 上述操作前后 `temperature=12、alarm_events=97、pending_uploads=0` 完全一致 | `160_db_before_nornal.db`、`188_db_after_noalarm.db` |
| 崩溃/ANR | 无 | `187_noalarm_logcat.txt`、`230_crash_buffer.txt` |

结论：**PASS**。

## 6. 守护倒计时到期（经停止分支）

- 前置：将 `guardtime` 暂设为 `0.05`（180 s）以可在一次会话内观察到期；**起点后不再切换页面**（避免导航销毁 HomeFragment 视图导致计时器重建），等待 180 s 自动读取触发报警。
- 执行：00:09:36 启动守护 → 00:10:20 真实读取触发报警（震动 startTime 00:10:20，MediaPlayer 活跃，见 `T6_alarm_vibrator.txt`、`T6_alarm_audio.txt`、`T6_alarm.png`）→ 00:12:36 倒计时到期。
- 到期日志：`00:12:36.206 AlarmSilencer: silence source=stop_button`、`00:12:36.218 silence source=service_guard_stop`（与点击停止路径**同两条入口日志**，且无 `activity_touch`）。
- 到期后：`mCurrentVibration=null`；`measure_state=starting`、`finish_guard_time=2026-12-02 00:12:36`（`T6_post_prefs.xml`、`T6_post1/5_vibrator.txt`）。
- 观察：00:11:18.754 存在一次**非本次测试注入**的 `activity_touch`（本次测试在该时刻没有任何输入命令），先于到期把当前铃声/震动取消（`T6_logcat.txt`）；因此“到期时仍有报警”的动态阶段被该外部触摸提前终止。但到期分支本身执行了与点击停止完全相同的 `stop_button`+`service_guard_stop`，且 SW-STP-01 已证明该分支实际静音，故“倒计时到期与点击停止行为一致”成立。
- 测试后将 `guardtime` 恢复为 `8`。

结论：**PASS（一致性）**；另记录环境异常：测试期间出现过无法归因的触摸注入（00:11:18 等），不属于本轮任何测试命令，未作为产品证据使用。

## 7. 宿主机、静态检查与正式包隔离

| 项 | 结果 | 证据 |
|---|---|---|
| 全量宿主机单测（独立强制重跑） | BUILD SUCCESSFUL；**40 suites / 307 tests / 0 failure / 0 error / 0 skipped**；`--rerun-tasks` 实际执行 25 tasks | `151_independent_unit_tests_rerun.log` |
| clean assembleDebug | BUILD SUCCESSFUL（13 s，36 tasks executed）；10 条编译告警，与 AB-004 基线一致，无新增 | `191_independent_clean_assembleDebug.log` |
| 静态核查四个入口与放行 | `AlarmSilencer` 同时调用两个播放器并 catch Throwable；Home 停止分支先取消后发 intent，倒计时 `onFinish→callOnClick` 复用同一分支；Service `guardaction=="0.0"` 调用 `service_guard_stop`；`BaseActivity.dispatchTouchEvent` 在 ACTION_DOWN 取消后 `return super.dispatchTouchEvent(ev)`，旧 `onTouchEvent` 已移除；`VibrationPlayer.stopVibration` 总是重新解析系统服务；`RingtonePlayer` 启停同步、释放旧实例、stop 后置空 | `200_static_check.md` |
| 正式包隔离 | `aapt2 dump badging` 与 AB-004（`43906509…`）**逐行一致**（空 diff）：权限/组件/versionCode/Name 未变；无新增测试组件或导出组件；新增 `AlarmSilencerItem001VerificationTest` 仅位于 `app/src/test`，不进入 APK | `140_aapt_badging.txt`、`142_badging_diff_vs_AB004.txt`、`200_static_check.md` |
| 范围未变 | 提交仅改动 `AlarmSilencer.kt`(新)/`BaseActivity.kt`/`MqtttService.kt`/`RingtonePlayer.kt`/`VibrationPlayer.kt`/`HomeFragment.kt` + 测试/证据；未改 `AndroidManifest.xml`、`build.gradle.kts`、BLE/AES/topic/upload_data/SQLite/告警阈值与文案/`alarm_events`/180 s 节拍 | `git show --stat e7206c5`、`200_static_check.md` |
| 修复版 APK 身份 | 新 SHA-256 `3220d5cc…`，不复用旧包 `80232c50…`（设备旧包）或 AB-004 `43906509…` | `02_device_apk_sha.txt` |

## 8. 未执行项与边界

1. **真实 >65 ℃ 紧急报警的“下一次读取仍提醒”**：当前现场只有网关固定缓存 `21.9/35.1`，用户明确不能调温；无固件注入测试构建。**未执行真机刺激**。源码核查：提交未改 `AlarmEvaluator`/紧急分支（`MqtttService.kt:1135-1147`），紧急路径不读 `lastAlarmTime`、不受 900 s 节流；`AlarmSilencer` 只调用两个播放器的停止方法、不写任何抑制状态。因此“点击停止不会永久关闭紧急提醒”的约束成立；但未产生真实 >65 读数，真机行为未核验。
2. **进程重启/服务重建后空缓存取消系统震动**（metadata 异常目标）：4 次 BLE 触发轮次均未获得报警（连接未收到 MTU 回调），未能在真机上构造“报警中强制停止进程→重启→点击取消”的场景。源码核查 `VibrationPlayer.stopVibration` 不依赖非空 `vibrator` 缓存、总是重新解析并 `cancel()`（`200_static_check.md §5`）。该真机项 **NOT EXECUTED**。
3. 测试期间出现无法归因的系统/外部触摸注入（如 00:11:18、以及早期 22:51/23:00 的触摸），不属于本轮脚本命令；所有 PASS 均以“报警开始后至本次受控点击前无其他 `activity_touch`”的日志时序确认，未用该异常作为结论。
4. 既有 BLE 连接成功率偏低（部分轮次 5 次尝试均无 MTU 回调）、测试机 MIUI 通知/手势行为，均按环境观察记录，不据此判定产品缺陷。

## 9. 结论

在当前有效范围（本轮 APK `3220d5cc…`、真实网关缓存触发的普通超限报警、SW-STP-01/02、四类空白区域、无报警幂等、倒计时到期分支、宿主机与静态核查）内，验收项全部满足，**TEST_PASS**。第 8 节两项未执行/未核验已如实列出，不能据此声称紧急真机行为或进程重启真机场景已通过；本次 PASS 不覆盖这两项动态证据。
