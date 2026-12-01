# AA-007 A-1（D1/D3）取消当前报警：实现与宿主机验证证据

- 工作项：`dengbei14/android/alarm-stop-cancel/v1`（TL-…-ITEM-001）
- 日期：2026-12-01
- 角色：android_engineer（Android 实现）
- 结论：**宿主机侧 IMPLEMENTED**；真机 ≤2 s 静音、触摸不吞事件、无 ANR、守护状态与倒计时到期行为由软件测试用本轮 APK 独立复测（本证据不代替真机验收）。

## 1. 改了什么

| 文件 | 变更 |
|---|---|
| `AlarmSilencer.kt`（新增） | 统一取消入口 `silence(context, source): SilenceOutcome`：调用 `RingtonePlayer.stopAlarm()` 与 `VibrationPlayer.stopVibration(context)`；各自 `catch (Throwable)`，不抛异常；记录 source/结果/耗时；不写 prefs/数据库/守护状态；可重复调用（无报警时为空操作） |
| `HomeFragment.kt` | 停止分支在 `val guardState = if (isStarted) "0.0" else "1.0"` 之后、`startService` 之前显式 `silenceCurrentAlarm("stop_button")`；`silenceCurrentAlarm` 在 context 不可用时安全跳过。守护倒计时 `onTick/onFinish` 仍走 `buttonToggle.callOnClick()` → 同一停止分支 |
| `MqtttService.kt` | `onStartCommand` 在主线程入口处：`intent.action == "START_STOP_GUARD" && guardaction == "0.0"` → `AlarmSilencer.silence(this, "service_guard_stop")`；`publish_start_data="$ga"`、`time_cali_cnt=3`、topic 载荷不变 |
| `BaseActivity.kt` | 删除 `onTouchEvent` 覆写，改为 `dispatchTouchEvent(ev)`：`ACTION_DOWN` 时 `AlarmSilencer.silence(this, "activity_touch")` + `HomeViewModel.clearAllDeviceAlarms()`（异常兜底），随后 `return super.dispatchTouchEvent(ev)`，不吞触摸；不再只覆盖“未被子 View 消费”的触摸（D3 根因） |
| `RingtonePlayer.kt` | `startAlarm`/`stopAlarm`/`releaseQuietly` 全部 `@Synchronized`；`startAlarm` 已在播放则直接返回，存在未播放旧实例时先 `release`；`stopAlarm` 先置空引用再 stop→release，异常只记日志 |
| `VibrationPlayer.kt` | `vibratePhone`/`stopVibration` `@Synchronized`；`stopVibration` 先取出并清空缓存引用，再**总是**重新解析 `VibratorManager.defaultVibrator`（API 31+）或 `VIBRATOR_SERVICE`（<31）并分别 `cancel()`；不再依赖非空缓存（D-43） |

未改动：告警判定/阈值/文案、`alarm_events`、SQLite、上传、BLE/GATT/AES/topic、守护时长语义、`AndroidManifest.xml`、`build.gradle.kts`、资源与版本号（`git diff` 为空）。

## 2. 宿主机验证（已实际执行）

```text
./gradlew clean :app:assembleDebug --offline      -> BUILD SUCCESSFUL (36 tasks executed)
./gradlew :app:testDebugUnitTest --offline        -> BUILD SUCCESSFUL
tests: suites 40 / tests 307 / failures 0 / errors 0 / skipped 0
new:   AlarmSilencerItem001VerificationTest (7/7 pass)
```

新增静态核查（`AlarmSilencerItem001VerificationTest`）覆盖：
1. `AlarmSilencer` 同时调用两个播放器、`catch (Throwable)`、不写 prefs/数据库；
2. 停止按钮在发送停止守护 intent 前调用取消，倒计时到期复用停止分支；
3. 服务在 `guardaction == "0.0"` 时调用 `service_guard_stop`，且既有载荷字段未改；
4. `BaseActivity` 使用 `dispatchTouchEvent` + `ACTION_DOWN` + `return super.dispatchTouchEvent(ev)`，旧 `onTouchEvent` 已移除，触屏不写 `measure_state`/参数；
5. `stopVibration` 重新解析 `VIBRATOR_MANAGER_SERVICE`/`VIBRATOR_SERVICE` 后取消；
6. `RingtonePlayer` 启停同步、释放未播放旧实例、stop 后引用置空。

## 3. 构建与包身份

- 变体：`debug`，`applicationId com.jinyuni.dengbei_care`，versionCode 10 / versionName 1.9
- 命令：`./gradlew clean :app:assembleDebug --offline`
- APK：`dengbei_care/app/build/outputs/apk/debug/app-debug.apk`，10,373,500 B
- SHA-256：`3220d5cc45bfde60e89c683fa358f54f7ebe8b14f12528b4850cacb28c497c21`
- 签名：Android Debug，v2 校验通过（cert SHA-256 `773e4ef6…`）
- `aapt2 dump badging` 与 AB-004（`43906509…`）逐行一致：权限、组件、版本号均未变
- 编译告警：与 AB-004 的 11 条基线相比无新增，且 `VibrationPlayer.kt` 的 “Parameter 'context' is never used” 已消失（10 条）
- dex 检查：`AlarmSilencer` 与 `activity_touch`/`service_guard_stop`/`stop_button` 字符串存在于打包 dex
- 修复版未复用 `80232c50…`（AB-003，设备上旧包）或 `43906509…`（AB-004，旧候选）

## 4. 未执行 / 交接软件测试

真机项本能力**未执行**（无授权设备操作；且属于测试能力职责）：
- 报警进行中点击「停止」：+0/1/2/5/30 s `dumpsys vibrator`、`dumpsys audio`、UI、prefs；按钮「启动」、`measure_state=starting`；再次「启动」恢复守护；
- 报警进行中点击卡片下方空白、标题栏空白、内容顶部窄条、列表空白：静音且 `measure_state` 不变；卡片点击/底部导航无回归、无 ANR/崩溃；
- 无报警时点击停止/空白：幂等、无异常、不误改守护/参数/数据库；
- 守护倒计时到期与点击停止行为一致；
- 播放器/震动服务不可用、进程重启后的取消行为（异常目标）；
- 紧急 >65 ℃ 在下一次读取仍再次提醒（现状安全行为；点击过停止不代表永久关闭）。

建议测试前置：用本轮 APK 重装并回读设备侧 `base.apk` SHA-256 = `3220d5cc…`；真机报警可用网关缓存越限值或 A-4 受控读数入口（本轮未实现 A-4，禁用其作为前置）。

## 5. CodeGraph 索引状态

本次修改了 CodeGraph 已覆盖的源码（`dengbei_care/.codegraph/codegraph.db` 存在）。本调用未暴露 `codegraph_explore`/`code_index` 工具（`allowed_mcp_tools` 声明了 codegraph，但工具未挂载），仓库内也无 codegraph CLI，因此**未能同步索引**。索引内容可能滞后于上述 7 个文件，需要后续在具备索引工具的调用中增量更新；本条不影响源码、构建与宿主机测试结果。

## 6. 清单核对

仓库内不存在任务提示提到的只读脚本 `scripts/check_file_manifest.py`（执行返回 No such file），因此未能运行该机械检查；已逐项核对本次新增/修改的 14 条清单路径在磁盘上均存在（含证据目录与 9 个证据文件），无缺失、无猜测扩展名。

