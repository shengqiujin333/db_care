# Android 实现记录：AA-007 A-1 停止/静音（D1 + D3）

- 工作项：`dengbei14/android/alarm-stop-cancel/v1`（TL-9e61d684-…-ITEM-001）
- 上游：`artifacts/android_architecture.md` AA-007 rev 7.0 §3 A-1（D-41/D-42/D-43）、`EV-SW-ALM-20261127` §4 D1/D3、TD-SW-ALM-001 SW-STP-01/02
- 实现日期：2026-12-01
- 结果：**IMPLEMENTED（宿主机范围）**；真机项交软件测试用本轮 APK 独立复测，本记录不声称真机通过。

## 1. 目标与实现摘要

D1：点「停止」只关守护、不停止当前铃声/震动；D3：只有内容顶部窄条触摸能静音。
A-1 将“取消当前报警”收敛为唯一入口 `AlarmSilencer`，四个入口全部接入：

| 入口 | 实现位置 | 行为 |
|---|---|---|
| 停止按钮（含守护倒计时 `onFinish → callOnClick`） | `ui/home/HomeFragment.kt` `toggleButton()` 停止分支 | 发送 `START_STOP_GUARD`/`0.0` 前调用 `silenceCurrentAlarm("stop_button")`；按钮文字/`measure_state`/`finish_guard_time` 语义不变 |
| 服务收到停止守护 intent | `MqtttService.kt` `onStartCommand` 主线程入口 | `guardaction == "0.0"` 时 `AlarmSilencer.silence(this, "service_guard_stop")`；`publish_start_data`/`time_cali_cnt`/topic 不变 |
| Activity 任意触屏 | `BaseActivity.kt` `dispatchTouchEvent` `ACTION_DOWN` | `AlarmSilencer.silence(this, "activity_touch")` + `clearAllDeviceAlarms()`，随后 `return super.dispatchTouchEvent(ev)`，不吞触摸；不改守护/参数/数据库 |
| 播放器实现 | `RingtonePlayer.kt` / `VibrationPlayer.kt` | 启停同步化；`stopVibration` 缓存为空时重新解析系统服务并 `cancel`；`RingtonePlayer.stopAlarm` stop→release→置空，`startAlarm` 先释放未播放旧实例 |

新增 `AlarmSilencer.kt`（`com.jinyuni.dengbei_care`）：`silence(context, source): SilenceOutcome`，不抛异常（含 Error）、可重复调用、只取消当前播放、不引入持久状态。紧急（>65 ℃）路径未改：下一次读数仍提醒。

## 2. 测试专用入口与正式包隔离

本项**未新增**任何测试专用源码、Receiver、构建类型或导出组件；`AndroidManifest.xml`、`build.gradle.kts`、资源均无改动（`git diff` 为空），`aapt2 dump badging` 与 AB-004 逐行一致（权限/组件/版本相同）。因此不存在需要从正式包排除的测试入口。

## 3. 已执行的构建与测试

| 项 | 命令 | 结果 |
|---|---|---|
| 全量宿主机用例 | `./gradlew :app:testDebugUnitTest --offline` | BUILD SUCCESSFUL；40 套件 / 307 项 / 0 失败 / 0 错误 / 0 跳过（基线 39/300，新增 `AlarmSilencerItem001VerificationTest` 7 项全通过） |
| clean 构建 | `./gradlew clean :app:assembleDebug --offline` | BUILD SUCCESSFUL，36 tasks executed；无新增编译告警（基线 11 条 → 10 条，减少 `VibrationPlayer` 未使用参数告警） |

新增静态核查覆盖：统一入口调用两播放器且兜住异常；停止分支在发送 intent 前调用；`guardaction=0.0` 路径；`dispatchTouchEvent` 放行 + 旧 `onTouchEvent` 移除；`stopVibration` 重新解析服务；`RingtonePlayer` 同步/释放/置空。

## 4. 构建产物身份

- 变体：`debug`；`applicationId com.jinyuni.dengbei_care`；versionCode 10 / versionName 1.9
- APK：`dengbei_care/app/build/outputs/apk/debug/app-debug.apk`，10,373,500 B
- SHA-256：`3220d5cc45bfde60e89c683fa358f54f7ebe8b14f12528b4850cacb28c497c21`
- MD5：`6ae957d42859ed707a6fb477355a7bb7`
- 签名：Android Debug，APK Signature Scheme v2 通过；cert SHA-256 `773e4ef63f06b85b2a1d20fd65a8df6b8dfafce1a41fcb2adddfd513b08d9255`
- 修复版不复用 AB-003 `80232c50…`（设备旧包）或 AB-004 `43906509…`（旧候选）
- 源码：在 `244b999` 基础上的工作区修改（Runtime 负责交接提交）；改动/新增文件 SHA-256 见 `evidence/android_alarm_stop_a1_20261201/source_changes.txt`

## 5. 证据位置

- `evidence/android_alarm_stop_a1_20261201/build_identity.txt`
- `evidence/android_alarm_stop_a1_20261201/clean_assembleDebug.log`
- `evidence/android_alarm_stop_a1_20261201/unit_tests.log`、`test_summary.txt`
- `evidence/android_alarm_stop_a1_20261201/apk_badging.txt`、`apksigner_verify.txt`、`apk_dex_check.txt`
- `evidence/android_alarm_stop_a1_20261201/source_changes.txt`
- `evidence/android_alarm_stop_a1_20261201/verification_notes.md`（含未执行真机项与边界说明）

## 6. 未执行项与剩余风险（交软件测试 / 发布）

真机未执行（本能力未操作设备，属测试能力职责）：报警中点击停止/四类空白区域的 +0/1/2/5/30 s `dumpsys vibrator`/`dumpsys audio`/UI/prefs；卡片点击与底部导航回归；无报警幂等；倒计时到期一致；播放器/震动服务不可用与进程重启后的取消；紧急下一次读取仍提醒。

剩余风险：
- 触摸静音覆盖所有 `BaseActivity` 页面的 `ACTION_DOWN`，包括按钮/卡片点击同一次按下；按设计只影响当前铃声/震动与卡片报警文案，不影响点击行为，但需真机确认无误触/无吞事件（静态上已 `return super.dispatchTouchEvent(ev)`）。
- `MqtttService` 在 `onStartCommand` 主线程取消震动/铃声；系统服务异常已兜底，仍需真机确认无 ANR。
- 停止后再读取到同一越限缓存值仍会再次报警（900 s 节流现状，D2 属 A-2，不在本项）；点击停止不代表紧急报警永久关闭。
- CodeGraph 索引未同步（本调用未暴露 `codegraph_explore`/`code_index`，仓库无 CLI），索引可能滞后于本次 7 个文件；源码/构建/测试不受影响。
