# iOS BLE 链路：真机条件复核与实现侧自检（2026-12-02 21:30–22:00）

角色：iOS 工程（实现侧自检）。**不是**独立验收，不替代软件测试者的真机结论。

## 1. 条件复核（操作者回复“已准备好”后实际检查）

| 条件 | 实际观察 | 结论 |
|---|---|---|
| iPhone 连接/配对 | `devicectl list devices`：`iPhone`，State `connected`，iPhone 13 (iPhone14,5)，iOS 17.6.1 (21G93)，booted | 已配对 |
| 开发者模式 | 设备可被 Xcode 列出并安装开发签名包 | 已开启（以安装成功为证） |
| 代码签名身份 | `security find-identity -v -p codesigning`：1 valid identity（Apple Development，个人 Team） | 可用 |
| Xcode Team | `IDEProvisioningTeamByIdentifier`：Personal Team `M72X5MLWSN` | 可用 |
| 描述文件 | 构建时自动生成 `iOS Team Provisioning Profile: com.jinyuni.aishouhu`，并嵌入 App | 可用 |
| 网关 | 操作者声明已通电；蓝牙可达性/是否在范围内**未独立确认** | 待真机读取验证 |

## 2. 签名构建、安装与启动（实际执行）

| 步骤 | 命令要点 | 结果 |
|---|---|---|
| 签名构建 | `xcodebuild … -destination 'generic/platform=iOS' DEVELOPMENT_TEAM=M72X5MLWSN CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates OTHER_CODE_SIGN_FLAGS='--keychain ~/Library/Keychains/login.keychain-db' build` | `** BUILD SUCCEEDED **` |
| 签名校验 | `codesign -dv --verify --deep --strict` | `valid on disk` / `satisfies its Designated Requirement` |
| entitlements | `codesign -d --entitlements :-` | `application-identifier=M72X5MLWSN.com.jinyuni.aishouhu`、`get-task-allow=true`（Debug） |
| 安装 | `devicectl device install app` | 退出 0；`device info apps` 中存在 `com.jinyuni.aishouhu` |
| 启动 | `devicectl device process launch --terminate-existing com.jinyuni.aishouhu` | 退出 0；3 秒后 `device info processes` 可见 AiShouHu 进程 |

**过程问题与修复**：SSH 会话首次签名失败 `errSecInternalComponent`（登录钥匙串锁定/签名会话）。
处理：`security unlock-keychain` 解锁后，显式给 codesign 传 `--keychain`（`OTHER_CODE_SIGN_FLAGS`），
构建与签名通过。未修改钥匙串内容；口令与 Team 均未写入仓库/证据。

## 3. 真机 UI 自检（只读复用软件测试者原用例）

- 用例：`TesterUITests/TesterShellUITests/testGatewayScanUnavailableStateIsVisible`
  （与模拟器同一条用例，未修改其代码）。
- 运行方式：`xcodebuild test -destination 'platform=iOS,id=00008110-001179523E53801E'`
  + `DEVELOPMENT_TEAM/CODE_SIGNING_ALLOWED=YES`（测试工程默认 `CODE_SIGNING_ALLOWED=NO`，仅真机运行需要；
  该覆盖只作用于测试工程，不进入产品构建）。
- 结果：**TEST SUCCEEDED**（17.75 s）。设备上实际观察：
  - 首次同意隐私 → 系统权限弹窗允许（日志有 `Tap "允许" Button`）；
  - “我的 → 网关与上传设置”可达；
  - 点击“开始扫描”后，页面离开“尚未开始扫描”，显示
    **“正在搜索附近网关（按 FFE0 过滤，最多 10 秒）…”** → 真实 CoreBluetooth 扫描已启动；
  - 截图 `screenshots/B1_gateway_settings_before_scan.png`（344481 B）与
    `screenshots/B2_scan_state_reflected.png`（350720 B）不同，证明真机重绘。
- 原始日志：`device_uitest_scan_state.log`、`signed_build.log`、`signed_app_check.log`、
  `device_install.log`、`device_launch.log`、`device_processes.log`、`device_readiness.log`。
- 测试结束后已从设备卸载测试运行器 `com.jinyuni.testeruitests.xctrunner`；产品 App `com.jinyuni.aishouhu`（1.9/10）
  保留在设备上，便于测试者继续真机验收。

## 4. 仍未执行（必须由测试者/操作者完成，不能由本自检替代）

| 验收项 | 状态 | 原因 |
|---|---|---|
| 真实网关候选（FFE0/RSSI/名称）与保存/清除 | NOT EXECUTED | 扫描只确认启动；未确认网关在范围内、未在 UI 选择候选 |
| 真实 FFE2 读取 `DATA_OK` 与 actual/expected | NOT EXECUTED | 需要先在 App 内绑定网关（正常 UI 流程） |
| 0xA1 写入（withResponse/withoutResponse、最大写长） | NOT EXECUTED | 同上；未绑定传感器时不写 |
| 180 s 前台节拍、前台/保存/守护立即触发 | NOT EXECUTED | 需真机持续观察 |
| 后台/锁屏 `bluetooth-central` 行为 | NOT EXECUTED | 需真机与时间窗口；本增量未注册 BGAppRefresh |
| 真实负温/多设备/未知 ID 展示 | NOT EXECUTED | 需真实网关数据 |

本自检只证明：**当前源码可用开发 Team 签名、可安装并在真机启动、真实蓝牙扫描能启动且页面反映状态**。
其余真机验收由软件测试按原用例执行；本文件不构成测试通过结论。

## 5. 复现

```bash
# 凭据/Team 只从环境变量读取
MAC_SSH_PASSWORD=... MAC_DEV_TEAM=M72X5MLWSN \
  python evidence/ios_ble_device_20261202/run_mac_device_smoke.py   # 签名构建+安装+启动
MAC_SSH_PASSWORD=... MAC_DEV_TEAM=M72X5MLWSN \
  python evidence/ios_ble_device_20261202/run_device_uitest.py     # 真机 UI 自检（测试者原用例）
```

## 6. D3 修复与真机复测（2026-12-02 23:0x）

软件测试真机报告 `evidence/ios_ble_device_verify_20261202/test_report.md` 的 D3：冷启动后首次 BLE 操作被误报
“蓝牙已关闭”，需手动/180 s 后才恢复。根因已核实：`CBCentralManager` 刚创建时为 `.unknown/.resetting`，
旧代码把它们与 `.poweredOff` 一起映射为 `BLUETOOTH_OFF`，且 `poweredOn` 到达后不重试挂起动作。

**修复（`Platform/BLE/BleGatewayClient.swift`）**：

- 新增 `PendingAction`（scan/read）队列：中央设备未就绪时排队并显示“正在等待蓝牙就绪…/正在搜索…”，
  不再落错误的 `BLUETOOTH_OFF`；
- `centralManagerDidUpdateState(.poweredOn)` 执行排队动作；`.poweredOff/.unauthorized` 分别落
  `BLUETOOTH_OFF`/`PERMISSION_DENIED` 并清理排队；`.unsupported` 的扫描落 `scanFailed`（可区分），
  链接态保留“当前设备不支持蓝牙”说明；
- 排队动作 10 s 未等到 `poweredOn` 时落 `READ_INCOMPLETE`（读）/`scanFailed`（扫描），不残留 `CONNECTING`；
- 进入后台/停止扫描会清理排队，避免旧动作在新会话里执行。

**真机复测（同一 iPhone 13 / iOS 17.6.1，测试者原用例 `testRealGatewayScanToggleBindWriteAndColdLaunch`，只读复用）**：

| 观察点 | 修复前（测试者报告） | 修复后（本次） |
|---|---|---|
| 冷启动 4 s 链路 | 蓝牙已关闭 | **已连接** |
| 冷启动 14 s 链路 | 蓝牙已关闭 | **已连接** |
| 已保存网关读取 | 需手动/180 s 后 `DATA_OK` | 立即 `DATA_OK`：`bytes=160 expected=32 devCount=1 placeholder=0 elapsedMs=217 id=AE13` |
| 绑定写入 | 手动读取后 `已写入 6 B（有响应确认）` | 保存后首轮即 `已写入 6 B（有响应确认）` |

用例结果：**TEST SUCCEEDED**（89.6 s）。原始日志：`device_uitest_coldlaunch_after_fix.log`；
截图：`screenshots_after_fix/H6_cold_launch_4s.png`、`H7_cold_launch_14s.png`、`H3_saved_terminal.png`。
本次运行首页 ID 提取为空（`reported_ids=`），因此未执行“绑定真实 ID 后手动读取”子步骤；
已保存网关的首轮读取与 0xA1 写入已在 `saved_*` 字段观察到。

**回归**：Mac `swift test` 133/0（含 `swift package clean`）；App Debug 构建与 `clean build` 均 `BUILD SUCCEEDED`；
模拟器原用例（`.unsupported` 分支）仍 `TEST SUCCEEDED`。

**冷启动首次扫描（D3 的另一个子项）**：在干净安装后立即用测试者的
`testRealGatewayScanSaveReadBindCadenceAndClear` 复测（同一 iPhone，未展开搜索）：
`used_expanded=false`、`candidate_count=1`、候选 `…AE13 · 含 FFE0 || RSSI -38 dBm`、
`first_terminal=已连接`、`first_diagnostics=DATA_OK bytes=160 expected=32 devCount=1 placeholder=0 elapsedMs=135`、
无绑定设备时 `未写入：没有绑定设备`、清除后 `未绑定网关/未绑定`。用例 `TEST SUCCEEDED`（390 s）。
证据：`device_uitest_coldstart_scan_after_fix.log`、`screenshots_after_fix/R1…R12`。

**仍未验证（不变）**：真实负温/多设备归因、真机权限拒绝/蓝牙关闭分支、9/10 容量拒绝、
后台/锁屏行为、以及“扩大搜索”开关的自动化（测试者列为 NOT VERIFIED）。
