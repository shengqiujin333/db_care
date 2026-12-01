# 实现核查记录：AA-007 A-2 / D2 普通报警 episode 去重

## 1. 验收项对照

| 验收要求 | 实现位置 | 核查 |
|---|---|---|
| 新增无 Android 依赖的 `AlarmEpisodeTracker` | `telemetry/AlarmEpisodeTracker.kt` | 单测断言无 `import android`/`android.`；35 项纯逻辑矩阵通过 |
| NONE/NOT_CONFIGURED 清除 episode | `onEvaluation` 的 `NO_ALARM` 分支 | `none_clearsEpisodeAndKeepsLastSideEffectAt`、`notConfigured_clearsEpisode` |
| DROP/THRESHOLD 以 `类型\|t10\|h10` 为 key | `makeKey` | `firstThreshold_buildsKeyAndFires`、`negativeQuantizedValues_areEncodedInKey` |
| key 变化/从空开始为新 episode | `isNewEpisode` | 值变化、湿度变化、类型变化用例 |
| guardOn=false 只记录不触发 | `GUARD_OFF` 分支 | `guardOff_recordsKeyWithoutFiringOrConsuming` 等 3 项 |
| episodeAlarmed=true 不再触发 | `EPISODE_ALARMED` 分支 | `sameKey_afterSideEffect_neverFiresAgainAcrossCyclesAnd900s` |
| floor `<900000` 不触发，`>=900000` 触发 | `floorElapsed` | 899999 / 900000 / 900001 三项边界 |
| 量化支持负数/0.1，非有限值不触发 | `quantizeX10` + null 分支 | `quantize_*` 两项、`nonFiniteQuantizedValue_*` |
| encode/decode 与 24 h 过期 | `encode`/`decode`/`isExpired`/`cleared` | 往返 2 项、损坏串 2 项、过期边界 3 项 |
| MqtttService 每次评估后调用 tracker，替换 `lastAlarmTime` | `processTemperatureHumidityData` → `handleAlarmEpisode` | 源码核查无 `lastAlarmTime`/`deviceHistory`；dex 中 `lastAlarmTime`=0 |
| 只有 fire+至少一个开关才副作用 | `if (decision.fireSideEffect)` + `!vibrateWanted && !ringWanted` | 接线核查 2 项 |
| 实际触发后 `onSideEffectFired`；开关全 0 不消费 | `persisted = onSideEffectFired(...)`；`switches_off` 分支 | 接线核查；守卫用例 |
| 900 s 后同值不二次副作用 | `EPISODE_ALARMED` 优先于 floor | 6 个 180 s 周期 + 900 s 用例 |
| 值变化后 floor 首次读取触发一次 | `FLOOR_NOT_ELAPSED` 保留未消费状态 | `newEpisode_insideFloor_firesAfterFloorOnSameKeyRead` |
| 清除后重越限可再报警 | NONE/NOT_CONFIGURED 清 key | `none_*`、`notConfigured_*` |
| guard off 期间新值、重启守护后报警 | guardOff 记录 + `START_STOP_GUARD` → `clearEpisodes` | `guardOff_newValueAfterOldAlarm_*`、`cleared_thenGuardOn_*`；源码核查 `clearEpisodes(applicationContext)` |
| 每设备持久化新键、24 h、上限 9、损坏不崩溃 | `AlarmEpisodeStore` | 持久化 6 项（往返/缺失/损坏/过期/9 台/清除） |
| 紧急 >65 ℃ 保持现状 | `if (verdict.outcome != EMERGENCY)` + 独立紧急块 | 源码核查 `emergencyPathStaysOutsideEpisodeDedup`；tracker 防御用例 |
| alarm_events 类型/文案/逐次不变 | 未改该块 | 源码核查 `alarmEventsSemanticsUnchanged` |
| 日志含 devId/key/reason/lastSideEffectAt/guardOn | `Log.i("AlarmEpisode", ...)` | 源码审阅 |
| clean assembleDebug 无新增告警 | 构建日志 | 10 条 Kotlin 告警，与 A-1 基线一致 |
| 全部宿主机用例通过 | 42 套件 / 354 项 | BUILD SUCCESSFUL，0 失败 |

## 2. 关键实现细节

- 并发：`alarmEpisodeLock` 串行化“load→decide→side effect→save”。BLE 回调与 MQTT `messageArrived` 同时到达时，后到者读到 `episodeAlarmed=true` 会被抑制。
- 持久化：`commit()` 同步落盘后返回，副作用与状态在同一临界区；进程重启后从 `MyPrefs` 恢复。每设备键 `alarm_episode_<devId>`，不触碰 `dev_<devId>_*`、全局参数键或数据库。
- 过期：`load()` 对过期/损坏条目删除并返回 null；`onEvaluation` 再独立做一次 24 h 判定（纯逻辑可测）。
- 开关全 0：`decision.fireSideEffect` 为 true 时仍写入未消费状态（`episodeAlarmed=false`），用户随后打开开关且值未变时可在 floor 后触发一次。
- 通知文案：普通通知复用 `AlarmEvaluator.MSG_DROP/MSG_THRESHOLD`，级别保持 WARNING；`alarm_events` 仍由原 `when(alarmMessage)` 分支落库。

## 3. 构建与证据一致性

- 源码 SHA-256、构建身份、APK 摘要见 `source_changes.txt`、`build_identity.txt`。
- APK 清单与 A-1 包逐行一致（147 行，0 差异）；本次未新增测试专用源集/Receiver/buildType，正式包无需额外排除项。
- `apk_dex_check.txt`：测试入口标记 0；`AlarmEpisodeTracker`/`AlarmEpisodeStore` 存在；`lastAlarmTime` 0。
- `unit_tests.log`、`test_summary.txt` 与 Gradle XML 结果一致。
- CodeGraph：最后一次源码修改后执行 `codegraph sync`（两轮：首轮 11 个变更文件，Added 6 / Modified 5，496 nodes；补并发用例后第二轮 Modified 1，50 nodes），并用 `codegraph query AlarmEpisodeTracker`、`codegraph query AlarmEpisodeTrackerTest`、`codegraph explore` 定向确认新模块、`AlarmEpisodeStore`、`MqtttService.handleAlarmEpisode` 的调用关系。索引库位于 `dengbei_care/.codegraph`（既有索引，未新建）。

## 4. 未执行项与交接

真机未执行（属软件测试）：

1. **SW-REP-01**：同一真实缓存值 ≥20 min、≥6 个 180 s 周期、覆盖 ≥900 s；首次报警后空白静音、守护保持；确认无第二次震动/铃声/通知；`alarm_events` 单独统计。
2. **SW-GRD-02**：守护关闭期间出现新值；重启守护后报警。新值优先固件注入；否则用 A-4 的 A-TEST（L1，App 读取级）注入 `y≠x` 并标明层级。**A-4 本项未实现**；两者均不可用时记 `NOT EXECUTED`，不得用同一旧缓存值替代。
3. **SW-REP-03**：进程重启后同值行为作为观察项记录。

真实手机安装/操作/验收不在本能力职责内；上述项需软件测试使用本轮 APK（SHA-256 `ed67a44c…b8646`）在 Redmi 8A/API 29 上执行。

## 5. 剩余风险

- 24 h 过期后同一值可重新获得一次报警资格（避免无限抑制的设计取舍）。
- 显式守护启动/停止清除 episode（D-45）：每次切换后当前越限值可再报警一次，但仍受 900 s floor。
- BLE 帧无法区分“新的同值采样”和“网关缓存复读”，按设计保守视为同一 episode。
- 进程内锁不覆盖多进程（本服务为单进程，无此场景）。
