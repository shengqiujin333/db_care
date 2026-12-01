# AA-007 A-1（D1/D3）静态核查：四个取消入口与 dispatchTouchEvent 放行

- 工作项：`dengbei14/android/alarm-stop-cancel/v1`
- 被测源码：Git `e7206c5`（[role:android_engineer] Update project work），本轮工作区无产品源码改动
- 核查方式：逐文件读取当前源码（Read/Grep），并核对 APK 反编译可见字符串；不代表真机功能通过
- 结论：源码层面四个入口均调用 `AlarmSilencer.silence`，后者实际调用两个播放器；`BaseActivity` 在 `dispatchTouchEvent` 观察后 `return super.dispatchTouchEvent(ev)`。真机证据见同名目录其余文件与 `test_report.md`。

## 1. 统一入口 AlarmSilencer

`dengbei_care/app/src/main/java/com/jinyuni/dengbei_care/AlarmSilencer.kt`

| 行 | 事实 |
|---|---|
| 21 | `object AlarmSilencer`（无状态、可重复调用） |
| 42 | `fun silence(context: Context, source: String): SilenceOutcome` |
| 49-54 | `try { RingtonePlayer.stopAlarm() } catch (t: Throwable) { ... }` |
| 57-62 | `try { VibrationPlayer.stopVibration(context) } catch (t: Throwable) { ... }` |
| 64-76 | 仅记录 source/结果/耗时，不写 prefs/数据库/守护状态 |

## 2. 入口一：HomeFragment 停止分支（含倒计时到期）

`dengbei_care/app/src/main/java/com/jinyuni/dengbei_care/ui/home/HomeFragment.kt`

| 行 | 事实 |
|---|---|
| 164 | `private fun toggleButton()` |
| 169-174 | 先算 `guardState`；`if (isStarted) { silenceCurrentAlarm("stop_button") }` |
| 175-179 | 之后才 `startService(START_STOP_GUARD)`；静音失败不阻断守护切换 |
| 219-222 | `silenceCurrentAlarm` 取 context 后调用 `AlarmSilencer.silence(ctx, source)`，context 不可用安全返回 |
| 250-255 | `startCountDown` 的 `onFinish()` 调用 `buttonToggle.callOnClick()`，复用同一 `toggleButton()` 停止分支 |

## 3. 入口二：MqtttService 收到停止守护 intent

`dengbei_care/app/src/main/java/com/jinyuni/dengbei_care/MqtttService.kt`

| 行 | 事实 |
|---|---|
| 1274-1276 | `onStartCommand` 入口，先 `startForeground` |
| 1278-1282 | `if (intent?.action == "START_STOP_GUARD" && intent.getStringExtra("guardaction") == "0.0") { AlarmSilencer.silence(this, "service_guard_stop") }` |
| 1310-1314 | 原有 `publish_start_data="$ga"`、`time_cali_cnt=3` 未改 |
| 1213-1233 | 普通报警 900 s 节流与震动/铃声启动逻辑未改 |

## 4. 入口三：BaseActivity.dispatchTouchEvent（ACTION_DOWN）

`dengbei_care/app/src/main/java/com/jinyuni/dengbei_care/BaseActivity.kt`

| 行 | 事实 |
|---|---|
| 31-43 | `override fun dispatchTouchEvent(ev: MotionEvent)`；`ACTION_DOWN` 时 `AlarmSilencer.silence(this, "activity_touch")` + `HomeViewModel.getInstance(application).clearAllDeviceAlarms()`（try/catch）；最后 `return super.dispatchTouchEvent(ev)` |
| 全文 | 原 `onTouchEvent` 覆写已移除（文件中无 `onTouchEvent`） |

放行语义：`dispatchTouchEvent` 只“观察”ACTION_DOWN，不返回 true、不调用 `ev.consume`，触摸继续按原链路分发给子 View，因此卡片点击、底部导航、停止/启动按钮行为不变。

## 5. 入口四（实现）：播放器取消语义

`VibrationPlayer.kt`

| 行 | 事实 |
|---|---|
| 65-88 | `@Synchronized fun stopVibration(context)`：先取出并清空 `vibrator`；**总是**重新 `resolveVibrator(context)`；对 cached/resolved 去重后逐个 `cancel()`；无服务只记日志 |
| 94-107 | `resolveVibrator`：API 31+ 用 `VIBRATOR_MANAGER_SERVICE.defaultVibrator`，否则 `VIBRATOR_SERVICE` |

`RingtonePlayer.kt`

| 行 | 事实 |
|---|---|
| 27-64 | `@Synchronized startAlarm`：已在播放直接返回；未播放旧实例先 `releaseInstance`；`create` 失败判空并返回；`start` 失败释放并兜底 |
| 69-82 | `@Synchronized stopAlarm`：先 `mediaPlayer = null` 再 stop/release；幂等、不抛异常 |
| 85-100 | `releaseInstance`/`releaseQuietly` 均 catch Throwable |

## 6. 打包产物核查

- `aapt2 dump badging`（`140_aapt_badging.txt`）与 AB-004（`43906509…`）逐行一致（`142_badging_diff_vs_AB004.txt` 为空）：权限、组件、versionCode 10 / versionName 1.9 未变。
- `apksigner verify --print-certs`（`141_apksigner.txt`）：Android Debug，cert SHA-256 `773e4ef6…`，v2 校验通过。
- 被测设备 `/data/app/.../base.apk` SHA-256 = `3220d5cc…`（`02_device_apk_sha.txt`），与工作区被测 APK 一致。
- 新增 `AlarmSilencerItem001VerificationTest` 位于 `app/src/test`（单元测试源集），不进入 APK；本轮未新增任何测试用 Activity/Receiver/导出组件。
