# iOS BLE 网关链路 修复复验报告（D3 冷启动修复）

- 结论：**TEST_PASS（本项与当前版本已测范围）**
- 被验实现：Git `c64dae2`（修复 `BleGatewayClient` 冷启动就绪排队；产品源其余部分与 `c24e480` 相同）
- 复验角色：software_tester / software_verification（独立签名构建、独立真机 UI 流程）
- 复验日期：2026-12-02 23:50 – 2026-12-03 00:5x（Mac 本地时间）
- 证据目录：`evidence/ios_ble_fixverify_20261202/`
- 前轮失败：`evidence/ios_ble_device_verify_20261202/test_report.md`（D3：冷启动误报蓝牙关闭）

---

## 1. 环境与身份

| 项 | 值 |
|---|---|
| Mac | `mac@192.168.0.100`（操作者既有授权；口令仅从环境变量读取，未写入证据） |
| macOS / Xcode | 15.5 (24F74) / Xcode 16.4 (16F6)，iPhoneOS SDK 18.5 |
| 真机 | iPhone 13（iPhone14,5），iOS 17.6.1 (21G93)，已配对、开发者模式开启、DDI 可用 |
| 签名 | Apple Development 身份；Team `M72X5MLWSN`（个人 Team）；自动描述文件 |
| 构建/安装 | Debug / generic iOS / 开发签名；`codesign` 校验通过；`devicectl install` 退出 0 |
| 源一致性 | `ios/` 94 + `scripts/ios` 3 = 97 个产品文件与工作区逐字节一致；证据目录随后本地增长 |

证据：`logs/device_signed_build.log`、`logs/device_codesign.log`、`logs/device_install.log`、`logs/device_readiness_fix.log`、`logs/mac_core_swift_test_133_pass.log`。

## 2. 前轮缺陷 D3 的修复复验（核心）

**修复点**：`BleGatewayClient` 在 `CBCentralManager` 为 `.unknown/.resetting` 时将扫描/读取排队并显示“正在等待/搜索”，
`poweredOn` 后执行排队动作；`.poweredOff/.unauthorized` 分别落明确状态；10 s 未就绪落 `READ_INCOMPLETE`/`scanFailed`。

| 复现 | 修复前（前轮） | 本次当前版本 | 证据 |
|---|---|---|---|
| 保存网关后终止/重启（蓝牙保持开启） | 4 s / 14 s 均“蓝牙已关闭”，需手动或 180 s 才恢复 | **4 s / 14 s 均“已连接”** | `logs/testA_cold_run_summary.log`、`screenshots/fix_cold_Y1_cold_launch_4s.png`、`Y2_…14s.png` |
| 冷启动首轮读取 | `diagnostics=nil` | **DATA_OK**：`bytes=160 expected=32 devCount=1 placeholder=0 elapsedMs=288 id=AE13` | `logs/fix_cold_hierarchy_launch_read_bind.txt`、`logs/testA_cold_run_summary.log` |
| 冷启动首轮绑定写入 | 无 | **已写入 6 B（有响应确认）** | 同上 |
| 干净安装后首次 FFE0 过滤扫描 | 0 候选/未启动，需第二次扫描 | **首次即 1 候选**：`…AE13 · 含 FFE0 · RSSI -37 dBm` | `logs/testB_scan_run_summary.log`、`screenshots/fix_scan_X1_first_filtered_scan.png` |

**结论**：D3 已修复；冷启动立即触发、首次扫描与首轮读取均按预期工作。

## 3. 真机验收项逐项结果

| 验收点 | 真实观察 | 证据 |
|---|---|---|
| 发现/候选展示 | 首次过滤扫描即显示候选名/`…AE13`/RSSI −37/含 FFE0；不自动连接 | `logs/testB_scan_run_summary.log`、`screenshots/fix_scan_X1…png` |
| 保存/清除 | 保存后持久化 identifier（冷启动仍可读）；清除后 `未绑定网关`/`未绑定`，无默认 MAC | `logs/testA_cold_run_summary.log`、`screenshots/fix_cold_Y6_after_clear.png` |
| 扩大搜索开关 | 坐标点击后值 0→1；点击“开始扫描”显示 **“正在扩大搜索（不过滤，最多 10 秒）…”**；停止后“扫描结束” | `logs/testZ_toggle_run_summary.log`、`screenshots/fix_toggle_Z2_toggle_scan.png` |
| 蓝牙关闭状态 | 在“设置→蓝牙”确认“关闭蓝牙？”后，扫描显示 **“蓝牙未开启：请打开系统蓝牙后重试”**（连续两次扫描一致） | `logs/testV_bluetooth_off_run_summary.log`、`screenshots/fix_poll_V1b…png` |
| 权限拒绝状态 | 在“设置→爱守护→蓝牙”关闭权限后，扫描显示 **“缺少蓝牙权限：请在系统设置中允许蓝牙后重试”** | `logs/testU_permission_run_summary.log`、`screenshots/fix_perm_U1…png` |
| 关闭/拒绝后恢复 | 重新开启蓝牙/权限后再次扫描均发现 1 个候选（AE13） | 同上 `V2`/`U2` |
| 连接/读取 | 真实 FFE2：`DATA_OK bytes=160 expected=32 devCount=1 placeholder=0 reason=- elapsedMs=133/288 id=AE13`；160 B 中只按 N=1 消费，尾块忽略 | `logs/fix_scan_hierarchy_saved_first_read.txt`、`logs/fix_scan_hierarchy_manual_read_bind_write_fix.txt` |
| 未知 ID 本地展示 | 真实传感器 `6A002C00` 以“未绑定设备（仅本地展示）”显示；保存/绑定后进入绑定卡片；不归因 | `logs/fix_scan_hierarchy_home_readings_fix.txt`、`screenshots/fix_scan_X3_home_readings.png` |
| 无绑定不写 | `未写入：没有绑定设备` | `logs/fix_scan_hierarchy_saved_first_read.txt` |
| 真实 0xA1 写入 | 绑定真实 ID 后手动读取：**`已写入 6 B（有响应确认）`**（withResponse） | `logs/fix_scan_hierarchy_manual_read_bind_write_fix.txt`、`screenshots/fix_scan_X4…png` |
| 立即触发 | 保存后立即读；手动读；启动守护后读取（00:04:55→00:05:50）；前台恢复后读取（00:05:50→00:05:59） | `logs/testA_cold_run_summary.log`、`logs/testB_scan_run_summary.log` |
| 180 s 前台节拍 | 最近读取 00:01:55 → 00:04:55（180 s 周期读取完成） | `logs/testA_cold_run_summary.log`、`screenshots/fix_cold_Y4_after_180s.png` |
| 停止守护后仍读取 | 停止守护后前台恢复仍触发并完成读取 | `logs/testA_cold_run_summary.log` |
| 诊断字段 | `link_state/bytes/expected/devCount/placeholder/reason/elapsedMs/id` 每轮一行；无密文/密钥 | `logs/fix_scan_hierarchy_manual_read_bind_write_fix.txt` |

## 4. 宿主与静态回归（同一产品源）

| 检查 | 结果 | 证据 |
|---|---|---|
| 产品 Core `swift test`（清空 `.build`） | **133 tests / 0 failures** | `logs/mac_core_swift_test_133_pass.log` |
| 静态兼容/状态核对 | **24/24 通过**（GATT、AES 同值仅输出 MATCH、无 `requestMtu`/`MTU_TOO_SMALL`、0xA1、观察/展示） | `logs/static_checks_output.txt` |
| 独立验证包（前一轮同一 Core 源：BLE 22 + 展示 3） | **25/0**（Core 未改；本修复只在 App 层 `BleGatewayClient`） | `evidence/ios_ble_reverify_20261202/logs/independent_final_pass_25.log` |
| 签名构建/安装 | `BUILD SUCCEEDED`、codesign 通过、install/launch 0 | `logs/device_signed_build.log`、`logs/device_codesign.log`、`logs/device_install.log` |

## 5. 未覆盖/限制（明确区别于通过）

| 项 | 状态 | 说明 |
|---|---|---|
| 真实负温、多设备数据 | NOT OBSERVED | 真实网关本轮仅 N=1、23.1 ℃ 正温；负温/多设备/尾块由宿主与独立测试覆盖（真实尾块已观察：160 B/expected 32 B） |
| 后台/锁屏固定节拍 | NOT VERIFIED | 本增量不承诺固定节拍；已验证前后台切换后立即读取；后台长期行为需专门时间窗口 |
| 9/10 容量与写长度上限的真机分支 | NOT EXECUTED（宿主覆盖） | 需构造 10 台真实设备；宿主 `GatewayBindList` 用例覆盖 |
| iOS 14 运行时 | NOT EXECUTED | 部署目标 14.0 由构建产物证实；Mac 仅有 iOS 18.6 模拟器与 iOS 17.6.1 真机 |
| MQTT 整批转发（未知 ID 拒绝） | 宿主覆盖，服务端链路属后续 | 本轮验证本地展示与转发拒绝逻辑；MQTT 连接/上报为后续增量 |

## 6. 测试侧工具性失败与修正（均已复跑）

| # | 现象 | 归属 | 处理 |
|---|---|---|---|
| 1 | 首次真机流程在“我的→传感器列表”失败（iPhone 13 上入口在屏外） | 测试脚本 | 增加滚动查找 |
| 2 | 从首页推入网关设置后切回“首页”仍停留推入页，取不到首页 ID | 测试脚本 | 增加导航返回/已在该页判断 |
| 3 | “立即读取一次”在列表底部不可见 | 测试脚本 | 滚动后再点击，获得真实 0xA1 结果 |
| 4 | “扩大搜索”开关普通 tap/行标签 tap 不变值 | 测试脚本 | 改为开关坐标点击（dx=0.92）；0→1 并观察到扩大搜索阶段 |
| 5 | “关闭蓝牙？”确认框未确认，导致误判蓝牙关闭无状态 | 测试脚本 | 确认框点击“关闭”后复测，得到“蓝牙未开启…” |
| 6 | 关闭 App 蓝牙权限后 App 被系统重启，未回到网关页 | 测试脚本 | 重新导航到网关设置并复测，得到“缺少蓝牙权限…” |
| 7 | App 权限页“蓝牙”是宽 358 pt 的行元素，tap 中心未切开关 | 测试脚本 | 点行右端开关坐标后 1→0 / 0→1 |

未修改产品源码、断言预期或验收判据。

## 7. 范围与安全

- `c64dae2` 仅改 `ios/AiShouHu/Platform/BLE/BleGatewayClient.swift`、README 与证据；未改 Android/固件/网关/服务。
- 证据/日志不含 AES 密钥、MQTT 口令、CA 私钥、完整账号或密文；密钥比较只输出 MATCH。
- 本证据目录全部文件已登记 `file_manifest.txt`；只读核对为 0 缺失/0 重复/0 未登记。

## 8. 证据索引

```
logs/device_signed_build.log / device_codesign.log / device_install.log
logs/device_readiness_fix.log
logs/mac_core_swift_test_133_pass.log
logs/static_checks_output.txt
logs/testB_scan_run_summary.log / testB_scan_uitest.log       # 干净安装首次扫描→保存→读取→绑定→0xA1
logs/testA_cold_run_summary.log / testA_cold_uitest.log       # 冷启动 4/14s、首轮读、180s、触发、清除
logs/testZ_toggle_run_summary.log / testZ_toggle_uitest.log   # 扩大搜索开关与阶段
logs/testV_bluetooth_off_run_summary.log / …_uitest.log       # 蓝牙关闭状态与恢复
logs/testU_permission_run_summary.log / …_uitest.log          # 权限拒绝状态与恢复
logs/fix_scan_hierarchy_first_filtered_scan.txt
logs/fix_scan_hierarchy_saved_first_read.txt
logs/fix_scan_hierarchy_manual_read_bind_write_fix.txt
logs/fix_cold_hierarchy_cold_launch_4s.txt / _14s.txt
logs/fix_cold_hierarchy_launch_read_bind.txt
logs/fix_cold_hierarchy_after_clear.txt
screenshots/fix_scan_X1…X4.png
screenshots/fix_cold_Y1…Y6.png
screenshots/fix_toggle_Z1…Z2.png
screenshots/fix_poll_V1…V2.png
screenshots/fix_perm_U1…U2.png
```

## 9. 复现

```
MAC_UNLOCK_PW=… bash …/run_fix_scan.sh    # 签名构建 + 干净安装 + 首次扫描/读取/绑定/0xA1
MAC_UNLOCK_PW=… bash …/run_fix_cold.sh    # 冷启动 + 180 s + 触发 + 清除
MAC_UNLOCK_PW=… bash …/run_fix_toggle.sh  # 扩大搜索开关
MAC_UNLOCK_PW=… bash …/run_fix_poll.sh    # 蓝牙关闭状态（需确认“关闭蓝牙？”）
MAC_UNLOCK_PW=… bash …/run_fix_perm.sh    # App 蓝牙权限拒绝/恢复
```
