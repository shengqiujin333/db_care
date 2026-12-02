# iOS 本地域与持久化 独立复验报告（ios/local-data/v1）

- 结论：**TEST_PASS（仅限本项验收范围）**
- 被验实现：Git `58e8709`（role: ios_engineer），`artifacts/ios_implementation.md` 任务项 2
- 复验角色：software_tester / software_verification（独立脚本、独立用例、Mac 实机执行）
- 复验日期：2026-12-02（Mac 本地时间 15:32–16:39）
- 证据目录：`evidence/ios_localdata_verify_20261202/`

> 本项只判定 `dengbei14/ios/local-data/v1` 的验收项。报告中另列出 1 项**本项验收范围之外**的界面观察
> （首页守护卡片在进程内切换后未刷新），归属 `ui-parity/v1` 的“守护按钮文字/颜色/状态”验收；它不作为本项
> 通过或失败的判据，但已保留复现与原始证据供后续工作项使用。

---

## 1. 被测对象与环境

| 项 | 值 |
|---|---|
| 源提交 | `58e8709`（工作区与提交一致，`git status` 仅含本证据目录） |
| Mac | `mac@192.168.0.100`（操作者既有授权；口令仅从环境变量读取，未写入仓库/日志） |
| macOS | 15.5 (24F74)，x86_64 |
| Xcode | 16.4 (16F6)，iPhoneOS SDK 18.5 |
| 模拟器 | iPhone 16 Pro，iOS 18.6 (22G86)，`99E3934E-56AC-4B55-B468-EAD0E9ED2DA7` |
| 远端源树 | `/tmp/aishouhu_localdata_verify_20261202` |
| 源一致性 | 86 个文件（`ios/` 79 + `scripts/ios` 3 + 本证据内 4 个测试文件）逐文件 SHA-256 与工作区一致，0 差异 |

关键源码 SHA-256（与 Mac 远端一致）：

```
5649b4c1…451df  ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Storage/DeviceBook.swift
7ea829ba…e25df  ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Storage/ParamsBook.swift
7597c082…cdcb0  ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Storage/GuardCountdown.swift
0d609621…f6d99  ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Storage/SQLiteStore.swift
8c7016ca…0d9070  ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Upload/UploadOutbox.swift
21a8e594…4348  ios/AiShouHu/Platform/Storage/LocalDataStore.swift
c7fd5929…c718  ios/AiShouHu/Features/Home/HomeView.swift
```

## 2. 执行命令与结果（原始日志均在本证据 `logs/`）

| # | 检查 | 命令（Mac） | 退出码 | 结果 | 证据 |
|---|---|---|---|---|---|
| 1 | 源一致性 | `python mac_source_sync_check.py`（SFTP 逐文件 SHA-256） | 0 | MATCH，86/86 | 本脚本输出 |
| 2 | 工程列表 | `xcodebuild -list -project AiShouHu.xcodeproj` | 0 | Targets `AiShouHu`；Schemes `AiShouHu`、`AiShouHuCore` | `logs/mac_xcodebuild_list.log` |
| 3 | 产品宿主测试（清空 `.build`） | `swift test` | 0 | **Executed 77 tests, 0 failures**（21 基线 + 56 本轮） | `logs/mac_core_swift_test.log` |
| 4 | 独立验证包 | `swift test`（`independent_tests/`，仅路径依赖 AiShouHuCore） | 0 | **18 tests, 0 failures** | `logs/independent_tests_final_pass.log` |
| 5 | App 目标构建 | `xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug -destination 'generic/platform=iOS' -derivedDataPath /tmp/aishouhu_localdata_dd CODE_SIGNING_ALLOWED=NO build` | 0 | **BUILD SUCCEEDED** | `logs/mac_xcodebuild_app_debug.log` |
| 6 | 模拟器构建 | 同一工程 `platform=iOS Simulator`，复用已解析 SPM 检出 | 0 | **BUILD SUCCEEDED** | `logs/mac_simulator_build.log` |
| 7 | 模拟器 App 行为 | 独立 XCUITest（测试侧工程，不进入产品构建） | 见第 4 节 | 逐项见下 | `logs/uitest_*`、`screenshots/*` |

## 3. 验收项逐条判定

### 3.1 DeviceBook（全部 PASS）

- 独立用例覆盖：8 位 HEX（大小写、首尾空白、7/9 位、非 HEX、内部空格/分隔符全部拒绝）；名称规则（汉字 ≤3、纯汉字、中英文混合/空格/符号拒绝、英数转小写 1–8）；重复 ID 拒绝；name→id 排序（同名按 ID）；第 9 台接受、第 10 台 `.capacityReached` 且提示含“9 台”；删除立即回调卡片清理、清理该设备 `dev_<id>_*`、其他设备与全局不受影响；新增设备只写 `macid_name_map`，不写参数快照。
- 持久化：使用真实 `UserDefaults` suite 两次实例化 `DeviceBook`，设备仍在；SQLite 重建后读数仍在（见 3.3）。
- 模拟器：通过界面新增 `a1b2c3d4`/`test`，列表显示 `A1B2C3D4`；应用终止再启动后首页仍有 `test` 卡片（G1 截图与层级树）。
- 删除：列表左滑出现系统“删除”，删除后列表空态；返回首页卡片立即消失（V2 用例通过，`screenshots/D2_card_removed_after_delete.png`）。
- 差异记录：实现文档已注明“Android removeDevice 未接线，iOS 删除即生效”，与设计一致。

### 3.2 ParamsBook（PASS）

- 读取顺序 `dev_<id>_<param>` → 全局 → 代码默认；空白值视为未设置并继续回退（不会被当作 0）。
- 首装默认值逐键核对：`humdrop=0.1`、`delayalarm=10`、`tempdrop=2`、`tempmax=35`、`tempmin=29`、`hummax=75`、`hummin=40`、`guardtime=8`、四个开关=1、`report_time=07:00`；第二次调用不覆盖用户值。
- 设定页“恢复默认”输入表 = 1 / 4 / 35 / 29 / 70 / 40 / 8 / 5（`ParameterDefaults.formReset` 精确比对）。其按钮交互属 `ui-parity/v1`，本项只验参数表与“不写存储”语义。
- 每设备键名 `dev_A1B2C3D4_humdrop` 与 Android 同名；删除只清理目标设备前缀，全局保留。
- 模拟器“设定”页实际显示首装默认值：`8 小时`、`10 秒`、`2 ℃`、`0.1 %RH`、`29 – 35 ℃`、`40 – 75 %RH`（`screenshots/L1_settings_first_run_defaults.png`）。

### 3.3 SQLite v3（PASS）

- 独立读取落盘结构：`PRAGMA user_version=3`；三表列名/类型/主键顺序与设计逐列一致：
  - `temperature(time INTEGER, device_id TEXT, temperature REAL, humidity REAL, PK(time, device_id))`
  - `alarm_events(id INTEGER PRIMARY KEY AUTOINCREMENT, time, device_id, type, message)`
  - `pending_uploads(device_id, time, temperature, humidity, attempts DEFAULT 0, next_attempt_at DEFAULT 0, PK(device_id, time))`
- 索引：`idx_temperature_device(device_id, time)`、`idx_alarm_device(device_id, time)`、`idx_pending_uploads_next(next_attempt_at)` 名称与列序一致。
- `temperature` 同 `(time, device_id)` 二次写入仅 1 行且取新值；守护未运行（`guardActive=false`）不写任何行。
- 数据库文件名 `bwtemperature_database1.sqlite`；源码无 Android 数据库读取/导入路径（全仓库搜索仅有文档说明）。
- 异常降级：缺 `temperature` 表时读取返回空、写入 `.failed` 且记录原因；缺 `pending_uploads` 表时待发箱返回 `false/[]/0`，不崩溃。
- 重建（模拟重启）：写入后关闭并重新打开同一文件，版本仍为 3，读数/湿度保留。

### 3.4 查询（PASS）

- 最新读数（全部设备/单设备）、范围样本（含端点、升序、倒置范围空）、设备/全部报警、每日统计、最近 30 条 sparkline（时间正序、取最新 30 条）均按设计。
- 下降判定基线严格为 `[now-W-30min, now-W]`（W=10 的独立用例验证端点为 `from`、`to`，窗口外样本不返回；`W<=0` 返回空）。
- 空库全部返回空 / `nil` / `0` 行，不构造伪造 0 值统计。

### 3.5 上传待发箱（PASS）

- 幂等键 `(device_id,time)`：重复入队返回 false 且不改写既有值；`pendingCount` 正确。
- 到期取批：`next_attempt_at <= now` 且 `attempts < 20`，按 `(next_attempt_at, time, device_id)` 升序；边界 `== now` 可取（与 Android SQL 一致）。
- 失败退避：attempts 递增，next = now + 60/120/240/480/960/1800 秒；成功 `ack` 删除；`park` 置 attempts=20 保留行且不再自动取批；手动 reset 恢复 0/0；数据库缺表降级不崩溃。
- 独立用例同时覆盖 SQLite 适配器与 `UploadOutbox` 策略，未只验内存替身。

### 3.6 守护倒计时与状态编码（PASS）

- `measure_state`：`stopping=运行中`、`starting=已停止`、未知/缺失按停止；键名 `measure_state`、`finish_guard_time` 与 Android 一致。
- `remaining = finish - now` 秒：30 分钟 = 1800 秒，明确断言不等于 108000（不复刻 Android 约 60 倍恢复缺陷）。
- 到期 → `.expired`；非法字符串（`2026/12/02 22:00:00`、`2026-02-30`、`24:00:00`、空串）→ `.invalidFinishTime`；跨日 `23:30 + 2h = 次日 01:30`，剩余 7200 秒。
- App 侧：启动守护写入 `measure_state=stopping` 与 8 小时后的结束时间；终止并重启 App 后首页显示“停止/守护中 · 剩余 …”（G1 层级树与截图），即“重启后状态保留”。

### 3.7 交付约束（PASS）

- 未修改 Android/固件/网关/服务：`58e8709` 只改 `ios/`、`artifacts/`、`evidence/`、`file_manifest.txt`；当前 `git status` 仅本证据目录。
- 未导入 Android 数据：iOS 源码/测试无 Android DB 读取或数据文件复制；仅设计文档对比。
- 不伪造数据：空库/无读数路径返回空或 `--`，模拟器首页卡片显示 `-- ℃ / -- %RH` 与“尚未收到读数”。
- 无凭据入仓：未发现 AES 密钥、MQTT 口令、私钥或 Team 证书；证据与日志无口令。
- SQLite 既有列语义/键名/告警类型/文案未改：与 `TemperatureDatabaseHelper.kt` 逐列比对一致；`AlarmDomain` 仅新增基线窗口函数。

## 4. 模拟器 App 行为（补充层，非真机）

| 步骤 | 结果 | 证据 |
|---|---|---|
| 首装隐私同意后进入主界面 | 通过 | 主流程用例前段；`L1` 截图 |
| “设定”显示首装默认值 | 通过（6 项逐项断言） | `screenshots/L1_settings_first_run_defaults.png` |
| 新增设备（ID 小写输入） | 通过：提示“已添加 test（A1B2C3D4）”，列表显示大写 ID | `screenshots/L2_device_added_uppercased_id.png` |
| 首页卡片未收到读数 | 通过：两个 `--` 与单位、无 `0℃`/`0 %RH` | 首页层级树（G1） |
| 守护启动写入存储 | 通过：`measure_state=stopping`、`finish_guard_time=次日 00:19:32`（8 小时默认值） | 模拟器容器 plist |
| 应用终止/重启后设备与运行中守护保留并显示 | 通过：G1 层级树含 `停止`、`守护中 · 剩余 07:52:24`、`test` 卡片 | `screenshots/G1_guard_running_after_launch.png`、`logs/guard_hierarchy_after_stop_tap.txt` |
| 左滑删除并返回首页 | 通过：列表清空，首页卡片立即消失、回到空态 | `screenshots/D2_card_removed_after_delete.png`、`logs/uitest_focus_delete_final_pass.log` |

**真机未执行**：iPhone 未连接；真机重启/覆盖安装持久化、签名/IPA 分发按任务 `device_dependency` 留给后续窗口，本报告不据此声明真机通过。模拟器无蓝牙硬件，与本项无关。

## 5. 范围外观察（不改变本项判定，归属 ui-parity/v1）

**现象**：首页守护卡片在进程内点击“启动/停止”后不刷新，存储已正确写入。

- 复现 A（启停同一会话）：已持久化运行中守护 → 启动 App 显示“停止/守护中 · 剩余 07:52:24” → 点击“停止” → 存储立即变为 `measure_state=starting`、`finish_guard_time=16:27:12`，但 5 秒内界面仍显示“停止/守护中”，层级树在点击后 5 秒仍为旧值；G1/G2 截图字节数完全相同（202818 B）。
- 复现 B（主流程）：点击“启动”后存储为 `measure_state=stopping`、`finish_guard_time=次日 00:19:32`；10 秒内按钮未变为“停止”，16:21 截图仍为“未启动/启动”。
- 对比：应用重启后能正确显示运行中守护，说明数据层/持久化正确，问题在视图未订阅 `LocalDataStore` 的状态变化。
- 代码佐证：`AppState.localData` 为普通 `let`，`AppState` 未转发 `objectWillChange`；`HomeView`/`SensorListView` 以 `@EnvironmentObject appState` 读取 `appState.localData.*`，未使用 `@ObservedObject/@StateObject`。
- 归属：`ui-parity/v1` 验收包含“首页：守护按钮文字/颜色/状态与设计一致”“设定/守护交互”，应由该工作项修复并复验（最小修复方向：让视图观察 `LocalDataStore` 或由 `AppState` 转发其 `objectWillChange`）。
- 本项验收的“守护编码/remaining/到期/非法/跨日”与“重启后状态保留”均由宿主测试与重启实测通过；该观察不用于改判本项。

## 6. 测试侧工具性失败与修复（均已复跑）

| # | 现象 | 归属 | 修复 | 结果 |
|---|---|---|---|---|
| 1 | 独立测试编译失败：`deviceKey` 是静态成员却按实例调用 | 测试脚本错误 | 改为 `ParamsBook.deviceKey(...)` | 重新编译通过 |
| 2 | 独立测试边界断言错误：退避到期后仍期望该行不可取；产品按 `next_attempt_at <= now` 返回，与 Android 一致 | 测试预期错误 | 改为“到期前不可取、到期边界可取” | 18/18 通过 |
| 3 | UI 用例点“首页”时键盘挡住 TabBar，误留在列表页 | 测试流程错误 | 先用导航返回按钮离开列表，再切页签并断言“爱守护”导航栏 | 进入首页 |
| 4 | 模拟器重建删除 DerivedData 后 SPM 拉取遇到 `HTTP2 framing layer` 网络错误 | 测试环境 | 复用已解析的 `SourcePackages` 并以 `-disableAutomaticPackageResolution` 构建 | BUILD SUCCEEDED |
| 5 | 删除用例在 `cell.buttons` 内找不到删除按钮 | 测试选择器错误 | 实际层级中删除按钮是行的兄弟节点；改用 `app.buttons["删除"]` | 删除用例通过 |

以上均只修改测试脚本/测试环境，未改产品源码或断言预期。

## 7. 未执行（条件缺失）

| 项目 | 状态 | 原因 |
|---|---|---|
| 真机安装/启动/重启/覆盖安装持久化 | NOT EXECUTED | iPhone 未连接；本轮 `CODE_SIGNING_ALLOWED=NO` |
| 签名 / Archive / IPA / 分发 | NOT EXECUTED | 未提供 Team/证书/描述文件 |
| 后台/锁屏到期行为 | NOT EXECUTED | 需真机与时间窗口 |
| 设定页“恢复默认”按钮 UI | NOT EXECUTED（属 ui-parity/v1） | 当前设定页只读；本项只验参数表与不写存储语义 |

## 8. 清单与复现

- `file_manifest.txt` 已登记本证据目录全部文件；只读核对结果见 `verify_manifest_consistency.py` 输出（无缺失、无重复、无未登记）。
- 独立测试包：`evidence/ios_localdata_verify_20261202/independent_tests/`（仅路径依赖 `ios/Packages/AiShouHuCore`）。
- UI 测试工程：`evidence/ios_localdata_verify_20261202/uitest_harness_tester/`（独立 `TesterUITests.xcodeproj`，不进入产品构建）。
- 复现（凭据只从环境变量读取）：
  - `MAC_SSH_PASSWORD=… python evidence/ios_localdata_verify_20261202/mac_source_sync_check.py`
  - Mac：`cd ios/Packages/AiShouHuCore && rm -rf .build && swift test`
  - Mac：`cd evidence/ios_localdata_verify_20261202/independent_tests && rm -rf .build && swift test`
  - Mac：`xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug -destination 'generic/platform=iOS' -derivedDataPath /tmp/aishouhu_localdata_dd CODE_SIGNING_ALLOWED=NO build`
  - Mac：`bash evidence/ios_localdata_verify_20261202/uitest_harness_tester/run_tester_uitests.sh`（需模拟器；SPM 已解析）

## 9. 证据索引

```
logs/mac_core_swift_test.log                          # 77/0
logs/independent_tests_final_pass.log                 # 18/0
logs/independent_tests_attempt1_compile_error.log     # 测试脚本错误（已修）
logs/independent_tests_attempt2_assertion_error.log   # 测试预期错误（已修）
logs/mac_xcodebuild_list.log
logs/mac_xcodebuild_app_debug.log                     # BUILD SUCCEEDED
logs/mac_simulator_build.log                          # BUILD SUCCEEDED
logs/mac_simulator_build_attempt2_spm_network_error.log
logs/uitest_main_attempt1_nav_blocked_by_keyboard.log
logs/uitest_main_guard_not_refreshed.log
logs/uitest_focus_guard_toggle.log
logs/uitest_focus_delete_attempt1_swipe_lookup.log
logs/uitest_focus_delete_final_pass.log
logs/guard_hierarchy_after_stop_tap.txt
logs/delete_hierarchy_after_swipe.txt
screenshots/L1_settings_first_run_defaults.png
screenshots/L2_device_added_uppercased_id.png
screenshots/L2b_home_card_after_add.png
screenshots/L3_guard_tap_state.png
screenshots/G1_guard_running_after_launch.png
screenshots/G2_guard_stop_not_reflected.png
screenshots/D2_card_removed_after_delete.png
```
