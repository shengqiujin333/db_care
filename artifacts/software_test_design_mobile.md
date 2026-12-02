# 软件测试设计（TD-MOB-001 v1.7 / Android 与 iOS 双端功能、报警与真机链路）

**v1.7 修订（2026-12-02）**：按 `artifacts/test_design_review_mobile.md` 的 `TEST_DESIGN_REWORK`（R14）修订 Android 读回调空密文用例——把 `value = null` 与 `value = ByteArray(0)`（非 null）拆为 `SW-RD-F19a`/`SW-RD-F19b`，按当前 `MqtttService.onCharacteristicRead` 控制流分别给出入口、调用顺序、唯一终态（null → `READ_INCOMPLETE`/`LENGTH_NOT_ALIGNED`；非 null 0 B → `CIPHERTEXT_NOT_ALIGNED`/`READ_INVALID`）与无读数等副作用断言；要求宿主验证从回调入口分别构造两种表示，不得只断言终态映射，也不得直接调用 `unaligned(0)` 制造假覆盖；同步 §8.1、§8.2、§9.2、§9.2.1、§13.6/§13.7 的 F19 范围。v1.6 的上游事实同步及 v1.5 的 R11/R12/R13/N1、v1.4 的 A-4 契约、v1.3 的 R10、v1.2 的 R6–R9、v1.1 的 R1–R5 关闭结论全部保留；**不重建用例矩阵、不新增产品功能门槛、不改产品业务规则**。本文件只做设计：设计时未安装、启动、操作手机，未构建/签名/烧录，未打开串口、逻辑分析仪、网关或服务写接口；仅做仓库/源码/工件只读核对与既有环境/验证证据的引用。`DESIGN_READY` 只表示本设计可被执行，**不表示任何 App 功能、报警、链路、真机安装或产品验收已执行/通过**。

状态：软件测试设计产物（`software_tester.software_test_design`，输出端口 `test_design`）。**v1.6 修订（2026-12-02）**：只同步当前上游事实与已批准契约，不重建用例矩阵、不新增产品功能门槛、不改产品业务规则——① Android A-1/A-2/A-3/A-4 已由实现交付并由独立验证能力实际复跑（§2.1、§4.3.2、§6.1、§11）；② iOS 架构以 **IA-002 rev 2.0** 取代 IA-001（I-FINAL/I-TEST 身份、必需 `IOS-H-READING`、可选帧级/上传桩、读取终态顺序新增空密文分支、iOS 无 `MTU_TOO_SMALL`；§7、§7.3.1）；③ 按实际验证证据补充执行前置（普通报警开关 0/0 的语义、`dev_id` 大小写规范化、`t_x10` 类型错误原因串、A-TEST 服务实例重建复位未直接触发、测试数据保留待授权）；④ A-FINAL/A-TEST 身份改记当前产品源码提交 `7d2943e` 的实际构建摘要（§2.1）。v1.5 的 R11/R12/R13/N1、v1.4 的 A-4 契约对齐、v1.3 的 R10 及 v1.2 的 R6–R9、v1.1 的 R1–R5 关闭结论全部保留；变更记录见 §13.6。本文件**只做设计**：设计时未安装、启动、操作手机，未构建/签名/烧录，未打开串口、逻辑分析仪、网关或服务写接口；仅做仓库/源码/工件只读核对与既有环境/验证证据的引用。`DESIGN_READY` 只表示本设计可被执行，**不表示任何 App 功能、报警、链路、真机安装或产品验收已执行/通过**。

**v1.5 修订（2026-12-01）**：按 `artifacts/test_design_review_mobile.md` 的 `TEST_DESIGN_REWORK`（R11/R12/R13/N1）修订——R11 拆分 `SW-CI-01` 的合法/非法/重复并发输入判据（同秒重放合法，只有递减才拒绝；`seq` 仅作关联，不作去重键）；R12 将 `SW-CI-02` 的通过条件限定为**注入事件自身的因果副作用**，并给出与生产自然流量（轮询/待发重试/外部 RF）的有界区分与污染 trial 处理；R13 明确 AB-003/AB-004 仅为历史对照，环境安装/回装门槛改按当次交付的 A-FINAL/A-TEST 身份（详见环境计划）；N1 统一 iOS 当前事实与层级字典（新增 `L2a` App 读取级，与 AA-007 的“L1”给出对照）。v1.4 的 A-4 契约对齐、v1.3 的 R10 及 v1.2 的 R6–R9、v1.1 的 R1–R5 关闭结论全部保留；v1.5 **不重建用例矩阵、不新增产品功能门槛、不改产品业务规则**，变更记录见 §13.5；v1.0–v1.4 保留在 Git 历史。本文件**只做设计**：设计时未安装、启动、操作手机，未构建/签名/烧录，未打开串口、逻辑分析仪、网关或服务写接口；仅做仓库/源码/工件只读核对与既有环境记录的引用。`DESIGN_READY` 只表示本设计可被执行，**不表示任何 App 功能、报警、链路、真机安装或产品验收已执行/通过**。

- 负责角色：软件测试
- 设计日期：2026-11-29（Asia/Shanghai）；修订日期：2026-11-29（v1.3）、2026-12-01（v1.4、v1.5）、2026-12-02（v1.6、v1.7）
- 被测对象：本轮仓库源码构建的 **Android App** 与 **原生 iOS App**；传感器、网关、既有服务只作为测试链路/外部条件。
- 主要依据：当前 Project Goal；`artifacts/test_design_review_mobile.md`（v1.6 复审 `TEST_DESIGN_REWORK` R14，v1.7 已修订；v1.5 复审 `TEST_DESIGN_APPROVED`，R1–R13 关闭结论保留）；`artifacts/system_analysis_mobile_current.md`（M01–M10）；`artifacts/android_architecture.md`（AA-007 rev 7.0，A-1/A-2/A-3/A-4，D1–D6、D-53–D-58）；`artifacts/android_tasks.yaml`（`alarm-stop-cancel/v1`、`alarm-episode-dedup/v1`、`alarm-diagnostics/v1`、`controlled-reading-input/v1`）；`artifacts/ios_architecture.yaml`（**IA-002 rev 2.0，取代 IA-001**；`delivery_identity`、`fixture_contract`、`state_order`）；`artifacts/ios_tasks.yaml`（IA-002 的 9 项实现任务）；`artifacts/ios_implementation.md`（IIMPL-001 脚手架）；`artifacts/ios_scaffold_fix.md`（IOS-SCAFFOLD-D01）；`artifacts/interface_contract.md`（IC-002，尤其 §7「每次有效读取形成一次观测」）；`artifacts/test_environment_plan_mobile.md`（2026-12-01，R13 修订）；`evidence/test_env_plan_20261201/checks.txt`；已交付实现与独立验证证据：`evidence/android_alarm_stop_verify_20261201/test_report.md`（A-1）、`evidence/sw_alarm_episode_d2_a4_20261202/test_report.md`（A-2/A-4）、`evidence/sw_alarm_diagnostics_a3fix_20261202/test_report.md`（A-3）、`evidence/android_controlled_reading_input_verify_20261202/test_report.md`（A-4/A-FINAL 排除）；`artifacts/codegraph_mobile_index.md`；`dengbei_care/iOS版功能需求文档.md`（历史产品意图，按 IA-002 与当前 Android 源码校准）；当前 Android 源码与 `ios/` 源码；`docs/04_安卓App安装与使用.md`、`docs/06_维护排障与已知限制.md`。
- 设计时只读事实（v1.7 复核）：仓库 `main` HEAD `95b42a4`（其前 `2710f6d` 为本设计 v1.6、`0cac3d1` 为 iOS 设计文档、`69c8827` 为测试证据，均不含产品源码变更）；相对 v1.5 基线 `35bd253` 的产品源码已推进——Android A-1（`e7206c5`）、A-2/A-4 首轮（`bd85c96`）、A-3 修复（`34868dc`）、A-4 收尾（`7d2943e`）均已提交，当前产品源码提交为 **`7d2943e8dce7b0e950afa0a229be08f0bc333202`**；iOS 设计已由 `0cac3d1` 更新为 **IA-002 rev 2.0 + `ios_tasks.yaml` 9 项任务**，`ios/` 源码树最后变更仍为 `dd669bb`（脚手架，功能增量未实现）。v1.7 就 R14 复核了 `MqtttService.kt` 的读回调与 `decryptAndParseEcbFrame` 当前源码：`onCharacteristicRead` 中 `value == null || size % 16 != 0` 走 `GatewayReadState.unaligned(size)`；非 null 的 `ByteArray(0)` 因 `0 % 16 == 0` 进入 `decryptAndParseEcbFrame`，其 `value.isEmpty()` 在 AES 前返回 `CIPHERTEXT_NOT_ALIGNED`，再经 `GatewayReadState.rejected` 映射 `READ_INVALID`；`GatewayReadState.kt` 的 `CIPHERTEXT_NOT_ALIGNED` 行确为 `READ_INVALID`。以上为静态源码核对，不冒充运行实测。当前产品源码 `7d2943e` 的独立构建与安装身份（证据见 `android_controlled_reading_input_verify_20261202/`）：A-FINAL(debug) `cd8c1d4946efd2160042ded88cfb56fdb351a0d80cac1c64cd961060221c7213`（10,399,836 B）、A-FINAL(release) `d016e14ea211e947d93e9bb8bbf524559300b622e0bf74e75ce2131214ec5f2d`（8,399,702 B）、A-TEST(atest) `8f94aa71da90094afdee4f7eb346117d395214ca9987f160316e1896af2d49bf`（10,410,775 B，`versionName=1.9-atest`）；各 A-1/A-2/A-3 验证轮次的实际字节（`3220d5cc…`、`ca25b325…`、`e2cd78ea…`、`9820de5d…`、`d14c773c…`）只对其各自源码提交/工作项范围有效，**不自动等于本轮最终交付**；Android 打包非确定性，执行必须以当次构建与设备回读的实际字节为准。设备当时安装/回读为 A-FINAL(debug) `cd8c1d49…7213`，A-TEST 使用后已重装 A-FINAL；AB-003 `80232c50…de4b` 与 AB-004 `43906509…b689` **仅作历史对照**。独立验证结论的范围与限制：A-1 `TEST_PASS`（真实 >65 ℃ 紧急刺激、进程重启后空缓存取消震动两项真机未执行）；A-2/A-4 `TEST_PASS`（App 读取级 `L1/L2a`，真实 BLE 缓存读数仅作端点证据）；A-3 `TEST_PASS`（诊断可复核、业务行为未变，D4/D6 根因仍“未定”）；A-4 设施 `TEST_PASS`（“仅服务实例重建”复位分支因平台限制 `NOT EXECUTED`，`dev_id` 小写被规范化接受，`t_x10` 类型错误实际原因串为 `t_out_of_range`，测试数据按授权保留未清理）。`ios/` 工程仍为脚手架，IOS-SCAFFOLD-D01 修复未在 Mac 重建；I-FINAL/I-TEST、功能增量与 `IOS-H-READING` 夹具未交付；Mac `192.168.0.103:22` 在 12-01 记录连接被拒（原因未判定）；iPhone/签名条件未确认；传感器板上电/UART1/镜像、网关供电/433/BLE、服务业务与物理刺激均未核验。CodeGraph 三个既有根（android/sensor/gateway）为 complete，iOS 无根。以上为静态源码/设计/既有证据事实，不证明本轮设备行为。

**结论先行**：

1. **设计可交付；Android 实现已交付、真机功能验收未完成；iOS 实现与执行条件未齐**。Android 真机与工具链、COM43/调试器/FX2 适配器在位；A-1/A-2/A-3/A-4 已实现并由独立验证能力实际复跑（范围与限制见 §2.1/§11），当前产品源码 `7d2943e` 的 A-FINAL(debug) `cd8c1d49…7213`、A-FINAL(release) `d016e14e…` 与 A-TEST `8f94aa71…49bf` 已产出并回读，但**本轮完整 Android 功能矩阵仍须在当次构建/实际安装字节上执行**，已有验证只覆盖其各自工作项与 App 读取级；iOS `ios/` 仍为脚手架（IA-002 + 9 项任务已设计，功能增量未实现），I-FINAL/I-TEST 未交付，Mac SSH 认证与 iPhone 签名条件未建立；传感器板上电/UART1/镜像、网关供电/433/BLE、服务业务与物理刺激均未核验。按 §9：外部前置按 `READY/SKIP/REASSESS` 处置，不以未确认之前提直接判 `TEST_FAIL`；实现交付缺失和实测缺陷仍按各自证据反馈。
2. **Android 当前产品源码已包含 A-1/A-2/A-3/A-4；交付身份按当次构建重新冻结**。当前产品源码 `7d2943e` 的构建已在独立验证中产出 A-FINAL(debug) `cd8c1d49…7213` / release `d016e14e…` / A-TEST `8f94aa71…49bf`，正式包无测试入口；但打包非确定性且各工作项曾以不同提交/字节验证（A-1 `e7206c5`/`3220d5cc…`、A-2 `bd85c96`/`ca25b325…`、A-3 `34868dc`/`e2cd78ea…`），**正式安装/回装门槛按当次交付的 A-FINAL 身份，不匹配任何旧摘要**（R13）；A-TEST 另以 `atest` 构建类型单独记录。AB-003 `80232c50…de4b` 与 AB-004 `43906509…b689` 仅作历史对照。
3. **交付包与测试注入包分开，退出义务也分开（R6）**：Android 交付包 `A-FINAL`（官方构建入口产物，测试入口编译排除）与测试包 `A-TEST`（`atest` 构建类型，含读取级受控输入；帧级注入仍属可选补充）均已按 A-4 交付并经独立验证；iOS 交付包 `I-FINAL` 与测试包 `I-TEST`（IA-002 `IOS_TEST_FIXTURE` + 必需 `IOS-H-READING`，尚未交付）。A-TEST/I-TEST 的结论不跨字节移交。**FINAL 只承担真实链路可达的终态**（合法读取、连接失败、未配置、权限/蓝牙关闭、容量 UI 等）；非 16 对齐、8 B 明文、低 MTU 等真实网关不会返回或授权资源无法产生的外部输入，**不在 FINAL 上强制复现**，由 `TEST`/`HOST` 分支结论 + 差异隔离规则（§9.2.1）归属到同一源码逻辑并明确披露；不得同时禁止入口又要求 FINAL 通过（§6.2.1、§7.3.1、§9）。
4. **受控输入分两层，且设施必要性按来源分类（R2/R6）**：判定前采样注入（INJ-S）才证明真实上报判定；判定后强制发送（INJ-F）只证明组帧/CRC/433/网关/BLE/App 链路，不得写成条件上报或物理响应通过（§4.2–4.3）。设施是否属于本轮交付义务按 §4.4 分类：App 读取级受控输入是 M06 下降/紧急与 A-2 新值恢复的必要测试条件；帧级注入、上传桩、INJ-L、INJ-S/INJ-F 属可选补充或链路证明，缺失时按各自影响记 `NOT EXECUTED`，不自动变成产品缺陷（§4.4、§9.6）。已批准的 A-3 诊断（`PrefsAudit`/`NotificationAudit`/`BleCycleSummary`）**不属可选测试设施**：它是 `android_tasks.yaml` 的 Android 实现任务，未交付按 `F-IMPL` 记实现交付缺项，稳定窗口不可用按 `P-EXT` 请求，诊断结论可为“未定”；三种情形分别处置，且都不把 D4/D6 直接写成已测业务缺陷（§4.3.4、§4.4 `APP-DIAG`、§9.6）。
   - **v1.4：Android `APP-CI` 已由 AA-007 rev 7.0 A-4 落实为实现契约**（`stable_item_id: dengbei14/android/controlled-reading-input/v1`，仅 `atest` 构建类型与 `app/src/atest/` 源集）。执行前先 `ATEST_ENABLE`，再以 `TEST_FEED_READING` 注入 `dev_id/t_x10/h_x10/time_sec/seq`；合法输入复用 BLE 解码后的 `processTemperatureHumidityData`（判定/episode/入库/UI/副作用一致），跳过云端上传，证据层级固定为 **App 读取级**（本设计记 `L2a`；AA-007 称 `L1`，对照见 §4.1）。**v1.6 事实**：A-4 已交付并经独立验证 `TEST_PASS`（`atest` 可独立构建、默认关闭、A-FINAL 无入口、校验/拒绝/合法注入/副作用隔离按契约工作；§4.3.2、§6.1），但“仅服务实例重建”复位分支因平台限制 `NOT EXECUTED`，测试数据按授权保留未清理；执行者仍须在当次 A-TEST/A-FINAL 字节上按 `SW-CI-01`/`SW-CI-02` 复核。**v1.5（R11/R12）**：注入的 `time_sec` 同秒重放与递增均合法（只有递减被拒）；`seq` 只是关联字段，不是去重键；注入**调用本身**不发起 BLE/GATT/433/上传，但注入窗口内的自然轮询、既有待发重试与外部 RF 不属注入缺陷，须按 §4.3.2.1 区分，不得以整窗静默作为通过判据。A-TEST 不证明 BLE/433/传感器判定，也不得作为 A-FINAL 交付对象（§4.3.2、§4.4、§4.3.2.1、§9.2、§9.6）。
5. **真实物理刺激不可自然取得**：现场有光、不能调温/调光、发布固件无光判据未启用。真实缓存 → 网关 → 手机 BLE 可验证 App 的接收/显示/参数边界报警；下降/紧急/新事件依赖读取级受控输入（A-TEST/I-TEST 或 INJ-S/INJ-F），证明边界分层记录，不得写成真实物理响应或传感器→手机新事件通过。
6. **必须区分当前已知行为与本轮修复项**：P-08（报警间隔不改变 900 s 节流）、P-09（Android 守护倒计时恢复约 60 倍）、P-10（震动无 5 分钟上限）、P-11/P-12（停止守护后仍读取/紧急仍提醒/alarm_events 仍记录）、P-13（紧急忽略震动/响铃开关）是当前已披露行为；本轮 Android 设计只新增 A-1/A-2/A-3/A-4（均已交付并独立验证），不把它们扩成本轮必须修复项；普通报警的铃声/震动仅在 `zhendongalarm`/`xianglingalarm` 至少一项为 1 时产生，开关全 0 时 `FIRE` 决策不产生副作用也不消耗 episode（与生产语义一致，执行前置见 §6.3）。iOS 按 IA-002 对齐当前正确语义，不复刻 P-09，相关差异单列。
7. **联合事件必须证明“转换”而非“同值命中”**：每次触发前先读真实缓存 `C_old`，目标载荷必须不同；以 `uid4 + 可区分值 + 发送结果 + 先后读取时刻` 关联；不接受固定载荷命中旧缓存、把 `TINJ` 模式跨端当关联键，或把分段采集拼成“四段一致”（§5.2/§5.4）。
8. **“未发送”不等于“App 无观测”（R8）**：按 IC-002 §7，每次成功缓存读取都形成一次观测，同值复读会产生同值新行/新候选基准。传感器侧“不上报”只以 `S` 行 `r=0`、无新 `P`/`y` 判定；网关只核对未出现本次不同目标值/转换；App 允许同值观测与门控行为，不与自然不上报捆绑（§6.2 `SW-NF-03`、§6.3.1）。
9. **守护恢复必须用真正的不同新读数（R7）**：`x` 报警 → 停止守护 → 关闭期间接收 `y≠x`（无副作用）→ 满足 floor → 开启守护 → 消费 `y` 并报警；参数变化或同缓存复读只能给局部结论，不能替代“新读数恢复资格”（§6.6）。
10. 平台字段级回读、API 31+、9 台真实快照、双手机并发、调温/调光/功耗不是本阶段必需退出条件；不得因未做而写成通过，也不得在退出时追加为本阶段门槛。真实服务写入/回读按用户既有决定与当前授权处理。
11. 本设计把用例矩阵、联合编排、证据、恢复和退出准则写在同一文件，后续执行能力无需本会话上下文即可复现；不创建第二份任务清单。

---

## 1. 范围、目标来源与不纳入项

### 1.1 当前 Project Goal 到本设计的映射

| 来源 | 要求 | 本设计覆盖 |
|---|---|---|
| PG-1 Android | 核对现有 App 完整功能，补齐缺失功能并修复复现问题；用本轮 APK 在安卓真机独立验证正常链路和异常；覆盖传感器连接、数据接收、报警触发与取消；修复后真机复测原缺陷及受影响功能 | §6 全部 Android 用例；A-1/A-2/A-3/A-4 对应 SW-STP、SW-REP、SW-GRD、SW-MOB-DIAG、SW-CI；构建/安装身份 SW-VER/SW-BLD |
| PG-2 iOS | 同仓实现原生 iOS App；通过 `mac@192.168.0.103` 的 SSH 同步到 Mac，用 Xcode 构建/签名/安装到已连接 iPhone；独立真机验证；修复后重建复测 | §7 全部 iOS 用例；IOS-VER/IOS-BLD 为构建与安装身份门 |
| PG-3 验收 | 两款 App 分别用本轮构建运行在真机上，按共同功能目标逐项记录；传感器/网关作测试链路；缺条件记录具体缺项，完成相应验证后再判通过 | §5 联合编排 + §6/§7 + §9 退出准则；缺条件项逐项 `NOT EXECUTED` 或按用户阶段决定处理 |
| M01 | 注册/登录/退出/账号状态与失败反馈 | SW-MOB-ACC-01、IOS-ACC-01 |
| M02 | 设备增删、名称/ID、网关发现绑定 | SW-MOB-DEV-01、SW-MOB-GW-01、IOS-DEV-01、IOS-GW-01 |
| M03 | 接收、按 ID 分流、无效数据拒绝、链路提示 | SW-MOB-RD-01、IOS-RD-01；联合 JNT-* |
| M04 | 首页卡片、详情、历史图表、报警记录 | SW-DSP-*、SW-MOB-DTL-01、IOS-DSP-01、IOS-DTL-01 |
| M05 | 全局守护、时长、到期、停止、重启恢复 | SW-STP-*、SW-GRD-*、SW-MOB-RSTR-01、IOS-STP-*、IOS-GRD-*、IOS-RSTR-01 |
| M06 | 下降/超限/紧急、取消、再触发 | SW-ALM-*、SW-REP-*、SW-STP-*、SW-MOB-DIAG-01、SW-CI-02（A-4 受控输入）、IOS-ALM-*、IOS-REP-*、IOS-STP-* |
| M07 | 全局与每设备参数、开关 | SW-MOB-PRM-01、IOS-PRM-01 |
| M08 | 早起报告、手动再生成、通知 | SW-MOB-RPT-01、SW-MOB-NTF-01、IOS-RPT-01、IOS-NTF-01 |
| M09 | 云连接、上传、异常保留/重试 | SW-MOB-UPL-01、SW-MOB-MQTT-01、IOS-UPL-01、IOS-MQTT-01 |
| M10 | 双端本轮构建分别真机独立验收 | SW-VER/SW-BLD/SW-CI-01/SW-RET、IOS-VER/IOS-BLD/IOS-RET；§9 退出准则 |

### 1.2 已知缺陷/风险到用例的映射

| 项 | 当前性质 | 对应用例 |
|---|---|---|
| D1 点「停止」后铃声/震动仍继续 | 已实测产品缺陷；A-1 已实现并独立验证 `TEST_PASS`（`e7206c5`/`3220d5cc…`；真实 >65 ℃ 紧急与进程重启空缓存取消震动两项未执行） | SW-STP-01（强制，在当次 A-FINAL 复测）；SW-STP-02 回归；SW-GRD-01 边界 |
| D2 同一未变化缓存值在 900 s 后再次报警 | 已实测产品缺陷；A-2 已实现并独立验证 `TEST_PASS`（`bd85c96`；同 key ≥900 s/8 次判定无第二次副作用，进程重启持久化抑制） | SW-REP-01（强制，在当次 A-FINAL 复测）；SW-REP-03 观察；SW-GRD-02 新值 |
| D3 首页空白区域静音仅在顶部窄条生效 | 已实测产品缺陷；A-1 已实现并独立验证（四类空白区域真实触摸） | SW-STP-02（强制回归） |
| D4 `zhendongalarm`/`xianglingalarm` 变为 0，根因未定 | 未定性；A-3 诊断已交付并独立验证可复核、业务行为未变；根因仍“未定”，不预设修复 | SW-MOB-DIAG-01-S/-D（静态/真机；证据定性，不预设修复） |
| D6-b `alarm_channel` 通知在 MIUI 不可见 | 无法区分 App 与 ROM；A-3 通知审计已交付；根因未定 | SW-MOB-DIAG-01-S/-D、SW-MOB-NTF-01 |
| D6-a BLE 读取成功率/`status=133` | 稳定性观察；A-3 `BleCycleSummary` 已交付（成功周期 `DATA_OK` 真机可见） | SW-MOB-DIAG-01-S/-D、SW-REG-02（非阻塞） |
| P-09 Android 倒计时恢复约 60 倍 | 当前已披露行为；Android 本轮设计不修 | SW-MOB-RSTR-01 观察；iOS 按真实剩余秒实现（IOS-GRD-01/03） |
| P-11/P-12/P-13 停止守护边界、紧急例外 | 当前产品安全/既有行为 | SW-GRD-03、SW-STP-03、SW-MOB-DIAG-01-D 记录；不擅自改成新门槛 |
| 已知行为 P-08/P-10 | 当前实现 | SW-MOB-PRM-01/SW-STP-03 记录；不改判据 |

### 1.3 明确不纳入本阶段

- 不修改传感器固件、网关固件、既有服务、数据库、Android/iOS 产品源码（除测试侧脚本/夹具；受控注入接口由实现责任方提供）。
- 不烧录/修改既有网关；不重新部署/重启既有服务；不直连数据库；不调用未授权写/回读接口。
- 不调温、不调光、不测功耗、不改硬件；真实升温/超温、真实无光双态、CR2032 功耗不安排。
- 不把平台字段级回读、HTTP 持久化证明、MQTT 业务认证、API 31+、9 台真实快照、双手机并发、iOS 后台准点/循环响铃保证列为本阶段必需通过条件；可用的按授权执行，缺条件按 §9 处理。
- 不以模拟器、AVD、宿主机单测、Web/API 脚本、旧 APK、旧截图或“安装成功”替代真机功能验收。

---

## 2. 测试对象、版本与身份绑定

### 2.1 对象清单

| 对象 | 当前/预期身份 | 本设计要冻结的内容 | 设计时状态 |
|---|---|---|---|
| Android App | 包名 `com.jinyuni.dengbei_care`，显示名“爱守护”；当前产品源码提交 `7d2943e`；该提交的独立构建：A-FINAL(debug) `cd8c1d49…7213`（10,399,836 B）、A-FINAL(release) `d016e14e…5f2d`（8,399,702 B）、A-TEST(atest) `8f94aa71…49bf`（10,410,775 B，`1.9-atest`）；设备在验证后回读为 A-FINAL(debug) `cd8c1d49…7213` | 本轮交付所选源码提交、构建命令/工具、A-FINAL APK SHA-256/大小、签名、versionCode/Name、安装后设备 `base.apk` 摘要、安装时间；A-TEST 的 `atest` 构建身份单独记录 | A-1/A-2/A-3/A-4 已交付并分别独立验证；当前产品源码已有 A-FINAL/A-TEST 候选且 A-FINAL 无测试入口；**完整功能矩阵尚未在当次 A-FINAL 上执行**；打包非确定性，必须以当次实际字节为准 |
| iOS App | IA-002 rev 2.0：Bundle ID 占位 `com.jinyuni.aishouhu`（按实际签名身份固定）；部署目标 iOS 14.0；SwiftUI + 本地 Swift Package AiShouHuCore | I-FINAL（Release/Archive，无夹具）/ I-TEST（Debug + `IOS_TEST_FIXTURE`，`-itest` 后缀、独立构建号、同 Bundle ID）；实际 Bundle ID/Team/描述文件/证书、版本/构建号、`xcodebuild` 日志、`codesign -dv/--verify`、安装 UDID/型号/OS、安装后应用身份；`IOS-H-READING` 必需、`IOS-H-FRAME`/`IOS-UPLOAD-BASE-URL` 可选 | `ios/` 脚手架（IIMPL-001，树 `dd669bb`）已存在；IOS-SCAFFOLD-D01 修复在源码中但**未在 Mac 重建**；IA-002 的 9 项实现任务已设计，本地数据/BLE/MQTT/上传/报警/UI 对等/报告/夹具等功能增量**均未交付**；未构建/签名/安装 |
| Android 手机 | Redmi 8A / Android 10 / API 29 / `12f046690506` | `adb devices -l`、型号/OS/API、权限/蓝牙/定位/通知/音量/勿扰、省电策略 | 环境记录为在线；执行前重新确认 |
| iPhone | 用户已连接的实体 iPhone（型号/OS/UDID 未确认） | 型号/OS/UDID、配对信任、开发者模式、可用 Team/证书/描述文件、屏幕尺寸 | 未确认 |
| 传感器 | CW32L010 + GXHT40 + 光照分压 + UM2005C；UART1 COM43 | 发布镜像 `fw_sensor_FD-002r8.zip` 或测试构建摘要、`mdk_flash` `Verify OK`、`BOOT uid`、`TINJ/P/S` 原始行 | 适配器在位；板上电/UART1/镜像未核验 |
| 网关 | 既有 CH592/beiwov2；仅转发 | App 发现/保存的 BLE MAC/名称、`GwID`、`devCount`、`valueSize`、MTU、绑定 ID；无版本回读 | 供电/433/BLE 未核验 |
| 既有服务 | `8.140.23.253`：EMQX 8883/1883/18083、注册服务 5000、MySQL 3306 | 当前运行版本/端口（只读）、HTTP 响应、MQTT CONNACK、`/upload_data` 受理；不直连 DB | 端口/HTTP 入口可达；业务/认证未核验 |
| Web/API（辅助） | 服务 HTTP 页面/API | Playwright + Edge 独立上下文，限时访问已确认入口 | 可用性未在本轮复核 |
| 逻辑分析仪（可选） | Cypress FX2，`sigrok` 枚举本次 `conn=2.11`（配置写 2.32） | 当次枚举串、D0=SCL/D1=SDA、共地、采样率、样点数、触发、原始 `.sr` | 仅枚举；接线/采集未核验 |

> 注（v1.6）：Android 当前产品源码 `7d2943e` 的独立验证已产出 A-FINAL(debug) `cd8c1d49…7213`、A-FINAL(release) `d016e14e…5f2d`、A-TEST `8f94aa71…49bf`，A-FINAL 清单/dex/设备回读均无测试入口；这些是**候选交付身份**，正式执行仍须以当次交付清单中的实际源码提交/构建命令/APK SHA-256/大小/签名与安装后 `base.apk` 摘要为准，打包非确定性使同一源码重建的摘要可能不同。各工作项历史验证字节（A-1 `3220d5cc…`、A-2 `ca25b325…`、A-3 `e2cd78ea…`、A-2/A-4 `9820de5d…`、A-3/A-4 `d14c773c…`）只对其源码提交与工作项范围有效，不自动等于最终交付。AB-003 `80232c50…de4b` / AB-004 `43906509…b689` 自 v1.5 起仅作历史对照与回退参照；设计时按实际路径、实际哈希与实际安装字节为准，不沿用任何旧窗口的“有/无 APK”或“最小摘要一致”结论。

### 2.2 版本闭合与相位

| 相位 | 目标 | 主对象 | 进入条件 | 结论有效范围 |
|---|---|---|---|---|
| P0 | 冻结身份/准备/观测 | Android 当前候选、iOS 无、传感器/网关/服务 | 设备在线、只读枚举、基线记录 | 只证明身份/就绪 |
| P1 Android 缺陷复现（可选） | 用历史候选复现 D1/D2/D3 | 当前安装/历史 APK | 当前候选与历史证据可用 | 只对旧候选/旧行为 |
| P2 Android 修复验证 | 当次 A-FINAL 的 A-1/A-2/A-3/A-4 与全功能；A-TEST 的设施自校验与受控输入用例 | 当次源码/当次 A-FINAL/同一手机；A-TEST（`atest`）单独构建 | P0 + 当次 A-FINAL + 修复后身份 + A-TEST 可用于受控输入 | 只对本轮修复版与 A-TEST 各自字节；A-1–A-4 的历史独立验证只作局部对照 |
| P3 iOS 构建/安装 | 源码同步、Xcode 构建、签名、安装 | Mac/iPhone/`ios/` 工程（IA-002，脚手架，功能增量与夹具未交付） | Mac 认证、签名、iPhone 条件、功能增量与 I-FINAL/I-TEST 交付 | 只对安装身份 |
| P4 iOS 功能验证 | IA-002 对等功能与报警/取消/守护 | iOS 构建 + iPhone | P3 + 网关/数据条件 | 只对本轮 iOS 构建 |
| P5 联合/真实链路 | 传感器→网关→各 App 的接收与报警 | 两 App + 传感器/网关 | 测试构建或受控注入 + 接收端就绪 | 同一组合版本/事件 |
| P6 回归/交付 | 完整复测、恢复、交付身份 | 两 App + 发布固件 | P2/P4/P5 | 只对实际字节/镜像 |

**规则**：每个用例结论只对实际安装的 App 字节、实际烧录的镜像、实际网关身份与同一时间窗有效；相位之间不得混用旧结论；受影响组件修复后，受影响链路必须重新采集。

---

## 3. 测试环境、准备与观测

> 本节只规定执行前必须完成的准备与判据；详细只读检查记录见 `artifacts/test_environment_plan_mobile.md` 与 `evidence/test_env_plan_20261129/checks.txt`。执行能力按本节的判据重新核验，不沿用旧窗口。

### 3.1 Android 准备与判据

```text
ADB = D:/software/platform-tools-latest-windows/platform-tools/adb.exe
SERIAL = 12f046690506
```

1. `adb devices -l` 中 `12f046690506` 为 `device`（不是 `unauthorized/offline`）；记录型号/OS/API。
2. 蓝牙开启；Android 10 扫描需定位总开关 + `ACCESS_FINE_LOCATION`；通知权限/渠道开启；系统铃声/媒体/闹钟音量 >0；关闭勿扰或记录；MIUI 省电白名单；保持屏幕常亮。
3. 记录 `MyPrefs` 关键键：`measure_state`、`finish_guard_time`、`guardtime`、`tempdrop`、`humdrop`、`tempmax`、`tempmin`、`hummax`、`hummin`、`delayalarm`、`dengbeialarm`、`yuzhialarm`、`zhendongalarm`、`xianglingalarm`、`registerphone`、`mac_addr`、`gateway_ble_addr`、`macid_name_map`、`alarm_episode_<devId>`；证据脱敏，不回显凭据/完整手机号。**普通报警副作用前置**：`zhendongalarm`/`xianglingalarm` 至少一项为 1；若既有 0/0，先记录，按 §6.3 决定是否通过设定页改为 1 并在测试后恢复——0/0 下 `FIRE` 决策按产品语义不产生铃声/震动且不消耗 episode，不得据此判产品失败。
4. 构建/安装（执行阶段）：
   - `cd dengbei_care && ./gradlew :app:assembleDebug --offline`（如环境变化，记录实际命令/工具版本）；使用 A-TEST 时另建 `:app:assembleAtest`（`versionName=1.9-atest`）并单独记录；记录源码提交、构建日志、APK 路径、SHA-256、大小、`aapt dump badging`、`apksigner verify --print-certs`。
   - 优先 `adb -s 12f046690506 install -r <apk>` 保留数据；签名/版本冲突需用户确认数据可丢并记录后才允许卸载安装。
   - 安装后 `pm path` + 拉取 `base.apk` 复算 SHA-256；`dumpsys package` 记录 versionCode/Name、first/last install time、签名摘要。
5. 观测：`adb logcat -v threadtime` 整窗；`uiautomator dump` + `screencap`；`dumpsys vibrator/audio/notification`；`run-as com.jinyuni.dengbei_care cat shared_prefs/MyPrefs.xml`；`run-as` 复制 `databases/bwtemperature_database1`（含 `-wal/-shm`）到主机只读查询。
6. 测试运行器放 `scripts/`（如 `scripts/sw_mobile_runner.py`），只使用 ADB/uiautomator/logcat/dumpsys/`run-as` 与主机 SQLite 副本；不修改产品源码。
7. 超时：`adb devices` 30 s；安装 120 s；`uiautomator dump` 30 s；单次 `dumpsys` 30 s；DB 拉取 60 s；`force-stop`/启动 60 s；单个等待窗口 ≤7 min（2 个读取周期+裕量）；重复/守护窗口按 §6 的 ≥20 min/≥900 s。
8. ADB/uiautomator 不可用属测试环境问题：在 test 权限内做有限修复（重新授权 USB 调试、`adb kill-server`/`start-server`、确认驱动），最多 3 次；仍不可用记录实际错误，相关用例 `NOT EXECUTED`，不改产品源码，不把“USB 在位”写成“手机可操作”。

### 3.2 iOS 准备与判据

1. 通过已授权账号 `mac@192.168.0.103` 建立 SSH；记录主机身份、macOS、`xcodebuild -version`、`xcrun --sdk iphoneos --show-sdk-version`、`xcode-select -p`、磁盘/工作路径。认证失败记录实际错误与所缺凭据；凭据不写入仓库/证据。
2. 源码同步：从仓库同步 `ios/` 工程、`AiShouHuCore`、配置与资源；若实现已提供 IA-002 的 `scripts/ios/sync_to_mac.sh`、`run_core_tests_on_mac.sh`、`build_install_on_mac.sh`、`build_test_fixture_on_mac.sh`（可选），优先使用并记录实际脚本/参数/退出码；否则按命令手工执行。记录同步方向、文件清单/校验；不在 Mac 创建私有分支或第二份项目。
3. 构建：`xcodebuild` 对真机目标（非模拟器）成功；记录完整命令、scheme、configuration、SDK、退出码、构建日志、Xcode/SDK 版本。分别构建 **I-FINAL**（Release/Archive，无夹具）与 **I-TEST**（Debug + `IOS_TEST_FIXTURE`，同 Bundle ID、`MARKETING_VERSION` 加 `-itest`、独立递增 `CURRENT_PROJECT_VERSION`）；记录两者配置/编译条件及 I-FINAL 的 `strings`/符号扫描（确认不含 `IOS-H-READING`/TestFixture、`IOS-H-FRAME`、`IOS-UPLOAD-BASE-URL`）。
4. 签名：记录 Team、证书、描述文件、Bundle ID、版本/构建号；`codesign -dv --verify` 结果；签名错误为 0；实际 Bundle ID 必须与描述文件匹配，源码中的占位值不构成通过。
5. 安装：`xcrun devicectl list devices` 显示目标 iPhone 已配对可用；`xcrun devicectl device install app --device <UDID> <path.app>`（按 Mac 实际 Xcode 使用等价命令）；安装后核对 Bundle ID/版本/构建号；启动无立即崩溃；记录 UDID/型号/OS/安装时刻。
6. 观测：设备控制台/`log stream`（按 App subsystem 过滤）、屏幕录制/截图、XCUITest（若工程提供测试目标；无则人工操作 + 录屏 + 日志），必要时 `xcrun devicectl device copy from` 读取 App 容器内 SQLite/UserDefaults 副本（只读）。
7. 通知/声音/震动：记录授权状态、系统声音/震动/勿扰/锁屏设置；前台/后台/锁屏/强退分别记录实际行为；无 critical alert entitlement，不假设系统级必达。
8. 若最低 OS/实际 iPhone OS/Xcode 与 iOS 14 目标冲突，记录具体限制并提交产品决定；不得默默提高最低版本。
9. iOS 构建/安装/观测命令以 Mac 当前 Xcode 实际可用为准；任何命令不可用记录实际错误，不伪造结果。

### 3.3 传感器、网关与服务准备

1. 传感器：COM43 以 9600 8N1 打开，原始字节+时间戳落盘；记录上电五行/`BOOT uid`；确认板上镜像身份（发布 `FD-002r8` 或测试构建）与 `TINJ` 约定；先开采集再复位/注入。
2. 网关：确认供电；App 正常发现/保存实际网关 BLE 地址；记录 MAC/名称/`GwID`/`devCount`/`valueSize`/MTU；缓存当前值与读取时刻；不烧录/不修改。
3. 服务：只读检查 `8.140.23.253` 5000/8883/18083 可达；`POST /login` 有可解释响应；MQTT TLS 与 CONNACK 分开记录；`/upload_data` 仅在明确授权下调用；不直连 DB；不重新部署/重启。
4. 测试身份：隔离手机号/账号（可接收短信）、已确认网关 `mac_addr`、测试 `dev_id`、测试温湿度；真实用户数据禁用；合成身份只证明流程/错误分类，不证明真实账号归属。
5. 物理刺激：当前有光、不可调温/调光；真实读数只作观测；受控值由固件测试构建（INJ-S/INJ-L/INJ-F）或 App 测试包（A-TEST/I-TEST）输入边界注入提供，按 §4 分层记录。

### 3.4 观测就绪顺序（先接收端、后触发）

1. 启动 Android `logcat`/UI 采集、iOS 设备日志/录屏、COM43 原始采集、可选的逻辑分析仪被动采样。
2. 记录 UI 基线、`dumpsys vibrator/audio/notification`、本地库行数/`alarm_events` 计数、prefs 快照、网关缓存值与读取时刻。
3. 记录 App/传感器/网关/服务版本身份。
4. 以上就绪后才触发注入/复位/网关读取/App 操作；不得先触发后补观测。
5. 每例记录刺激时刻、参数、设备、版本、窗口与原始证据路径。

### 3.5 临时条件与恢复

| 临时条件 | 记录 | 恢复 | 证据 |
|---|---|---|---|
| 测试 APK/版本 | 构建摘要、安装字节、安装/更新时间 | 重新 `install -r` 上一版同签名 APK；卸载前确认数据可丢 | 安装/回退前后 `dumpsys package`、哈希 |
| App prefs（参数/守护/绑定/身份） | 测试前 `run-as` 快照；脱敏 | 测试后按快照恢复；测试专用值逐项列出 | prefs 前后、差异说明 |
| App 本地数据库 | 测试前只读复制/记录行数/时间范围 | 保留或按授权清理；不无授权清空 | DB 副本、行数/范围 |
| 权限/蓝牙/定位/勿扰 | 测试前状态 | 恢复原授权/开关；不强制关闭用户功能 | `settings`/`dumpsys` 前后 |
| 网关绑定/设备映射 | `macid_name_map`、BLE 地址、`GwID`、`devCount` | 删除测试绑定/恢复原映射；不刷写网关 | prefs、日志、读取结果 |
| 传感器测试构建 | 镜像/摘要、模式、烧录时刻 | 恢复发布镜像 `fw_sensor_FD-002r8.zip`、`Verify OK`、确认无 `TINJ`、重读 `BOOT uid` | 下载日志、Verify 输出、串口 BOOT |
| 串口/逻辑分析仪接线 | D0/D1/GND、当次 `conn`、采样参数 | 断电拆线恢复；不终止无关进程 | 接线记录、采集参数、`.sr` |
| 手机网络/代理 | SSID、路由、DNS、代理 | 恢复默认；不改路由器/网关 | `ip route`、Wi-Fi/dumpsys |
| 服务测试数据 | 请求时刻、身份、dev_id、time、响应（脱敏） | 按用户决定保留/清理；无 DB 直连授权时只披露 | HTTP 响应、服务只读日志 |
| iOS 测试构建/描述文件 | Bundle ID、版本、Team、安装时刻 | 重装上一版或移除测试版；不撤销开发者账号/证书 | `devicectl`/Xcode 日志、设备应用信息 |
| Android A-TEST（注入测试包） | `atest` 构建类型、`ATEST_INGEST`、源码提交/APK SHA-256/大小/签名/`1.9-atest`、`ATEST_ENABLE` 与各次 `seq` | 重装 A-FINAL 并回读其身份；不保留为交付对象；A-TEST 结论只标 `L2a`（App 读取级；AA-007 称 `L1`） | 构建日志、APK 摘要、安装/回退前后 `dumpsys package`、`ATEST_FEED` 日志 |
| Android A-FINAL（交付包） | 官方构建入口产物、源码提交、APK SHA-256/大小/签名、versionCode/Name、安装身份 | 作为交付对象保留 | 构建日志、badging、签名、无测试入口扫描、设备 `base.apk` 摘要 |
| iOS I-TEST / I-FINAL | I-TEST `IOS_TEST_FIXTURE` 开关、Bundle ID/版本/构建号/签名、安装 UDID | I-FINAL 作为交付对象；I-TEST 可移除或覆盖安装 | 构建日志、`codesign`、`devicectl`、无夹具符号扫描 |
| App 测试输入注入 | 注入层（cipher/plain/reading）、来源、模式/值、构建标识 | 关闭/重装交付包；确认交付包无测试入口或夹具 | 构建日志、APK/包扫描、安装身份、注入开关状态 |

---

## 4. 测试策略与可证明边界

### 4.1 分层

| 层 | 使用条件 | 能证明 | 不能证明 |
|---|---|---|---|
| L0 真实 App + 真实网关缓存 | 网关已有有效缓存；不依赖测试构建 | 真实 BLE 读取、App 解密/守卫/解码/显示/入库/判定、参数边界报警、停止/守护副作用 | 不证明本轮传感器→网关新 433 事件；缓存值不是物理采样时刻；同值无法区分新旧样本 |
| L1a 真实 App + 真实网关 + 固件测试构建：判定前采样注入（INJ-S） | INJ-S + 可选光照分类注入（INJ-L）；默认关闭、发布排除 | 受控采样值经**真实 `sensor_decide_report` 判定**，再到冻结/组帧/CRC/433/网关/BLE/App | 注入值不是物理量；不证明传感器对物理刺激的响应、电气/功耗 |
| L1b 真实 App + 真实网关 + 固件测试构建：测试专用强制发送（INJ-F） | INJ-F；默认关闭、发布排除 | 指定冻结样本绕过资格后，真实组帧/CRC/433/网关/BLE/App 链路 | **不证明**条件上报资格/判定；不得写成自然上报或物理响应通过 |
| **L2a** App 读取级受控输入（A-TEST `TEST_FEED_READING`；I-TEST `IOS-H-READING`） | 交付包的真实缓存/参数无法产生可区分的下降/紧急/新读数；按 `layer=reading` | App 生产处理链（判定/episode/入库/UI/报警/取消/守护），复用 BLE 解码后的同一入口 | 不证明帧格式/解密、BLE/GATT/433、网关、传感器判定或物理响应；结论固定为 App 读取级（AA-007 称 `L1`），不跨字节移交 |
| **L2b** App 帧级注入（A-TEST `TEST_FEED_FRAME`；I-TEST `IOS-H-FRAME`） | 交付包无法触发、需隔离 App 帧层缺陷；按 `layer=cipher/plain` 分开 | App 既有解密（仅 cipher）/守卫/解码/归因/入库/UI | 不证明 BLE 传输、433、网关、传感器；AES 解密成功只能由真实 BLE 证明；属可选补充 |
| L3 宿主机单测/静态 | 工具链可用 | 纯逻辑（编解码、判定、episode、归因、参数、上传策略、倒计时）、构建结构 | 不证明真机权限、BLE、通知、声音/震动、后台、真实链路 |
| L4 iOS 模拟器 | 仅作 UI/逻辑对照 | 页面结构、部分权限流程、UI 回归 | 不证明真实 BLE、通知/声音/震动、后台保活、系统回收 |
| L5 Web/API 脚本 | Playwright + Edge 访问已确认测试入口 | Web/API 响应、页面状态 | 不证明手机 App |
| L6 服务桩/本地 API | 仅隔离网络/契约问题 | 请求结构、错误分类 | 不证明真实服务受理/持久化/认证 |
| L7 合成测试身份 | 隔离测试数据 | 流程可达性、错误分类 | 不证明真实用户/真实网关身份；合成 MAC 可能不通过 EMQX 认证 |
| L8 历史候选/旧证据 | 缺陷复现/回退对照 | 旧版本旧行为 | 不证明本轮修复版；不得作为本轮通过依据 |

> **层级字典对照（N1）**：本设计证据层级为 L0/L1a/L1b/L2a/L2b/L3–L8，其中 `L1a`/`L1b` **专指固件注入**（INJ-S/INJ-F），`L2a` **专指 App 读取级**、`L2b` 专指 App 帧级。AA-007 A-4 把 App 读取级简称为 `L1`，与本设计固件的 `L1a/L1b` **不是同一字典**；`test_environment_plan_mobile.md` §7 的 L0–L9 又是由“替代方式”编号的另一字典（见该处对照）。证据标签必须同时写出证明层、`reading/cipher/plain`、包身份（A-FINAL/A-TEST/I-FINAL/I-TEST）与证明范围；不得把 App 读取级（`L2a`，AA-007 `L1`）与固件采样注入（`L1a`）混用或互相替代。

### 4.2 真实环境优先与受控输入（按注入层分开定义）

- 当前可访问的真实对象优先：Android 真机、网关缓存/BLE、COM43、传感器板上电观测、既有服务只读入口。不得因本机模拟更方便而用桩替代真实链路。
- **真实物理刺激不可自然取得**：现场有光、不可调温/调光，发布固件 `LIGHT_DARK_THRESHOLD_CODE=0`（`fw_core.c::light_is_dark` 在阈值 0 时恒返回 false），室温不会自然满足“升温且无光”分支，通常也不会 >35.0 ℃。受控输入按以下两层分开定义，不得混写。

#### 4.2.1 判定前采样注入（INJ-S，可证明真实上报判定）

在 `sensor_decide_report` **之前**覆盖本周期测量值（可选覆盖光照分类），随后仍执行真实判定、冻结、组帧、CRC、Feistel/433、网关、BLE 与 App。**只有 INJ-S 的结果可写“满足/不满足真实上报资格”**。

- 输入：`(temp_x10, hum_x10, light_class ∈ {LIGHT, DARK, UNKNOWN})`。
- 当前发布固件没有该入口（本轮只读核对未发现 `TINJ`/`INJ`/`force` 等测试控制）；需固件实现方提供默认关闭的测试构建，接口见 §4.3。
- 可覆盖的判定（`SENSOR_REPORT_RISE_X10=9`、`SENSOR_REPORT_HIGH_X10=350`）：

| 输入序列（℃） | 光照 | 真实判定（温湿度有效时） | 能否自然产生 RF |
|---|---|---|---|
| 30.0 → 30.0 | LIGHT/DARK | 不报（≤35 且无升温） | 否 |
| 30.0 → 30.9 | DARK | 不报（严格 >0.9 才报） | 否 |
| 30.0 → 31.0 | DARK | 报（升温 1.0 >0.9 且无光） | 是（需 INJ-L 暗分类） |
| 30.0 → 31.0 | LIGHT/UNKNOWN | 不报（缺少暗门） | 否 |
| 34.0 → 35.0 | DARK | 报（升温 1.0）；35.0 不触发超温分支 | 是（需 INJ-L） |
| 34.9 → 32.0 | 任意 | 不报（下降且 ≤35） | 否 |
| 66.0（任意前值） | 任意 | 报（>35.0 超温分支，不受光照/前值限制） | 是 |

- 若未提供光照分类覆盖（INJ-L），升温分支无法在真实判定下执行：相关子项 `NOT EXECUTED`，不得用“假定为暗”替代。

#### 4.2.2 测试专用强制发送（INJ-F，只证明后续传输与 App 行为）

在判定**之后**、433 组帧之前，把测试指定的冻结样本强制置入待发槽并发送，**绕过资格**。用于把 NORM/下降基准/下降当前值等“自然不会发送”的值送到网关与手机，以隔离 App 行为。

- **明确边界**：INJ-F 成功到达手机只证明冻结/组帧/CRC/Feistel/433/网关/BLE/App 消费链；**不证明**传感器真实上报资格、判定或物理响应。不得写成“条件上报判定通过”或“真实新事件”。
- 下降报警所需两个样本（BASE/CUR）都必须由 INJ-F 送出（二者按真实判定都不会上报）；同时必须满足 App 侧时间窗与无污染基准（§6.3 `SW-ALM-02`）。
- 启用、模式、切换、周期、超时和 `TINJ/P/S` 观察在 §4.3 精确列出；未提供时依赖它的用例 `NOT EXECUTED`。

#### 4.2.3 参数边界与真实缓存

- 可在 App 参数边界调整 `tempmin/tempmax/hummin/hummax/tempdrop/humdrop`，使真实缓存值落入/离开判定区间，用于验证 `THRESHOLD`、正常不误报和停止/守护副作用；必须记录参数修改、恢复原值和证明边界。
- 该方式**不能**产生新 RF 事件，不能产生下降所需的两个不同时间样本，也不能产生 >65 ℃ 紧急值；不得用参数伪造代替事件。
- **R7 限制**：参数变化不改变 `(T,H)`，因此只能证明“同一缓存值在当前参数下的判定/副作用”，**不能**证明“关闭守护期间接收到不同新读数、开启后保留其副作用资格”。`SW-GRD-01-B`/`SW-GRD-02` 的“新读数恢复资格”必须用 `y≠x` 的真实不同读数（读取级受控输入或 INJ-S/INJ-F）；无该入口时对应路径 `NOT_EXECUTED`，不得用参数/同缓存复读补足。
- **不直接写数据库、不直接调用播放器、不伪造发送成功、不绕过本次要测的业务路径。**

#### 4.2.4 未提供注入时的处置

- 没有 INJ-S/INJ-F/INJ-L 或 App 帧层注入时：依赖它们的用例记 `NOT EXECUTED`，写明“缺测试专用注入/强制上报构建/帧注入接口”，不得写成通过，不得用旧缓存值或宿主机测试替代。
- 真实缓存（L0）与参数边界（§4.2.3）可执行的子项照常执行；它们只证明对应观察点。

### 4.3 最小测试专用接口请求（条件性；接口、触发与观察必须闭合）

> §4.3.1–4.3.3 是**请求实现方/其他专业提供的测试专用接口**，不是当前已有能力。当前发布固件没有 `TINJ`/强制发送，Android/iOS 也没有帧级注入或上传桩覆盖。未提供时按 §4.4 的分类处理（`APP-CI` 缺失 ⇒ 对应验证未完成；其余为可选/链路补充）；不得把“未提供注入”改写成“功能通过”“不可修复”或“只能豁免”。**§4.3.4 的 A-3 不是测试专用接口请求，而是已批准的 Android 实现交付**，分类见 §4.4 `APP-DIAG`。

#### 4.3.1 传感器测试构建（INJ-S / INJ-L / INJ-F）

统一约束：仅测试构建；默认关闭；发布镜像排除；测试后恢复发布镜像并 `Verify OK`；控制入口只用现有 UART1 调试通道或编译期常量，不新增线上协议字段。三种设施必须可独立启用/停用，状态在启动 `BOOT` 或新增 `TINJ` 行中可区分。

| 设施 | 请求的最小接口 | 生效层与语义 | 触发/切换/超时 | 观察 | 证明边界 |
|---|---|---|---|---|---|
| INJ-S 采样注入 | UART1 行命令 `I S <t_x10> <h_x10> <LIGHT/DARK/UNKNOWN> <once/hold>`；或等价编译期常量 | 在 `sensor_decide_report` 前覆盖本周期测量值/光照分类；温湿度有效性门控仍生效（越界值按无效处理，不造读数） | 命令在下一采样机会（≤180 s + 测量）生效；`once` 用一次后自动失效，`hold` 持续到 `I C` 清除或新命令；240 s 内未见 `TINJ`/`P` 视为未生效，可重试 ≤2 次并记录 | 新增 `TINJ` 行（`k,mode,src,t,h,light`）、既有 `S`、`P`、`y` 发送结果 | 可证明真实判定/资格；注入值不是物理量 |
| INJ-L 光照分类注入 | 同上命令的 `<light>` 参数；或独立 `I L <class>` | 覆盖 `light_result.valid/dark`；不改变 ADC 采集事实与线上字段 | 同上；`hold` 到清除；光照无效时仍按 `UNKNOWN`（不得伪造 DARK） | `TINJ`/`S` 的 `V/o/D` 字段、`light` 记录 | 可执行升温+无光分支；不证明真实光环境 |
| INJ-F 强制发送 | UART1 行命令 `I F <t_x10> <h_x10> <once/hold>` | 判定**之后**、组帧之前，把待发冻结样本替换为指定值并发送，**绕过资格**；真实 CRC/Feistel/433 不变 | 下一采样机会发送；`once` 一次，`hold` 每周期发送直到 `I C`；240 s 内未见 `P`/`y` 视为未生效，重试 ≤2；`y` 连续 3 次失败记录发送失败 | `TINJ`（`mode=FORCE`）、`P` 冻结值、`y` 发送结果、网关缓存→App | **只证明后续传输与 App 行为**，不证明资格/判定 |

- `TINJ` 为新增调试行，字段至少：`k`（RTC 分钟）、`mode`（SAMPLE/FORCE）、`src`（INJ/NORMAL）、`t`/`h`（x10）、`light`（LIGHT/DARK/UNKNOWN）、`once`；不含密钥/敏感信息。若实现选择不新增行，则必须以 `S`/`P` 中可区分字段和构建标识满足同样的可追溯性，并在构建说明中写明。
- 若只能提供编译期常量而无运行时命令：允许以“每次构建一个固定值”的方式交付；此时模式切换靠重新烧录，每值记录镜像摘要/烧录时刻；`once/hold` 语义按编译选项明示。
- 未提供 INJ-L 时，**所有依赖“升温 >0.9 且无光”的自然判定子项** `NOT EXECUTED`；不得假定暗。

#### 4.3.2 Android App 帧/读取层注入（A-TEST）

> **v1.4 契约来源**：AA-007 rev 7.0 §A-4（`android_tasks.yaml` `stable_item_id: dengbei14/android/controlled-reading-input/v1`）。读取级入口已从“请求的最小实现”升级为**已批准实现契约**；本节按该契约给出执行方式与判据。A-4 **只实现读取级**；`TEST_FEED_FRAME`（帧级）与 `TEST_UPLOAD_BASE_URL`（上传桩）仍是可选补充，不属于 A-4 交付内容。

| 接口 | 实现契约（A-4） | 生效层 | 输入/构造 | 启用/排除 | 证明边界 |
|---|---|---|---|---|---|
| `ATEST_ENABLE` | `atest` 源集显式组件广播 `com.jinyuni.dengbei_care/.atest.TestFeedReceiver`，action `com.jinyuni.dengbei_care.atest.ENABLE`；无参数；置**进程内存**开关 `feedEnabled=true`，**默认 false**，进程死亡/服务重建即复位 | App 测试入口 | 无 | 仅 `atest` 构建类型；A-FINAL 不含该组件/action/`atest` 包 | 只证明测试入口已启用；不证明任何业务链路 |
| `TEST_FEED_READING`（读取级；§4.4 `APP-CI`，M06/`SW-GRD-02` 必需） | 同一接收器，action `com.jinyuni.dengbei_care.atest.FEED`；参数 `dev_id`（8 位 HEX，**大小写均接受并规范化为大写**，须已绑定）、`t_x10`（int，−400…1000）、`h_x10`（int，0…1000）、`time_sec`（可选 Unix 秒，默认 now，须 ∈`[now−3600, now]`，同一设备注入序列非递减——**同秒重放合法，只有递减被拒**）、`seq`（可选日志关联，**仅关联不去重**）；前置 `feedEnabled==true`、`MqtttService.current()!=null`、`dev_id` 已绑定 | `processTemperatureHumidityData(devId, tX10/10.0, hX10/10.0, timeSec, skipCloudUpload=true)`——与 BLE 解码后**同一生产处理链** | 单条结构化读数 | 同上；默认关闭；非法输入逐项拒绝（`not_enabled`/`service_not_running`/`unbound`/格式/范围/时间递减），无库写入、无报警、无崩溃 | 只证明 App 判定/报警/入库/UI/副作用；不证明帧格式/解密、BLE/GATT/433、网关或传感器判定；证据层级固定为 **`L2a`（App 读取级；AA-007 称 `L1`）** |
| `TEST_FEED_FRAME`（`layer=cipher`） | **非 A-4 内容**；若由实现另提供，须为 DEBUG-only 广播，与 `onCharacteristicRead` 的 `value` 同一点（进入 `size % 16` 判定之前） | 读取回调入口 | 任意字节长度（1..160 B 非对齐/对齐边界）；不注入密钥 | 仅测试包；A-FINAL 不含；未提供则本项 `NOT EXECUTED` | 只证明读取回调完整性守卫/终态；不证明真实 BLE/AES/网关 |
| `TEST_FEED_FRAME`（`layer=plain`） | 同上，明文交给解密后 `GatewayFrameCodec.decodeAggregatedFrame` 入口 | codec/守卫入口 | 已解密明文帧（头 16 B + N×16 B） | 同上 | 只证明 codec/守卫/归因/入库/UI |
| `TEST_UPLOAD_BASE_URL`（授权时） | **非 A-4 内容**；DEBUG-only 编译开关/启动参数，把 `CloudConfig.HTTP_BASE_URL` 指向本机桩 | 上传出站 | 桩返回 200/401/403/400/408/429/500/连接重置/超时 | 同上；不得修改既有服务 | 只证明客户端分类/退避；不证明真实服务受理/持久化 |

**A-4 执行方式（v1.6）**

1. **构建与身份**：`atest` 构建类型（`initWith(debug)`、`versionNameSuffix="-atest"`、`applicationId` 保持 `com.jinyuni.dengbei_care`、`BuildConfig.ATEST_INGEST=true`、debug 签名）；测试代码/清单只在 `app/src/atest/`；记录 A-TEST 源码提交、构建命令、APK SHA-256/大小/签名、`versionName=1.9-atest`。**A-TEST 不是交付对象**。
2. **安装与启用**：`adb -s 12f046690506 install -r <A-TEST.apk>`（同 applicationId，优先保留数据；卸载需按 §8 经操作者确认）；每次进程启动后先发送：
   ```text
   adb shell am broadcast -n com.jinyuni.dengbei_care/.atest.TestFeedReceiver -a com.jinyuni.dengbei_care.atest.ENABLE
   ```
   记录返回与 `ATEST_ENABLE ok` 日志；进程死亡/服务重建后必须重新启用。
3. **注入**：确认服务运行、`dev_id` 已绑定后发送：
   ```text
   adb shell am broadcast -n com.jinyuni.dengbei_care/.atest.TestFeedReceiver \
     -a com.jinyuni.dengbei_care.atest.FEED \
     --es dev_id <8HEX> --ei t_x10 <T> --ei h_x10 <H> --el time_sec <unix> --es seq <label>
   ```
   `time_sec` 省略时默认 now；`seq` 用于与 logcat/动作记录关联。合法注入日志为 `ATEST_FEED accept dev=… t=… h=… time=… seq=…`。
4. **时间窗构造与合法性（R11）**：同一设备注入的 `time_sec` **非递减**；**相等（同秒重放）与递增且落在 `[now−3600, now]` 内均属合法**，进入生产处理链；只有**递减**或超出时间窗被拒。`time_sec` 只影响读数/窗口判定，**不修改系统时钟**，普通副作用 floor 仍按 `System.currentTimeMillis()` 计算。下降用例先注入 `now−360 s` 的高值基准，再注入 `now` 的低值当前值。`seq` 只用于把 logcat/动作记录与同一次注入关联，**不得**当作去重键或产品语义序号。注入顺序/`seq`/时刻必须写入证据。
5. **上传与链路隔离（R12 限定）**：合法注入强制 `skipCloudUpload=true`——**注入调用本身**不发起 BLE/GATT/433、不改变 `GatewayReadState`、不写网关缓存、不把测试读数放入待发箱、不因其自身发起 `/upload_data` 请求；BLE/MQTT 生产调用点保持默认 `false`。**服务仍在线，生产 BLE/MQTT 轮询与既有待发重试策略不变**：注入窗口内的自然轮询、已有待发项重试或外部 RF 不属注入副作用，须按 §4.3.2.1 区分，**不得以“整窗无网络/无 BLE”作为通过判据**，也不得因自然流量把注入 trial 判失败或判通过。
6. **A-FINAL 排除验证**：`aapt dump xmltree`/`dumpsys package` 无 `com.jinyuni.dengbei_care.atest` 包、`TestFeedReceiver` 组件或 `ATEST_ENABLE`/`TEST_FEED_READING` action；`dexdump`/`strings` 无 `atest` 包/测试符号；`app/src/main` 不引用 `TestFeed*`。结果落盘（见 `SW-BLD-01`/`SW-BLD-02`/`SW-CI-01`）。
7. **恢复**：测试结束按 §8 处理 A-TEST 数据/`alarm_episode_<devId>`/`alarm_events`，重装 A-FINAL，回读其安装身份（`base.apk` 摘要/版本/签名），确认无测试入口；A-TEST 结论不跨字节移交。

**v1.6 已交付与独立验证事实（`evidence/android_controlled_reading_input_verify_20261202/test_report.md`）**

- 源码提交 `7d2943e` 的 A-TEST `8f94aa71…49bf` 已在真机实际安装；未 `ATEST_ENABLE` 时 `reject reason=not_enabled`、服务未运行 `service_not_running`、进程死亡后重启未重新启用仍 `not_enabled`、重新启用后恢复接受；非法 `dev_id`/缺失值/范围/时间窗/递减逐项拒绝且无处理行；`time_sec=now−3595` 与 `now` 边界接受。
- 合法注入驱动了下降、超限、紧急与 `x→停止→y≠x→floor→启动→消费 y`，日志/本地库/UI 与生产路径一致；A-TEST 读数未入 `pending_uploads`、无对应 `/upload_data`、未改变 `GatewayReadState`；生产 BLE/MQTT 调用点保持 `skipCloudUpload=false`。
- A-FINAL(debug/release) 及设备回读 `base.apk` 的清单/dex 均无 `atest` 包、`TestFeedReceiver`、`ATEST_ENABLE`/`TEST_FEED_READING` action 或测试符号（`versionName=1.9`）；A-TEST 后已重装 A-FINAL 并回读身份。
- **如实保留的偏差/未执行**：①“仅服务实例重建”复位分支因 `MqtttService` 未导出、`am stopservice` 被拒，`NOT EXECUTED`（进程死亡复位已实测）；②`dev_id` 小写被接受并规范化为大写（本设计接受该宽松解析，不新增拒绝门槛）；③`--es t_x10 abc` 的实际原因串为 `t_out_of_range`（仍满足“拒绝+不崩溃+无副作用”）；④普通报警副作用因用户既有开关 0/0 被抑制（`FIRE fired=false suppressed=switches_off`，未消耗 episode）；⑤边界 `t_x10=1000` 触发紧急并被页面点击静音；⑥测试数据（读数/`alarm_events`/episode key）按授权保留未清理。以上均不改变 `SW-CI-01`/`SW-CI-02` 的判据，只在执行时按实际记录并在当次构建复核。

- 触发者：测试执行者通过 `adb broadcast` 主动触发，不由 App 自动注入；每次注入记录 `dev_id/t_x10/h_x10/time_sec/seq/触发时刻/期望行为`。
- **必要性分类（§4.4）**：`TEST_FEED_READING` 属 `APP-CI-AND`（M06 下降/紧急与 `SW-GRD-02` 的必要条件，A-4 已批准交付）；`TEST_FEED_FRAME`（cipher/plain）属 `APP-FRAME`（可选补充，纯逻辑由宿主测试覆盖）；`TEST_UPLOAD_BASE_URL` 属 `UPLOAD-STUB`（可选）。
- **不得**把 A-TEST 的注入读数写成真实 BLE/433/传感器/物理刺激通过；不得把 A-TEST 当作 A-FINAL 交付包；不得以 A-TEST 结论替代 A-FINAL 上真实可达路径的复测。

**§4.3.2.1 A-4 副作用归因与生产噪声区分（R12）**

对 `SW-CI-02` 及所有依赖 A-TEST 的报警/守护用例，通过条件只针对**本次注入事件的可归因副作用**，按以下有界步骤执行：

1. **注入前基线**：记录当前网关缓存 `C_old`、最近一次真实读取时刻、设备待发箱/待重试项计数（只读观测，不清理）、`dev_id` 绑定、`MqtttService.current()` 与 `ATEST_ENABLE` 状态；记录 App/服务启动或重建后的状态。
2. **区分来源**：每次注入使用唯一 `seq`，并记录注入发送时刻、`ATEST_FEED accept/reject` 日志、`dev_id/t/h/time_sec`；同时保留该窗口的自然读取日志（含 `mac_addr` 分支/来源标记）与上传日志，用于判断某条读数/请求是否来自注入。
3. **单次注入**：只注入一条目标读数；确认 `ATEST_FEED accept` 及其后的生产处理（判定/入库/UI）按**同一 `dev_id/time_sec/seq` 对应**。
4. **上传因果核对**：分别核对（a）测试读数**未进入待发箱**；（b）**无因该测试读数产生的** `/upload_data` 请求。窗口内若存在其他生产上传（旧待发项重试/自然读数），逐条标明来源，不计为注入副作用；**不以“窗口内零网络请求”代替本项**。
5. **报警/副作用归因**：以 `ATEST_FEED accept` 时刻之后、同一 `dev_id` 的可归因处理为准；若该时间窗内自然输入可能覆盖目标值或独立触发报警，则该 trial 标为“不可唯一归因”并重试，**不据此判注入通过或失败**。
6. **污染处理**：若自然轮询/外部 RF 覆盖目标 `x`/`y`，或污染下降基准（`[r2−35min, r2−5min]` 出现不同值），按 §6.3.1/§5.2 换值重试（≤3 次）；污染 trial 既不判失败也不判通过。
7. **生产路径回归**：保持 `skipCloudUpload=false` 的生产调用点不被改动——静态核查 + 一次真实 BLE 读数按既有策略上传/留在待发箱的观测，证明测试参数未改变生产语义（`SW-HOST-01`/`SW-CI-01` ③）。

> 允许通过**不改生产代码、不改网关**的方式隔离来源：使用唯一 `dev_id`/唯一可区分值、注入前快照、`seq`+日志关联、必要时暂停无关测试动作；不要求停止 App 服务、不改网关或清理既有待发项。

#### 4.3.3 iOS App 测试构建（I-TEST）

| 接口 | 请求的最小实现 | 生效层 | 输入/构造 | 启用/排除 | 证明边界 |
|---|---|---|---|---|---|
| `IOS-H-FRAME`（`layer=cipher`） | DEBUG-only 启动参数/隐藏入口，把字节作为 `CBCharacteristic.value` 交给 `BleGatewayClient` 的读取回调（进入长度对齐判定之前） | BLE 客户端读取回调入口 | 任意字节长度；不注入密钥 | 仅 DEBUG；Release/Archive 编译排除；`strings`/符号扫描确认 | 只证明读取完整性守卫/终态；不证明真实 BLE/AES |
| `IOS-H-FRAME`（`layer=plain`） | 同上，把明文交给 `GatewayFrameCodec`/守卫入口 | 解密后 codec 入口 | 明文帧（头 16 B + N×16 B） | 同上 | 只证明 codec/守卫/归因/入库/UI |
| `IOS-H-READING`（IA-002 `TestFixture` 读取级；§4.4 `APP-CI-IOS`，M06/`IOS-GRD-02` 必需；当前未交付） | 仅 DEBUG + `IOS_TEST_FIXTURE`、默认关闭；显式启动参数（如 `-IOSFixtureEnabled YES`）或 DEBUG 隐藏入口；进程重启复位；输入 `devId/temperatureC/humidityPct/timeSeconds/source`（`source ∈ ble/mqtt/fixture`，只作证据分层）；入口 `ReadingPipeline.process(...)`，不绕过参数/历史/判定/入库/告警/门控 | 读数管线唯一入口 | 单条结构化读数；`devId` 规范化 8 位大写 HEX、数值有限、时间为正 Unix 秒；非法拒绝并记录原因 | Release/Archive 编译条件与符号排除；I-TEST 同 Bundle ID + `-itest` 后缀与独立构建号 | 只证明 App 业务路径（`L2a`）；**不证明真实 BLE 解密路径** |
| `IOS-UPLOAD-BASE-URL`（授权时） | DEBUG-only 覆盖上传 base URL 指向本机桩 | 上传出站 | 同 Android 桩状态序列 | 同上；不修改既有服务 | 只证明客户端分类 |

- **必要性分类（§4.4）**：`IOS-H-READING` 属 `APP-CI-IOS`（M06 下降/紧急与 `IOS-GRD-02` 的必要条件）；`IOS-H-FRAME` 属 `APP-FRAME`（可选补充，F02–F14/F19 纯逻辑由宿主 XCTest 覆盖）；`IOS-UPLOAD-BASE-URL` 属 `UPLOAD-STUB`（可选）。
- 若实现只交付 IA-002 的结构化 `IOS-H-READING` 而无帧接口：帧级“真机集成”`NOT EXECUTED`，宿主分支照常；**不得**用结构化读数注入冒充帧级/解密测试，也不因此判阶段失败。
- I-TEST 使用后按 §8 重装 I-FINAL 并回读 Bundle/版本/构建号；I-TEST 结论逐条标注 “I-TEST only”，不跨字节移交。

#### 4.3.4 Android 诊断（A-3，已批准实现交付，不是测试设施请求）

| 对象 | 交付内容 | 启用/排除 | 证明边界 | 责任 |
|---|---|---|---|---|
| Android 诊断 A-3 | `PrefsAudit`（四条开关写入路径的 caller/scope/key/old→new/时间）、`NotificationAudit`（总开关/渠道/权限/activeNotifications/异常，移除静默 return）、`BleCycleSummary`（每读取周期 attempts/终态/elapsed/mtu/valueSize/devCount） | 随修复版交付；至少测试构建/候选启用；不改变业务规则、开关值、通知策略、重试策略或告警规则 | 只提供可复核日志与审计，不预设根因；诊断结论可为“未定” | Android 实现提供；测试按 `SW-HOST-01`/`SW-MOB-DIAG-01` 独立验证 |

- 来源：AA-007 A-3 与 `android_tasks.yaml` 的 `stable_item_id: dengbei14/android/alarm-diagnostics/v1`，是本轮四项 Android 实现任务之一，**不是**新请求的测试注入设施。
- **v1.6 事实**：A-3 已交付并由独立验证 `TEST_PASS`（`34868dc`；`PrefsAudit` 正向对照、`NotificationAudit`、`BleCycleSummary` 成功周期 `DATA_OK` 真机可见；业务行为未变）；D4/D6 根因仍“未定”，未宣称修复。执行者仍须在当次构建按 `SW-MOB-DIAG-01-S/-D` 复核。
- **未交付**（若当次构建缺失）：按 §4.4 `APP-DIAG` / §9.1 `F-IMPL` 记录**实现交付缺项**；不得以“诊断可选”豁免，也不得把 D4/D6 直接写成已测业务缺陷。
- **已交付但稳定窗口/网关/通知观察条件不可用**：按 §9.5 `EXT-09` 的 `P-EXT` 逐例请求操作者；不得等同于缺实现，也不得自动免除该用例。
- **诊断已取得但 D4/D6 根因未定**：如实写“未定”，不判功能失败，不要求本轮修复未知根因；标准 Android 对照设备可选。取消 A-3 需实际范围决定，不由测试方案自行降级。

### 4.4 测试设施必要性分类与来源（R6/R10）

> 本节回答“哪些是新请求、哪些是本轮交付/验收义务、缺失时算谁的问题”。**可选测试设施**缺失只影响对应证明范围，不自动写成产品功能失败；**已批准的 `APP-DIAG`（A-3）与 `APP-CI-AND`（A-4）**缺失则记实现交付缺项（不判 D4/D6 业务缺陷）。不得因 FINAL 无法产生外部输入而要求不可达入口。

| 类 | 设施 | 来源（为何需要） | 缺失时处置 | 责任/性质 |
|---|---|---|---|---|
| `APP-CI-AND` Android 读取级受控输入（A-4） | `atest` 构建类型 + `app/src/atest/` + `ATEST_ENABLE`/`TEST_FEED_READING`（action `com.jinyuni.dengbei_care.atest.*`） | **来源：AA-007 rev 7.0 A-4 / `android_tasks.yaml` `dengbei14/android/controlled-reading-input/v1`；Project Goal PG-1「报警触发与取消」+ M06 下降/紧急 + A-2 `SW-GRD-02` 新读数恢复**；这些分支在当前环境无法由真实物理/缓存产生 | **已交付并独立验证 `TEST_PASS`**（`7d2943e`/`8f94aa71…49bf`；§4.3.2）。当次构建缺实现 ⇒ `F-IMPL` 交付缺项；已交付但 A-TEST 未安装/未启用/服务或绑定不就绪 ⇒ 记录具体条件（必要时 `P-EXT` `EXT-10`），保持阻塞；已交付且可用 ⇒ 按 §4.3.2/§6 执行 | 已批准实现交付（测试专用，非产品功能）；A-TEST 不是 A-FINAL |
| `APP-CI-IOS` iOS 读取级受控输入 | IA-002 `IOS-H-READING`（DEBUG + `IOS_TEST_FIXTURE`、默认关闭、Release/Archive 排除；`devId/temperatureC/humidityPct/timeSeconds/source`） | **来源：Project Goal PG-2 同构需求 + M06 下降/紧急 + `IOS-GRD-02`** | 未交付 ⇒ 受影响子项 `NOT_EXECUTED`；阶段按验证未完成记录 `TEST_FAIL`；请求 iOS 实现提供最小测试专用读数入口；**不得**用宿主机/Android 结果替代 iOS 真机结论 | 测试可测性依赖；iOS 功能增量未交付时一并阻塞 |
| `APP-FRAME` 帧级受控输入 | Android `TEST_FEED_FRAME layer=cipher/plain`；iOS `IOS-H-FRAME` | **来源：M03「接收、按 ID 分流、无效数据拒绝」**；真机集成验证，纯逻辑分支可由测试员宿主测试覆盖 | **非退出必需**：宿主测试（测试员自建、纯逻辑/公开入口）覆盖分支逻辑；提供时增加真机注入证据；缺失时仅“真机帧集成” `NOT_EXECUTED` 并披露，分支逻辑按宿主 + §9.2.1 差异隔离归属 | 可选补充；不作为产品缺陷 |
| `FW-INJ-S` 判定前采样注入 | 传感器测试构建 | **来源：M03/M06 的传感器侧判定与跨链路事件**（`sensor_decide_report`、升温+无光需配合 `INJ-L`）；传感器固件**不在本轮手机 App 交付范围** | 依赖它的“传感器真实判定/跨链路新事件”子项 `NOT_EXECUTED`；不因此判手机 App 失败；若同时缺少 `APP-CI-AND`/`INJ-F`，则 Android M06 下降/紧急仍无法驱动（按 `APP-CI-AND` 行处置） | 链路补充条件（`C-CHAIN`）；不是本轮 App 交付义务 |
| `FW-INJ-F` 判定后强制发送 | 传感器测试构建 | **来源：M03/M06 链路隔离**；把真实判定不会发送的值送到网关/手机 | 同 `FW-INJ-S`：链路证明 `NOT_EXECUTED`；若作为 M06 受控输入的替代路径可用，则可满足 `APP-CI` 的触发需求（仍只证明 App 行为，不证明传感器资格） | 链路补充条件（`C-CHAIN`） |
| `FW-INJ-L` 光照分类注入 | 传感器测试构建 | **来源：M06 升温>0.9 且无光分支**；当前发布固件阈值 0 | 该分支 `NOT_EXECUTED`；不得假定为暗 | 链路补充条件（`C-CHAIN`） |
| `UPLOAD-STUB` 上传响应桩 | Android `TEST_UPLOAD_BASE_URL`；iOS `IOS-UPLOAD-BASE-URL` | **来源：M09「上传、异常保留/重试」**；401/403/4xx/408/429/5xx/网络分类无法由只读既有服务制造 | 宿主单测覆盖分类逻辑；真机桩部分 `NOT_EXECUTED`；真实服务只验证实际可用路径；2xx 只写受理 | 可选补充；不得修改既有服务 |
| `APP-DIAG` 已批准诊断交付 | Android A-3：`PrefsAudit`/`NotificationAudit`/`BleCycleSummary`（含移除静默 return） | **来源：AA-007 A-3、`android_tasks.yaml` `dengbei14/android/alarm-diagnostics/v1`（本轮四项 Android 实现任务之一）**；不是新请求的测试设施 | 已交付并独立验证 `TEST_PASS`（`34868dc`）。当次构建缺实现 ⇒ `F-IMPL`：`SW-MOB-DIAG-01-S`/`SW-HOST-01` 的 A-3 静态核查与 `SW-MOB-DIAG-01-D` 记交付缺项，阶段“验证未完成”，但不判 D4/D6 为业务缺陷；已交付但稳定窗口不可用 ⇒ `P-EXT`（`EXT-09`）；有证据但根因未定 ⇒ 如实“未定” | 已批准实现交付；不是可选设施，不得自行取消（取消需范围决定） |

- 判定原则（v1.6）：`APP-CI-AND`（A-4）与 `APP-DIAG`（A-3）均已交付并分别独立验证；**独立验证只覆盖各自工作项与 App 读取级，不等于本轮 Android 功能矩阵通过**，执行仍须在当次 A-FINAL 上按 §6/§9 复跑。`APP-CI-IOS`（IA-002 `IOS-H-READING`）仍为待交付的测试可测性依赖；缺实现时相关子项 `NOT_EXECUTED`，不得改写成宿主机/模拟器通过。`APP-FRAME`、`FW-*`、`UPLOAD-STUB` 缺失只缩小证明范围并披露，不把新请求自动升级为产品缺陷，也不从必需目标中删除 App 自身可见行为。A-3 有证据但根因未定 ⇒ 如实“未定”，不判功能失败；其真机稳定窗口属 `P-EXT`（`EXT-09`）。A-4 的安装/回装与测试数据处置按 `EXT-10` 与 §8 处理。
- **A-4 时间/重复语义与副作用归因（R11/R12）**：注入 `time_sec` 同秒重放与递增合法、仅递减拒绝；重复普通值按 A-2 视为同一 episode（不产生第二次普通副作用），紧急仍每次读取提醒；`seq` 仅关联。注入**调用**自身无 BLE/GATT/433/上传副作用，注入窗口的自然轮询/待发重试/外部 RF 按 §4.3.2.1 区分，不以整窗静默判通过。
- 若固件设施（`FW-INJ-S/INJ-F`）由其他专业提供，测试按 §4.3.1 使用并记录镜像摘要；其存在替代 `APP-CI` 触发 M06 时，结论仍为“App 行为 + 链路”，不写成传感器自然判定。

---

## 5. 跨专业联合测试方案（同一份测试设计）

> 本节把跨端/跨专业内容写入本设计，不新建第二份任务清单；软件测试负责 App/接口/服务证据，其他专业提供各自真实观察；不假定后续测试员有本会话上下文。

### 5.1 链路与参与对象

```text
GXHT40 温湿度 + 光照分压
  → CW32L010 采样（180 s 机会）→ sensor_decide_report（>35.0 ℃ 或 升温>0.9 ℃ 且无光）
  → UM2005C 433 10 B 加密帧
  → 既有 CH592 网关：433 接收 → 按绑定 ID 组 16 B 块 → AES-ECB → FFE2 160 B 缓存
  → Android App / iOS App：BLE 读取 → 解密/长度守卫/逐 ID 消费
  → 判定 → 本地库 + 卡片/详情 + 铃声/震动/通知
  → 既有 HTTP /upload_data、MQTT（按当前分支）
```

| 端 | 真实对象 | 版本/身份 | 本设计的观察点 |
|---|---|---|---|
| 传感器 | CW32L010 + GXHT40 + 光照 + UM2005C + UART1 | 发布镜像或测试构建摘要、`Verify OK`、`BOOT uid`、`TINJ/P/S` | 采样机会、判定/冻结值、发送结果；不证明手机消费 |
| 网关 | 既有 CH592/beiwov2 | App 扫描/保存的 BLE MAC/名称、`GwID`、`devCount`、`valueSize`、MTU | 433→BLE 缓存/转发；无版本回读；不烧录 |
| Android App | `com.jinyuni.dengbei_care` | 本轮修复 APK/安装字节/源码提交 | 接收/显示/入库/报警/取消/守护/上传 |
| iOS App | 原生 iOS 工程 | 本轮 Bundle ID/版本/构建号/签名/安装 UDID | 同上，按 IA-002 |
| 手机 | Redmi 8A / iPhone | 序列号/UDID、OS/API | 真机 UI/日志/播放器/通知/后台 |
| 服务 | `8.140.23.253` | 当前运行版本/端口/只读状态 | HTTP 受理、MQTT CONNACK；不直连 DB |

### 5.2 关联键与可区分载荷（同一事件的判定规则）

- `uid4`：传感器 `BOOT uid` 前 4 字节（8 位大写 HEX）= 433 帧设备 ID = 网关块 `id4` = App `MacIdBook` ID；同板复位不变。
- **会话前置缓存校验（每次联合事件触发前强制执行）**：
  1. 先完成接收端观测就绪，读取一次真实 BLE，记录目标 `uid4` 的当前缓存 `C_old=(T_old,H_old)`、读取时刻与读取结果；
  2. 本次目标载荷 `P_new=(T_new,H_new)` 必须与 `C_old` **不同**；
  3. 若相同，必须在同一用途的备选值中换一个值后重新读取校验；不得带着“可能命中旧缓存”的载荷触发；
  4. 记录 `C_old`、`P_new`、换值理由与时刻。
- **有界可区分值集合**（不改协议、不新增序号、不要求网关清缓存）：

| 用途 | 备选序列（x10） |
|---|---|
| 正常值（INJ-F） | (300,550) / (302,552) / (298,548) |
| 超限（INJ-S 或 INJ-F） | (360,550) / (362,550) / (364,550) |
| 下降基准 BASE / 当前 CUR（INJ-F） | BASE (349,600)/(351,602)/(347,598)；CUR (320,550)/(318,548)/(322,552) |
| 紧急（INJ-S 优先） | (660,550) / (670,550) / (680,550) |
| 新值（守护重启/新 episode） | 在对应用途序列中取与上一事件不同的下一个值 |

  同一 trial 内不得复用已用值；每次重试换下一个值。若某用途的备选值会改变 App 判定类别（例如把超限改成正常），必须按该用例的目标选择，不得混用。
- **同一事件成立的三条同时条件**：
  1. 传感器侧本次发送结果已知：`P` 冻结值等于 `P_new`，`y` 给出本次发送结果（无 COM43 记录时不能建立传感器侧证据）；
  2. App 在本次触发时刻**之后**的读取中出现 `id=uid4, T=P_new.T, H=P_new.H`；
  3. 该读取之前 App 已观察到 `C_old`（或至少一个与 `P_new` 不同的值），且触发前缓存校验通过。
- **网关无独立 RF 接收日志**：接收只能由“App 前读 `C_old` → 触发 → App 后读 `P_new`”的缓存转换**间接**证明；不得写成网关直接收包证据。`TINJ` 的 `k/mode` 不随 433/BLE 帧到达手机，**不能**作为端到端关联键。
- **缓存复读与观测语义（R8）**：同一有效缓存被 App 每 180 s 复读时，会按 IC-002 §7 形成多条同值观测（不同接收秒）；这些行不证明新 RF，也不构成“未发送”的反例。判定“传感器未上报”只使用传感器侧 `S/P/y` 与网关未出现本次目标值/转换，**不以 App 行数/事件数作判据**；App 的同值观测、门控和已存在旧缓存触发的行为单独记录。
- **重试与迟到值**：单次触发后 2 个读取周期（约 6.5 min）内未观察到转换 ⇒ 本次未成立；最多 3 次，每次换值。若之后出现的是更早尝试的值，按值表归因到对应尝试并记录为迟到，**不得**当作当前尝试成功。传感器 `y` 已报发送失败时，不得期待缓存转换。
- **串行会话**：Android 与 iOS 的联合事件分别在独立会话执行，互不共享同一次转换；不得把同一 `uid4` 的一次转换同时算作两端证据。网关连接容量未知时按会话交替执行并记录连接/断开时刻。
- 时间语义：传感器 `S/P` 的 `k` 是 RTC 累计分钟节拍；App 接收时间是手机读取时刻；网关缓存复读会产生“同值不同秒”。**不以“时间接近”猜同一事件**，以 `uid4 + 可区分值 + 发送结果 + 先后读取时刻` 关联。
- 对 MQTT 入站批次，时间取载荷首段 Unix 秒；无逐项 devId，只能按绑定顺序严格归因；数量/ID/顺序/重复不符整批拒绝。

### 5.3 接收端先就绪检查表（触发前）

1. 传感器：COM43 已打开，原始字节+时间戳落盘；`BOOT uid`、上电五行、测试构建模式/`TINJ` 约定已确认。
2. 网关：上电；App 已保存经用户确认的 BLE 地址；记录 MAC/名称/`GwID`/`devCount`/`valueSize`/MTU；缓存当前值与读取时刻。
3. Android App：安装字节/versionCode/Name/签名已核对；`MacIdBook` 含 `uid4`；守护/参数/通知渠道/音量/勿扰已记录；logcat 已开始并记录起点；UI 基线已保存。
4. iOS App：安装身份/版本/签名已核对；`DeviceBook` 含 `uid4`；权限/通知/声音/震动设置已记录；设备日志/录屏已开始；UI 基线已保存。
5. 服务：按范围只读确认；MQTT/HTTP 观测不进入不相关用例判据；不重新部署/重启。
6. 本地库：两 App 分别记录 `temperature` 行数/最大时间、`alarm_events` 计数、`pending_uploads`；测试期间只读副本查询。
7. 触发发生在以上全部就绪之后；不得先注入后补基线。

### 5.4 串行节点间的采集编排（本次授权内可执行）

- **首选**：同一执行窗口内由具备对应授权的执行能力同时持有 COM43 采集与 App 观测（ADB 或 Xcode/devicectl）；传感器注入/上报与 App 读取/判定在同一时间窗完成。
- **若无法保持跨节点持续采集通道**：不等待、不阻塞后序，改用“模式/值可区分”的分段采集：
  - 每个分段只使用一个可区分值；记录分段起止、COM43 原始日志、App 日志/UI/DB 副本、版本身份与触发前 `C_old`；
  - 分段必须保留“触发前 `C_old` → 触发 → 触发后 `P_new`”的转换证据；用 `uid4 + 可区分值 + `y` 发送结果 + 先后读取时刻` 关联；
  - 分段之间不得拼成“连续未验证”；分段采集若错过转换（看不到 `C_old` 或看不到 `P_new`），只能给该端“局部缓存消费”结论，**不得**给同一事件 PASS；
  - 一端未采到或只有“时间接近” ⇒ 该联合用例不通过，不得部分通过。
- **Android 与 iOS 不要求同时连接网关**：当前网关连接容量未知；按两个独立会话分别验证，记录每次连接/断开时刻；不得把“另一台手机未同时在线”写成缺陷。若网关只能服务一个连接，按会话交替执行并记录。
- **不新增未编排的 Agent/任务清单**；跨专业配合通过本设计的联合用例与证据关联实现。

### 5.5 联合用例

| ID | 目标/来源 | 刺激/入口 | 各端观察点 | 通过判据 | 责任/边界 |
|---|---|---|---|---|---|
| `JNT-CACHE-AND-01` | PG-1/M03：真实网关缓存→Android 显示 | 网关已有有效缓存；保存/触发一次 BLE 读取；先记录 `C_old` | App log `id=uid4/T/H`、卡片/详情/DB、`link_state` | App 读数与本次读取到的缓存值一致；`DATA_OK` 或明确终态；无异常 | 软件测试；不证明新 433 事件 |
| `JNT-CACHE-IOS-01` | PG-2/M03：真实网关缓存→iOS 显示 | 同上，iOS 独立会话 | iOS 日志/UI/DB 与缓存一致；终态可判定 | 同上；iOS 独立构建/安装 | 软件测试；不证明新 433 事件 |
| `JNT-EVT-AND-01` | PG-1/M03/M06：传感器新事件→网关→Android | INJ-S/INJ-F（§4.2/§4.3.1）；接收端就绪；触发前 `C_old` 校验通过；目标值取自 §5.2 序列且 ≠`C_old` | `P` 冻结值/`y` 发送结果 → 网关缓存 → App `id/T/H` → UI/DB/报警 | §5.2 三条同时成立：`P=P_new` 且 `y` 已知；App 在触发后读到 `P_new`；触发前 App 已读到不同的 `C_old`；未满足任一条即不成立 | 软件测试 + 固件/嵌入式；无测试构建/接口则 NOT EXECUTED |
| `JNT-EVT-IOS-01` | PG-2/M03/M06：传感器新事件→网关→iOS | 同上；iOS 独立会话，不与 Android 共享一次转换 | `P`/`y`→网关→iOS 日志/UI/DB/报警 | 同上 | 软件测试 + 固件/嵌入式；无测试构建/接口则 NOT EXECUTED |
| `JNT-THR-AND-01` | PG-1/M06：真实 BLE 数据 + 参数边界超限 | 真实缓存；将 `tempmax/tempmin` 设到使当前值越限；记录并恢复 | App 判定/卡片/`alarm_events`/通知/播放器 | 越限值 → `THRESHOLD`；恢复参数后不再响；证明 App 判定/副作用，不证明物理响应 | 软件测试；参数修改需恢复 |
| `JNT-THR-IOS-01` | PG-2/M06：同上 iOS | 同上 | iOS 同判据 | 同上 | 软件测试 |
| `JNT-REP-AND-01` | PG-1/M06：同一真实值重复读取的去重 | **INJ-F hold** `THR 36.0/55.0` 或参数边界真实值持续 ≥20 min（≥6 周期、≥900 s）；首次后空白静音保持守护 | 播放器/通知/`alarm_events`/episode 日志 | 修复版同一 episode 只副作用一次；`alarm_events` 单独统计 | 软件测试；无注入时仅参数边界路径可用 |
| `JNT-REP-IOS-01` | PG-2/M06：同上 iOS | 同上 | iOS 同判据 | 同上 | 软件测试 |
| `JNT-RET-AND-01` | PG-3：Android 修复版完整链路复测 | A-FINAL 真实链路 +（如提供）A-TEST 受控输入，按 §6 顺序复跑；必须包含 `SW-GRD-01-B`→`SW-GRD-02` 的 `x→停止→y≠x→floor→启动→消费 y` 序列 | 版本身份、显示/正常/异常/重复/停止/守护/回归、FINAL/TEST 退出归属（§9.2.1） | 每个强制子用例按自身判据通过；FINAL 真实可达项在 A-FINAL 通过；TEST/HOST 分支按 §6.2.1 退出地位通过且差异隔离成立；会话内版本一致；无 FATAL/ANR；不以参数变化替代新读数恢复 | 软件测试；固件/嵌入式仅在提供 INJ 时配合 |
| `JNT-RET-IOS-01` | PG-3：iOS 本轮构建完整链路复测 | 同上，iOS 会话 | 同上 | 同上 | 软件测试 + 固件/嵌入式 |
| `JNT-RESTORE-01` | 恢复/交付 | 测试结束 | 发布镜像 `Verify OK`、无 `TINJ`；A-FINAL/I-FINAL 无测试入口/夹具（或按已记录的范围决定）；A-TEST/I-TEST 身份单独记录 | 恢复记录完整；交付身份可追溯 | 固件/嵌入式 + 软件测试 |

**联合判定规则**：

- 任何联合用例只有在**同一构建身份、同一 `uid4`、满足 §5.2 三条同时条件**时，两端观察都成立才判 PASS。
- 触发前缓存校验失败（`P_new == C_old`）、发送结果未知、App 未在触发后读到 `P_new`、或只有“时间接近” ⇒ 整例不通过，不得部分通过。
- 一端 `NOT EXECUTED`、观察缺失，或分段采集错过转换 ⇒ 整例不通过；分段只能给该端局部结论。
- 局部 PASS 只证明对应观察点；受影响组件修复后，重新采集受影响链路，不得沿用旧结论。
- 阶段 PASS 不等于完整产品通过；平台/云/DB 与调温/调光/功耗不进入本设计判据。

---

## 6. Android 用例矩阵

> 每个用例独立判定。`分类`：**强制**=本阶段该端退出必需（条件具备时）；**条件**=依赖外部条件/注入/账号，缺条件按 §9；**观察**=记录但不单独阻塞；**回归**=受影响面。前置除特别说明外含 §3 的版本/安装/权限/观测准备。

### 6.1 身份、构建与安装

| ID | 目标/来源 | 前置/刺激 | 判据 | 证据 | 分类 |
|---|---|---|---|---|---|
| `SW-VER-01` | PG-1/M10：Android 实际安装字节 | 手机在线、ADB 授权、本轮 APK 已安装 | `dumpsys package` 的 versionCode/Name/安装时间；`pm path` + 拉取 `base.apk` 复算 SHA-256 与所测 APK 一致；签名与候选一致；记录源码提交 | `dumpsys package`、`base.apk` 摘要、`apksigner`/签名摘要、安装时间 | 强制 |
| `SW-VER-02` | PG-1/M03：链路身份 | 已绑定 `uid4`、保存网关；触发读取 | 绑定 `uid4` = 传感器 `BOOT uid4`；网关 BLE 地址为用户确认/扫描保存；App 读到 `id=uid4`、`dev>=1`；网关版本“未知/无回读”明确记录 | prefs、日志、UI、网关候选截图 | 强制（链路用例前置） |
| `SW-VER-03` | PG-1/M10：修复版交付包（A-FINAL）身份 | 当次修复版已构建 | 当次源码提交 + 当次 APK SHA-256/大小/签名；与 AB-003 `80232c50…`、AB-004 `43906509…` 及 A-TEST（`1.9-atest`）均可区分；设备 `base.apk` 与当次 A-FINAL 一致（当前候选见 §2.1 注；打包非确定性，以实际字节为准） | 构建日志、APK 摘要、`dumpsys package` | 强制 |
| `SW-BLD-01` | PG-1/M10：交付配置与测试入口排除 | 当次修复版已构建；实现声明本轮交付对象 | 默认 A-FINAL = 官方构建入口产物；A-FINAL 与 A-TEST 各自记录源码提交/构建命令/APK SHA-256/大小/签名/versionCode/Name；A-FINAL 不含可导出的测试 action/组件、`com.jinyuni.dengbei_care.atest` 包、`TestFeedReceiver`、`ATEST_ENABLE`/`TEST_FEED_READING` action、`TEST_FEED_FRAME`、`TEST_UPLOAD_BASE_URL` 覆盖或测试专用符号（或以编译开关排除并提供构建证据）；扫描方法（`aapt dump xmltree`/`dumpsys package`/`dexdump`/`strings`）与结果落盘；若实现选择交付含默认关闭测试代码的包，须先记录用户/产品范围决定与排除依据，执行者不得自行放宽。**v1.6 已有证据**：`7d2943e` 的 debug/release/设备回读扫描均为 0 命中（§4.3.2），执行时在当次构建复跑。 | 构建日志、badging、签名、manifest/dex 扫描、安装身份、范围决定 | 强制 |
| `SW-BLD-02` | PG-1：A-TEST 隔离身份（A-4） | 使用读取级注入时 | `atest` 构建类型；`versionName=1.9-atest`、同一 applicationId、debug 签名；源码提交/构建命令/APK SHA-256/大小/签名；仅用于注入用例；其结论逐条标注 “A-TEST only / `L2a`（App 读取级）”；不得作为交付验收；测试后重装 A-FINAL 并回读身份。**v1.6 已有证据**：`8f94aa71…49bf` 已在真机安装并回退（§4.3.2）；当次仍需记录自己字节。 | 构建日志、APK 摘要、安装/回退记录 | 强制（使用 A-TEST 时） |
| `SW-HOST-01` | PG-1：宿主机构建/纯逻辑回归 | 源码/工具链可用 | `./gradlew :app:testDebugUnitTest --offline` 0 失败/0 错误；`clean assembleDebug` 成功且无新增告警；至少覆盖 `GatewayReadGuardTest`、`GatewayFrameCodecTest`、`GatewayReadStateTest`、`AlarmEvaluatorTest`、`AlarmEpisodeTracker` 矩阵；静态核查 A-1/A-2/A-3 调用点（A-3 四条开关写入路径、通知禁用/异常路径、BLE 汇总调用点）与交付包无测试钩子；A-3 静态核查属已批准交付完整性证据，不因功能报警通过而免除；**A-4 静态核查**：`atest` 可独立构建、`assembleDebug` 产物无 `atest` 包/接收器/action、生产调用点 `skipCloudUpload` 均为默认 `false`、`app/src/main` 不引用 `TestFeed*`、输入按合法/非法/重复并发三组判定（见 `SW-CI-01`）；**不能替代真机**。**v1.6 已有证据**：`7d2943e` 实测 47 套件/401 项（debug 变体）与 48 套件/422 项（atest 变体）均 0 失败，执行时按当次源码记录实际套件/项数，不锁定数量。 | 构建日志、单测日志、静态核查输出 | 强制（构建级） |
| `SW-CI-01` | PG-1/A-4：A-TEST 设施自校验（宿主/静态） | A-4 已交付（v1.6）；`atest` 与 `assembleDebug` 均可构建 | 逐项：①`atest` 构建成功且 `versionName=1.9-atest`；②A-FINAL 清单/dex/字符串无 `atest` 包、`TestFeedReceiver`、`ATEST_ENABLE`/`TEST_FEED_READING`；③生产 BLE/MQTT 调用点 `skipCloudUpload=false`；④输入按三组判定——**④a 合法**：`time_sec` 同秒重放（相等）与递增、且落在 `[now−3600, now]`（含边界）均**被接受**并进入生产处理链，日志含 dev/值/时间/`seq`，判定/入库/UI 按生产语义；**④b 非法**：未启用、服务未运行、未绑定、`dev_id` 非 8 位 HEX 或长度不符（**大小写均接受并规范化为大写，小写不判非法**）、`t_x10`/`h_x10` 越界、`time_sec` 超窗或**递减**，全部拒绝且无入库/报警/崩溃，日志含原因（`t_x10` 类型错误实际可为 `t_out_of_range`，仍满足拒绝）；**④c 重复/并发**：与生产相同的并发保护（无竞态/崩溃）；重复普通值按 A-2 视为同一 episode、**不产生第二次普通副作用**；紧急仍每次读取提醒；库/事件按生产语义观察，**不要求拒绝合法业务消费或取消全部入库**；`seq` 仅关联、不是去重键；⑤合法注入走 `processTemperatureHumidityData` 且日志含 dev/值/时间/`seq`；⑥注入**调用本身**不产生 BLE/GATT/433、不改 `GatewayReadState`、不入待发箱/不访问 `/upload_data`（窗口自然流量按 §4.3.2.1 区分）；⑦`am force-stop` 后进程重启未重新 `ATEST_ENABLE` 时再注入被拒（`not_enabled`），重新启用后被接受；**⑧ 服务实例重建复位**：`MqtttService` 未导出，当前平台无法直接 `stopservice`，“仅服务实例重建”分支 `NOT EXECUTED`（进程死亡复位已实测）；静态核查 `WeakReference` 实例变化检测，不伪造该分支真机结论 | 构建/单测日志、静态扫描、合法/非法/重复矩阵输出、进程/服务重建前后日志 | 强制（使用 A-TEST 时，随 `SW-HOST-01`/`SW-BLD-01`） |
| `SW-CI-02` | PG-1/A-4：A-TEST 真机启用、注入与恢复（L2a） | A-TEST 已安装；服务运行；`dev_id` 已绑定；**普通副作用用例需至少一项报警开关为 1**（0/0 时按产品语义只观察判定/事件/卡片） | 安装身份与 A-FINAL 可区分；每次进程启动后未 `ATEST_ENABLE` 时注入被拒（`not_enabled`）；**进程死亡后同样须重新 `ATEST_ENABLE`，未重新启用即再注入仍被拒**；启用后合法注入被接受并产生与生产一致的判定/显示/落库/副作用；非法输入逐项拒绝；`seq`/logcat/动作记录可关联同一注入；**通过条件仅限本次注入的可归因副作用**：测试读数未进入待发箱、无因该读数产生的 `/upload_data` 请求；窗口内自然轮询/既有待发重试/外部 RF 按 §4.3.2.1 区分，**不把“整窗静默”当通过**；重复普通值不产生第二次普通副作用、紧急仍每次提醒；污染 trial 不判失败/通过；测试后重装 A-FINAL、回读身份并确认无测试入口。**v1.6 已有证据**：`8f94aa71…49bf` 已实测未启用/服务未运行/未绑定/格式/范围/时间窗/递减拒绝与合法注入、下降/超限/紧急、`SW-GRD-02` 序列、A-FINAL 排除与回退；测试数据按授权保留未清理；执行时按当次字节复跑并补足开关为 1 的副作用证据。 | 安装身份、`ATEST_ENABLE`/`ATEST_FEED` accept/reject 日志、服务重建前后 logcat、DB/UI、待发箱/上传日志、恢复记录 | 强制（使用 A-TEST 时） |

> **A-4 合法/非法/重复输入矩阵（R11）与副作用归因（R12）**：执行时按三组分别判定，不得把合法重复误当非法、也不得要求产品拒绝合法业务消费。**①合法**：`time_sec` 同秒重放、递增、窗边界 `now`/`now−3600` → 进入生产链；**②非法**：递减 1 s、超窗、未启用/未绑定/服务缺失/格式/范围 → 拒绝；**③重复/并发**：同值重复、并发广播 → 无竞态，普通值同一 episode 无第二次副作用、紧急每次提醒。每次 accept/reject 与库/episode/副作用按 `dev_id/time_sec/seq` 对应；来源区分、上传因果核对与污染处理见 §4.3.2.1。

### 6.2 显示、接收与正常不误报

| ID | 目标/来源 | 前置/刺激 | 判据 | 证据 | 分类 |
|---|---|---|---|---|---|
| `SW-DSP-01` | PG-1/M03/M04：真实网关缓存→App 显示 | 网关缓存有效；绑定/网关地址就绪；守护可开；触发读取 | App 日志 `id=uid4, H=<h>, T=<t>`；卡片温度 `%.1f°C`、湿度 `%.0f%%` 与日志一致；状态 chip 与判定一致；详情/本地库同一读数；`link_state` 落 `DATA_OK` 或实际 `GATEWAY_NO_*`；无 FATAL/ANR | 日志、UI dump/截图、DB 查询、链路状态 | 条件（缓存有效时执行） |
| `SW-DSP-02` | PG-1/M03/M04：受控 `NORM` 显示 | **INJ-F** `30.0/55.0`（NORM 按真实判定不会上报，必须强制发送）；App 绑定 `uid4`/网关；45 min 内无高位/下降基准；观测就绪 | `TINJ mode=FORCE`、`P t=300 h=550`、`y` 已知；App 日志 `id=uid4, T=30.0, H=55.0`；卡片 `30.0°C`/`55%`；详情/DB 同一值；`DATA_OK`；干净基线无副作用。**只证明 App 显示/消费，不证明自然上报判定** | `TINJ/P/y`、日志、UI、DB | 条件（INJ-F 可用） |
| `SW-NF-01` | PG-1/M06：正常值不误报（App 侧） | **INJ-F** `NORM 30.0/55.0`；清数据/全新安装后重新绑定/网关/默认参数；守护启动 | 30.0 在 `[29,35]`、55 在 `[40,75]`；`AlarmEvaluator` = `NONE`；`dumpsys vibrator` 无当前震动、`dumpsys audio` 无 App 活跃播放器、无新 `alarm_channel` 通知；`alarm_events` 无新行；卡片“正常”。**不证明自然资格** | 日志、UI、DB 前后计数、vibrator/audio/notification | 条件（INJ-F 可用） |
| `SW-NF-03` | PG-1/M06：正常值自然判定不上报（**仅传感器侧**，R8） | **INJ-S** `30.0/55.0`（前值 ≤30.0 且不满足升温分支）；COM43 观测就绪；网关缓存基线已记录 | `S` 行 `q=1`（温湿度有效）且 `r=0`（不满足上报）；限定窗口（本周期 + 下一周期，约 360 s）内无新 `P`、`y=0`（未发送）；COM43 无对应待发/发送；网关缓存中**未出现本次目标值 `P_new`，也无可归因于本次触发的转换**；已存在的待发/旧缓存基线单独记录，不计失败。**不得以“App 没报警/App 无新行”替代“未上报”** | `S/TINJ` 行原文、COM43 原始日志、网关缓存前后快照（含基线） | 条件（INJ-S 可用） |
| `SW-NF-04` | PG-1/M06：App 正常不误报（独立基线，R8 拆分） | 真实正常缓存或 `INJ-F NORM`；干净的参数/历史基线（记录既有 `alarm_events`/episode 状态）；守护启动 | `AlarmEvaluator=NONE`；无新铃声/震动/`alarm_channel` 通知；`alarm_events` 无**新增**行（允许已有行）；卡片“正常”。**只证明 App 在当前基线下不误报；不推断传感器未上报** | 日志、UI、DB 前后计数、vibrator/audio/notification | 观察/条件（与 `SW-NF-03` 分开判定） |
| `SW-NF-02` | PG-1/M06：真实环境读数与默认阈值 | 当前真实缓存/真实 `S` 读数；默认参数；守护中读取 | 记录真实 T/H 与判定。若真实温度低于 `tempmin=29` 或湿度低于 `40` 而报警，归为“环境/默认参数不匹配”，不得判 App 误报；若在范围内且无报警，记录为真实正常读数 | 日志、UI、DB、环境说明 | 观察（非阻塞） |
| `SW-MOB-RD-01` | PG-1/M03：接收/终态/非法帧矩阵 | 真实 BLE（FINAL 行）+ 测试员宿主单测（F02–F14 纯逻辑）+ 可选 `A-TEST` 帧/读取注入；逐项按 §6.2.1 退出地位构造 | 见下表 6.2.1；FINAL 只要求真实可达终态，TEST/HOST 分支按唯一终态 + §9.2.1 差异隔离归属；不得把不可达外部输入写成 FINAL 通过 | `link_state` 日志、UI、DB、原始帧/宿主断言 | FINAL 核心真实终态 + TEST/HOST 分支；容量/API31+ 条件 |

#### 6.2.1 `SW-MOB-RD-01` 子矩阵（按入口分层、逐项独立判定）

**当前源码的判定顺序（以 `MqtttService.onCharacteristicRead` / `decryptAndParseEcbFrame` / `GatewayFrameCodec` / `GatewayReadGuard` 为准）**：

1. 读回调：`value == null` 或 `size % 16 != 0` → `GatewayReadState.unaligned(size)` = `READ_INCOMPLETE`（reason `LENGTH_NOT_ALIGNED`），不解密；**非 null 的 `ByteArray(0)` 不满足此条件（`0 % 16 == 0`），进入第 2 步**；
2. `decryptAndParseEcbFrame`：空或非 16 对齐 → `CIPHERTEXT_NOT_ALIGNED` → `READ_INVALID`（防御路径；正常读回调不会走到）；AES 抛异常 → `DECRYPT_FAILED` → `READ_INVALID`；
3. `decodeAggregatedFrame`（解密后明文）：<16 B → `FRAME_TOO_SHORT` → `READ_INVALID`；N=0 → `NO_DEVICE` → `GATEWAY_NO_DEVICE`；<`16*(1+N)` → `LENGTH_MISMATCH` → `READ_INCOMPLETE`；>期望且对齐 → 成功，按 N 消费；
4. `GatewayReadGuard.lengthVerdict(size, N)`：非对齐或 <期望 → `READ_INCOMPLETE`。

> **同一“非 16 对齐”在不同入口结论不同**：①/④ 为 `READ_INCOMPLETE`，②（直接调用解密器）为 `READ_INVALID`。必须按实际入口记录，不得混用。若构造在真实接线中被前一层先拒绝，记录实际终态与层，不得为凑期望绕过生产顺序。
>
> **空密文按数据表示分开（R14，v1.7）**：`value = null` 与 `value = ByteArray(0)` 在当前读回调中走不同分支，不得合并为“空（0 B）”。`null` 命中 `value == null` → `unaligned(0)` → `READ_INCOMPLETE/LENGTH_NOT_ALIGNED`；非 null 的 `ByteArray(0)` 因 `0 % 16 == 0` 不进入 `unaligned`，进入 `decryptAndParseEcbFrame` 并在 AES 前被 `isEmpty()` 拒绝为 `CIPHERTEXT_NOT_ALIGNED` → `READ_INVALID`。**宿主验证必须从回调入口选择构造**：分别以 `null`、`ByteArray(0)`、17 B 非对齐值驱动同一 `onCharacteristicRead` 等价分支（真实 `Service`、等价纯函数包装或 Robolectric），断言各自入口、调用顺序与唯一终态；**不得**只单测 `GatewayReadState` 终态映射后声称覆盖入口，也**不得**对 `ByteArray(0)` 直接调用 `unaligned(0)` 让断言通过（那会绕过真实回调条件、产生假覆盖）。若 `MqtttService` 在宿主不可实例化且无可测包装、Robolectric 也不可用，F19a/F19b 记 `NOT_EXECUTED`（测试可测性缺口，属 `F-IMPL`），不得用真机近似或伪造覆盖。
>
> **`DECRYPT_FAILED` 不能由任意密文构造**：AES/ECB/NoPadding 对任意 16 B 对齐密文都会“成功”解密（无认证），结果再由 codec 判短头/N/长度。因此该终态只能由宿主测试直接调用解密器并传入非法长度 key 触发（F05）；不得把任意密文注入的随机明文结果误写成 `DECRYPT_FAILED`。
>
> **F05/F09 的宿主可达性**：`decryptAndParseEcbFrame` 当前位于 `MqtttService`（Android `Service`）。宿主测试优先调用纯逻辑 `GatewayFrameCodec`/`GatewayReadGuard`；若 `MqtttService` 无法在宿主实例化，请求实现提供等价的纯函数/可测包装或使用 Robolectric（测试侧可自建，不改产品行为）。两者都不可用时 F05/F09 记 `NOT_EXECUTED`（测试可测性缺口，属 `F-IMPL`），不得用真机近似 `DECRYPT_FAILED` 或把随机解密结果当作该分支。

**入口与可证明范围**：`真实 BLE` = A-FINAL/I-FINAL 连接真实网关；`A-TEST cipher`/`plain`、`I-TEST cipher`/`plain` = §4.3 的测试包注入；`宿主` = 测试员自建、使用纯逻辑/公开入口的 JVM 单测（不修改产品源码）。注入不证明 AES 解密成功或 BLE 传输；解密成功只能由真实 BLE 的 `DATA_OK` 证明。

**退出地位代码（R6，两端通用）**：

| 代码 | 含义 |
|---|---|
| `FINAL` | 必须在本轮交付包 + 真实网关/真机上执行，进入该端最终退出；不能用 TEST/宿主替代 |
| `TEST` | 在测试包受控输入下执行真机集成；进入**分支逻辑退出**，不写成 FINAL 真机通过；缺失时该真机集成部分 `NOT EXECUTED` 并披露 |
| `HOST` | 测试员自建宿主测试执行纯逻辑分支；进入**分支逻辑退出** |
| `UNREACH` | 真实网关/授权资源不可能产生该输入；**无 FINAL 复现义务**，明确披露未在 FINAL 运行 |
| `CHAIN` | 传感器/网关受控输入补充；不属于手机 App 交付退出 |

| 子项 | 构造/入口 | 输入（字节/参数） | 唯一期望终态 | 观测/超时 | 可证明层 | 退出地位 |
|---|---|---|---|---|---|---|
| `SW-RD-F01` 合法 `DATA_OK` | 真实 BLE；网关缓存有效 | 真实 FFE2 密文，N≥1，至少一个非占位 | `DATA_OK`；每个合法 ID 1 条读数；入库/显示 | `link_state=DATA_OK`、`id/T/H`、UI、DB；≤240 s | 真实 BLE（唯一可证 AES 解密/传输） | `FINAL` |
| `SW-RD-F02` `GATEWAY_NO_DEVICE` | `A-TEST plain` 或宿主 codec；真实网关仅在自然产生 N=0 时记录 | 明文 16 B，byte[6]=`0x00` | `GATEWAY_NO_DEVICE`；无读数/入库/上传/报警 | `link_state=`、UI 文案、DB 计数不变；30 s | A-TEST/宿主；真实仅自然出现时记录 | `TEST`+`HOST`；真实自然出现时附记 |
| `SW-RD-F03` `GATEWAY_NO_DATA` | `A-TEST plain` 或宿主 codec；真实网关仅在自然产生时记录 | 明文 N=1 + 设备块 8 B 全零（ID `00000000`、RH=0、T=0）+8 B 填充 | `GATEWAY_NO_DATA`；跳过占位；无读数/入库/上传/报警 | 同上；30 s | A-TEST/宿主 | `TEST`+`HOST` |
| `SW-RD-F04` `READ_INCOMPLETE`（读回调非对齐） | `A-TEST cipher` 或宿主读回调守卫 | `characteristic.value` 长度 17 B 或 20 B（非 16 倍数） | `READ_INCOMPLETE`；reason `LENGTH_NOT_ALIGNED`；不解密 | `link_state=` 原文；30 s | A-TEST/宿主；真实网关返回对齐的 FFE2，非对齐不可自然产生 | `TEST`+`HOST`；`UNREACH`（真实路径） |
| `SW-RD-F05` `READ_INVALID`（`DECRYPT_FAILED`） | `宿主` 直接调用 `decryptAndParseEcbFrame`，传入非法长度 key（如 15 B） | 合法 16 B 密文 + 错误 key | `READ_INVALID`；reason `DECRYPT_FAILED` | 单测断言；<10 s | 宿主 L3；真实读路径固定合法 key | `HOST`；`UNREACH` |
| `SW-RD-F06` `READ_INVALID`（`FRAME_TOO_SHORT`） | `A-TEST plain` 或宿主 codec | 明文 8 B | `READ_INVALID`；reason `FRAME_TOO_SHORT` | `link_state=`；30 s | A-TEST/宿主；解密后明文不直接暴露给真实 BLE 入口 | `TEST`+`HOST`；`UNREACH`（真实外部） |
| `SW-RD-F07` `READ_INCOMPLETE`（`LENGTH_MISMATCH`） | `A-TEST plain` 或宿主 codec | 明文 16 B，byte[6]=`0x01`（N=1，需 32 B） | `READ_INCOMPLETE`；reason `LENGTH_MISMATCH`；不补零/不拼接 | 同上；30 s | A-TEST/宿主 | `TEST`+`HOST`；`UNREACH`（真实外部） |
| `SW-RD-F08` 尾块 | `A-TEST plain` 或宿主 codec | 明文 48 B：头 16 B（N=1）+ 设备块 16 B + 16 B 尾块 | `DATA_OK`；只消费 N=1 个设备；尾块不计设备 | 1 条读数、DB 1 行；30 s | A-TEST/宿主 | `TEST`+`HOST` |
| `SW-RD-F09` `READ_INVALID`（`CIPHERTEXT_NOT_ALIGNED`） | `宿主` 直接调用 `decryptAndParseEcbFrame` | 15 B 密文 | `READ_INVALID`；reason `CIPHERTEXT_NOT_ALIGNED` | 单测断言；<10 s | 宿主 L3；读回调入口见 F04（`READ_INCOMPLETE`） | `HOST`；`UNREACH` |
| `SW-RD-F10` `READ_INCOMPLETE`（MTU 不足，**仅 Android**） | `宿主` `GatewayReadGuard.mtuVerdict(23,1)`；真机需低 MTU 控外设 | 协商 MTU < `16*(1+N)+3` | `READ_INCOMPLETE`；reason `MTU_TOO_SMALL`；不发起读 | 单测 + 代码路径审查；真实低 MTU 路径 `NOT EXECUTED` | 宿主；真实需受控外设 | `HOST`；`UNREACH`（本轮） |
| `SW-RD-F11` 负温 | `A-TEST plain` 或宿主 codec | 绑定 ID；RH=`0x0258`(60.0)；T=`0xFFCE`(-5.0) | `-5.0 ℃` 显示/入库；仅缩放一次；符号保留 | UI/DB/log；30 s | A-TEST/宿主 | `TEST`+`HOST` |
| `SW-RD-F12` 合法零值 | `A-TEST plain` 或宿主 codec | 绑定 ID；T=`0x0000`、RH=`0x0000` | 作为有效读数（0.0/0.0）；不按占位跳过 | UI/DB/log；30 s | A-TEST/宿主 | `TEST`+`HOST` |
| `SW-RD-F13` 未知 ID | `A-TEST plain` 或宿主归因 | 合法设备块，ID 不在绑定 | 本地展示/入库/判定；不转发整批；不归因到其他 ID | DB/日志；30 s | A-TEST/宿主 | `TEST`+`HOST` |
| `SW-RD-F14` 重复 ID | `A-TEST plain` 或宿主 codec/归因（**精确判据见下**） | **手机已绑定 2 台不同 ID 设备**（X=`01020304` 与 Y 不出现，`MacIdBook` 顺序任选，记录实际）；注入 N=2，两个设备块均为 X：块1 T=`0x012C`(30.0)/RH=`0x0226`(55.0)，块2 T=`0x0136`(31.0)/RH=`0x0230`(56.0)，同接收秒；守护运行 | `DATA_OK`；`devCount=2`、`validCount=2`；**两次** `processTemperatureHumidityData`（两条 `id=X` 日志）；`temperature` 因主键 `(time,device_id)` + `INSERT OR REPLACE` 最终 **1 行**且值=块2（31.0/56.0）；`pending_uploads` 同键最多 1 行（若入队）；**转发 0 批**且 `Refuse(DUPLICATE_ID)`（不是 `COUNT_MISMATCH`）；不得把一块转发、合并成一条本地消费或错配到其他 ID；NORMAL 值下 `alarm_events` 新增 0 行 | `link_state`、两条消费日志、DB 行数/值、转发日志（含 `shouldPublishBle` 前置状态与绑定数量）；30 s | A-TEST/宿主；网关正常绑定下不会返回重复块 | `TEST`+`HOST`；`UNREACH`（真实外部） |
| `SW-RD-F15` 绑定容量 | 真实 UI 添加第 10 台；宿主 `capacityVerdict(10)` | 已绑定 9 台后输入第 10 个合法 8 位 HEX | 第 10 台被拒绝并提示 `MAX_DEVICES=9`；不静默截断；读取/A1 写入拒绝 | Toast/列表计数/prefs；单测 | 真实 UI + 宿主；真实读取门控需 10 台绑定（UI 不允许）⇒ 读取门控 `NOT EXECUTED` | `FINAL`（UI 部分）+`HOST` |
| `SW-RD-F16` `CONNECT_FAILED` | 真实 BLE | 网关断电或保存错误地址 | `CONNECT_FAILED`；退避/重试；不残留 `CONNECTING`；不伪造数据 | `link_state=`、日志；≤240 s | 真实 BLE | `FINAL` |
| `SW-RD-F17` `GATEWAY_UNSET` | 真实 UI 清除网关地址 | 清除后触发读取 | `GATEWAY_UNSET`；不连接；提示配置；不回退默认 | UI/prefs/log；30 s | 真实 UI | `FINAL` |
| `SW-RD-F18` 权限/蓝牙关闭 | 真实 API 29 | 拒绝权限或关闭蓝牙 | 可区分状态与提示；不自动重复弹窗；不扫描/连接 | UI/dumpsys/log；30 s | 真实 BLE | `FINAL` |
| `SW-RD-F19a` 读回调空密文（null） | `A-TEST cipher` 或宿主读取回调守卫 | `characteristic.value = null`（GATT_SUCCESS） | 读回调 `size=0`、`value == null` 成立 → `GatewayReadState.unaligned(0)` → `READ_INCOMPLETE`，reason `LENGTH_NOT_ALIGNED`；**不解密**、不产生读数/入库/上传/报警 | `link_state=` 原文、`valueSize=0`、无解密/读数日志；30 s | A-TEST/宿主；真实网关不返回 null | `TEST`+`HOST`；`UNREACH`（真实外部） |
| `SW-RD-F19b` 读回调空密文（非 null 0 B） | `A-TEST cipher` 或宿主读取回调守卫 | `characteristic.value = ByteArray(0)`（非 null，GATT_SUCCESS） | `size=0` 但 `value != null` 且 `0 % 16 == 0` → **不进入** `unaligned`，调用 `decryptAndParseEcbFrame`；其 `value.isEmpty()` 在 AES 前返回 `CIPHERTEXT_NOT_ALIGNED`，经 `GatewayReadState.rejected` → `READ_INVALID`；不解密、不产生读数/入库/上传/报警 | `link_state=READ_INVALID` 原文、rejected reason `CIPHERTEXT_NOT_ALIGNED`、无 AES/读数日志；30 s | A-TEST/宿主；真实网关不返回 0 B | `TEST`+`HOST`；`UNREACH`（真实外部） |

> **F14 的唯一判据依据（R9）**：`BleBatchForwarding.plan` **先查数量**（`readings.size != bound.size → COUNT_MISMATCH`），再查重复（`ids.toSet().size != ids.size → DUPLICATE_ID`）。因此必须绑定 **2 台**不同设备、注入 2 个均为 X 的块，才能唯一得到 `DUPLICATE_ID`；只绑 1 台会先得 `COUNT_MISMATCH`，不属于本项。`processBleSamples` 对每个有效块逐条调用 `processTemperatureHumidityData`（因此 2 次本地消费）；本地表 `temperature`/`pending_uploads` 主键含 `(time, device_id)` 且使用替换语义，因此同秒同 ID 最终各 1 行。执行时若实际与上述任一不符，记录期望/实际并判该子项 `F-DEF`，不接受“按当前实现记录”作为通过。若设备未设置有效 `mac_addr`（`shouldPublishBle=false`），转发拒绝观察记 `NOT EXECUTED`，但宿主 `BleBatchForwarding.plan` 断言（2 绑定 + 重复块 → `DUPLICATE_ID`）仍必须执行。
>
> API 31+ 的 `BLUETOOTH_SCAN`/`POST_NOTIFICATIONS` 分支在现有 API 29 真机不可覆盖，记 `NOT EXECUTED`，不以静态代码替代真机结论。**FINAL 的退出义务只包含 `FINAL` 行**；`TEST`/`HOST` 行按 §9.2.1 以“测试包/宿主分支结论 + 差异隔离”归属，不要求在 A-FINAL 上制造不可达外部输入，也不把其写成 A-FINAL 真机通过。

### 6.3 异常报警（含边界与自然判定）

> **A-TEST 使用约定（v1.5）**：凡写“读取级受控输入（A-TEST）”处，均指先 `ATEST_ENABLE`，再按 §4.3.2 发送 `TEST_FEED_READING`（`dev_id/t_x10/h_x10/time_sec/seq`）。同一设备注入的 `time_sec` 非递减；**同秒重放与递增均合法，仅递减被拒**；下降基准用 `now−360 s`、当前值用 `now`；每次注入记录 `seq` 与 logcat。A-TEST 结论只标 **`L2a`（App 读取级；AA-007 称 `L1`）**，不证明 BLE/433/传感器判定，也不写成 A-FINAL 真机通过。

| ID | 目标/来源 | 前置/刺激 | 判据 | 证据 | 分类 |
|---|---|---|---|---|---|
| `SW-ALM-01` | PG-1/M06：超限报警 | **首选读取级受控输入**（A-TEST `TEST_FEED_READING`）`36.0/55.0`；或 INJ-S `36.0/55.0`（>35.0 自然可报）；或 INJ-F/参数边界 + 真实缓存；默认参数；守护启动；距上次普通副作用 ≥900 s 或新进程 | 36.0 > 35 ⇒ `THRESHOLD/温湿度超限报警/WARNING`；`alarm_events` 新增 `threshold`；卡片“警告”+文案；`alarm_channel` 通知；App 震动/铃声（dumpsys + 操作员） | 读取注入/`TINJ/P`、日志、DB、UI、vibrator/audio/notification | 强制（读取级输入/INJ-S/参数边界可用时） |
| `SW-ALM-02` | PG-1/M06：下降报警 | **读取级受控输入**（A-TEST reading；先 `ATEST_ENABLE`，再注入 `BASE 34.9/60.0`、`time_sec=now−360`，随后注入 `CUR 32.0/55.0`、`time_sec=now`，各带 `seq`）或 **INJ-F**：两值按真实判定都不会上报，必须由受控输入送达；默认 `tempdrop=2/humdrop=0.1`；守护启动；距上次普通副作用 ≥900 s；时间窗与无污染基准按 §6.3.1 | 基准不超限；当前 32.0 在范围内，但 `34.9-32.0=2.9>2` 且 `60.0-55.0=5.0>0.1` ⇒ `DROP/温度湿度下降报警`；`alarm_events type=drop`；卡片/副作用 | 两条读取级/`TINJ/P/y`、日志、DB 两条读数、事件、UI/播放器 | 条件（读取级输入/INJ-F 可用；否则 NOT EXECUTED） |
| `SW-ALM-03` | PG-1/M06：紧急报警 | **首选读取级受控输入** `66.0/55.0`；或 INJ-S `66.0/55.0`；或 INJ-F；守护启动；默认开关 | >65.0 ⇒ `EMERGENCY/紧急报警，温度超过65度，谨防火灾/ALARM`；`alarm_events type=emergency`；卡片“紧急”；通知文案逐字；即使震动/响铃开关关闭也应震动+响铃（记录实际） | 同 `SW-ALM-01` + 文案逐字 | 条件（读取级输入/INJ-S/INJ-F 可用；否则 NOT EXECUTED） |
| `SW-ALM-04` | PG-1/M06：升温 >0.9 且无光分支（自然判定） | **INJ-S + INJ-L**：前一有效 `30.0/55.0` → 当前 `31.0/55.0`，`light=DARK`；守护启动 | 真实 `sensor_decide_report` 判为上报；`S` 的 `p=300`/`t=310`/`D` 可见、`q=1`、`r=1`；`P t=310`、`y` 已知；网关→App 出现 31.0；App 判定按参数（默认 31.0 在 `[29,35]` 为正常，不应报警） | 两个 `S`、`TINJ`、`P/y`、App 日志/DB/UI | 条件（INJ-S+INJ-L 可用；否则 NOT EXECUTED） |
| `SW-ALM-05` | PG-1/M06/M08：阈值与紧急边界 | 宿主纯逻辑 +（条件具备时）真机 | 35.0 不触发超温但可因升温分支上报；35.1 触发 `THRESHOLD`；升温 0.9 不报、1.0 报（x10 严格 >9）；65.0 不紧急、65.1 紧急；温湿任一未严格下降不构成 `DROP`；`delayalarm` 不改变 900 s 节流（P-08 记录） | 单测断言 + 真机记录（若执行） | 强制（宿主）；真机观察 |

> `SW-ALM-01/02/03` 的 App 行为可由读取级受控输入（`APP-CI`）或 INJ-S/INJ-F 驱动；无 INJ-S 时 `SW-ALM-01` 仍可用参数边界 + 真实缓存证明 `THRESHOLD`，`SW-ALM-02` 必须有两条不同时间的受控读数，`SW-ALM-04` 必须 INJ-S+INJ-L（传感器真实判定）。未取得时 `NOT EXECUTED`，不得写成通过。**INJ-F 到达手机不等于自然上报判定通过；读取级注入也不证明帧/BLE/传感器。**
>
> **普通报警副作用前置（v1.6，依据独立验证）**：`DROP`/`THRESHOLD` 的铃声/震动/通知仅在守护运行且 `zhendongalarm`/`xianglingalarm` 至少一项为 1 且 episode 判定 fire 时执行；开关全 0 时日志为 `FIRE fired=false suppressed=switches_off`，不产生副作用、不消耗 episode（同 key 再读取仍为 FIRE）。执行前记录两开关；要验证用户可见副作用时经设定页置 1（记录并恢复），或如实记录“开关 0/0 导致仅判定层证据”，**不得判为产品失败**。紧急（>65.0）不受开关/守护限制，每次读取都执行。

#### 6.3.1 `SW-ALM-02` 下降时间窗与无污染基准（必须按此编排）

1. 触发 `BASE` 前先读真实 BLE 记录 `C_old`，且 `BASE ≠ C_old`；
2. 触发 `BASE`；确认 App 已读入该行（日志/DB 时间 `r1`）；期间不得对同一 `devId` 触发其他值；
3. 距 `BASE` 的发送时刻 ≥5 min 且 ≤15 min 时触发 `CUR`（`CUR ≠ BASE`）；确认 App 在 `r2` 读入；
4. 判据要求 `r2 - r1 ∈ [5, 15] min`，且 `[r2-35min, r2-5min]` 内除 `BASE` 外没有同一 `devId` 的**不同值**样本（无污染基准）。**R8**：App 每 180 s 复读同一缓存会按 IC-002 §7 产生多条同值观测/候选基准；这些同值行**不构成污染**，但必须记录实际候选行的时间与值，并按 `AlarmEvaluator` “取窗口内最新合格样本”的规则解释最终所用基准；**不得以“本次未发送”推断“不存在历史行”**。
5. 若 `r2-r1` 不满足，或窗口内出现同一 `devId` 的不同值样本（真实污染）⇒ 本 trial 不成立，按 §5.2 换值重试（≤3 次），不得改判据迁就实际时间；同值复读不触发重试。

### 6.4 重复报警（D2 / episode）

| ID | 目标/来源 | 前置/刺激 | 判据 | 证据 | 分类 |
|---|---|---|---|---|---|
| `SW-REP-01` | PG-1/M06：同一未变化超限值反复报警 | **INJ-F hold** `THR 36.0/55.0`（或参数边界真实缓存）；默认参数；守护启动；**至少一项报警开关为 1**（0/0 时无副作用也不消耗 episode，只作判定层记录）；首次报警后**空白区域静音**保持守护；同一值每 180 s 读取 ≥20 min（≥6 周期、覆盖 ≥900 s） | **A（旧候选）**：首次普通报警后，在 `lastAlarmTime+900 s` 后的下一次读取再次出现震动/铃声/通知，记录第 2 次时间戳。**B（修复版）**：同一未变化值在一个 episode 内只产生一次普通副作用；≥900 s 且 ≥3 周期无第 2 次；值变化/条件清除后重新越限才允许新 episode；`alarm_events` 单独统计，不作唯一判据 | 每次 `TINJ/P/y`、App 日志、播放器/通知时间、`alarm_events`、静音时刻、UI、episode 日志 | 强制（B 判据；INJ-F 或真实参数边界可用） |
| `SW-REP-02` | PG-1/M06：同一未变化紧急值重复 | **INJ-S/INJ-F** `EMG 66.0/55.0` 持续 ≥20 min；随后 `67.0/55.0` 一次；空白静音 | **A**：同一 66.0 每次读取都触发紧急（不节流）。**B/范围**：是否要求同一紧急值只报警一次属产品安全/范围决定；未确认前记录实际，不作为普通 `SW-REP-01` 的阻塞条件 | 同 `SW-REP-01` + 67.0 对照 + 用户决定 | 观察/范围决定 |
| `SW-REP-03` | PG-1/M06：进程重启后同值再报警 | 已产生一次普通报警；`am force-stop` 后重启 App/服务，守护保持；同一值下一次读取（INJ-F hold 或真实缓存） | **A**：内存状态清零可能再次报警。**B**：修复版若持久化 episode，同值不重复；记录重启时刻、首次读取、是否报警 | `force-stop`/启动日志、App 日志、`alarm_events`、播放器/通知 | 观察（非阻塞） |

> `SW-REP-01` 的静音必须用空白区域点击（保持守护）；用「停止」按钮会关闭守护，无法观察同值重复，这是 `SW-STP-01` 与 `SW-REP-01` 的区分实验。若空白点击不能静音（即 `SW-STP-02` 失败），记录实际并改用「停止」+重启守护作为受限变体，明确其改变守护状态，不得当作原连续守护场景通过。

### 6.5 停止与取消

| ID | 目标/来源 | 前置/刺激 | 判据 | 证据 | 分类 |
|---|---|---|---|---|---|
| `SW-STP-01` | PG-1/M06/D1：点「停止」后铃声+震动停止 | 普通报警正在响/震动；App 在首页；同一相位构建固定 | 用 `uiautomator` 定位 `startGuardButton`（文字「停止」）点击，记 t0；**≤2 s**：`dumpsys vibrator` 无当前震动、`dumpsys audio` 无 App 活跃播放器、操作员确认静音；按钮变「启动」、`measure_state="starting"`；此后同值 ≥900 s 且 ≥3 周期不再响/震/通知；卡片点击/底部导航无回归 | 点击前后 UI/截图、vibrator/audio、日志、后续窗口 | 强制（D1） |
| `SW-STP-02` | PG-1/M06/D3：空白区域取消 | 普通报警进行中；守护保持 | 首页卡片下方/标题栏/内容顶部窄条/列表空白点击，t0；≤2 s 停止铃声/震动；守护状态不变；卡片仍可点击进入详情；底部导航不受影响；无 ANR/崩溃 | 同 `SW-STP-01`；分区域记录 | 强制（D3/回归） |
| `SW-STP-03` | PG-1/M06：紧急报警中的停止 | `EMG` 报警进行中 | 点「停止」后 ≤2 s 铃声/震动停止（“取消后停止”适用于紧急）；随后因紧急代码在守护门控前，下一次读取可能再次报警；记录时刻与是否再次报警；是否要求停止守护后连紧急也静默属产品安全决定 | 点击前后 UI/播放器/通知、后续读取日志 | 观察/范围决定 |

### 6.6 守护

> **A-TEST 使用约定（v1.6）**：`SW-GRD-01-B`/`SW-GRD-02` 的 `x`、`y` 均按 §4.3.2 先 `ATEST_ENABLE` 再 `TEST_FEED_READING` 注入；`y≠x` 必须真的被 App 读入（日志/DB/卡片），同一设备 `time_sec` 非递减（同秒重放合法）；`SW-GRD-02` 重放同一 `y` 时保持同值，不得换值或改参数。**普通副作用需至少一项报警开关为 1**；若为 0/0，`FIRE` 仍可被日志/`alarm_events`/卡片观察，但无铃声/震动、也不消耗 episode（独立验证已实测 `FIRE fired=false suppressed=switches_off`），此时只能给判定层结论；要证明用户可见报警须先记录并置开关为 1、测试后恢复。A-TEST 结论只标 **`L2a`（App 读取级；AA-007 称 `L1`）**，不得写成传感器/433/BLE/真实链路通过。**v1.6 已有证据**：`7d2943e`/`8f94aa71…49bf` 已完成 `x→停止→y≠x→floor→启动→消费 y`（开关 0/0 下判定层）；当次执行补足开关为 1 的副作用证据。

| ID | 目标/来源 | 前置/刺激 | 判据 | 证据 | 分类 |
|---|---|---|---|---|---|
| `SW-GRD-01` | PG-1/M05/M06：停止守护后普通报警副作用关闭（R7 拆分为 A/B） | **前置**：守护运行；已用受控输入产生普通超限 `x`（如 36.0/55.0）并记录最后一次普通副作用时刻 `t_x`；点「停止」后按钮「启动」、`measure_state="starting"`；观测就绪 | **01-A（同缓存/参数，仅局部结论）**：保持当前缓存 `x`（或不改值只调参数使 `x` 越限），观察 ≥2 周期（约 6.5 min）：无铃声/震动/`alarm_channel` 通知；App 仍可读 BLE/更新卡片/写 `alarm_events`（记录，不判失败）。**只证明“守护关闭对当前值的副作用抑制”**。<br>**01-B（新读数，强制）**：关闭守护下用受控输入（A-TEST reading 或 INJ-S/INJ-F）触发 `y≠x`（如 37.0/56.0）并确认 App 已读入（日志/DB/卡片）；观察 ≥1 周期 + 30 s：**无**铃声/震动/通知；记录 `y` 读取时刻、值、卡片、`alarm_events` 实际写入（允许按设计记录）；若 `y` 未被读入则本 trial 不成立，换值重试（≤3 次） | 点击前后 UI/播放器、`x`/`y` 触发记录、App 日志/DB/卡片、通知/播放器；guard 状态 | 强制（需受控输入；01-B 为本项核心） |
| `SW-GRD-02` | PG-1/M05/M06/A-2：重启守护后**新读数**仍报警（R7） | **前置**：完成 `SW-GRD-01-B`，`y≠x` 已在守护关闭期间读入且无普通副作用；距 `t_x` ≥900 s（floor）；守护仍关闭 | 点「启动」，确认按钮「停止」/`measure_state="stopping"`；等待下一次读取（缓存复读 `y` 自然发生）或对同一 `y` 重放受控输入（**同值，不换值**）；1 个周期 + 30 s 内：`y` 触发新的普通超限报警（铃声/震动/`alarm_channel` 通知、`alarm_events` 新增 `threshold`、卡片“警告”）；记录与 `t_x` 的时间差。若仅把参数改回或用与 `x` 相同的缓存复读，**不得**计为本项通过；参数变化只支持 `SW-GRD-01-A` 的局部结论。无受控输入时本项 `NOT_EXECUTED`，不得用参数路径补足 | 同 `SW-ALM-01` + `y` 在关闭期间的读取记录 + 上次报警时刻 + 守护状态 + 启动点击时刻 | 强制（需受控输入；对应 A-2 关闭期间接收新值/开启后保留副作用资格） |
| `SW-GRD-03` | PG-1/M05/M06：停止守护 + 紧急 >65 | 守护停止；INJ-S/INJ-F `66.0/55.0` 或真实越限 | 当前文档行为：紧急仍震动/铃声/通知；记录实际；若用户要求“停止守护后不再报警”按字面包含紧急，则属安全规则变更，需当前用户明确决定后才作为强制判据；未确认前不阻塞 `SW-GRD-01` | 同 `SW-ALM-03` + 守护状态 + 决定记录 | 观察/范围决定 |

### 6.7 账号、设备、参数

| ID | 目标/来源 | 前置/刺激 | 判据 | 证据 | 分类 |
|---|---|---|---|---|---|
| `SW-MOB-ACC-01` | PG-1/M01：注册/登录/退出/注销/限制 | 真实服务 + 隔离手机号/短信；或仅本地页面 | 登录/注册互斥勾选与字段禁用；手机号 `^1[3-9]\d{9}$`；验证码 6 位数字；密码 6–16 位允许字符；两次一致；发送成功才 60 s 倒计时；注册成功写 `registerphone` 并回“我的”；登录成功写 `registerphone`；已登录拒绝重复登录；`LOGIN_CNT` 登录先自增、>30 拦截；退出清空 `registerphone`、退出不计数；忘记密码提示原文；联系邮箱；连续点击注销 >3 次后才触发；隐私/服务条款可打开；失败清空 `registerphone`（按当前实现） | UI/日志/prefs（脱敏）、服务响应（若可用） | 强制（本地校验）；真实注册/登录为条件 |
| `SW-MOB-DEV-01` | PG-1/M02：设备增删/ID/名称/容量 | 我的页；传感器列表 | 8 位 HEX（大小写归一为大写）；名称纯中文 ≤3 或英数 1–8；中英混合/符号/空/重复拒绝；成功提示；9 台可加，第 10 台拒绝并提示容量；列表按 name→id；单项/批量删除；删除清理 `dev_<id>_*` 参数；重启后保留；当前 Android `HomeViewModel.removeDevice` 未接线导致卡片保留到重启——记录为已知差异，不作为本轮新增强制修复 | UI、prefs、列表、日志 | 强制（M02）；卡片即时移除为观察 |
| `SW-MOB-PRM-01` | PG-1/M07：全局/每设备参数 | 设定页；全局与某设备 | 首装（`MainActivity` 首次运行写入）默认 `tempdrop=2/humdrop=0.1/tempmax=35/tempmin=29/hummax=75/hummin=40/guardtime=8/delayalarm=10` 与四开关=1；`loadDeviceParams` 无键时回退 `2/1/35/29/75/40/8/8`，两者分别记录；读取优先级 `dev_<id>_<param>` → 全局 → 代码默认；输入 0..100、最多两位小数；非法提示原文；保存全局/设备提示区分；默认按钮只重置输入框为 `1/4/35/29/70/40/8/5` 不写存储；重启保留；删除设备清理参数；`guardtime` 影响下一次守护；`delayalarm` 保存但不改变固定 900 s 节流（P-08 记录） | UI、prefs、日志 | 强制（M07） |
| `SW-MOB-GW-01` | PG-1/M02：网关发现/保存/清除/重连 | 我的→网关与上传设置；网关在线/离线 | 有界扫描 ≤10 s、FFE0 优先、可扩大搜索；授权后自动续扫；拒绝/蓝牙关/定位关分别提示；候选名称/MAC/RSSI；保存格式校验 6 组 HEX；保存触发立即读取；清除后不回退默认；重连/未配置有明确状态；不自动连接；读取回调后按当前绑定写 `0xA1` 单包（≤9；>9 拒绝；写失败/超时记录，不伪造成功）；上传状态/待发条数/最近结果/重试上传可见 | UI/日志/prefs | 强制（M02，网关可用时） |

### 6.8 详情、报告、通知、权限、生命周期

| ID | 目标/来源 | 前置/刺激 | 判据 | 证据 | 分类 |
|---|---|---|---|---|---|
| `SW-MOB-DTL-01` | PG-1/M04：详情/历史/报警记录 | 已选设备；有/无读数；有/无事件 | 标题设备名；未收到显示 `最新读数：--`；>35.0 ℃ 红色 + `· 高温`，=35.0 不强调；规则原文；双轴图（左 -30..70 ℃ 红、右 0..100 %RH 青绿、X 轴 HH:mm、35.0 虚线参考）；时间范围 ≤24 h，超限提示且不查询；报警列表近 24 h、空态文案；不显示光照/原因 | UI/截图、DB、日志 | 强制（M04） |
| `SW-MOB-RPT-01` | PG-1/M08：早起报告/再生成 | 我的→查看今日报告；有/无设备/样本 | 无设备/无样本提示；缓存报告/生成时间；「重新生成」进度/禁用/恢复；快速连点串行；成功刷新；通知权限拒绝仍可查看；WorkManager 漂移记录；无空报告伪造 | UI/日志/WorkManager/DB | 强制（条件：有数据时成功路径） |
| `SW-MOB-NTF-01` | PG-1/M06/M08：通知 | 通知权限授予/拒绝；报警/报告 | `alarm_channel` 重要性/锁屏可见；标题 `[设备名] 报警`、正文/大文本含设备；同设备重复更新同 id；点击打开首页；权限拒绝有可见降级；不存在“静默 return 无日志”（A-3 交付项；**A-3 已交付并独立验证**，当次构建缺 A-3 时记实现交付缺项，不判通知功能失败） | `dumpsys notification`、渠道、日志、UI | 强制（M06）；拒绝路径条件 |
| `SW-MOB-PERM-01` | PG-1：权限/蓝牙/定位 | 首次启动；拒绝/关闭 | 隐私同意/不同意退出；通知/蓝牙/定位权限；蓝牙关闭/定位关闭/权限拒绝分别提示；授权后扫描自动续跑；不反复弹窗；API 29 路径可执行；API 31+ 分支 `NOT EXECUTED` | UI/日志/dumpsys | 强制（API29 路径）；API31+ 观察 |
| `SW-MOB-RSTR-01` | PG-1/M05：重启/升级/后台 | 守护中；force-stop/冷启动；`install -r`；后台 | 守护状态/按钮/`measure_state` 恢复；倒计时按当前实现记录（P-09 若仍存在则记录，不作为本轮新增强制）；`install -r` 保留数据；卸载清数据提示；后台服务继续读取；无 FATAL/ANR | UI/prefs/日志/安装记录 | 强制（核心）；P-09 观察 |
| `SW-MOB-DIAG-01` | PG-1/M06：D4/D6 诊断（A-3 已批准交付） | **S（静态/宿主）**：修复版源码/构建；**D（真机）**：稳定窗口（`EXT-09`）、不执行保存动作、真实报警 | **S**：四条开关写入路径均有 caller/scope/key/old→new/时间，通知禁用/渠道缺失/权限未授予/异常均有审计，BLE 汇总每周期一行且调用点不改变控制流；**D**：`PrefsAudit`/`NotificationAudit`（总开关/渠道/权限/activeNotifications/异常）/`BleCycleSummary` 原文；无凭据/完整手机号；业务行为不变；D4/D6 结论可为“未定” | 静态核查输出、构建日志、logcat 原文、prefs 前后、`dumpsys notification` | 强制（S 随 `SW-HOST-01`；D 需 A-3 已交付 + `EXT-09`）；诊断未定不判功能失败 |
| `SW-MOB-UPL-01` | PG-1/M09：上传/待发箱 | 守护中/关闭；已注册/未注册；授权测试身份；**状态分类入口**：§4.3 `TEST_UPLOAD_BASE_URL` 隔离桩（授权时，返回 200/401/403/400/408/429/500/连接重置/超时）或宿主单测；真实服务只验证实际可用的路径 | 门控：守护中且 `registerphone` 非空才入队/上传；`(dev_id,time)` 幂等；2xx 删除；401/403 全局暂停保留；其他 4xx 保留暂停；408/429/5xx/网络退避 60→1800、20 次；达限保留不再自动；手动重试恢复；状态 UI；2xx 仅受理不声称持久化；失败不影响入库/报警/显示 | prefs、DB、日志、桩/HTTP 响应（脱敏） | 强制（授权/条件）；否则 NOT EXECUTED |
| `SW-MOB-MQTT-01` | PG-1/M09：MQTT/TLS/归因 | 已确认 `mac_addr`、MQTT 凭据/测试身份；broker 可达 | `mac_addr` 非空且不以 `1010` 开头时发布 BLE 批次、不订阅；`1010` 开头时订阅、不启动 BLE 轮询；topic/载荷 `epoch:temps:humis` 逐字；数量/ID/顺序/重复不符拒绝；同 epoch 去重；TLS 1.2/CA 无 SAN/链错误；CONNACK 结果分开记录；不关证书校验、不加 Authorization/token；日志无凭据 | 日志、网络/服务端只读日志、CONNACK | 强制（凭据/条件）；否则 NOT EXECUTED |

- `SW-MOB-DIAG-01` 分两段独立判定：`SW-MOB-DIAG-01-S`（静态/宿主，属 A-3 实现交付完整性，随 `SW-HOST-01`）与 `SW-MOB-DIAG-01-D`（真机稳定窗口）。**v1.6**：A-3 已交付并独立验证（`34868dc`），D4/D6 根因“未定”。**当次构建缺 A-3** ⇒ `F-IMPL` 记录交付缺项；**有 A-3 但稳定窗口未就绪** ⇒ `P-EXT`（`EXT-09`）请求后等待 `READY`/`SKIP`/`REASSESS`；**有诊断证据但根因未定** ⇒ 如实记录“未定”，不判 D4/D6 为业务缺陷。标准 Android 对照设备为可选补充，不作为退出条件。

### 6.9 回归与完整复测

| ID | 目标/来源 | 前置/方法 | 判据 | 证据 | 分类 |
|---|---|---|---|---|---|
| `SW-REG-01` | PG-1：UI/功能回归 | 修复版安装后冷启动；首页/设定/我的/报告/详情/传感器列表/网关对话框；守护启停；通知渠道；AA-006 N-1/N-2/N-3 | 页面可达、导航正确、空态/文案/默认值正确；无 FATAL/ANR；不把平台/云失败误判为报警失败 | UI/截图/logcat | 强制 |
| `SW-REG-02` | PG-1：有界稳定性 | INJ-F `NORM`/`THR` 或真实缓存；≥6 周期（约 18 min） | 无崩溃/ANR；每周期有读取终态；无未解释重启/断连；失败率只记录，不扩成通过 | logcat、周期汇总 | 观察（非阻塞） |
| `SW-REG-03` | PG-1：宿主机纯逻辑回归 | 修复版源码；Gradle 可用 | 0 失败/0 错误；新增测试与产品源码分离；不能替代真机 | 单测日志 | 强制（构建级） |
| `SW-RET-01` | PG-1/M10：修复版完整复测 | 当次 A-FINAL + 同一固件测试构建/受控输入；按 `SW-VER-01/02/03`→`SW-BLD-01`→`SW-DSP-02`→`SW-NF-01`→`SW-MOB-RD-01` 核心终态→`SW-ALM-01/02/03/04`→`SW-REP-01`→`SW-STP-01`→`SW-GRD-01/02`→`SW-REG-01` 顺序；普通副作用用例前确认至少一项报警开关为 1；若用过 A-TEST，逐条标注并说明 A-FINAL 复测/保持未执行 | 每个强制子用例按自身判据通过；版本/构建身份会话开始/结束一致；无 FATAL/ANR；`SW-REP-01` 修复判据至少复跑一次；A-TEST 结论已按 §9 处理 | 全套证据 | 强制 |

---

## 7. iOS 用例矩阵

> iOS 用例以 **IA-002 rev 2.0**（取代 IA-001）为行为基线。**当前事实（v1.6）**：`ios/` 原生工程（Xcode 工程 + `AiShouHuCore` 包 + 脚手架 UI）**已存在**（IIMPL-001，树 `dd669bb`）；IOS-SCAFFOLD-D01 修复已写入源码但**未在 Mac 重建**；IA-002 已给出 `ios_tasks.yaml` 9 项实现任务，但功能增量、I-FINAL/I-TEST 与 `IOS-H-READING` **均未交付**。I-FINAL 未交付属 `F-IMPL`，Mac 认证/iPhone 签名属 `P-EXT`（§9.5）；在构建/安装/观测建立前相关用例为 `NOT_EXECUTED`/阻塞，不得用 Android 结果替代。按 §4.4：读取级 `IOS-H-READING`（`APP-CI-IOS`，读取级证明层 `L2a`）是 DROP/EMERGENCY/`IOS-GRD-02` 的必要条件；帧级 `IOS-H-FRAME`（`APP-FRAME`，`L2b`）与上传桩为可选补充。宿主 `swift test` 只覆盖核心包逻辑，不替代真机。平台差异按 IA-002 `platform_adaptations` 记录。

### 7.1 身份、构建、安装与宿主测试

| ID | 目标/来源 | 前置/方法 | 判据 | 证据 | 分类 |
|---|---|---|---|---|---|
| `IOS-VER-01` | PG-2/M10：iOS 安装身份 | Mac 认证、构建/安装完成 | `xcrun devicectl list devices` 显示目标 iPhone；安装后 Bundle ID/版本/构建号与构建产物一致；`codesign -dv --verify`；记录 UDID/型号/OS/安装时刻；实际 Bundle ID 与描述文件匹配 | devicectl、codesign、设备信息、安装日志 | 强制 |
| `IOS-BLD-01` | PG-2/M10：交付包（I-FINAL）构建/签名与夹具排除 | 源码同步到 Mac；Xcode/签名条件 | `xcodebuild` 真机目标成功（非模拟器）；记录 scheme/configuration/SDK/退出码/日志；Xcode/SDK 版本；Team/证书/描述文件/Bundle ID/版本/构建号；签名错误 0；依赖 `Package.resolved` 固定；最低 OS 冲突记录并提交决定；I-FINAL 的 Release/Archive 不含 `IOS-H-READING`/`IOS-H-FRAME`/`IOS-UPLOAD-BASE-URL`（`IOS_TEST_FIXTURE` 编译条件排除 + `strings`/符号扫描）；若实现选择交付含默认关闭夹具的包，须先记录范围决定 | 构建日志、codesign、xcconfig、Package.resolved、符号扫描 | 强制 |
| `IOS-BLD-02` | PG-2：I-TEST 隔离身份 | 使用 iOS 注入时 | I-TEST 为 Debug + `IOS_TEST_FIXTURE`；同 Bundle ID、`MARKETING_VERSION` 含 `-itest`、独立递增构建号；记录 configuration/编译条件、Bundle/版本/构建号、安装 UDID；仅用于注入用例；结论逐条标注 “I-TEST only”；不得作为交付验收；测试后重装 I-FINAL 并回读身份 | 构建日志、devicectl、安装记录 | 强制（使用 I-TEST 时） |
| `IOS-HOST-01` | PG-2：核心包宿主机测试 | Mac 上 `swift test`（AiShouHuCore；当前为脚手架 Core 包，11-29 历史基线 21/21，需当次复核） | 编解码/读取守卫/判定/episode/归因/参数/倒计时/上传策略/报告等全部通过；不依赖模拟器；不能替代真机；功能增量未交付时对应测试仍 `NOT_EXECUTED` | swift test 日志 | 强制（构建级） |

### 7.2 账号、设备、网关

| ID | 目标/来源 | 前置/刺激 | 判据 | 证据 | 分类 |
|---|---|---|---|---|---|
| `IOS-ACC-01` | PG-2/M01：账号 | iOS 构建；真实服务 + 隔离账号（或本地页面） | 与当前 Android 行为对等：登录/注册互斥、字段禁用、手机号/验证码/密码校验、60 s 倒计时、`registerphone`、重复登录拒绝、`LOGIN_CNT` >30、退出清空、忘记密码提示、注销 >3 次、隐私同意/不同意退出、联系邮箱；失败清空 `registerphone`；不泄露固定注销口令 | UI/录屏/日志/服务响应（脱敏） | 强制（本地校验）；真实账号条件 |
| `IOS-DEV-01` | PG-2/M02：设备管理 | iOS 构建 | 8 位 HEX 大写；名称规则；重复/混合/符号/空拒绝；≤9，第 10 台拒绝；name→id 排序；单项/批量删除；删除清理 `dev_<id>_*` 与卡片；重启保留；与 Android 的“卡片保留到重启”差异记录 | UI/UserDefaults 副本/日志 | 强制 |
| `IOS-GW-01` | PG-2/M02：网关发现/保存/清除 | iOS 构建；网关在线/离线 | FFE0 有界扫描 ≤10 s、可扩大搜索；候选名称/RSSI/标识后 4 位；保存 `CBPeripheral.identifier`（不按 MAC 连接）；清除不回退默认；蓝牙关/权限拒/无候选分别提示；保存后立即读取；不自动连接 | UI/日志/UserDefaults | 强制（网关可用时） |

### 7.3 接收、显示、正常不误报

| ID | 目标/来源 | 前置/刺激 | 判据 | 证据 | 分类 |
|---|---|---|---|---|---|
| `IOS-RD-01` | PG-2/M03：接收/终态/非法帧 | iOS 构建；真实网关 + I-TEST 帧/读取注入（见 §7.3.1） | 逐项见 §7.3.1；终态映射按 IA-002（iOS 读回调空密文 0 B → `READ_INVALID`；读回调非对齐/长度不足 → `READ_INCOMPLETE`；短头/解密失败/直接调用解密器非对齐 → `READ_INVALID`；N=0 → `GATEWAY_NO_DEVICE`；全占位 → `GATEWAY_NO_DATA`）；**Android 空密文按数据表示另分 `F19a`/`F19b`（§6.2.1），不套用本行单一结论**；iOS 不 requestMtu，按实际 `characteristic.value` 长度判定；0xA1 单包写 FFE3 用 `maximumWriteValueLength` 检查 | iOS 日志/UI/DB/原始帧 | 强制核心终态；缺 I-TEST 帧接口时对应子项 NOT EXECUTED |
| `IOS-DSP-01` | PG-2/M03/M04：显示 | 真实缓存或 INJ-F `NORM` | 卡片名称/四态（未收到/正常/警告/紧急，无“离线”）、最新温度一位小数/湿度整数、sparkline 最多 30 点、最近读取相对时间 + “按条件上报”提示、报警文案；详情最新读数 `--`/`>35.0` 红色 + “· 高温”/`=35.0` 不强调；规则原文；不显示光照/原因 | 截图/录屏/日志/DB | 强制 |
| `IOS-NF-01` | PG-2/M06：正常不误报（App 侧） | **INJ-F** `NORM 30.0/55.0` 或真实缓存 + 参数边界；干净基线；守护启动 | 判定 `NONE`；无通知/声音/震动；`alarm_events` 无新行；卡片“正常”；前台正常值不误报。**不证明自然资格** | 日志/UI/DB/通知 | 条件（INJ-F/参数边界） |
| `IOS-NF-02` | PG-2/M06：真实环境读数 | 真实缓存/读数；默认参数 | 记录 T/H 与判定；低于默认下界而报警归为环境/参数不匹配，不判误报 | 日志/UI/DB | 观察 |

#### 7.3.1 `IOS-RD-01` 子矩阵（与 `SW-RD-F01..F14`、`F19a/F19b` 同构）

- 入口：`真实 BLE` = I-FINAL 连真实网关；`I-TEST cipher/plain` = §4.3.3 `IOS-H-FRAME`；`宿主` = Mac `swift test`/XCTest（测试员自建，使用 AiShouHuCore 纯逻辑/公开入口）。**结构化 `IOS-H-READING` 只用于读取级，不得冒充帧级/解密测试。**
- IA-002 承诺结构化 `IOS-H-READING`（`devId/temperatureC/humidityPct/timeSeconds/source`）为必需；`IOS-H-FRAME` 尚未实现、为可选。帧级注入是否提供只影响“真机帧集成”证据（按 §4.4 `APP-FRAME` 为可选补充）；F02–F14/F19 的纯逻辑分支由宿主测试覆盖；F05/F09/F10 始终由宿主测试覆盖。**不得用 Android 宿主断言替代 iOS 结论。**
- 终态映射按 IA-002 `state_order` 与 §6.2.1 的判定顺序执行：**iOS 读回调空密文（0 B）→ `READ_INVALID`；读回调非对齐 → `READ_INCOMPLETE`；直接调用解密器非对齐 / 解密失败 / 短头 → `READ_INVALID`；长度不足 → `READ_INCOMPLETE`；N=0 → `GATEWAY_NO_DEVICE`；全占位 → `GATEWAY_NO_DATA`**；实现若不同，记录差异并按与 Android 对等性判断，不得静默接受歧义。**注意（R14）**：Android 读回调空密文按数据表示分为 `null`（`READ_INCOMPLETE`）与非 null `ByteArray(0)`（`READ_INVALID`），iOS 的单一 0 B 结论**不得**套到 Android，Android 的两种表示也不得合并（§6.2.1 F19a/F19b）。
- **iOS MTU 规则（R9）**：IA-002 明确 iOS 不 requestMtu、不预判读 MTU，只按实际 `characteristic.value` 长度判定；**iOS 不存在 `MTU_TOO_SMALL` 终态**，长度不足只记 `READ_INCOMPLETE` 并给出实际返回字节数与 reason。`MTU_TOO_SMALL` 只保留在 Android `SW-RD-F10`。
- **reason 字段边界**：IA-002 只承诺终态码（`READ_INCOMPLETE`/`READ_INVALID` 等）；reason 字符串（`LENGTH_MISMATCH`/`FRAME_TOO_SHORT`/`CIPHERTEXT_NOT_ALIGNED`/`DECRYPT_FAILED`）若实现暴露则按上述取值，未暴露时以终态 + 实际描述为准，不得因此改变终态，也不得凭 reason 缺失判通过。
- 退出地位沿用 §6.2.1 的代码：`FINAL`/`TEST`/`HOST`/`UNREACH`。

| 子项 | iOS 入口 | 输入/构造 | 唯一期望终态 | 退出地位 |
|---|---|---|---|---|
| `IOS-RD-F01` | 真实 BLE | 真实 FFE2 密文，N≥1 | `DATA_OK`；读数入库/显示 | `FINAL` |
| `IOS-RD-F02` | I-TEST plain 或宿主 | 明文 16 B，N=0 | `GATEWAY_NO_DEVICE` | `TEST`+`HOST` |
| `IOS-RD-F03` | I-TEST plain 或宿主 | 明文 N=1 + 全零设备块 | `GATEWAY_NO_DATA`；跳过占位 | `TEST`+`HOST` |
| `IOS-RD-F04` | I-TEST cipher 或宿主读取回调 | 17/20 B 非对齐 | `READ_INCOMPLETE`（读回调非对齐） | `TEST`+`HOST`；`UNREACH`（真实路径） |
| `IOS-RD-F05` | 宿主 | 直接调用解密器 + 非法长度 key | `READ_INVALID`（`DECRYPT_FAILED`） | `HOST`；`UNREACH` |
| `IOS-RD-F06` | I-TEST plain 或宿主 | 明文 8 B | `READ_INVALID`（`FRAME_TOO_SHORT`） | `TEST`+`HOST`；`UNREACH`（真实外部） |
| `IOS-RD-F07` | I-TEST plain 或宿主 | 明文 16 B、N=1（需 32 B） | `READ_INCOMPLETE`（`LENGTH_MISMATCH`） | `TEST`+`HOST`；`UNREACH`（真实外部） |
| `IOS-RD-F08` | I-TEST plain 或宿主 | 明文 48 B、N=1 + 尾块 | `DATA_OK`；按 N 消费 | `TEST`+`HOST` |
| `IOS-RD-F09` | 宿主 | 15 B 密文直接调用解密器 | `READ_INVALID`（`CIPHERTEXT_NOT_ALIGNED`） | `HOST`；`UNREACH` |
| `IOS-RD-F10` | 宿主 / I-TEST 读取回调 | **N=2，期望 `16*(1+2)=48 B`；实际返回 32 B（16 对齐但不足）**；不预判 MTU | `READ_INCOMPLETE`（长度不足）；reason 若实现暴露则必须为 `LENGTH_MISMATCH`，**不得为 `MTU_TOO_SMALL` 或 `READ_INVALID`**；不拼接/不补零 | `HOST`；`UNREACH`（真实低 MTU 不作要求） |
| `IOS-RD-F11` | I-TEST plain 或宿主 | T=`0xFFCE`、RH=`0x0258` | `-5.0 ℃`；仅缩放一次；符号保留 | `TEST`+`HOST` |
| `IOS-RD-F12` | I-TEST plain 或宿主 | 绑定 ID、T=0、RH=0 | 有效 `0.0/0.0`；非占位 | `TEST`+`HOST` |
| `IOS-RD-F13` | I-TEST plain 或宿主归因 | 未绑定 ID | 本地展示/入库/判定；不整批转发 | `TEST`+`HOST` |
| `IOS-RD-F14` | I-TEST plain 或宿主 codec/归因 | **手机已绑定 2 台不同 ID 设备**（X=`01020304` 与 Y 不出现）；注入 N=2，两块均为 X：块1 T=`0x012C`(30.0)/RH=`0x0226`(55.0)，块2 T=`0x0136`(31.0)/RH=`0x0230`(56.0)，同接收秒；守护运行 | `DATA_OK`；`devCount=2`、valid 2；**两次** `ReadingPipeline.process`；`temperature` 主键 `(time,device_id)` + `INSERT OR REPLACE` 最终 **1 行**且值=块2（31.0/56.0）；`pending_uploads` 同键最多 1 行；**转发 0 批**且拒绝原因为重复 ID（不是数量不符；IA-002 要求 ID 无重复）；不错配到其他设备；NORMAL 值下 `alarm_events` 新增 0 行 | `TEST`+`HOST`；`UNREACH`（真实外部） |
| `IOS-RD-F15` | 真实 UI + 宿主 | 第 10 台绑定；`max_devices=9` | 第 10 台拒绝并提示；不截断 | `FINAL`（UI）+`HOST` |
| `IOS-RD-F16` | 真实 BLE | 网关断电/错误 identifier | `CONNECT_FAILED`；不残留 `CONNECTING` | `FINAL` |
| `IOS-RD-F17` | 真实 UI | 清除网关身份 | `GATEWAY_UNSET`；不回退默认 | `FINAL` |
| `IOS-RD-F18` | 真实 iPhone | 蓝牙关/权限拒 | 可区分状态；不重复弹窗 | `FINAL` |
| `IOS-RD-F19` | I-TEST cipher 或宿主读取回调 | `characteristic.value` 为空（0 B） | `READ_INVALID`（读回调空密文，IA-002 `state_order`）；不解密、不产生读数/入库/上传/报警 | `TEST`+`HOST`；`UNREACH`（真实网关不返回空值） |

> `IOS-RD-F14` 的 2 次本地消费来自 IC-002 §7“每次有效读取形成一次观测”与 IA-002 `reading_pipeline_order`（逐块处理）；转发拒绝来自 `ID 均已知且无重复`。**必须绑定 2 台不同设备再注入 2 个同 ID 块**，否则数量检查会先失败、无法证明重复 ID 归因。若实现选择在归因前拒绝重复块，必须给出 IA-002 的明确依据并在 I-TEST 记录实际消费次数；**不得以“记录过/按实现”作为通过**。若存储层合并为 1 行，值必须为后块；其他行为判 `F-DEF` 或记录设计差异并按对等性评审。

### 7.4 报警、重复、取消、守护

| ID | 目标/来源 | 前置/刺激 | 判据 | 证据 | 分类 |
|---|---|---|---|---|---|
| `IOS-ALM-01` | PG-2/M06：超限 | **首选读取级受控输入**（I-TEST `IOS-H-READING`）`36.0/55.0`；或 INJ-S/INJ-F/参数边界；守护启动；≥900 s 或新进程；普通副作用需 `zhendongalarm`/`xianglingalarm` 至少一项为 1（0/0 时按产品语义只记录判定/事件/卡片，不判失败） | `THRESHOLD/温湿度超限报警/WARNING`；`alarm_events threshold`；卡片警告；通知 `[设备名] 报警`/正文；前台声音+震动；每次判定顺序与 Android 对等 | 注入/`TINJ`、日志/UI/DB/通知/录屏 | 强制（读取级输入/INJ-S/参数边界可用时） |
| `IOS-ALM-02` | PG-2/M06：下降 | **读取级受控输入**（I-TEST）或 **INJ-F**：`34.9/60.0` → `32.0/55.0`（二者按真实判定都不会上报）；默认阈值；守护启动；按 §6.3.1 的时间窗与无污染基准 | 5/10/15 窗口取 `[now-W-1800, now-W]` 最新基准；温降 AND 湿降严格超阈值；`DROP`；事件/卡片/副作用 | 两条读取级/`TINJ/P/y` + iOS 日志/DB/UI | 条件（读取级输入/INJ-F 可用；否则 NOT EXECUTED） |
| `IOS-ALM-03` | PG-2/M06：紧急 | **首选读取级受控输入** `66.0/55.0`；或 INJ-S/INJ-F；守护启动 | `>65.0` ⇒ `EMERGENCY/紧急报警，温度超过65度，谨防火灾/ALARM`；每次判定提醒，不受守护/开关/episode/floor；事件/卡片/通知 | 同 `IOS-ALM-01` + 文案 | 条件（读取级输入/INJ-S/INJ-F 可用；否则 NOT EXECUTED） |
| `IOS-REP-01` | PG-2/M06：同值 episode 去重 | **INJ-F hold** `THR 36.0/55.0` 或参数边界值持续 ≥20 min；首次后任意点击静音（守护保持）；普通副作用需至少一项开关为 1（否则按产品语义记录判定/事件，不消耗 episode） | 同 key 只副作用一次；≥900 s 且 ≥3 周期无第二次；值变化/条件清除/显式启停守护可新 episode；进程重启同 key 不重复；>24 h 过期；紧急不纳入 | 日志/UI/DB/通知/录屏 | 强制 |
| `IOS-REP-02` | PG-2/M06：紧急重复 | **INJ-S/INJ-F** `66.0/55.0` 持续 ≥20 min；`67.0/55.0` 对照 | 紧急每次提醒；是否去重按产品安全决定；记录 | 同上 | 观察/范围决定 |
| `IOS-REP-03` | PG-2/M06：进程重启 | 报警后强退/重启，守护保持 | 持久化 episode 恢复；同值不重复；记录 | 日志/DB/通知 | 观察 |
| `IOS-STP-01` | PG-2/M06：停止按钮 | 普通报警进行中；首页 | 点「停止」先静音再关守护；≤2 s 停止前台音频/震动；按钮/状态正确；同值不复发 | 录屏/日志/通知 | 强制 |
| `IOS-STP-02` | PG-2/M06：任意点击静音 | 普通报警进行中；守护保持 | 根容器级 simultaneousGesture：卡片下方/标题/列表空白点击静音，不吞卡片/按钮/页签点击；≤2 s；守护不变；卡片报警文案清除 | 录屏/日志 | 强制 |
| `IOS-STP-03` | PG-2/M06：通知动作/紧急停止 | 报警通知；紧急报警 | 通知 `停止报警` 动作打开 App 并统一静音；已投递通知不撤回；紧急即时停止；后续可能再报警记录 | 录屏/通知/日志 | 观察/强制前台动作 |
| `IOS-GRD-01` | PG-2/M05/M06：停止守护后普通报警静默（R7 同构） | 守护运行；已产生普通超限 `x` 与副作用时刻 `t_x`；点「停止」后守护关闭 | **01-A（局部）**：保持当前缓存/只改参数，≥2 周期无声音/震动/通知；BLE 读取/卡片/`alarm_events` 按设计继续（记录）。**01-B（新读数，强制）**：关闭期间用 I-TEST 读取级输入或 INJ-S/INJ-F 触发 `y≠x` 并确认已读入（日志/DB/卡片）；≥1 周期 + 30 s 无普通副作用；记录 `y` 时刻/值/卡片/事件写入（允许记录）。`y` 未读入则换值重试（≤3） | UI/日志/DB/通知；guard 状态 | 强制（需受控输入；01-B 为本项核心） |
| `IOS-GRD-02` | PG-2/M05/M06：重启守护后**新读数**报警（R7 同构） | 完成 `IOS-GRD-01-B`（`y≠x` 已在关闭期间读入且无副作用）；距 `t_x` ≥900 s；守护仍关闭 | 点「启动」；下一次读取（缓存复读 `y`）或同值重放 `y`；1 周期 + 30 s 内 `y` 形成新 episode 并报警一次（声音/震动/通知/`alarm_events`）；记录与 `t_x` 时间差。仅改参数或用与 `x` 相同的缓存**不得**计为通过；无受控输入时 `NOT_EXECUTED` | 同 `IOS-ALM-01` + `y` 关闭期间读取记录 + 守护状态 | 强制（需受控输入；对应 IA-002 关闭期间新值/开启后资格） |
| `IOS-GRD-03` | PG-2/M05/M06：到期/重启恢复 | 设定短 `guardtime`；重启 App | `remaining=finish-now`（不乘 60）；到期走 stop 并静音；非法/过期字符串视为已停止并记录；后台不保证准点，回前台补判 | 日志/UI/录屏 | 强制（前台）；后台观察 |

### 7.5 详情、参数、报告、MQTT、上传、通知、权限、生命周期

| ID | 目标/来源 | 前置/刺激 | 判据 | 证据 | 分类 |
|---|---|---|---|---|---|
| `IOS-DTL-01` | PG-2/M04 | 已选设备；有/无数据 | 最新读数/高温强调/规则原文；双轴图（自绘，iOS 14 无 Swift Charts）、35.0 虚线；范围 ≤24 h、超限提示；报警列表近 24 h/空态；不显示光照/离线推断 | 截图/录屏/DB | 强制 |
| `IOS-PRM-01` | PG-2/M07 | 设定页 | 首装有效默认（`humdrop=0.1`、`delayalarm=10` 等）；每设备 `dev_<id>_<param>` → 全局 → 代码默认；输入校验；默认按钮只重置输入；保存提示；重启保留；删除清理；`guardtime` 影响下一次守护；`delayalarm` 不参与 900 s | UI/UserDefaults 副本/日志 | 强制 |
| `IOS-RPT-01` | PG-2/M08 | 报告页/后台 | 昨日 00:00–24:00 本地时区统计；空设备/无样本/单/多设备/建议阈值文案；缓存 `last_report_text/time`；手动生成进度/禁用/恢复；默认 07:00；BGTask 尽力、不承诺准点；通知拒绝仍可查看；无空报告 | 截图/日志/UserDefaults/DB | 强制（前台/手动）；后台观察 |
| `IOS-MQTT-01` | PG-2/M09 | 已确认 `mac_addr`/凭据 | CocoaMQTT TLS 1.2 + 随包 CA；keepalive 20/QoS1/随机 clientId；分支与 topic/载荷逐字；发布/订阅二选一；严格归因；同 epoch 去重；离线仅保留最近 1 批；TLS 与 CONNACK 分开；不关证书校验/不加认证头 | 日志/网络/服务端只读日志/CONNACK | 强制（凭据/条件） |
| `IOS-UPL-01` | PG-2/M09 | 授权测试身份；**状态分类入口**：§4.3.3 `IOS-UPLOAD-BASE-URL` 隔离桩（授权时）或 Mac XCTest；真实服务只验证实际可用路径 | 门控守护中+`registerphone`；`/upload_data` 字段/单位/时间；2xx/401/403/其他 4xx/408/429/5xx/网络分类；退避 60→1800/20 次；park/reset/手动重试；2xx 仅受理；失败不影响入库/报警/UI | prefs/DB/日志/桩响应（脱敏） | 强制（条件） |
| `IOS-NTF-01` | PG-2/M06/M08 | 通知授予/拒绝；报警/报告 | 授权请求；`alarm` category + “停止报警”；标题/正文/identifier；点击打开首页/卡片；前台 `willPresent` 行为；拒绝后卡片报警可见、不崩溃；不撤回已投递通知 | 录屏/通知中心/日志 | 强制（前台）；后台观察 |
| `IOS-PERM-01` | PG-2：权限 | 首次启动；拒绝/关闭 | 隐私同意/不同意退出；通知/蓝牙/相机权限按需；不请求定位；蓝牙关/权限拒有降级；不反复弹窗；相机拒后扫码降级 | 录屏/日志/设置 | 强制（可执行路径） |
| `IOS-RSTR-01` | PG-2/M05：重启/覆盖安装 | 守护中；强退/重启；覆盖安装 | 守护状态/倒计时/报警状态恢复；覆盖安装保留数据；无崩溃；日志可读 | 录屏/日志/UserDefaults/DB | 强制（前台） |
| `IOS-BG-01` | PG-2：后台/锁屏/强退 | 前台→后台→锁屏→强退 | 记录实际：BLE 后台唤醒、读取节拍、通知展示、声音/震动、是否被挂起；不承诺固定节拍/必达/循环；无 critical alert 假设；不得用前台结果外推 | 设备日志/录屏/通知/系统设置 | 观察（非阻塞） |
| `IOS-DIFF-01` | PG-2：平台差异 | 对照 IA-002 | `CBPeripheral.identifier` 非 MAC；不 requestMtu；无固定后台 180 s 承诺；倒计时不复刻 P-09；不迁移 Android 数据；无每设备守护/Widget/Watch；启动/前台补判；差异逐项记录，不写成缺陷 | 日志/UI/实现记录 | 强制（差异披露） |
| `IOS-REG-01` | PG-2：UI/回归 | 主要页面/导航/空态/深色/尺寸 | 页面可达、无截断/重叠、无崩溃/ANR；权限拒绝/蓝牙关/未配置/无设备/无数据有可见状态；不伪造 0/占位 | 截图/录屏/日志 | 强制 |
| `IOS-RET-01` | PG-2/M10：iOS 完整复测 | 本轮 iOS 构建 + 测试构建/受控输入；按 §7 顺序 | 每个强制子用例按自身判据通过；版本/签名/安装身份会话内一致；无崩溃；平台差异已披露 | 全套证据 | 强制 |

---

## 8. 边界、异常与跨端不一致

### 8.1 纯逻辑/边界（宿主机与 App 输入边界）

| 主题 | 边界/期望 |
|---|---|
| BLE 帧码 | 明文 <16 B ⇒ `FRAME_TOO_SHORT`→`READ_INVALID`；N=0 ⇒ `NO_DEVICE`→`GATEWAY_NO_DEVICE`；明文 <`16*(1+N)` ⇒ `LENGTH_MISMATCH`→`READ_INCOMPLETE`；密文非 16 对齐：直接调用解密器 ⇒ `CIPHERTEXT_NOT_ALIGNED`→`READ_INVALID`，经读回调 ⇒ `READ_INCOMPLETE`（不得混用）；读回调空密文按数据表示区分：**Android `value=null` ⇒ `READ_INCOMPLETE`/`LENGTH_NOT_ALIGNED`（`unaligned(0)`）；Android 非 null `ByteArray(0)` ⇒ `0%16==0` 进入解密器、AES 前 `isEmpty()` 拒绝 `CIPHERTEXT_NOT_ALIGNED` ⇒ `READ_INVALID`；iOS（IA-002）0 B ⇒ `READ_INVALID`**（不得把 iOS 结论套到 Android，也不得把 Android 两种表示合并）；解密异常 ⇒ `DECRYPT_FAILED`→`READ_INVALID`；长度大于期望且对齐 ⇒ 只消费 N 个块；负温 `-5.0`、合法 `0.0`、全零占位、未知 ID、重复 ID 按 §6.2.1 |
| 读取守卫 | 9/10 容量；**Android** MTU < `16*(1+N)+3` 拒绝（`READ_INCOMPLETE`/`MTU_TOO_SMALL`）；**iOS 不预判 MTU**，只按实际返回长度：16 对齐但 < `16*(1+N)` ⇒ `READ_INCOMPLETE`/`LENGTH_MISMATCH`，**不出现 `MTU_TOO_SMALL`**；两端均不补零/不拼接/不裁密文 |
| 归因 | 至少三段、正 epoch、温湿序列非空且有限、数量等于绑定数、ID 无重复、顺序一致；失败整批拒绝；同 epoch 重复跳过 |
| 判定 | 65.0 不紧急/65.1 紧急；温度/湿度恰好等于阈值不触发；下降 `>` 且温湿 AND；5/10/15 窗口取 `[now-W-1800, now-W]` 最新；无基准不成立；超限覆盖下降；两开关都关为“未设置报警”；NORMAL 不写 `alarm_events` |
| Episode | 同 key 一次副作用；900 s floor；NONE 清除；key 变化新 episode；guard off 不消耗；24 h 过期；损坏/缺失按空；紧急不纳入；开关全 0 不消耗 |
| 参数 | 优先级、默认值、0..100/两位小数、默认按钮、删除清理、重启保留 |
| 上传 | 2xx/401/403/其他 4xx/408/429/5xx/网络分类；`(dev_id,time)` 幂等；退避/20 次/park/reset；2xx 仅受理 |
| 倒计时 | `remaining=finish-now`（iOS）；Android 按当前实现记录 P-09；非法字符串/跨日/过期处理 |

### 8.2 跨端一致性

| 主题 | Android 当前基线 | iOS 目标 | 处理 |
|---|---|---|---|
| BLE 连接身份 | `gateway_ble_addr` MAC | `CBPeripheral.identifier` | 不互相推导；各自记录；见 `IOS-DIFF-01` |
| MTU | `requestMtu(240)` 后判定；有 `MTU_TOO_SMALL` | 不 requestMtu、不预判 MTU，只按实际返回长度；无 `MTU_TOO_SMALL` | 分别验证；不得把 Android MTU 结论或宿主 `mtuVerdict` 断言套到 iOS |
| 读回调空密文 | `null` ⇒ `READ_INCOMPLETE`/`LENGTH_NOT_ALIGNED`；非 null `ByteArray(0)` ⇒ `CIPHERTEXT_NOT_ALIGNED`/`READ_INVALID` | 0 B（IA-002）⇒ `READ_INVALID` | 各自按实际入口与数据表示记录；Android 两种表示必须分开，不得互相套用，也不得用 iOS 单一结论覆盖 Android |
| 缓存复读/观测 | 每次有效读取形成观测（IC-002 §7），同值复读产生新行 | 同语义 | 不以“无新 RF”推断“App 无观测”，也不以 App 行数证明 RF 发送（§5.2、`SW-NF-03`） |
| 后台轮询 | 前台服务 + 180 s | bluetooth-central/BGAppRefresh 尽力 | iOS 只记录实际；不承诺固定节拍 |
| 报警响铃/震动 | 系统铃声循环 + 无限震动 | 前台循环音频 + 定时震动；后台受系统限制 | 前台 ≤2 s 静音；后台只记录 |
| 倒计时恢复 | P-09 约 60 倍（当前实现） | 真实剩余秒 | 记录差异；不要求 Android 本轮修复；不把 P-09 写进 iOS |
| 历史范围 | 24 h | 24 h | 一致 |
| 离线显示 | 不显示“离线” | 同 | 一致 |
| 光照 | 不显示/不重算 | 同 | 一致 |
| 数据迁移 | 本地 SQLite v3 | 不支持 Android 数据迁移 | 记录 |

### 8.3 不得写成通过的情形

- 没有 INJ-S/INJ-F/App 注入、只做了真实缓存显示/参数边界 ⇒ 不能写“传感器→手机新事件/下降/紧急完整链路通过”。
- 用 INJ-F 强制发送到达手机 ⇒ 只能写“后续传输与 App 行为通过”，**不能**写“条件上报判定/真实物理响应通过”。
- 只看到 `y=成功` 或 App 有日志、没有满足 §5.2 三条同时条件（含触发前 `C_old ≠ P_new`） ⇒ 不能证明同一事件；目标值等于触发前缓存时不得触发。
- 同一 `uid4` 的一次缓存转换只能属于一个端/一个会话，不能同时作为 Android 与 iOS 的新事件证据。
- A-TEST/I-TEST 的结论不能跨字节移到 A-FINAL/I-FINAL；移除/关闭测试入口后的包必须复测受影响路径或保持未执行。
- **FINAL 无法产生的外部输入**：非对齐/短头/尾块/重复 ID/低 MTU 等不能要求 A-FINAL 真机复现；只能由 `TEST`/`HOST` 分支结论 + §9.2.1 差异隔离归属，任何写法不得把其写成“A-FINAL 上实测通过”，也不得因不可达入口判 FINAL 失败。
- **参数/同缓存不能替代新读数恢复**：只改阈值或复读与 `x` 相同的缓存，不能证明 `SW-GRD-02` 的关闭期间 `y≠x` 恢复资格；无受控新值时该项 `NOT_EXECUTED`。
- **“未发送”≠“App 无观测”**：传感器 `r=0`/无新 `P` 不能用 App DB 计数反证；App 同值复读行既不是新 RF 证据，也不是误报证据。
- 注入密文/明文只证明读取守卫/codec；**AES 解密成功与 BLE 传输只能由真实 BLE 证据证明**。
- 只点空白区域能停、没点「停止」按钮 ⇒ 不能证明 D1 已修复。
- 只验证同值不重复、未验证新值仍报警 ⇒ 不能证明 `SW-GRD-02`。
- 只验证正常值不报警、未验证异常值能报警 ⇒ 不能证明报警链路。
- 只跑宿主机单测/静态检查/模拟器 ⇒ 不能证明真机报警、取消、守护、BLE、通知、后台或链路。
- 只安装成功/启动不崩溃 ⇒ 不能证明功能通过。
- 把 iOS 后台限制、Android P-09/P-08/P-10/P-13 等已知行为写成“本轮新缺陷已修复”，或反之擅自放宽。
- 用合成账号/合成 MAC 的 HTTP 2xx 写成真实用户持久化通过。

---

## 9. 退出准则与缺条件处置

### 9.1 判定类别与统一规则（R1）

执行结论先归类，再按类别处置；不得把“尚未确认的外部前置”直接写成 `TEST_FAIL`，也不得用外部条件掩盖实测缺陷或实现交付缺失。

| 类别 | 含义 | 处置 |
|---|---|---|
| `F-IMPL` | **实现交付缺失**：本轮修复 APK/A-FINAL、iOS 工程/I-FINAL 未交付，或 §4.4 判定为 `APP-CI` 的必要读取级受控输入未交付，导致必需用例无法执行 | 记录缺失对象、源码提交/构建期望、已尝试的获取方式与实际错误；相关用例 `NOT_EXECUTED`；阶段结论 `TEST_FAIL`（验证未完成，责任为实现交付），交实现补齐后在同一用例复测。**不得**把它归为外部前置而豁免。可选设施（`APP-FRAME`/`CHAIN`/`UPLOAD-STUB`）缺失不套用本类，按 §4.4 缩小证明范围并披露。**`APP-DIAG`（A-3）属已批准实现交付：未交付按本类记录交付缺项，但不据此把 D4/D6 判为已测业务缺陷**；其真机稳定窗口属 `P-EXT`（`EXT-09`），诊断“未定”不判功能失败。 |
| `F-DEF` | **实测行为不符**：用例判据未满足 | 记录用例、期望/实际、原始证据与影响面；阶段结论 `TEST_FAIL`，交实现修复后在同一构建身份复测。 |
| `P-EXT` | **待操作者/外部确认的前置**：Mac 认证、iPhone/签名、隔离账号/短信、MQTT 凭据、传感器/网关/服务在线等（**不含用户已明确决定本阶段暂不执行的真实物理刺激/回读**） | 先做**限时核验**（§9.5 的具体命令/上限），未就绪时向操作者发 `HUMAN_INPUT_REQUIRED`，逐项附 `test_item_id`、`title`、`missing_condition`、`bounded_check`、`operator_action`；等待 `READY`/`SKIP`/`REASSESS`。**未确认前不判 `TEST_FAIL`**。 |
| `PASS` | 判据满足且证据完整 | 只对实际版本/构建/事件/窗口有效；局部 PASS 不外推。 |

- `READY`：外部条件已就绪；执行能力**重新核验**后执行，不得凭操作者口头就绪免检。
- `SKIP`：操作者明确同意本阶段不执行**指定**用例/项；记 `NOT_EXECUTED`/`APPROVED_DEFERRED`，写依据与证明边界，在最终报告披露；该项不计 PASS，也不再列为同阶段必需退出条件。
- `REASSESS`：暂不判定，**不等于就绪也不等于跳过**；保持阻塞，后续同一任务内重新核验。
- 本轮没有 `SKIP` 记录时，不得自行豁免任何必需项；已批准跳过项不得在后续门槛中被重新加回。
- 缺少候选实现与实测缺陷按 `F-IMPL`/`F-DEF` 反馈，不借 `P-EXT` 规则淡化。
- 阶段结论只覆盖当前实际有效范围，不等于未测真实服务/设备/完整产品通过。

### 9.2 Android 阶段退出（P2/P5）

在同一 A-FINAL、同一手机、同一声明参数、同一受控输入来源/固件测试构建下，按以下三类退出：

**A. A-FINAL 身份/构建与真实链路必测（`FINAL` 行 + 构建级）**：`SW-VER-01/02/03`、`SW-BLD-01`、`SW-HOST-01`（使用 A-TEST 时另加 `SW-BLD-02`、`SW-CI-01`）；`SW-RD-F01`、`SW-RD-F15`（UI 部分）、`F16`、`F17`、`F18`；`SW-DSP-01`（缓存有效时）、`SW-DSP-02`（NORMAL 输入）；`SW-NF-04` 为观察（记录 App 在干净基线不误报，不单独阻塞）；`SW-MOB-ACC-01`（本地校验）、`SW-MOB-DEV-01`、`SW-MOB-GW-01`、`SW-MOB-PRM-01`、`SW-MOB-DTL-01`、`SW-MOB-RPT-01`、`SW-MOB-NTF-01`、`SW-MOB-PERM-01`、`SW-MOB-RSTR-01`、`SW-REG-01`、`SW-REG-03`。（外部/凭据条件按 §9.5；缺失不直接判失败。）

**B. 分支逻辑退出（`TEST`/`HOST` 行）**：`SW-RD-F02`–`F14`、`F19a`/`F19b` 按 §6.2.1 的“唯一期望终态”取得**宿主测试**证据（测试员自建 JVM 单测，使用纯逻辑/公开入口，不修改产品源码）；提供 A-TEST 时另记真机注入结果。**F19a/F19b 必须从读回调入口分别构造 `null` 与 `ByteArray(0)`，并各自断言入口分支、调用顺序与终态；只断言 `GatewayReadState` 映射或对 0 B 直接调用 `unaligned(0)` 不算覆盖**（§6.2.1 注）。A-FINAL 上**不要求**复现真实网关不产生的输入；按 §9.2.1 差异隔离归属到同一源码逻辑，并明确披露 FINAL 未运行这些外部输入。`F05/F09/F10` 为宿主必测；`F10` 真实低 MTU 路径 `NOT_EXECUTED`；`F15` 的宿主容量门控属于本类。

**C. 受控输入驱动的用户可见行为（必需）**：`SW-ALM-01`（THRESHOLD 可用真实缓存 + 参数边界；DROP/EMERGENCY 需受控输入）、`SW-ALM-05`（宿主必测 + 真机记录）、`SW-REP-01`（B 判据）、`SW-STP-01`、`SW-STP-02`、`SW-GRD-01-B`、`SW-GRD-02`、`SW-MOB-UPL-01`/`SW-MOB-MQTT-01`（授权/凭据具备时）、`SW-MOB-DIAG-01-S`（A-3 静态/交付完整性）、`SW-MOB-DIAG-01-D`（A-3 真机，稳定窗口按 `EXT-09`）、`SW-CI-02`（A-4 真机启用/注入/恢复）、`SW-RET-01`。

- 下降/紧急与 `SW-GRD-02` 的新读数必须由 `APP-CI-AND`（A-4 `A-TEST` `TEST_FEED_READING`）或 `FW-INJ-S/INJ-F` 任一路径驱动（§4.4）；**v1.6：A-4 已交付并独立验证**，当次构建仍须重新确认 A-TEST 安装/启用/服务/绑定，不就绪时记录具体条件并保持阻塞（`EXT-10`）；当次构建缺实现 ⇒ `F-IMPL`。两者都不可用时，对应子项 `NOT_EXECUTED`，阶段按“验证未完成”记 `TEST_FAIL`，**不得**用参数/同缓存代替。普通副作用判据需至少一项报警开关为 1；0/0 只给判定层记录（§6.3/§6.6）。
- `SW-GRD-01-A` 只给局部结论；`SW-GRD-02` 必须使用关闭期间读入的 `y≠x`（§6.6）。
- **A-4 输入合法性与重复语义（R11）**：注入 `time_sec` 同秒重放与递增合法、仅递减/超窗拒绝；重复普通值按 A-2 同一 episode 无第二次普通副作用、紧急每读提醒；`seq` 不作去重键；`dev_id` 大小写均接受并规范化为大写。**副作用归因（R12）**：`SW-CI-01`/`SW-CI-02` 以注入自身因果副作用判定，窗口内自然轮询/待发重试/外部 RF 与污染 trial 不判注入失败或通过（§4.3.2.1）。
- **链路证明（不属 App 退出）**：`SW-ALM-04`（INJ-S+INJ-L）、`SW-NF-03`（INJ-S 传感器侧不上报）、`JNT-EVT-*` 的传感器侧判定/新事件；缺失按 §4.4 `CHAIN` 记 `NOT_EXECUTED` 并披露，不判手机 App 失败。
- **A-3 三态（v1.6 已交付）**：当次构建缺实现 ⇒ `F-IMPL`（记录实现交付缺项，不判 D4/D6 业务缺陷，阶段验证未完成）；已交付但稳定窗口未就绪 ⇒ `P-EXT`（`EXT-09`，逐例请求，不判失败也不豁免）；有诊断证据但根因未定 ⇒ 结论“未定”，A-3 义务已履行，不要求本轮修复未知根因。独立验证 `TEST_PASS` 只覆盖诊断交付，不等于 D4/D6 已修复。

**判定**：A 类任一 `F-DEF` ⇒ 阶段 `TEST_FAIL`；A 类 `F-IMPL`（当次 A-FINAL/构建/宿主入口/A-3/A-4 交付缺失）⇒ `TEST_FAIL`（验证未完成；不判 D4/D6 业务缺陷）；B 类宿主/分支不通过 ⇒ `TEST_FAIL`；B 类真机注入未提供仅使该真机集成为“未执行/披露”，**不单独判失败**；C 类 `F-DEF` 或必要受控输入缺失 ⇒ `TEST_FAIL`（写明类别、用例、期望/实际、证据缺口）；`P-EXT` 阻塞项按 §9.1 请求并等待；A-3 有诊断证据但根因未定 ⇒ 记“未定”，不判功能失败。**未执行始终不等于通过；阶段通过不等于完整产品通过；A-1–A-4 的独立验证 PASS 不等于 Android 完整功能矩阵通过。**

### 9.2.1 FINAL 与 TEST 的差异隔离规则（R6，两端通用）

当测试包与交付包不是同一字节时，按以下条件判定“分支逻辑结论可否用于交付包”：

1. **同一源码提交**：A-TEST/I-TEST 与 A-FINAL/I-FINAL 由同一产品源码提交构建；版本号可相同，但必须记录构建命令、配置与源码提交。
2. **差异仅测试入口（影响分析）**：两包差异只允许在 DEBUG-only 测试输入组件/开关及其编译排除配置；用 `git diff` 路径清单、manifest/dex/`strings` 扫描、构建配置三者证明，不允许业务逻辑差异；必须说明注入组件不参与 FINAL 的生产读取/解码/守卫/入库路径，且 FINAL 的 F01 真实读取覆盖同一业务路径。
3. **交付包无入口**：FINAL 的 manifest/dex/符号扫描确认不含测试 action/组件/夹具，且 adb/启动参数不能触发。
4. **FINAL 真实路径通过**：FINAL 上 `FINAL` 行（至少 F01、F16、F17、F18 与实际可用的显示/报警路径）有真实证据。
5. **分支终态一致**：TEST/HOST 按 §6.2.1/§7.3.1 的唯一期望终态通过。

满足时结论表述**唯一**为：“交付包真实链路与可达终态通过；`SW-RD-F02..F14`、`F19a/F19b` / `IOS-RD-F02..F14`、`F19` 为同源测试包/宿主分支结论；交付包上对应外部输入不可达、未运行；不跨字节声称交付包已实测这些分支。”任一条件不满足 ⇒ 分支结论不得归属 FINAL，相关项在 FINAL 记 `NOT_EXECUTED` 并披露，不计 PASS。**F19a/F19b 的空密文分支属外部不可达**：不得要求 A-FINAL 制造 `null`/0 B 读回调；其结论只按同源宿主（或 A-TEST 注入）取得，且两种数据表示不得互相替代。

- **`APP-CI` 驱动的报警/守护结论同样受本规则约束**：`SW-ALM-02/03` 的 DROP/EMERGENCY、`SW-GRD-01-B`/`SW-GRD-02`（及 iOS 对应项）在 A-TEST/I-TEST 上通过后，只能写“测试包上 App 判定/副作用通过”；A-FINAL/I-FINAL 上只复测真实可达的 THRESHOLD/显示/停止路径（真实缓存 + 参数边界），不得把注入产生的 DROP/EMERGENCY 写成交付包真机通过。若无法在 FINAL 上复测任何等价的用户可见路径，报告必须同时列出“FINAL 未覆盖的注入驱动行为”。
- **不得以差异隔离替代真实链路**：差异隔离只把“同一源码逻辑”的分支结果归属到交付包，不证明 FINAL 的 BLE/解密/网关/传感器链路；真实链路仍由 F01/F16/F17/F18 与 §5 联合用例单独证明。

> **R6 关闭示例**：A-FINAL 无钩子、A-TEST 帧测通过、真实链路正常时：A 类 FINAL 行通过 → 条件 4 成立；A-TEST 与 A-FINAL 同源且差异仅为注入组件 → 条件 1/2/3 成立；A-TEST 分支终态按表通过 → 条件 5 成立；于是 §9 得到唯一结论“FINAL 真实链路通过 + 同源分支逻辑通过、FINAL 外部输入未运行”，既不需要在 FINAL 上制造非对齐/短头，也不会把未运行项写成 PASS。

### 9.3 iOS 阶段退出（P4/P5）

在同一 I-FINAL 构建/签名/安装身份下，按同一 A/B/C 结构退出（差异隔离引用 §9.2.1）：

**A. I-FINAL 身份/构建与真实链路必测（`FINAL` 行 + 构建级）**：`IOS-VER-01`、`IOS-BLD-01`、`IOS-HOST-01`；`IOS-RD-F01`、`F15`（UI）、`F16`、`F17`、`F18`；`IOS-DSP-01`、`IOS-NF-01`（条件具备时）；`IOS-ACC-01`（本地校验）、`IOS-DEV-01`、`IOS-GW-01`、`IOS-DTL-01`、`IOS-PRM-01`、`IOS-RPT-01`、`IOS-NTF-01`、`IOS-PERM-01`、`IOS-RSTR-01`、`IOS-DIFF-01`、`IOS-REG-01`。

**B. 分支逻辑退出（`TEST`/`HOST` 行）**：`IOS-RD-F02`–`F14`、`F19` 按 §7.3.1 的“唯一期望终态”取得 Mac XCTest/`swift test` 宿主证据；提供 I-TEST 时另记真机注入结果；`F05/F09/F10` 宿主必测；`F10` 按实际返回长度判 `READ_INCOMPLETE`，不使用 Android MTU 规则。I-FINAL 上不要求复现真实网关不产生的输入；按 §9.2.1 归属并披露。

**C. 受控输入驱动的用户可见行为（必需）**：`IOS-ALM-01`（THRESHOLD 可用真实缓存 + 参数边界；DROP/EMERGENCY 需受控输入）、`IOS-ALM-02`、`IOS-ALM-03`（受控输入）、`IOS-REP-01`、`IOS-STP-01`、`IOS-STP-02`、`IOS-GRD-01`、`IOS-GRD-02`、`IOS-GRD-03`（前台）、`IOS-MQTT-01`/`IOS-UPL-01`（授权/凭据具备时）、`IOS-RET-01`。

- 下降/紧急与 `IOS-GRD-02` 的新读数必须由 `APP-CI-IOS`（I-TEST `IOS-H-READING` 读取级）或 `FW-INJ-S/INJ-F` 任一路径驱动；两者都不可用时，对应子项 `NOT_EXECUTED`，阶段记 `TEST_FAIL`（验证未完成），不得用参数/同缓存代替。普通副作用判据需至少一项报警开关为 1；0/0 只给判定层记录。

**判定**：A 类 `F-DEF`/`F-IMPL` ⇒ `TEST_FAIL`；B 类宿主/分支不通过 ⇒ `TEST_FAIL`，B 类真机注入未提供仅披露；C 类 `F-DEF` 或必要受控输入缺失 ⇒ `TEST_FAIL`；`P-EXT` 按 §9.1 请求并等待。iOS 后台/锁屏/强退（`IOS-BG-01`）为观察项，不以“未达固定节拍”判失败，但必须记录实际。**安装成功/启动不崩溃不等于功能通过。**

### 9.4 联合/整体阶段退出（P5/P6）

1. 两 App 各自交付包（A-FINAL/I-FINAL）身份、安装身份、签名/版本可追溯；Android/iOS 分别有独立证据；A-TEST/I-TEST 结论已按 §9.1 标注且未跨字节移交。
2. 每端按 §9.2/§9.3 的 A/B/C 结构通过（FINAL 真实行 + TEST/HOST 分支行 + 受控输入驱动的用户可见行为）；分支结论按 §9.2.1 差异隔离归属，未归属项保持未执行；联合用例（§5.5）在同一构建、同一 `uid4` 且满足 §5.2 三条同时条件时成立。
3. 真实链路可证明的部分：真实网关缓存→手机 BLE→显示/入库；传感器真实采样（COM43）可观测；有测试构建/受控输入时传感器→网关→手机同一事件逐项一致。
4. Android 当次构建不具备 `APP-CI-AND`（A-4/A-TEST）或 iOS 不具备 `APP-CI-IOS`（`IOS-H-READING`），且无 `FW-INJ` 时，M06 的下降/紧急与 `SW-GRD-02`/`IOS-GRD-02` 新读数 `NOT_EXECUTED`，阶段按验证未完成记 `TEST_FAIL`；仅缺少 `FW-INJ-S/L`（传感器判定/光照分支）时，相关跨链路/判定项 `NOT_EXECUTED` 并披露，**不因此判手机 App 失败**；仅缺少帧级注入/上传桩时，仅对应真机集成 `NOT_EXECUTED`，宿主分支结论仍有效。任何阶段结论必须明确“未测真实链路”的具体项。A-3 已交付并独立验证，当次构建缺实现 ⇒ `F-IMPL` 交付缺项（不判 D4/D6 业务缺陷）；稳定窗口未就绪 ⇒ `P-EXT`（`EXT-09`）；有证据但根因未定 ⇒ 记“未定”，不判功能失败，不要求本轮修复。A-4 已交付并独立验证；当次构建缺实现 ⇒ `F-IMPL`；A-TEST 未安装/未启用/服务或绑定不就绪 ⇒ `EXT-10` 记录并保持阻塞。
5. 交付/恢复：发布镜像 `Verify OK`、无 `TINJ`；A-FINAL/I-FINAL 无测试入口/夹具（或有已记录的范围决定）；证据/清单更新；无未解释的 FATAL/ANR。
6. 任一端强制项 `F-DEF`/`F-IMPL` ⇒ 总体 `TEST_FAIL`，写明端、用例、期望/实际、缺项与责任；不得用另一端通过抵消。

### 9.5 外部前置清单、限时核验与操作者请求（P-EXT）

| 条件 ID | 外部前置 | 限时核验（示例，实际以当前环境为准） | 受影响用例 | `operator_action` | 允许决定 |
|---|---|---|---|---|---|
| `EXT-01` | Mac SSH 认证 | `ssh -o BatchMode=yes -o ConnectTimeout=10 mac@192.168.0.103 true`（≤30 s），记录实际错误 | `IOS-VER-01`、`IOS-BLD-01`、`IOS-BLD-02`、全部 iOS 真机用例 | 提供已有凭据/建立免密认证；凭据不写入仓库/证据 | READY / SKIP（指定 iOS 项）/ REASSESS |
| `EXT-02` | iPhone、配对/信任、开发者模式、Team/证书/描述文件、UDID | `xcrun devicectl list devices`（≤30 s）与签名身份检查 | `IOS-VER-01`、全部 iOS 真机用例 | 连接并信任 iPhone、开启开发者模式、提供可用签名资产 | READY / SKIP / REASSESS |
| `EXT-03` | 隔离测试手机号/短信/账号 | 发送验证码前先确认可接收短信号码与隔离边界 | `SW-MOB-ACC-01`、`IOS-ACC-01` 的真实注册/登录；本机校验不受阻 | 提供隔离号码/账号；不写入仓库 | READY / SKIP / REASSESS |
| `EXT-04` | MQTT 凭据、已确认网关 `mac_addr`、绑定关系 | 只读确认 broker 可达与凭据存在；不打印口令 | `SW-MOB-MQTT-01`、`IOS-MQTT-01`、BLE 批次转发路径 | 提供业务凭据/已确认网关身份；合成 MAC 只用于错误分类 | READY / SKIP / REASSESS |
| `EXT-05` | 平台字段级回读/上传持久化回读授权 | 用户既有“不用回读，传上去就行”决定；验证只写受理；不直连 DB | 持久化回读部分（非本阶段必需） | 无需重复索要；如需回读，另行明确只读授权与隔离身份 | 已决定暂不执行（`NOT_EXECUTED` 披露）；不阻塞 |
| `EXT-06` | 物理刺激（升温/无光/功耗） | 用户已明确现场有光、不可调温/调光；发布固件阈值 0 | 真实升温/无光/功耗项 | 本阶段不安排，无需重复索要 | 已决定暂不执行（`NOT_EXECUTED`/`APPROVED_DEFERRED` 披露）；不阻塞 |
| `EXT-07` | 传感器/网关/服务在线与链路 | COM43 打开、BOOT/`S`/`P`；网关供电/BLE 扫描；服务端口只读检查（均设上限） | `JNT-*`、`SW-VER-02`、链路用例 | 上电/接线/确认网关身份与服务可用 | READY / SKIP / REASSESS |
| `EXT-08` | API 31+ 真机、双手机并发、9 台真实快照 | 设备清单核对 | 不作为本阶段必需退出项 | 本阶段不要求；需要时另行安排 | 不阻塞 |
| `EXT-09` | A-3 真机诊断稳定窗口 | 连续 logcat 的有限时长窗口；不执行保存动作；可复现真实报警/通知；网关 BLE 读取可用；提前说明需用户配合避免系统清理/幽灵触摸 | `SW-MOB-DIAG-01-D`、`SW-MOB-NTF-01`、`SW-REG-02`（观察） | 提供稳定窗口与真实报警/通知条件；标准 Android 对照设备可选 | READY / SKIP（指定 A-3 真机项）/ REASSESS |
| `EXT-10` | A-TEST 安装/回装与测试数据处置 | `adb install -r` 更换为 A-TEST；确认测试数据/`alarm_episode_<devId>`/`alarm_events` 的保留或清理边界；如需卸载，确认数据可丢 | `SW-BLD-02`、`SW-CI-02`、`SW-ALM-*`、`SW-GRD-*`（使用 A-TEST 时） | 授权安装 A-TEST 并允许测试后重装 A-FINAL；确认测试数据可保留/清理、卸载是否可丢数据 | READY / SKIP（指定 A-TEST 项）/ REASSESS |

> 请求格式：每次 `HUMAN_INPUT_REQUIRED` 只列当前实际阻塞的条件簇；每项带 `test_item_id`、`title`、`missing_condition`、`bounded_check`、`operator_action`、期望决定。`READY` 后重新核验再执行；`SKIP` 只覆盖指定项并披露；`REASSESS` 保持阻塞。不要把操作者未回复或未确认写成 `TEST_FAIL`。

### 9.6 缺条件处置（不自行豁免）

| 条件 | 类别 | 缺失时的处置 |
|---|---|---|
| 本轮 Android 当次 A-FINAL 未产出/未安装 | `F-IMPL` | `SW-VER-03`/`SW-BLD-01`/B 相位无法执行；记录缺失证据；阶段 `TEST_FAIL`（验证未完成，实现交付）；不得用 AB-003 `80232c50…` 或 AB-004 `43906509…` 充当修复版，也不把其他工作项的历史 APK 自动当成本轮交付 |
| iOS 功能增量 / I-FINAL 未交付 | `F-IMPL` | `ios/` 脚手架存在不等于功能实现；IA-002 的 9 项任务未实现、I-FINAL/I-TEST 未产出；iOS 强制项 `NOT_EXECUTED`；阶段 `TEST_FAIL`（实现交付）；不得用模拟器/Android 结果替代 |
| Android A-4 / A-TEST 未交付，且无 `FW-INJ-S/INJ-F` 可用 | `F-IMPL` / `APP-CI-AND`（已批准实现交付） | **v1.6 已交付并独立验证**；当次构建缺实现时：下降/紧急/`SW-GRD-02` 的驱动条件缺失，对应子项 `NOT_EXECUTED`，阶段 `TEST_FAIL`（验证未完成）；记录 A-4 实现交付缺项（`atest`/`src/atest`/接收器/action/校验/`skipCloudUpload`）；不得按可选设施豁免，也不得用参数/同缓存替代 |
| A-4 已交付但 A-TEST 未安装/未启用/服务或绑定不就绪 | 测试条件（`EXT-10`） | 记录具体条件（安装身份、`ATEST_ENABLE`、`MqtttService.current()`、`dev_id` 绑定），保持阻塞；按 §9.5 请求 `READY/SKIP/REASSESS`；不得把“已验证/可构建”写成当次可用或通过 |
| iOS `IOS-H-READING` 未交付，且无 `FW-INJ-S/INJ-F` 可用 | `APP-CI-IOS`（测试可测性依赖） | `IOS-ALM-02/03`、`IOS-GRD-02` 驱动条件缺失；对应子项 `NOT_EXECUTED`；阶段 `TEST_FAIL`（验证未完成）；请求 iOS 实现提供最小测试专用读取入口（默认关闭、Release/Archive 排除）；不得用宿主机/Android 结果替代 iOS 真机结论 |
| 普通报警开关 `zhendongalarm`/`xianglingalarm` 均为 0 | 测试条件/产品语义 | 记录既有值；`FIRE` 决策不产生铃声/震动/通知且不消耗 episode；需要用户可见副作用时经设定页置 1 并恢复；只以判定/事件/卡片观察时可给判定层结论，不判产品失败（紧急不受开关限制） |
| 帧级注入（`TEST_FEED_FRAME` cipher/plain、`IOS-H-FRAME`）未交付 | `APP-FRAME`（可选补充） | 宿主测试照常覆盖 F02–F14/F19 纯逻辑分支；仅“真机帧集成” `NOT_EXECUTED` 并披露；不据此判阶段失败，也不把宿主结果写成真机通过 |
| `INJ-S`/`INJ-L`/`INJ-F` 未交付（固件，非本轮手机交付） | `CHAIN`（§4.4） | 传感器真实判定/升温+无光/跨链路新事件 `NOT_EXECUTED` 并披露；不因此判手机 App 失败；若同时无 `APP-CI-AND`，则按“Android A-4 / A-TEST 未交付”行处置 M06 |
| 上传响应桩未交付 | `UPLOAD-STUB`（可选） | 宿主覆盖错误分类；真机桩分类 `NOT_EXECUTED`；真实服务只验证实际可用路径；2xx 只写受理 |
| 当次构建缺 A-3 实现 | `F-IMPL` / `APP-DIAG`（已批准实现交付） | **v1.6 已交付并独立验证**；当次构建缺实现时 `SW-MOB-DIAG-01-S`/`SW-HOST-01` 的 A-3 静态核查与 `SW-MOB-DIAG-01-D` 记 `NOT_EXECUTED`；记录具体实现交付缺项（四路径审计/通知审计/BLE 汇总）；阶段 `TEST_FAIL`（验证未完成）；不得以“诊断可选”豁免，也不得把 D4/D6 写成已测业务缺陷；取消 A-3 需实际范围决定 |
| A-3 已交付但稳定窗口/网关/通知条件未就绪 | `P-EXT`（`EXT-09`） | 按 §9.5 逐例请求操作者并等待 `READY`/`SKIP`/`REASSESS`；未确认前不判 `TEST_FAIL`；不等同缺实现，也不自动免除该用例；`SKIP` 仅豁免指定真机项并披露 |
| A-3 已交付且有诊断证据但 D4/D6 根因未定 | 诊断结论“未定”（A-3 范围） | 如实记录“未定”与证据，A-3 交付义务已履行；不判功能失败，不要求本轮修复未知根因；标准 Android 对照设备可选 |
| Mac SSH 认证缺失 | `P-EXT`（`EXT-01`） | 记录实际错误；按 §9.5 请求操作者；等待 `READY`/`SKIP`/`REASSESS`；未确认前不判 `TEST_FAIL`；不伪造构建/安装 |
| iPhone/签名条件缺失 | `P-EXT`（`EXT-02`） | 同上；iOS 真机项保持阻塞或按 `SKIP` 记 `NOT_EXECUTED` |
| 隔离测试账号/短信/MQTT 凭据缺失 | `P-EXT`（`EXT-03/04`） | 真实注册/登录/MQTT 部分 `NOT_EXECUTED` 或按 `SKIP`；本地校验/页面路径照常执行；不得用合成身份 2xx 写成真实用户通过 |
| 上传持久化回读未授权 | 用户既有决定（`EXT-05`） | 记 `NOT_EXECUTED` 并在报告披露；不重复索要；2xx 只写受理；不作为本阶段必需 |
| 物理刺激不可得 | 用户既有决定（`EXT-06`） | 不安排调温/调光/功耗；真实升温/无光/功耗项 `NOT_EXECUTED`/`APPROVED_DEFERRED` 并披露；不重复索要；不得用模拟替代真实物理结论 |
| 网关/传感器/服务不可达 | `P-EXT`（`EXT-07`） | 记录实际错误；相关链路用例 `NOT_EXECUTED` 或按 `SKIP`；不得以“端口开放/设备枚举”写成业务通过 |
| 用户未对必需项给出范围决定 | `P-EXT` | 按 §9.1 返回 `HUMAN_INPUT_REQUIRED`；不自行把必需项删除或改称通过 |
| 用户明确同意本阶段延期某项 | `SKIP` | 该项记 `NOT_EXECUTED`/`APPROVED_DEFERRED`，写依据与证明边界；不再列为同阶段必需退出条件；不得写成通过 |

### 9.7 不得追加的门槛 / 不得重新加回

- 平台字段级回读、HTTP 持久化证明、MQTT 业务认证、API 31+、9 台真实快照、双手机并发、iOS 后台固定节拍/循环响铃、真实升温/无光/功耗，均不是本设计在条件不足时自行追加的必需退出项；需要时由用户明确范围决定。
- **不得把交付包无法产生的外部输入追加为 FINAL 门槛**（非对齐/短头/尾块/重复块/低 MTU）；同时不得把 TEST/宿主分支结果写成 FINAL 真机通过；差异隔离不满足时相关项保持 `NOT_EXECUTED`，不得靠新增未授权硬件或修改捕获接口“凑”退出。
- **不得用参数变化、显式守护重置或同缓存复读替代 `SW-GRD-02`/`IOS-GRD-02` 的新读数恢复资格**；`y≠x` 是必要条件。
- **不得以 App 的观测行数/报警事件数反推或替代传感器是否发送**；传感器未上报只由 `S/P/y` 与网关目标值/转换判定。
- **A-3 是已批准实现交付，不得被“可选设施”条款豁免**；v1.6 已交付并独立验证（`TEST_PASS` 只覆盖诊断可复核/业务未变，D4/D6 根因未定）；当次构建缺实现记 `F-IMPL` 交付缺项，但不把 D4/D6 根因判成已测业务缺陷；稳定窗口属 `P-EXT`（`EXT-09`），诊断“未定”不构成功能失败，也不要求本轮修复未知根因。
- **A-4 同为已批准实现交付（v1.6 已交付并独立验证）**：当次构建缺实现记 `F-IMPL` 交付缺项；有实现但 A-TEST 未安装/未启用/服务或绑定不就绪记具体测试条件（`EXT-10`），不得把“已验证/可构建/已设计”写成当次可用或通过；A-TEST 结论只标 `L2a`（App 读取级；AA-007 称 `L1`），不得写成 BLE/433/传感器/真实链路或 A-FINAL 通过；“仅服务实例重建”复位分支平台不可达记 `NOT EXECUTED`；注入时间/重复语义按 R11、副作用归因按 R12/§4.3.2.1。
- **A-1–A-4 的独立验证 PASS 不等于完整 Android 功能矩阵通过**：各结论只覆盖其工作项、源码提交与实际字节；本设计 §6 的其余强制用例仍须在当次 A-FINAL/A-TEST 上执行。
- 普通报警开关全 0 时的副作用缺失属产品语义，不判缺陷；需要用户可见副作用时先置 1 并恢复。
- 标准 Android 对照设备、通知可见性对照为可选补充，不作为本阶段退出条件。
- 已批准 `SKIP` 的项不得在同阶段重新列为必需；也不得把未执行项计为 PASS。
- 阶段 PASS 仅覆盖当前适用用例与判据；不得写成整体产品/真实服务/未测设备通过。

---

## 10. 证据规范

### 10.1 目录与命名

- 执行证据：`evidence/sw_mobile_<UTC>/`
  - `00_scope_versions.txt`：仓库 HEAD/工作区、两 App 源码提交、构建命令/工具、A-FINAL/A-TEST（`atest`）APK 与安装身份、iOS 工程/签名/安装身份、传感器/网关/服务身份、时间窗。
  - `android/`：`10_device.txt`、`11_install.txt`、`11a_atest_identity.txt`（A-TEST 源码提交/构建命令/APK 摘要/版本/签名/安装回退）、`11b_atest_enable_feed.log`（`ATEST_ENABLE`/`ATEST_FEED` 与 `seq`）、`12_logcat_*.txt`、`13_ui_*.xml`、`14_screencap_*.png`、`15_dumpsys_vibrator_*.txt`、`16_dumpsys_audio_*.txt`、`17_dumpsys_notification_*.txt`、`18_prefs_*.xml`、`19_db_*.sqlite`、`20_case_<ID>.md`、`21_afinal_exclusion_scan.txt`（A-FINAL 无 `atest` 包/接收器/action）。
  - `ios/`：`30_device.txt`、`31_build_sign.txt`、`32_install.txt`、`33_device_log_*.txt`、`34_screen_*.mp4/png`、`35_notification_*.txt`、`36_db_*.sqlite`、`37_case_<ID>.md`。
  - `joint/`：`40_sensor_com43_*.log`、`41_tinj_p_*.txt`、`42_gateway_*.txt`、`43_event_<uid4>_<mode>.md`、`44_sr_*`（可选）、`45_restore.txt`。
  - `90_verdict.yaml`：逐用例 `pass/fail/not_executed` + 期望/实际 + 证据路径。
- 正式报告/设计：`artifacts/`，并在 `file_manifest.txt` 登记。
- 原始证据按仓库规则保留；不在正文回显口令、密钥、完整手机号、AES 密钥、SSH/DB 凭据。

### 10.2 每例必须保存

1. **版本/身份**：仓库 HEAD、两 App 源码提交/构建命令/A-FINAL/A-TEST/I-FINAL/I-TEST 的 APK 或包摘要/签名/version；设备/UDID/OS；传感器镜像/`BOOT uid`/`Verify OK`/测试设施；网关 MAC/`GwID`/`devCount`/`valueSize`/MTU；服务只读状态。
2. **刺激**：注入层（INJ-S/INJ-L/INJ-F、cipher/plain/reading）、模式/值/`TINJ`、参数修改前后、守护状态、点击/注入/读取时刻、网络/权限/通知/音量/勿扰状态、触发前 `C_old`。
3. **原始观测**：Android 整窗 logcat、dumpsys、UI dump/截图、DB 副本；iOS 设备日志/录屏/截图、DB/UserDefaults 副本；COM43 原始字节+时间戳、`.sr`（若用）。
4. **判据表**：逐项“期望/实际/pass/fail/not_executed/blocked(P-EXT)”，不得只写总结。
5. **清理/恢复**：停止注入、恢复发布固件 `Verify OK`/无 `TINJ`、恢复 App 参数/权限/网络/绑定、关闭采集、记录保留/清理的测试数据。
6. **关联**：`uid4`、交付/测试包、传感器镜像、网关身份、时间窗、`C_old/P_new/y`、证据路径。

### 10.3 关联模板

```text
uid4=<BOOT uid 前 4B>
artifact=<A-FINAL|A-TEST|I-FINAL|I-TEST + versionCode/Name 或 Bundle/版本/构建号 + APK/app sha256 + 源码提交 + 签名摘要>
sensor_build=<axf/hex sha256 + Verify OK + 测试模式 INJ-S/INJ-L/INJ-F>
gateway=<BLE MAC/identifier + name + GwID + devCount + valueSize + mtu>
window=<start/end + timezone + 分段说明>
pre_trigger_cache=<C_old T/H + 读取时刻 + 读取结果>
stimulus=<layer=reading/cipher/plain|INJ-S/INJ-L/INJ-F, mode, inj_t, inj_h, light, force, once/hold, 注入/读取/点击时刻, 参数前后, y≠x序列>
sensor_evidence=<TINJ/P/S 行原文 + k + y 发送结果>
app_evidence=<日志 id/T/H + link_state/终态 + UI/DB + 触发后读取时刻>
alarm_evidence=<vibrator/audio/notification/录屏 + 时间戳>
transition=<C_old → 触发 → P_new 是否成立 + 未成立原因/迟到值归因>
verdict=<pass/fail/not_executed/blocked(P-EXT) + 逐项依据 + 类别 F-DEF/F-IMPL/P-EXT>
```

### 10.4 证据边界

- App 日志/本地库/UI 证明 App 消费与用户可见结果；不证明平台/云端持久化。
- `dumpsys vibrator/audio`/iOS 录屏证明系统层面当前状态；不证明用户实际听到/感到。
- `link_state=DATA_OK` 证明一次读取终态；不证明传感器在线或物理采样时刻。
- 缓存值不是新物理采样；注入值不是物理量；App 注入不证明 BLE/433/网关。
- **同值缓存复读按 IC-002 §7 形成新观测**：App 的观测行数/`alarm_events` 计数不证明 RF 是否发送，也不能作为“未上报”的必要条件或反证；传感器未上报只由 `S/P/y` 与网关目标值/转换判定（`SW-NF-03`）。
- **INJ-S 证明真实判定；INJ-F 只证明后续传输与 App 行为**；两者都不能证明物理响应。
- **注入 cipher/plain 不证明 AES 解密成功或 BLE 传输**；解密与传输只能由真实 BLE 证据证明。
- **A-TEST/I-TEST 的证据只对其字节有效**；不能推断 A-FINAL/I-FINAL 行为。
- **`C_old → P_new` 的缓存转换是网关接收的间接证据**；网关无独立 RF 日志时不得写成直接收包。
- 网关无版本回读；不得推断网关固件版本。
- HTTP 2xx 只表示受理；MQTT CONNACK rc 与 TLS 分别判定；隔离桩结果不等于真实服务通过。

---

## 11. 风险、未决与交接

| ID | 事项 | 当前状态/影响 | 处置/责任 |
|---|---|---|---|
| O-MOB-01 | Android 当次 A-FINAL 身份/安装（v1.6） | 当前产品源码 `7d2943e` 已有 A-FINAL(debug) `cd8c1d49…7213` / release `d016e14e…`，A-FINAL 无测试入口；但打包非确定性与各工作项历史字节并存，**完整功能矩阵尚未在当次 A-FINAL 上执行** | Android 实现/测试：当次重新构建并从设备回读实际 `base.apk` 摘要；测试按 §6 在当次字节上复跑；不以历史工作项摘要作为交付门槛 |
| O-MOB-02 | iOS 功能增量/I-FINAL 未交付（`F-IMPL`） | `ios/` 脚手架（IIMPL-001，树 `dd669bb`）存在，IOS-SCAFFOLD-D01 修复未重建；IA-002 的 9 项任务未实现；I-FINAL/I-TEST 与 `IOS-H-READING` 未交付，iOS 全部功能用例 `NOT_EXECUTED` | iOS 实现：按 IA-002/`ios_tasks.yaml` 交付增量、夹具与构建；产出构建/签名/安装记录 |
| O-MOB-03 | Mac SSH 认证/主机身份（`P-EXT`/`EXT-01`） | 环境记录显示本次无可用认证 | 按 §9.5 限时核验并请求操作者；不写凭据；不直接判 TEST_FAIL |
| O-MOB-04 | iPhone/签名条件（`P-EXT`/`EXT-02`） | 型号/OS/UDID/配对/开发者模式/Team/证书/描述文件未确认 | 按 §9.5 请求操作者/Apple 账号持有者；未确认前不判 TEST_FAIL；冲突提交产品决定 |
| O-MOB-05 | 传感器 INJ-S/INJ-L/INJ-F 测试构建/发布排除（`CHAIN`，§4.4） | 未提供：传感器真实判定、升温+无光、跨链路新事件无法证明；若同时无 App 读取级输入，M06 下降/紧急也缺驱动 | 固件/嵌入式按 §4.3.1 提供时使用并记录镜像；无则相关链路项 `NOT_EXECUTED` 并披露，**不判手机 App 失败**；若 M06 无任何受控输入，则按 `APP-CI` 缺口处置 |
| O-MOB-06 | Android A-TEST 读取级/帧级注入与上传桩（§4.4） | 读取级 (`APP-CI-AND`) 已交付并独立验证（`7d2943e`/`8f94aa71…49bf`），是 M06 下降/紧急、A-2 新值恢复的必要条件；帧级 (`APP-FRAME`) 与上传桩 (`UPLOAD-STUB`) 仍为可选补充 | 当次构建按 `SW-CI-01`/`SW-CI-02` 复核；A-TEST 未安装/未启用/服务或绑定不就绪 ⇒ `EXT-10` 记录并保持阻塞；帧级/桩未提供 ⇒ 仅对应真机集成未执行，宿主分支照常；A-FINAL 排除测试入口 |
| O-MOB-15 | iOS I-TEST 读取级/帧级注入（§4.4） | 读取级 `IOS-H-READING`（IA-002）是 iOS DROP/EMERGENCY/`IOS-GRD-02` 的必要条件，尚未交付；`IOS-H-FRAME` 为可选补充 | 读取级未提供且无 FW INJ ⇒ 相关子项 `NOT_EXECUTED`、阶段验证未完成；帧级未提供 ⇒ 宿主覆盖 F02–F14/F19 纯逻辑，真机帧集成未执行；Release 排除 |
| O-MOB-16 | FINAL 不可达外部输入（R6） | 非对齐/短头/尾块/重复块/低 MTU 等真实网关不产生，FINAL 无入口 | 按 §9.2.1 用 TEST/HOST 分支 + 差异隔离归属；不要求 FINAL 复现，不写成 FINAL 真机通过；差异隔离不成立则对应项 `NOT_EXECUTED` |
| O-MOB-17 | 守护恢复新读数（R7） | 参数/同缓存不能替代 `y≠x`；无受控输入时 `SW-GRD-02`/`IOS-GRD-02` 无法执行 | 按 §6.6 使用读取级受控输入或 FW INJ；否则 `NOT_EXECUTED` 并作为验证缺口披露 |
| O-MOB-18 | Android A-3 诊断交付（R10，v1.6 已交付） | 已交付并独立验证 `TEST_PASS`（`34868dc`；审计可复核、业务行为未变；D4/D6 根因仍“未定”） | 当次构建复核；缺实现 ⇒ `F-IMPL` 交付缺项（不判 D4/D6 业务缺陷）；稳定窗口未就绪 ⇒ `P-EXT`（`EXT-09`）；有证据但根因未定 ⇒ 如实“未定”，不要求本轮修复；取消 A-3 需范围决定 |
| O-MOB-19 | Android A-4 `APP-CI` 交付与使用（v1.6 已交付） | 已交付并独立验证 `TEST_PASS`（`7d2943e`/`8f94aa71…49bf`）；“仅服务实例重建”复位分支平台不可达 `NOT EXECUTED`，测试数据按授权保留 | 当次构建按 `SW-CI-01`/`SW-CI-02` 自校验（含同秒/递增/递减、重复/并发、进程死亡复位；服务实例重建以静态核查披露）；A-TEST 只标 `L2a`（App 读取级；AA-007 称 `L1`）；副作用归因按 §4.3.2.1；测试后按 `EXT-10`/§8 重装 A-FINAL 并回读身份 |
| O-MOB-20 | 当前对象身份刷新（v1.6） | AB-003/AB-004 仅历史对照；`7d2943e` 的 A-FINAL/A-TEST 候选已产出；iOS 脚手架在位但未重建；Mac 22 被拒 | 执行前按 §3 重新核验并记录当次 A-FINAL/A-TEST 实际字节/安装身份；不以本设计中的身份记录替代当次检查 |
| O-MOB-07 | 隔离测试账号/短信/网关 `mac_addr`/MQTT 凭据/上传授权（`P-EXT`/`EXT-03/04/05`） | 未落实 | 按 §9.5 限时核验并请求操作者/产品/平台；无则对应真实路径 `NOT_EXECUTED` 或按 `SKIP`；合成身份不证明真实归属 |
| O-MOB-08 | 传感器/网关在线与链路（`P-EXT`/`EXT-07`） | 适配器在位，板上电/UART1/镜像/网关供电/BLE/433 未核验 | 测试执行限时确认；记录实际；不可达则链路用例 `NOT_EXECUTED` 或按 `SKIP`；未确认前不判 TEST_FAIL |
| O-MOB-09 | FX2 连接串 2.11 vs 配置 2.32 | 可能变化 | 使用当次枚举；更新证据；不猜地址 |
| O-MOB-10 | 平台字段级回读/持久化 | 用户既有“不用回读”决定；未授权 DB 直连 | 不作为本阶段必需；需要时由用户明确授权；2xx 只写受理 |
| O-MOB-11 | iOS 后台/锁屏/声音/震动限制 | 平台限制；不能保证 Android 式循环 | 按实际记录；不写成缺陷；产品如需更强告警另行决定 |
| O-MOB-12 | Android P-09/P-08/P-10/P-13 | 当前已知行为；AA-007 本轮不修 | 记录为观察/已知限制；不作为本轮新增强制；若产品决定修复，另立任务与判据 |
| O-MOB-13 | API 31+/9 台真实/双手机并发 | 现无设备/条件 | 明确 `NOT EXECUTED`；静态/构造只作补充，不写真实通过 |
| O-MOB-14 | 1200+ 历史证据/旧结论 | 只对旧版本 | 不复用为本轮通过；只作缺陷复现/回退对照 |

---

## 12. 设计自检

- [x] 每个强制用例都有目标来源、被测版本/交付包、前置、刺激、观察点、判据、证据与清理。
- [x] 覆盖 Android M01–M10、D1–D6；iOS M01–M10 对等；正常/异常/边界/重复/取消/守护/重启/上传/通知/权限/后台/回归。
- [x] Android A-1/A-2/A-3/A-4 与 iOS IA-002 的停止/静音、episode、诊断、受控读数、警报判定、静音、守护、上报/上传逐项有可执行判据。
- [x] **v1.4**：§4.3.2 的 `APP-CI` 已对齐 AA-007 rev 7.0 A-4 实际契约（`atest`/`src/atest`、`ATEST_ENABLE`/`TEST_FEED_READING`、参数/校验/时间窗/`seq`/`skipCloudUpload`/`L2a`）；§4.4 将 Android `APP-CI-AND` 列为已批准实现交付、iOS `APP-CI-IOS` 仍为待交付；新增 `SW-CI-01`/`SW-CI-02`、`EXT-10` 与 A-TEST/A-FINAL 身份/恢复要求；同步 `SW-VER-03`/`SW-BLD-01`/`SW-BLD-02`/`SW-HOST-01`/§9.2/§9.6/§9.7/§10/§11 的表述，未新增产品功能门槛。
- [x] 真实环境优先；L0/L1a/L1b/L2a/L2b 分层与证明边界明确（固件注入 L1a/L1b 与 App 读取级 L2a 分字典，见 §4.1 对照）；受控输入位于产品输入边界；不直接写 DB/伪造发送/绕过业务。
- [x] **R1**：§9 区分 `F-IMPL`/`F-DEF`/`P-EXT`；外部前置先限时核验再按 `test_item_id/title/missing_condition/operator_action` 请求并等待；`READY` 后复检、`SKIP` 仅记指定项 `NOT_EXECUTED` 并披露、`REASSESS` 不等于就绪/跳过；无本轮 `SKIP` 记录时不得自行豁免；删除“未确认外部条件即 TEST_FAIL”的通用路径。
- [x] **R2**：§4.2 把判定前采样注入（INJ-S，证明真实判定）与判定后强制发送（INJ-F，仅证明后续链路）分开；§4.3 逐设施给出启用/排除、作用层、触发/切换/超时、`TINJ/P/S/y` 观察；NORM/下降明确说明只能由 INJ-F 到达手机且不证明资格；下降时间窗与无污染基准见 §6.3.1；没有“未满足资格却期待 P/新缓存”的用例。
- [x] **R3**：§5.2 增加触发前 `C_old` 校验、有界可区分值序列、三条同时条件、重试/迟到值归因、Android/iOS 分会话与“网关无 RF 日志⇒间接证明”；§5.4 分段采集错过转换时只给局部缓存结论；固定同值命中旧缓存不能判新事件 PASS。
- [x] **R4**：§3.5/§6.1/§7.1/§9 明确 A-FINAL/A-TEST、I-FINAL/I-TEST 身份与排除；A-TEST/I-TEST 结论不跨字节移交；受影响路径在交付包复测或保持未执行；保留默认关闭测试代码须有范围决定与设计依据，执行者不得放宽。
- [x] **R5**：§6.2.1/§7.3.1 给核心子项独立编号，逐项指定入口（真实 BLE、`A-TEST/I-TEST cipher/plain`、宿主）、输入字节/MTU、唯一期望终态、观察与超时；区分 `READ_INCOMPLETE`（读回调非对齐/长度不足）与 `READ_INVALID`（直接解密器 `CIPHERTEXT_NOT_ALIGNED`/短头/解密异常）；上传异常用授权隔离桩或宿主单测，不修改既有服务，不把桩当真实服务。
- [x] **R6**：§6.2.1/§7.3.1 为每个子项标注 `FINAL/TEST/HOST/UNREACH` 退出地位；§9.2/§9.3 按 A/B/C 分层；§9.2.1 给出“同源、差异仅测试入口、FINAL 无入口、FINAL 真实路径通过、分支终态一致”的差异隔离规则；FINAL 不再强制不可达非法输入；§4.4 明确设施必要性与来源（`APP-CI`/`APP-FRAME`/`CHAIN`/`UPLOAD-STUB`/`APP-DIAG`），不以统一 F-IMPL 把所有请求变成产品缺陷。
- [x] **R7**：§4.2.3 明确参数不改变 `(T,H)`；§6.6 拆分 `SW-GRD-01-A`（同缓存局部结论）与 `01-B`/`SW-GRD-02`（`x→停止→y≠x→floor→启动→消费 y`）；§8.3/§9.7 禁止用参数/同缓存替代新读数恢复；对应 A-2 关闭期间接收新值/开启后保留资格。
- [x] **R8**：§6.2 `SW-NF-03` 仅以 `S/TINJ`、`r=0`、无新 `P/y`、网关无目标值/转换为判据；App 同值观测按 IC-002 §7 允许；新增 `SW-NF-04` 独立验证 App 正常不误报；§5.2/§6.3.1/§10.4 明确缓存复读多条基准与“不以未发送推断无历史行”。
- [x] **R9**：`SW-RD-F14`/`IOS-RD-F14` 给出精确字节、两次本地消费、最终 1 行/后块值、0 批转发与唯一终态；`IOS-RD-F10` 改为“N=2 期望 48 B、实际 32 B → `READ_INCOMPLETE/LENGTH_MISMATCH`”，明确 iOS 无 `MTU_TOO_SMALL`，Android MTU 项保留在 Android；边界/退出表同步。
- [x] **R10**：§4.3.4/§4.4/§6.1/§6.8/§9.1–9.7/§11/§13 把已批准 A-3 与新请求测试设施分开：A-3 列为 `APP-DIAG` 已批准实现交付，恢复静态（`SW-MOB-DIAG-01-S`/`SW-HOST-01`）与真机（`SW-MOB-DIAG-01-D`）证据义务；未交付 `F-IMPL` / 稳定窗口 `P-EXT`（`EXT-09`）/ 根因未定三态在各表一致；功能报警通过不再自动解除 A-3 交付；D4/D6 “未定”不判业务缺陷；取消 A-3 需范围决定。
- [x] **R11**：§4.3.2 行/点 4、§6.1 `SW-CI-01` ④a/④b/④c/⑦、`SW-CI-02`、§6.3/§6.6 使用约定统一——`time_sec` 同秒重放与递增合法、只有递减（或超窗）拒绝；重复普通值按 A-2 同一 episode 不产生第二次普通副作用、紧急每读提醒；`seq` 仅关联不许升为去重键；补服务重建未重新 `ATEST_ENABLE` 被拒检查；不新增产品去重规则。
- [x] **R12**：§4.3.2 点 5、新增 §4.3.2.1、§6.1 `SW-CI-01` ⑥/`SW-CI-02`/矩阵注——通过条件限定为注入事件自身的因果副作用；给出注入前基线、来源区分（`mac_addr` 分支/`seq`/日志）、测试读数未入待发箱且无对应 `/upload_data` 的分别核对；窗口自然流量不判注入失败/通过，污染 trial 重试；保留 `skipCloudUpload=false` 生产调用点回归；不以整窗静默代替。
- [x] **R13**：§2.1 注与头部结论 2 明确 AB-003/AB-004 仅历史对照，正式安装/回装按当次 A-FINAL/A-TEST 身份；`test_environment_plan_mobile.md` 的 P3/§6.1 同步改为当次交付身份、四项交付与 `ATEST_ENABLE`/服务重建复位/绑定/服务状态/测试后回装，不要求新包匹配旧摘要 `43906509…`。
- [x] **N1**：§4.1 拆分 `L2a`（App 读取级）/`L2b`（App 帧级）并给出与 AA-007 “L1”及环境计划 L0–L9 的字典对照；§7 引言改为 `ios/` 脚手架已存在、修复未重建、功能增量未交付；全文 A-TEST 证据标签统一为 `L2a`，证据同时写 reading/cipher/plain、包身份与证明范围。
- [x] **v1.6 上游同步**：§2.1/§2.2/§6.1/§11 记录 Android A-1–A-4 已交付并独立验证、当前产品源码 `7d2943e` 的 A-FINAL/A-TEST 实际字节与各验证限制；§4.3.2 记录 A-4 已验证事实、`dev_id` 大小写、类型错误原因串、服务实例重建复位 `NOT EXECUTED`、测试数据保留；§6.3/§6.4/§6.6 增加普通报警开关 0/0 的执行前置；§7/§7.3.1/§9.3 对齐 IA-002（I-FINAL/I-TEST、`IOS-H-READING`、`IOS_TEST_FIXTURE`、`-itest`、空密文 `READ_INVALID`）、新增 `SW-RD-F19`/`IOS-RD-F19`；未新增产品功能门槛，未把独立验证 PASS 写成完整功能矩阵通过。
- [x] **R14**：§6.2.1 将 Android 读回调空密文拆为 `F19a`（`value=null` → `READ_INCOMPLETE`/`LENGTH_NOT_ALIGNED`，`unaligned(0)`，不解密）与 `F19b`（非 null `ByteArray(0)` → `CIPHERTEXT_NOT_ALIGNED`/`READ_INVALID`，AES 前 `isEmpty()` 拒绝），给出各自入口/调用顺序/终态/无副作用断言；宿主验证必须从回调入口分别构造 `null`、`ByteArray(0)`、17 B 非对齐值，不得只断言终态映射或直接 `unaligned(0)`；§7.3.1/§8.1/§8.2/§9.2/§9.2.1/§13.6 同步 F19 范围与两端差异披露；保留 `TEST`+`HOST`、真实外部 `UNREACH`，不要求 A-FINAL 制造空值，不改产品代码。
- [x] 跨专业联合用例写明目标来源、版本、刺激入口、各端观察点、关联标识/载荷/时间窗、通过判据、责任边界；接收端先就绪；串行分段采集可执行且不阻塞后序。
- [x] 退出准则只汇总当前有效范围内的强制用例；平台回读、API 31+、9 台、双手机、iOS 后台保证、调温/调光/功耗等未擅自追加；已披露已知行为不扩成新门槛；已批准 `SKIP` 不重新加回。
- [x] 未安排调温/调光/功耗；未修改产品源码/网关/服务；未创建下游流程节点或第二份任务清单。
- [x] 新增/修改文件按 `file_manifest.txt` 路径/状态/用途登记；提交前回读实际文件。

---

## 13. 评审意见关闭记录（R1–R10 保留；v1.4 设施契约对齐；v1.5 R11–R13/N1 修订；v1.6 上游事实同步；v1.7 R14 修订）

### 13.1 v1.1 已关闭项（R1–R5，保留）

| 意见 | 关闭位置 | 关闭依据 |
|---|---|---|
| R1 外部条件与实测缺陷判定冲突 | §9.1–9.7、§11 | 引入 `F-IMPL`/`F-DEF`/`P-EXT` 三类；`P-EXT` 先限时核验再按项请求 `READY/SKIP/REASSESS`；删除“未确认外部条件即 TEST_FAIL”；无 `SKIP` 记录不得豁免；跳过项不重新加回、不计 PASS |
| R2 注入层次/资格/触发不闭合 | §4.1、§4.2.1–4.2.4、§4.3.1、§6.2（DSP-02/NF-01/NF-03）、§6.3、§6.3.1 | 拆分 INJ-S（判定前，证明真实判定）与 INJ-F（判定后，只证明后续链路）；引用 `fw_core.c` 判定顺序说明 NORM/34.9/32.0 自然不会上报；给出设施启用/切换/超时/观察；`SW-DSP-02`/`SW-NF-01` 改用 INJ-F 并明示边界；新增 `SW-NF-03`（自然不上报）与 `SW-ALM-04`（升温+无光）、`SW-ALM-05`（边界）；`SW-ALM-02` 给出时间窗与无污染基准 |
| R3 固定载荷/分段不足以认定新事件 | §5.2、§5.4、§5.5、§8.3、§10.3/10.4 | 触发前 `C_old` 校验且 `P_new ≠ C_old`；有界可区分值序列；三条同时条件（`P/y` 已知 + 触发后读到 `P_new` + 触发前已读不同值）；重试/迟到值归因；Android/iOS 分会话；“网关无 RF 日志 ⇒ 缓存转换间接证明”；分段错过转换只给局部结论 |
| R4 测试包与最终候选身份矛盾 | §3.5、§4.3.2/4.3.3、§6.1（VER-03/BLD-01/BLD-02/HOST-01）、§7.1（BLD-01/BLD-02）、§9、§11 | 定义 A-FINAL/A-TEST、I-FINAL/I-TEST；交付验收用 FINAL；测试包结论逐条标注且不跨字节移交；受影响路径在 FINAL 复测或保持 `NOT_EXECUTED`；交付包排除测试入口/夹具并提供扫描证据；保留默认关闭代码需范围决定 |
| R5 非法帧等缺少可执行触发接口 | §4.3.2/4.3.3、§6.2.1（F01–F19）、§7.3.1、§6.7（UPL-01）、§8.1、§9 | 核心子项独立编号并逐项指定入口、输入、唯一期望终态、观察、超时；区分 cipher/plain/reading 层与可证明范围；`READ_INCOMPLETE`/`READ_INVALID` 按入口分开；上传异常用授权隔离桩或宿主单测，不修改既有服务；无法在真机触发的子项明确 `NOT_EXECUTED` 与替代边界 |

### 13.2 v1.2 新增关闭项（R6–R9）

| 意见 | 关闭位置 | 关闭依据 |
|---|---|---|
| R6 FINAL 强制门槛与可达入口冲突 | §4.4、§6.2.1、§7.3.1、§9.2、§9.2.1、§9.3、§9.4、§9.6、§9.7、§11 O-MOB-05/06/15/16 | 子项标注 `FINAL/TEST/HOST/UNREACH`；FINAL 只承担真实可达终态；非对齐/短头/尾块/重复块/低 MTU 不在 FINAL 强制；新增差异隔离五条件与唯一结论表述；设施按 `APP-CI`/`APP-FRAME`/`CHAIN`/`UPLOAD-STUB`/`APP-DIAG` 分类，不以统一 `F-IMPL` 扩大产品缺陷。“FINAL 无钩子 + TEST 帧测通过 + 真实链路正常”示例在 §9.2.1 闭环 |
| R7 守护恢复被参数变化替代 | §4.2.3、§6.6、§8.3、§9.2 C、§9.7、§11 O-MOB-17 | `SW-GRD-01` 拆 A（同缓存局部）/B（`y≠x` 无副作用）；`SW-GRD-02` 明确 `x→停止→y≠x→floor→启动→消费 y` 的时序与证据；参数/同缓存只给局部结论，不得补足；对应 A-2 关闭期间新值与开启后资格 |
| R8 不上报用例与缓存观测语义冲突 | §5.2、§6.2 `SW-NF-03`/新增 `SW-NF-04`、§6.3.1、§8.2、§8.3、§10.4 | 传感器侧只以 `S/r=0`、无新 `P/y`、网关无目标值/转换为判据；App 允许同值观测与门控；App 正常不误报独立成例；下降窗口允许同值复读多条候选基准并记录实际值/时间，不以“未发送”推断“无历史行” |
| R9 重复 ID/iOS MTU 判据不唯一 | §6.2.1 `SW-RD-F14`、§7.3.1 `IOS-RD-F14`/`IOS-RD-F10`、§8.1、§8.2、§9.2 B、§9.3 B | F14 固定“2 台绑定 + N=2 同 ID 块”（否则先触发 `COUNT_MISMATCH`）、精确字节、2 次本地消费、最终 1 行后块值、0 批转发与唯一终态；iOS F14 同构；iOS F10 改为实际返回 32 B/期望 48 B → `READ_INCOMPLETE`（reason 若存在必须为 `LENGTH_MISMATCH`），明确无 `MTU_TOO_SMALL`；Android MTU 项保留；边界/退出同步 |

### 13.3 v1.3 新增关闭项（R10）

| 意见 | 关闭位置 | 关闭依据 |
|---|---|---|
| R10 已批准 A-3 被误归为可选设施、退出规则不一致 | §4.3.4、§4.4、§6.1 `SW-HOST-01`、§6.8 `SW-MOB-DIAG-01-S/-D`、§9.1、§9.2 C、§9.4、§9.5 `EXT-09`、§9.6、§9.7、§11 `O-MOB-18` | A-3 与测试设施分开，列为 `APP-DIAG` 已批准实现交付（`android_tasks.yaml` `dengbei14/android/alarm-diagnostics/v1`）；未交付 ⇒ `F-IMPL` 交付缺项（不判 D4/D6 业务缺陷），已交付但稳定窗口未就绪 ⇒ `P-EXT`（`EXT-09`），有证据但根因未定 ⇒ 如实“未定”；三态在各表一致；取消 A-3 需范围决定，不由测试方案降级；标准 Android 对照可选 |

- v1.3 只修改本测试设计文件；未执行产品验证，不存在新的 PASS、缺陷修复或设备在线声明。
- 修订后按原流程重新独立评审；本表是关闭依据索引，不代替评审结论。

### 13.4 v1.4 修订记录（2026-12-01，非新评审意见）

> v1.4 不新增或重开评审意见；R1–R10 的关闭结论保留。本次修订原因是上游 `artifacts/android_architecture.md` AA-007 rev 7.0 已把测试设计所需的读取级 `APP-CI` 落为已批准实现任务 A-4，原 §4.3.2 的“请求的最小接口”需与实现契约对齐，否则执行者按旧参数无法驱动；同时对象身份事实已变化。

| 变更项 | 位置 | 依据 | 验证范围 |
|---|---|---|---|
| `APP-CI` 契约对齐 A-4：`atest` 构建类型、`app/src/atest/`、`ATEST_ENABLE` → `TEST_FEED_READING`（`dev_id/t_x10/h_x10/time_sec/seq`）、默认关闭、绑定/服务/时间窗校验、`skipCloudUpload=true`、L1 | 头部结论 4、§2.1、§4.3.2、§4.4 | AA-007 rev 7.0 §A-4、D-53–D-58；`android_tasks.yaml` `dengbei14/android/controlled-reading-input/v1` | 静态设计核对；未安装/未启用/未注入 |
| Android `APP-CI` 分类由“测试可测性依赖”改为“已批准实现交付”：未交付 ⇒ `F-IMPL`；已交付但 A-TEST 未安装/未启用/服务或绑定不就绪 ⇒ 记录条件并阻塞（`EXT-10`） | §4.4、§9.2 A/C、§9.6、§9.7、§11 O-MOB-06/O-MOB-19 | 同上；与 A-3 三态处理保持同构 | 静态设计核对 |
| 新增 `SW-CI-01`（宿主/静态设施自校验）与 `SW-CI-02`（真机启用/注入/恢复）；扩展 `SW-HOST-01`、`SW-BLD-01`、`SW-BLD-02`、`SW-VER-03` 的 A-4 检查项 | §6.1、§9.2 A/C | A-4 验收条款；不新增产品功能门槛，只验证设施本身与交付包排除 | 静态设计核对 |
| 新增 `EXT-10`：A-TEST 安装/回装与测试数据处置 | §9.5、§9.6、§11 | A-4 要求测试数据保留/清理与卸载需授权/人工确认 | 静态设计核对 |
| 刷新对象身份：AB-004 `43906509…b689` 候选在位、设备仍 AB-003 `80232c50…de4b`、两者均不含 A-1..A-4；`ios/` 脚手架存在但未重建、功能增量未交付；Mac 22 被拒 | 头部、§2.1、§2.2、§7.1、§11 O-MOB-01/02/20 | `artifacts/test_environment_plan_mobile.md`（2026-12-01）、`evidence/test_env_plan_20261201/checks.txt`、`artifacts/ios_implementation.md`、`artifacts/ios_scaffold_fix.md` | 环境记录引用；本能力未连接设备/Mac |

- v1.4 未修改任何产品源码、网关/服务/固件、其他角色工件；未构建、安装、注入或执行任何用例；未产生新的 PASS/FAIL 或设备在线声明。
- 修订后应按原流程重新独立评审；评审重点为 §4.3.2/§4.4/§6.1/§9.2/§9.6/§9.7/§13.4 与 A-4 契约及既有 R1–R10 的一致性，不要求重做已关闭用例设计。

### 13.5 v1.5 修订记录（2026-12-01，R11–R13/N1 关闭索引）

> v1.5 回应 `artifacts/test_design_review_mobile.md` 的 `TEST_DESIGN_REWORK`（R11/R12/R13/N1）。只修正设施判据、副作用归因、环境身份门槛与层级/事实表述；不重建用例矩阵、不新增产品功能门槛、不改产品业务规则；R1–R10 及 v1.4 结论保留。

| 意见 | 关闭位置 | 关闭依据 |
|---|---|---|
| R11：`SW-CI-01` 把合法时间序列和重复广播列为必须拒绝 | §4.3.2 表内 `TEST_FEED_READING` 行与点 4、§4.4 判定原则、§6.1 `SW-CI-01` ④a/④b/④c/⑦与矩阵注、`SW-CI-02`、§6.3/§6.6 使用约定、§11 O-MOB-19 | 同秒重放与递增且在 `[now−3600,now]` 内合法、只有递减/超窗拒绝；重复普通值按 A-2 同一 episode 无第二次副作用、紧急每读提醒；`seq` 仅关联；补服务重建未重新 `ATEST_ENABLE` 被拒；与 AA-007 A-4 第 374/386 行一致，不新增去重规则 |
| R12：`SW-CI-02` 把注入入口无链路副作用写成整窗无流量 | §4.3.2 点 5、新增 §4.3.2.1、§4.4 判定原则、§6.1 `SW-CI-01` ⑥/`SW-CI-02`/矩阵注 | 通过条件限定为注入事件因果副作用；给出注入前基线、来源区分、测试读数未入待发箱与无对应上传的分别核对；自然流量不判注入失败/通过，污染 trial 重试；保留 `skipCloudUpload=false` 生产回归；服务在线仍可执行 x→y 序列 |
| R13：环境安装/回装门槛锁定未修复的 AB-004 | §2.1 注、头部结论 2、§6.1 `SW-VER-03`/`SW-BLD-01`；`test_environment_plan_mobile.md` 头部/§0/§3/§4/§5 P0/P3/§6.1/§7/§9/§11 | AB-003/AB-004 仅历史对照；P3/§6.1 按当次 A-FINAL/A-TEST 交付身份、四项交付、`ATEST_ENABLE`/服务重建复位/绑定/服务状态与测试后回装；不再要求新包匹配 `43906509…` |
| N1：iOS 事实与层级字典残留 | §4.1 表与新增对照注、§7 引言、§6.3/§6.6/§10/§11 证据标签 | `ios/` 脚手架已存在（修复未重建、功能增量/`TestFixture` 未交付）；新增 `L2a`（App 读取级）/`L2b`（帧级）并对照 AA-007 `L1` 与环境计划 L0–L9；证据统一写层/reading/cipher/plain/包身份/证明范围 |

- v1.5 未修改任何产品源码、网关/服务/固件、其他角色工件；未构建、安装、注入、烧录、连接设备/Mac 或执行任何用例；未产生新的 PASS/FAIL、缺陷修复或设备在线声明。
- 修订后按原流程重新独立评审；评审重点为 R11–R13/N1 的关闭及与 A-4 契约、§9 退出、环境计划的一致性，不要求重做已关闭用例设计。

### 13.6 v1.6 修订记录（2026-12-02，上游事实同步，非新评审意见）

> v1.6 不新增或重开评审意见；v1.5 已获 `TEST_DESIGN_APPROVED`，R1–R13/N1 关闭结论保留。本次修订原因是上游实现/验证已经推进（A-1–A-4 交付并独立验证、iOS IA-002 取代 IA-001），原设计中的“未交付/A-4 未实现/IA-001”事实需要对齐，否则执行者会按过期身份或过期契约执行。

| 变更项 | 位置 | 依据 | 验证范围 |
|---|---|---|---|
| Android A-1–A-4 已交付并独立验证；记录各工作项提交/字节/结论与限制（A-1 真实 >65 ℃ 与进程重启空取消未执行；A-2/A-4 App 读取级；A-3 根因“未定”；A-4 服务实例重建复位 `NOT EXECUTED`、测试数据保留） | 头部、§1.2、§2.1/§2.2、§4.3.2、§4.3.4、§4.4、§6.1、§6.8、§9.2、§9.6、§9.7、§11 O-MOB-01/06/18/19/20 | `evidence/android_alarm_stop_verify_20261201/test_report.md`、`evidence/sw_alarm_episode_d2_a4_20261202/test_report.md`、`evidence/sw_alarm_diagnostics_a3fix_20261202/test_report.md`、`evidence/android_controlled_reading_input_verify_20261202/test_report.md` | 既有验证证据引用；本能力未连接设备/执行用例 |
| 当前产品源码 `7d2943e` 的 A-FINAL(debug/release)/A-TEST 实际字节与设备回读；AB-003/AB-004 仅历史对照；打包非确定性 | 头部、§2.1 注、§6.1 `SW-VER-03`/`SW-BLD-01`/`SW-BLD-02`、§11 O-MOB-01/20 | 同上 A-4 验证报告 §1/§2/§6；`git log` | 静态证据核对 |
| A-4 执行契约按实测补充：`dev_id` 大小写均接受并规范化；`t_x10` 类型错误实际为 `t_out_of_range`；`ATEST_ENABLE` 进程死亡复位已实测、仅服务实例重建复位不可达；测试数据保留待授权 | §4.3.2、§6.1 `SW-CI-01`/`SW-CI-02`、§9.2、§9.6、§9.7、§11 O-MOB-19 | 同上 A-4 验证报告 §3/§4/§7 | 静态设计核对；不新增产品去重/拒绝规则 |
| 普通报警副作用开关 0/0 语义：`FIRE fired=false suppressed=switches_off`、不消耗 episode；执行前记录/必要时置 1 并恢复；紧急不受开关限制 | §1.2、头部结论 6、§3.1 准备、§6.3 注、§6.4 `SW-REP-01`、§6.6 使用约定、§9.2、§9.3、§9.6 | `evidence/android_controlled_reading_input_verify_20261202/test_report.md` §7.4；IA-002 `alarm_side_effects` | 设计前置同步；不新增功能门槛 |
| iOS 以 IA-002 rev 2.0 取代 IA-001：I-FINAL/I-TEST 身份（`IOS_TEST_FIXTURE`、`-itest`）、必需 `IOS-H-READING`、可选 `IOS-H-FRAME`/`IOS-UPLOAD-BASE-URL`、读取终态顺序（空密文 `READ_INVALID`）、无 `MTU_TOO_SMALL`、9 项实现任务未交付 | §3.2、§4.3.3、§4.4 `APP-CI-IOS`、§7/§7.1/§7.3.1/§7.4、§9.3、§11 O-MOB-02/15、§12 | `artifacts/ios_architecture.yaml`（IA-002）、`artifacts/ios_tasks.yaml`（9 项） | 静态设计核对；iOS 未构建/安装/执行 |
| 新增 `SW-RD-F19`（Android 读回调空密文 → `READ_INCOMPLETE`）与 `IOS-RD-F19`（iOS 读回调空密文 → `READ_INVALID`），均为 TEST/HOST 分支、`UNREACH`（真实外部） | §6.2.1、§7.3.1、§9.2 B、§9.3 B | 当前 Android `MqtttService.onCharacteristicRead` 判定顺序；IA-002 `state_order` | 设计分支补充；不新增产品功能门槛。**该 Android 单一预期已由 v1.7 R14 取代**：v1.6 把 `null` 与非 null 0 B 合并为“空（0 B）”，与当前控制流不符；v1.7 拆为 `F19a`/`F19b`（见 §13.7），历史记录保留，执行以 v1.7 为准 |

- v1.6 未修改任何产品源码、网关/服务/固件、其他角色工件；未构建、安装、注入、烧录、连接设备/Mac 或执行任何用例；未产生新的 PASS/FAIL、缺陷修复或设备在线声明。
- 修订后应按原流程重新独立评审；评审重点为 v1.6 的事实同步、A-4/A-3 验证范围表述、普通报警开关前置与 IA-002 一致性，不要求重做已关闭用例设计。

### 13.7 v1.7 修订记录（2026-12-02，R14 关闭索引）

> v1.7 回应 `artifacts/test_design_review_mobile.md` 的 `TEST_DESIGN_REWORK`（R14）。只修正 Android 读回调空密文用例的入口/数据表示/终态与宿主覆盖要求，并同步引用范围；不重建用例矩阵、不新增产品功能门槛、不改产品业务规则；R1–R13/N1 及 v1.4–v1.6 结论保留。

| 意见 | 关闭位置 | 关闭依据 |
|---|---|---|
| R14：Android 空密文把 `null` 与非 null 0 B 合并，F19 预期与当前源码不符 | §6.2.1 `SW-RD-F19a`/`F19b` 与“空密文按数据表示分开”注、§7.3.1 iOS 说明、§8.1 BLE 帧码行、§8.2 跨端一致性新增“读回调空密文”行、§9.2 B、§9.2.1 唯一结论与 F19 归属、§13.6 历史行标注、§12 自检 | 当前 `MqtttService.onCharacteristicRead`：`value == null` 命中 `unaligned(0)` → `READ_INCOMPLETE`/`LENGTH_NOT_ALIGNED`；非 null `ByteArray(0)` 因 `0 % 16 == 0` 进入 `decryptAndParseEcbFrame`，`isEmpty()` 在 AES 前返回 `CIPHERTEXT_NOT_ALIGNED`，经 `GatewayReadState.rejected` 映射 `READ_INVALID`（`GatewayReadState.kt` `CIPHERTEXT_NOT_ALIGNED` 行）；iOS 按 IA-002 对 0 B 仍为 `READ_INVALID` |

- **修订内容**：① 将 `SW-RD-F19` 拆为 `F19a`（`value=null` → `READ_INCOMPLETE/LENGTH_NOT_ALIGNED`，不解密）与 `F19b`（非 null `ByteArray(0)` → `CIPHERTEXT_NOT_ALIGNED`/`READ_INVALID`，AES 前拒绝），分别给出入口、调用顺序、终态与无读数/入库/上传/报警断言；② 明确宿主验证必须从回调入口分别构造 `null`、`ByteArray(0)`、17 B 非对齐值，断言各自分支，不得只断言 `GatewayReadState` 映射或对 0 B 直接调用 `unaligned(0)`；③ 同步 §8.1/§8.2/§9.2/§9.2.1 的 F19 范围与差异披露；④ 明确 F19a/F19b 属 `TEST`+`HOST`、真实外部 `UNREACH`，不要求 A-FINAL 制造空值，也不新增真实网关空值能力；⑤ §13.6 的 v1.6 F19 单一预期标注为已被本版取代，历史保留。
- **验证范围**：本次只做静态源码核对与设计修订；未执行回调/宿主测试，未连接设备/Mac，未产生新的 PASS/FAIL 或产品缺陷判定。`MqtttService.kt` 主源集最后变更仍为 `34868dc`，当前产品源码提交仍为 `7d2943e`；`2710f6d`/`95b42a4` 仅测试设计与评审文档。
- 修订后应按原流程重新独立评审；评审重点为 R14 关闭及 §6.2.1/§8.1/§8.2/§9.2/§9.2.1 的一致性，不要求重做已关闭用例设计。
