# iOS 报警域与取消路径 独立验证报告（dengbei14/ios/alarm-silence/v1）

- 结论：**TEST_FAIL**。
- failure_cause：`MEASURED_DEFECT`（源级证实；运行时报警触发受受控输入缺失限制，见 §4）。
- 被验实现：Git `3fb4b8e`（`[role:ios_engineer] Update project work`，报警与静音），
  `artifacts/ios_implementation.md` 任务项 5 / 第 29 节。
- 验证角色：software_tester / software_verification（独立 SPM 用例、独立 UI 用例、只读静态核对）。
- 验证日期：2026-12-07（Mac 本地时间 22:25–22:50；实现提交日期为 2026-12-04）。
- 证据目录：`evidence/ios_alarm_verify_20261204/`。

---

## 1. 被测对象与环境

| 项 | 值 |
|---|---|
| 源提交 | `3fb4b8e`；工作区只新增本证据目录/清单，产品源码未被测试侧改动 |
| 源一致性 | 本地与 Mac 构建树逐文件 SHA-256：**129/129 一致，0 缺失、0 多出、0 差异**（`logs/source_identity_129_match.log`） |
| Mac | `mac@192.168.0.100`（`MacdeMacBook-Pro.local`，macOS 15.5 / Xcode 16.4；口令未写入证据） |
| 模拟器 | iPhone 16 Pro，iOS 18.6，`99E3934E-56AC-4B55-B468-EAD0E9ED2DA7` |
| 真机 | iPhone 13，`9933C55E-D770-55AD-8866-A02EFA325B3F`，devicectl `available (paired)`；已安装 `com.jinyuni.aishouhu 1.9 (10)` |
| 签名 | 非交互 SSH 无法解锁登录钥匙串（`User interaction is not allowed`），本轮未重做签名安装；安装包启动烟测见 §2 |
| 受控输入 | 无 I-TEST / integration-fixture；真实网关供电/无线/配对未验证；无法制造真实 DROP/THRESHOLD/EMERGENCY |

## 2. 已执行且通过的项目

| # | 检查 | 方法 | 结果 | 证据 |
|---|---|---|---|---|
| 1 | 产品宿主测试 | Mac `swift package clean && swift test` | **228 tests, 0 failures** | `logs/mac_core_swift_test_228_pass.log` |
| 2 | 独立验证包（本项新建） | 独立 SPM 包，仅路径依赖交付核 | **26 tests, 0 failures** | `logs/independent_alarm_tests_26_pass.log` |
| 3 | 构建 | Debug 模拟器 / Debug 真机架构 / Release（未签名） | 三者 **BUILD SUCCEEDED** | `logs/mac_simulator_build.log`、`logs/mac_debug_build.log`、`logs/mac_release_build.log` |
| 4 | 随包音频与符号 | Debug/Release App 包内容扫描 | `alarm.wav` 44 144 B；`AlarmController`/`AlarmSilenceController`/`AlarmEpisodeTracker`/`WindowTapSilencer`/`stop_alarm` 均在产物中 | `logs/release_product_checks.log` |
| 5 | 正式产物测试开关排除 | Release 整包扫描 | `IOS-UPLOAD-BASE-URL`/`IOS_TEST_FIXTURE`/`IOS-H-READING`/`IOS-H-FRAME`/`127.0.0.1:18080` 均 **0**；Debug 仅 DEBUG 分支 1 处 | `logs/release_product_checks.log` |
| 6 | 任意点击不吞页签/导航 | 模拟器 XCUITest，安装当前构建 | 设定页签、我的页签、`网关与上传设置` 导航均可达；`settings_tab=true`、`profile_tab=true`、`gateway_navigation=true` | `logs/alarm_uitest*.log`、`logs/hierarchy_tabs_and_navigation_clickable.txt`、`screenshots/A1_tabs_and_navigation_clickable.png` |
| 7 | 任意点击不改变守护；停止按钮可停止 | 模拟器 XCUITest | 启动守护后点击中性位置，仍为 `守护中`；点击 `停止` 后为 `未启动`；`neutral_tap_kept_guard_running=true`、`stop_button_stopped_guard=true` | `logs/hierarchy_any_tap_kept_guard_then_stop.txt`、`screenshots/A2_any_tap_kept_guard_then_stop.png` |
| 8 | 已安装真机包启动烟测 | `xcrun devicectl device process launch` | exit 0，进程可见 | `logs/device_app_launch.log` |

独立用例（26 项）覆盖：紧急 65.0/65.1 与开关无关、阈值严格等于/上下限、5/10/15 窗口精确边界与最新样本、
温降 AND 湿降严格比较、超限覆盖下降、开关全关 `未设置报警`、非有限值不伪造报警、文案/级别/事件类型；
episode 首触发/同 key/值或类型变化、899999/900000/900001、守护关闭不消费、NONE/NOT_CONFIGURED 清理保留 floor、
紧急防御性忽略、24 h 精确过期、序列化/损坏/负数/无 key、×10 量化；episode 存储存取/过期/损坏清理/清除保留 floor/
9 台上限淘汰；管线调用顺序（基准在写读数前）、守护关闭、紧急每条提醒、开关全 0、全失败不消费并重试、NONE 清理、
非法 ID/非有限值、20 并发最大并发 1；静音开关语义、紧急忽略开关、仅通知成功、全失败、幂等、无报警 no-op、
删除设备、通知标题/正文/identifier/category/动作。

## 3. 失败项（交实现）

### D1. 通知“成功”为无条件 true，通知被拒时仍会消费普通 episode

- **当前版本**：`3fb4b8e`。**入口**：`Platform/Alarm/AlarmController.swift:76-93`。
- **实际**：`SystemAlarmSideEffectPort.postNotification` 在调用 `UNUserNotificationCenter.add` 后**立即返回 true**；
  `add` 的 completion 错误只写日志。权限被拒绝或投递失败时，调用方 `AlarmSilenceController.fire`
  仍把 `notified=true` 计入 `anySideEffect`，于是 `ReadingProcessingPipeline` 认为至少一项副作用成功，
  调用 `AlarmEpisodeTracker.onSideEffectFired` 消费 episode 并写 `lastSideEffectAt`。
- **预期**：验收条“至少一项副作用成功启动/投递后才写 episodeAlarmed/lastSideEffectAt；全部失败则不消耗 episode”。
  通知权限被拒且音频/震动未实际启动时，应返回失败、不消费 episode，并在下一次同 key 读取重试。
- **复现（源级）**：拒绝通知权限；只开响铃（震动关）；令音频启动失败（例如资源缺失/音频会话失败）；触发一次普通报警。
  期望：episode 未消费；实际：通知端口返回 true，episode 被消费。
  App 级触发受缺少受控读数入口限制（§4），但 Core 的“全失败不消费”已由独立用例
  `testPipelineSwitchesOffAndAllFailRetry` 证实；本缺陷位于 App 端口对失败的谎报。
- **建议修复边界**：在端口内检查 `getNotificationSettings().authorizationStatus`（或使用同步可判定结果），
  权限拒绝/请求失败时返回 false；不要把“已发起请求”当作“已投递”。不改 Core 契约、文案或 episode 语义。

### D2. `alarm.wav` 缺失时未降级到系统声音

- **当前版本**：`3fb4b8e`。**入口**：`Platform/Alarm/AlarmController.swift:18-44`。
- **实际**：`Bundle.main.url(forResource:"alarm", withExtension:"wav")` 为 nil 时只记录
  `alarm.wav missing from bundle` 并 `return false`；没有调用任何系统声音作为降级。
- **预期**：验收条“资源不可用时降级系统声音并记录”。
- **复现（源级）**：从测试副本的 App 包移除 `alarm.wav`，开启响铃并触发普通报警；期望听到系统降级提示音并有一条降级日志；
  实际无音频，只有缺失日志（音频启动失败）。
- **建议修复边界**：资源缺失时改用系统声音（例如 `AudioServicesPlaySystemSound` 的短提示音）并记录降级原因；
  返回是否成功启动降级音频，供 episode 消费判定。正常随包资源路径不变。

### D3. 通知点击只静音，不导航到首页/卡片墙

- **当前版本**：`3fb4b8e`。**入口**：`Platform/Alarm/AlarmController.swift:199-206`；`App/MainTabView.swift` 无 `selection` 绑定。
- **实际**：`userNotificationCenter(_:didReceive:)` 只调用 `silence(.notificationAction)`，没有切换页签或路由到卡片墙。
  如果 App 在后台时停留在“我的/设定”页，点击通知后仍停留在原页签；报警音被静音，但用户看不到报警卡片。
- **预期**：验收条“通知 category=alarm、标题/正文/device identifier 按设计，默认点击打开首页/卡片墙”。
- **复现（源级）**：切到“我的”页 → 退到后台 → 点击一条 alarm 通知；期望落在首页/卡片墙，实际落在原页签。
  App 级通知点击受缺少报警触发/通知投递条件限制，本轮未做运行时复现（§4）。
- **建议修复边界**：为 `TabView` 增加选择绑定（或等价路由），在通知 response（默认点击与“停止报警”动作）中
  切到首页/卡片墙；静音行为保持不变。

### D4. 守护停止按钮的静音顺序为“先关守护、后静音”

- **当前版本**：`3fb4b8e`。**入口**：`Features/Home/HomeView.swift:180-191` →
  `Platform/Storage/LocalDataStore.swift:225-235` → `App/AppState.swift:214-225`。
- **实际**：`toggleGuard()` 先调用 `localData.stopGuard(now:)`；`stopGuard` 先写停止状态并清 episode，
  然后才通过 `onGuardStateChanged?(false)` → `AppState.guardStateChanged(false)` → `alarms.silence(.guardStopped)`。
  即“先关守护、后静音”。
- **预期**：验收条“停止按钮先静音再关守护；守护停止/倒计时到期同样静音；失败只记录不阻断守护切换”。
- **影响**：前台音频/震动实际在同一同步调用链内停止，用户可感差异很小；但顺序与验收文本相反，
  且若未来在停止路径引入可失败步骤，可能先关守护而漏掉静音。
- **建议修复边界**：守护停止按钮先调用统一静音入口（如 `.stopButton`/`.guardStopped`），再执行 `stopGuard`；
  到期路径继续由状态变化触发静音。静音失败只记录，不阻断守护切换。

### D5.（次要观察）×10 量化的半值舍入与 Android `roundToInt` 不同

- Swift `Double.rounded()` 默认按“远离 0”处理 .5（`-1.5 → -2`）；Kotlin `roundToInt()` 按“向 +∞”处理（`-1.5 → -1`）。
  当前 BLE/网关读数为一位小数（×10 为整数），正常路径不受影响；若未来出现两位小数的负半值读数，
  episode key 可能与 Android 不同（`-0.15` → Swift -2 / Kotlin -1）。未实测，仅记录为对等性观察。
- 建议由实现确认是否需要与 Android 完全一致的舍入函数；不改变当前一位小数路径。

## 4. 未执行（不得写成通过）

| 验收项 | 状态 | 实际条件 |
|---|---|---|
| 真机报警显示/横幅、停止按钮、任意点击静音、通知动作、倒计时到期、同值不复发 | **NOT EXECUTED** | iPhone 可用且安装包可启动，但无受控读数入口（I-TEST）且真实网关不可用，无法制造真实报警；钥匙串非交互不可解锁，无法重装当前签名版做真机 UI 自动化 |
| 受控输入的下降/紧急/新 episode 子项 | **NOT EXECUTED** | 无 integration-fixture I-TEST；不以占位数据/伪造报警替代 |
| 前台音频/震动 ≤2 s 停止、通知权限拒绝、后台/锁屏/勿扰矩阵 | **NOT EXECUTED** | 需真实报警与系统设置时间窗；本轮只做了任意点击不吞点击/不改变守护的 App 级检查 |
| `IOS-MQTT-01` / `IOS-UPL-01` 真实平台联测 | **NOT EXECUTED（人工批准延期）** | 沿用既有 `APPROVED_DEFERRED`，本项未重测、未改判 |

宿主与独立用例只证明状态机/管线逻辑；不冒充真实 RF、真实 >65℃ 或真实通知投递。
真机安装包的启动烟测只证明所装 1.9 (10) 可启动，不能证明该包由 `3fb4b8e` 构建（§1）。

## 5. 测试侧修复与尝试记录（只改测试工具/数据）

| # | 现象 | 归属 | 修复 | 复跑 |
|---|---|---|---|---|
| 1 | 独立用例把“5 分钟窗口外”样本写成 `now-2101s`，实际落入 10 分钟窗口 | 测试数据 | 改为 `now-2701s`（所有窗口外） | 通过 |
| 2 | “只命中 10/15 分钟”样本取值落在 5 分钟窗口内 | 测试数据 | 改为 `now-2200s` / `now-2500s` | 通过 |
| 3 | 独立用例试图重置 fake 的 `private(set)` 计数 | 测试代码 | 将 fake 的 `calls`/`fireCount` 改为可写 | 通过 |
| 4 | 34 个独立用例首次编译失败（访问级别/可选 `.none`） | 测试代码 | 修正访问级别与 `AlarmOutcome.none` | 26/0 |

未修改产品源码、断言预期或验收判据。

## 6. 范围与安全

- 被验提交只涉及 iOS 报警/静音实现；本轮未修改产品源码、权限或既有服务。
- 证据/日志未包含凭据、密钥、证书或完整手机号；设备 ID 均为合成/既有测试标识。
- 未向既有服务写入数据；未改 Android/固件/网关/服务。
- 未撤回通知、未删除 `alarm_events` 的行为通过源码核对和 Core 用例确认；真机通知投递矩阵未执行。
- `file_manifest.txt` 一致性在交付前由测试侧只读脚本核对，结果见 §8。

## 7. 复现命令

```
# Mac 源树（129 文件 SHA-256 与仓库一致）
cd ios/Packages/AiShouHuCore && swift package clean && swift test        # 228/0
cd evidence/ios_alarm_verify_20261204/independent_tests && swift test    # 26/0

xcodebuild -project ios/AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination 'platform=iOS Simulator,id=99E3934E-56AC-4B55-B468-EAD0E9ED2DA7' \
  -derivedDataPath /tmp/aishouhu_retest3_dd -disableAutomaticPackageResolution \
  CODE_SIGNING_ALLOWED=NO build
xcodebuild -project ios/AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath /tmp/aishouhu_retest3_dd \
  -disableAutomaticPackageResolution CODE_SIGNING_ALLOWED=NO build
xcodebuild -project ios/AiShouHu.xcodeproj -scheme AiShouHu -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath /tmp/aishouhu_retest3_dd \
  -disableAutomaticPackageResolution CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build

bash evidence/ios_alarm_verify_20261204/uitest_harness_tester/run_alarm_uitest.sh
xcrun devicectl device process launch --device 9933C55E-D770-55AD-8866-A02EFA325B3F com.jinyuni.aishouhu
```

## 8. 证据索引

```
logs/mac_core_swift_test_228_pass.log            # 228/0
logs/independent_alarm_tests_26_pass.log          # 26/0
logs/source_identity_129_match.log                # 129/129 MATCH
logs/mac_simulator_build.log / mac_debug_build.log / mac_release_build.log
logs/release_product_checks.log                   # alarm.wav/符号/测试开关扫描
logs/defect_source_refs.log                       # D1–D4 源码行号摘录
logs/device_and_keychain.log                      # 真机可用/安装包/钥匙串/无受控输入
logs/device_app_launch.log                        # 已安装包启动烟测
logs/alarm_uitest_run.log / alarm_uitest.log / alarm_uitest_app_build.log
logs/summary_any_tap_guard.txt / summary_tabs_navigation.txt
logs/hierarchy_any_tap_kept_guard_then_stop.txt
logs/hierarchy_tabs_and_navigation_clickable.txt
screenshots/A1_tabs_and_navigation_clickable.png
screenshots/A2_any_tap_kept_guard_then_stop.png
uitest_harness_tester/                            # 独立 UI 测试工程与运行脚本
independent_tests/                                # 独立 SPM 测试包（26 项）
```
