# Android 测试证据：AA-007 A-2 普通报警 episode 去重（D2）

- 工作项：`dengbei14/android/alarm-episode-dedup/v1`
- 被测版本：`f86768d` + 工作区变更，debug APK（versionCode 10 / versionName 1.9）
- APK SHA-256：`ed67a44cd96943470ebd61e604da9ae78fcc3754233dc8ecfe9fffd49c2b8646`
- 执行时间：2026-12-02（宿主机）
- 结论：宿主机构建与全部用例通过；**真机项未执行**，交软件测试按 SW-REP-01/SW-GRD-02/SW-REP-03 独立复测。

## 1. 环境与命令

| 项 | 值 |
|---|---|
| 主机 | Windows AMD64 |
| JDK | OpenJDK 21.0.2 |
| Android SDK | `D:/mylearn/android_jdk`（compileSdk 34 / build-tools 34.0.0） |
| 构建 | `cd dengbei_care && ./gradlew clean :app:assembleDebug --offline` |
| 单测 | `cd dengbei_care && ./gradlew :app:testDebugUnitTest --offline` |

## 2. 结果

| 检查 | 结果 |
|---|---|
| clean assembleDebug | BUILD SUCCESSFUL；36 tasks；Kotlin 告警 10 条（与 A-1 基线 10 条相同，无新增） |
| 全量宿主机用例 | BUILD SUCCESSFUL；42 套件 / 354 项 / 0 失败 / 0 错误 / 0 跳过 |
| 基线对比 | A-1 交付 40 套件 / 307 项；本项新增 2 套件 / 47 项 |
| APK 签名校验 | `apksigner verify` 通过；Android Debug 证书 SHA-256 `773e4e…9255` |
| 清单对比 | 与 `evidence/android_alarm_stop_a1_20261201/apk_badging.txt` 147 行完全一致，无新增组件/权限 |
| 测试入口排除 | dex 中 `TestFeedReceiver`/`com/jinyuni/dengbei_care/atest`/`ATEST_INGEST`/`TEST_FEED_READING` 均为 0；`lastAlarmTime` 为 0 |

## 3. 新增用例

| 套件 | 用例数 | 覆盖 |
|---|---|---|
| `telemetry/AlarmEpisodeTrackerTest` | 35 | 同值跨 900 s/6 周期不复发；值/类型变化；NONE/NOT_CONFIGURED 清除；guard off/重启；floor 899999/900000/900001；encode/decode 往返与损坏串；24 h 过期边界；量化负数/0.1/非有限值；连续读取顺序与并发线程（调用方锁）只产生一次副作用；紧急误传防御 |
| `verification/AlarmEpisodeDedupItem002VerificationTest` | 12 | 纯逻辑无 Android 依赖；`MyPrefs` 新键往返、既有键不变、损坏/过期清理、9 台上限、守护清除保留 `lastSideEffectAt`；`MqtttService` 无 `lastAlarmTime`、fire+开关门控、`onSideEffectFired`、`START_STOP_GUARD` 清除、紧急路径独立、`alarm_events` 不变 |

## 4. 未执行 / 不覆盖

- 真机 SW-REP-01（同一真实缓存值 ≥20 min、≥6 周期、≥900 s、空白静音保持守护）未执行。
- 真机 SW-GRD-02（守护关闭期间新值、重启守护后报警）未执行；新值注入依赖固件测试构建或 A-4 A-TEST（A-4 不在本项范围）。
- 真机 SW-REP-03（进程重启观察项）未执行。
- 模拟器/宿主机断言不能代替上述真机结论。
