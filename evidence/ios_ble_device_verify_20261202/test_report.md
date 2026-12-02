# iOS BLE 网关链路 真机复验报告（ios/ble-link/v1）

- 结论：**TEST_FAIL**
- failure_cause：`MEASURED_DEFECT`
- 被验实现：Git `132b965`（产品源码与 `c24e480` 相同；本提交只新增实现侧真机证据与 README）
- 复验角色：software_tester / software_verification（独立签名构建、独立真机 UI 流程）
- 复验日期：2026-12-02（Mac 本地时间 22:24–23:00）
- 证据目录：`evidence/ios_ble_device_verify_20261202/`
- 前轮记录：`evidence/ios_ble_verify_20261202/`（D1/D2）、`evidence/ios_ble_reverify_20261202/`（修复复验与外部条件）

---

## 1. 环境与身份

| 项 | 值 |
|---|---|
| Mac | `mac@192.168.0.100`（操作者既有授权；口令仅从环境变量读取，未写入证据） |
| macOS / Xcode | 15.5 (24F74) / Xcode 16.4 (16F6)，iPhoneOS SDK 18.5 |
| 真机 | iPhone 13（iPhone14,5），iOS 17.6.1 (21G93)，`pairingState: paired`、`developerModeStatus: enabled`、`ddiServicesAvailable: true` |
| 签名 | 1 valid Apple Development identity；Team `M72X5MLWSN`（个人 Team）；自动生成描述文件 |
| 产品构建 | Debug / generic iOS / 开发签名；`codesign --verify --deep --strict` 通过；entitlements `application-identifier=M72X5MLWSN.com.jinyuni.aishouhu`、`get-task-allow=true`（仅 Debug） |
| 安装/启动 | `devicectl install` / `process launch` 均退出 0 |
| 源一致性 | `ios/` 94 文件、`scripts/ios` 3 文件与工作区逐字节一致（证据目录在上传后本地继续增长，故整体目录比对会列出本地证据文件，不影响产品源结论） |

原始证据：`logs/device_signed_build.log`、`logs/device_codesign.log`、`logs/device_install.log`、`logs/device_uninstall.log`、`logs/source_sync_output.txt`。

## 2. 真机实测通过项

| # | 验收点 | 真实观察 | 证据 |
|---|---|---|---|
| 1 | 发现/保存/清除 | 初始化完成后扫描发现 `…AE13 · 含 FFE0 · RSSI -37 dBm`；保存后显示 `xxx（…AE13）`；清除后 `未绑定网关` / `未绑定`，无默认 MAC | `logs/device_scanbind_run_summary.log`、`screenshots/H2_expanded_scan.png`、`logs/hierarchy_after_clear_followup.txt` |
| 2 | 真实 FFE2 读取 | **DATA_OK**；`bytes=160 expected=32 devCount=1 placeholder=0 reason=- elapsedMs=166/258/260 id=AE13`；返回 160 B 中只按 N=1 消费，尾块未当设备 | `logs/hierarchy_bound_read_write.txt`、`logs/device_first_uitest.log`、`logs/device_bindwrite2_uitest.log` |
| 3 | 真实数据解码/展示 | 网关 ID `AE13`；真实传感器 ID `6A002C00`，**23.1 ℃ / 36 %RH**，`最近接收 22:25:39`；合法未知 ID 以“未绑定设备（仅本地展示）”显示，说明不参与整批转发/不归因 | `logs/hierarchy_home_readings.txt`、`screenshots/R5_home_readings.png` |
| 4 | 无绑定不写 | 绑定列表为空时显示 `未写入：没有绑定设备` | `logs/hierarchy_first_read_terminal.txt`、`logs/device_scanbind_run_summary.log` |
| 5 | 真实 0xA1 写入 | 绑定真实 ID `6A002C00` 后手动读取：`已写入 6 B（有响应确认）`（withResponse；`[0xA1,1,6A002C00]` = 6 B） | `logs/hierarchy_bound_read_write.txt`、`screenshots/L1_bound_read_write.png`、`logs/device_bindwrite2_run_summary.log` |
| 6 | 立即触发（保存/手动/启动守护/前台） | 保存与手动立即读取；守护启动后最近读取 22:36:35 → 22:37:29；前台 22:37:29 → 22:37:39 | `logs/device_followup_run_summary.log` |
| 7 | 180 s 前台节拍 | 冷启动后首轮失败（见缺陷），下一轮在激活约 180 s 后完成：`有效 1 台 / 占位 0 台（最近读取 22:36:35）` | `logs/device_followup_run_summary.log`、`screenshots/F5_after_180s_cadence.png` |
| 8 | 停止/页面销毁 | 点击“停止”后 `扫描结束（未自动连接）`；离开页面再返回仍为已结束 | `logs/device_followup_run_summary.log` |

宿主侧（同一源码）：产品 `swift test` **133/0**；独立包 **25/0**；静态核对 **24/24**（GATT/0xA1/AES 同值/无 MTU/观察修复/本地展示）。
证据：`logs/static_checks_output.txt`、`evidence/ios_ble_reverify_20261202/logs/…`（前轮，同一源码）。

## 3. 实测缺陷（阻断通过）

### D3. 冷启动后的首次 BLE 操作被误报为“蓝牙已关闭”，且不会立即重试

**复现（当前版本，真机，无需人工改蓝牙）**：

1. App 已保存网关 `AE13`，并已成功读取 `DATA_OK`（同一会话内）。
2. 终止 App 后重新启动；手机蓝牙保持开启，无任何用户操作。
3. 首页“网关链路”显示 **“蓝牙已关闭 / 蓝牙未开启”**：冷启动 4 s、14 s 均如此；继续观察（约 30 s 的截图 H8）仍为“蓝牙已关闭”，`最近读取` 为空、`绑定写入` 为“尚未读取”。
4. 在同一会话内点击“立即读取一次”（或等待 180 s 周期读取）后，立刻得到 `DATA_OK`，并在绑定真实 ID 后写入成功 `已写入 6 B（有响应确认）`。
5. 另一轮冷启动（此前无绑定）同样：launch `蓝牙已关闭`，约 180 s 后的周期读取才恢复为 `DATA_OK`。

**预期**：冷启动/进入前台应立即开始一轮读取；蓝牙实际开启时不得显示“蓝牙关闭”；若中央设备尚在初始化，应等待 `poweredOn` 后重试，而不是落一个错误的 `BLUETOOTH_OFF` 终态。

**实际**：冷启动后的首次读取/扫描在 `CBCentralManager` 尚未就绪时被判定为 `BLUETOOTH_OFF`；界面显示蓝牙已关闭，数据要等 180 s 周期或用户手动点击才恢复。首次按 FFE0 过滤的扫描同样未启动（`filtered_count=0`、无扫描阶段文案），第二次扫描才找到 `AE13`。

**代码根因（定位给实现）**：

- `BleGatewayClient.readRound` 与 `startScan` 将 `central.state` 的 `.poweredOff / .resetting / .unsupported / .unknown` 一并映射为 `.bluetoothOff`（`BleGatewayClient.swift` 状态分支）。
- `GatewayCoordinator.activate()` 的立即触发 → `activeClient()` 才惰性创建 `CBCentralManager`；创建瞬间状态通常为 `.unknown/.resetting`，于是首轮立即读/扫描被误判为蓝牙关闭。
- `centralManagerDidUpdateState(.poweredOn)` 仅写日志，不重试待处理轮次；下一次机会只能是 180 s 周期定时器或用户手动读取。

**影响验收条**：

- “蓝牙关闭/权限拒绝/扫描失败分别给出可区分状态”：实际把“初始化中”显示成“蓝牙关闭”。
- “App 进入前台…立即触发”：触发发生了，但以错误终态结束，用户在约 180 s 内看不到数据。
- “发现流程 FFE0 过滤 10 s”：冷启动后的首次扫描可能根本不启动，需要用户再次点击。
- “每轮落明确终态，不残留 CONNECTING”：虽落到终态，但终态错误且掩盖真实链路可用性。

**证据**：

- 冷启动层级（14 s）：`logs/hierarchy_cold_launch_14s.txt` — `网关链路 / 蓝牙已关闭 / 蓝牙未开启`。
- 冷启动截图 4 s/14 s：`screenshots/H6_cold_launch_4s.png`、`H7_cold_launch_14s.png`。
- 同一会话手动读取恢复：`logs/device_bindwrite2_run_summary.log` —
  `launch_terminal=蓝牙已关闭 … final_terminal=已连接 … link_state=DATA_OK bytes=160 expected=32 devCount=1 … final_bind=已写入 6 B（有响应确认）`。
- 前一轮 180 s 后恢复：`logs/device_followup_run_summary.log` —
  `launch_terminal=蓝牙已关闭 … cadence_after=有效 1 台 / 占位 0 台（最近读取 22:36:35）`。
- 首次过滤扫描未启动、第二次扫描成功：`logs/device_scanbind_run_summary.log` —
  `filtered_count=0`、`expanded_count=1`、`…AE13 · 含 FFE0`、`RSSI -37 dBm`。

**建议修复边界**：区分“初始化中/重置中”和“蓝牙关闭”；在 `activate()` 或首次读取前等待 `centralManagerDidUpdateState(.poweredOn)`，成功后再执行挂起的读取/扫描；`poweredOn` 到达时重试待处理轮次。修复后需在同一真机重做：冷启动立即读、冷启动首次扫描、180 s 周期、手动/守护/前台触发。

## 4. 未验证 / 未观察（不得写成通过）

| 项 | 状态 | 原因 |
|---|---|---|
| “扩大搜索（不过滤 FFE0）”开关 | NOT VERIFIED | UI 自动化对开关/行标签的点击未改变其值（0→0），未观察到“正在扩大搜索…”阶段；可能是自动化限制或 UI 问题，需人工点按确认 |
| 真实负温、多设备、未知 ID 的多设备归因 | PARTIAL | 真机仅观察到 N=1、23.1 ℃ 正温；负温/多设备由宿主测试覆盖，真机未出现该数据 |
| 后台/锁屏 bluetooth-central 行为 | NOT VERIFIED | 仅验证前台节拍与前后台切换立即触发；后台固定节拍本增量不承诺 |
| 真机权限拒绝/蓝牙关闭分支 | NOT VERIFIED | 本轮权限已授予、蓝牙开启；宿主/模拟器覆盖状态机，真机分支未单独触发 |
| 9/10 容量拒绝与写长度上限的真机分支 | NOT VERIFIED | 需构造超容量/写长度场景；宿主测试覆盖编码与上限判断 |

## 5. 测试侧工具性失败与修正（均已复跑）

| # | 现象 | 归属 | 处理 |
|---|---|---|---|
| 1 | 首次真机用例在“我的→传感器列表”失败：iPhone 13 上该入口在屏幕外 | 测试脚本 | 增加滚动查找后重跑；后续用例绑定成功（`hierarchy_bound_read_write.txt`） |
| 2 | 从首页进入网关设置属于 Home 导航栈，切回“首页”仍停留在推入页，导致取不到首页传感器 ID | 测试脚本 | 增加导航栏返回/已在该页判断；后续用已确认真实 ID 完成 0xA1 |
| 3 | “立即读取一次”按钮位于列表底部，XCUITest 视为不可点击 | 测试脚本 | 滚动到按钮后再点击；`已写入 6 B` 由此获得 |
| 4 | 开关值点击后仍为 0 | 未定（自动化或 UI） | 保留观察，列为 NOT VERIFIED，不据此判产品缺陷 |

未修改产品源码、断言预期或验收判据；签名 Team/口令只用于本次构建，未写入证据。

## 6. 范围与安全

- Git `132b965` 仅新增实现侧真机证据与 README；产品源码与 `c24e480` 相同。
- 未修改 Android/固件/网关/服务源码。
- 证据与日志不含 AES 密钥、MQTT 口令、CA 私钥、完整账号或密文；签名口令/Team 私密信息未写入。
- 本证据目录全部文件已登记 `file_manifest.txt`；只读核对为 0 缺失/0 重复/0 未登记。

## 7. 证据索引

```
logs/device_signed_build.log              # 签名构建 BUILD SUCCEEDED
logs/device_codesign.log                  # codesign/entitlements
logs/device_install.log                   # 真机安装退出 0
logs/device_uninstall.log
logs/device_first_run_summary.log         # 首轮真机流程（DATA_OK/未知 ID 展示）
logs/device_first_uitest.log
logs/device_followup_run_summary.log      # 180s、守护/前台触发、清除
logs/device_followup_uitest.log
logs/device_rebind_run_summary.log
logs/device_rebind_uitest.log
logs/device_scanbind_run_summary.log      # 首次过滤扫描失败、第二次发现 AE13
logs/device_scanbind_uitest.log
logs/device_bindwrite_run_summary.log
logs/device_bindwrite_uitest.log
logs/device_bindwrite2_run_summary.log    # 冷启动缺陷 + 手动恢复 + 0xA1 写入
logs/device_bindwrite2_uitest.log
logs/hierarchy_first_read_terminal.txt    # DATA_OK · 160 B · N=1；未写入：没有绑定设备
logs/hierarchy_home_readings.txt          # 6A002C00 / 23.1 ℃ / 36 %RH / 仅本地展示
logs/hierarchy_cold_launch_4s.txt
logs/hierarchy_cold_launch_14s.txt        # 蓝牙已关闭/蓝牙未开启
logs/hierarchy_bound_read_write.txt       # DATA_OK + 已写入 6 B（有响应确认）
logs/hierarchy_after_clear_followup.txt   # 未绑定网关/未绑定
logs/static_checks_output.txt             # 24/24
logs/source_sync_output.txt               # ios/scripts 与工作区一致（证据目录本地增长）
screenshots/R5_home_readings.png
screenshots/F1_launch_immediate_read.png
screenshots/F5_after_180s_cadence.png
screenshots/H2_expanded_scan.png
screenshots/H6_cold_launch_4s.png
screenshots/H7_cold_launch_14s.png
screenshots/H8_toggle_validation.png
screenshots/L1_bound_read_write.png
```

## 8. 复现命令

签名构建/安装与本轮 UI 流程由测试侧脚本执行（凭据/Team 只从环境变量读取）：

```
MAC_UNLOCK_PW=… bash …/run_device_verify.sh        # 签名构建/安装/首轮流程
MAC_UNLOCK_PW=… bash …/run_device_followup.sh      # 180s/触发/清除
MAC_UNLOCK_PW=… bash …/run_device_scan_bind.sh     # 扫描/开关/冷启动
MAC_UNLOCK_PW=… bash …/run_device_bindwrite2.sh    # 绑定真实 ID 后 0xA1
```

冷启动缺陷最小复现：真机保存网关并成功读取一次 → 终止 App → 重新打开（蓝牙保持开启）→ 首页显示
“蓝牙已关闭/蓝牙未开启”；点击“立即读取一次”后立刻恢复 DATA_OK 并可完成 0xA1 写入。
