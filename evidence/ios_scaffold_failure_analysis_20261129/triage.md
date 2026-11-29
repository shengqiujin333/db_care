# iOS 工程脚手架 · 软件失败分析（Triage）

- 工作项：`dengbei14/ios/project-scaffold/v1`
- 分析能力：软件失败分析（软件测试角色）
- 报告时间：2026-11-29
- 结果码：**REPAIR_REQUIRED**
- 原始失败引用：`evidence/ios_scaffold_20261129/test_report.md`（software_verification 判定 `TEST_FAIL`，`failure_cause=MEASURED_DEFECT`）
- 本次分析对象：仓库 `ios/` 原生 iOS 工程基线（Xcode 工程 + 本地 Swift Package `AiShouHuCore`）

## 1. 结论摘要

原始失败是一条**可在源码定位的 Swift 编译错误**，不是环境缺失、工具调用错误或测试脚本自身缺陷：

- 文件：`ios/AiShouHu/Features/Legal/LegalDocumentView.swift`
- 位置：第 83–84 行（`makeUIView(context:)` 内）
- 编译器原文：`error: value of type 'Bool' has no member 'wrappedValue'`
- 机制：`@Binding var loadFailed: Bool` 的裸名在实例方法中求值为被包装的 `Bool`，`let binding = loadFailed` 因此得到 `Bool`；随后 `binding.wrappedValue = true` 不成立。同一文件 `makeCoordinator()` 已用正确的投影 `$loadFailed`，说明这是局部写法错误而非设计/API 不兼容。

该对象属于本工作项实现角色产出的源码（变更历史 `IMPLEMENTED` 产出 `artifacts/ios_implementation.md`），修复在实现职责内，故判定 **REPAIR_REQUIRED**，返工对象为上述 iOS App 源码，复验目标为同一 `xcodebuild` 构建命令及受此阻断的运行时验收项。

## 2. 原始失败与版本核对

| 项 | 值 | 核对方式 |
|---|---|---|
| 报告判定 | `TEST_FAIL` / `MEASURED_DEFECT` | 读 `test_report.md` |
| 报告被测版本 | Git HEAD `51125e3c875e20f61f8218666b8e9bb878f1b5d4`，iOS 树 `b56ead1` | 报告第 4 节 |
| 当前 HEAD | `b7e05840018816de2570b838e6afdbe17aa5478f` | `git rev-parse HEAD` |
| iOS 树是否变化 | 否，`git diff b56ead1..HEAD -- ios scripts/ios` 为空；工作区对该路径无改动 | `git diff --stat` / `git status --porcelain` |
| 缺陷文件提交点 | `b56ead1`（`git log -1 -- <file>`） | Git |
| 缺陷行现状 | 第 83–84 行与报告一致（工作区与 `b56ead1` 版本相同） | `Read` + `git show b56ead1:<file>` |

结论：报告所述失败发生在与当前仓库**完全相同的 iOS 源码树**上，缺陷在当前版本仍存在，未被后续提交改动或掩盖。

## 3. 证据来源与执行边界

| 证据 | 类型 | 本次是否复核 | 说明 |
|---|---|---|---|
| `evidence/ios_scaffold_20261129/xcodebuild_build_full.log` | 真实目标（Mac/Xcode 16.4）原始构建日志 | 已复核 | 第 105–107 行含错误原文与 48 列定位；第 179 行 `** BUILD FAILED **`；失败前 `-target arm64-apple-ios14.0`、`-swift-version 5` |
| `evidence/ios_scaffold_20261129/test_report.md` | 软件验证报告 | 已复核 | 记录两次独立执行均复现、退出码 65 |
| `ios/AiShouHu/Features/Legal/LegalDocumentView.swift` | 产品源码 | 已阅读 | 第 34–108 行完整核对语义 |
| 其他 App 源码 | 产品源码 | 定向检索 | 全 App 源内仅第 84 行存在该 `wrappedValue` 误用；第 101/105 行作用于 `Binding<Bool>` 存储属性，用法合法 |
| 当前 Mac 重新构建 | 目标复现 | **未执行** | 当前会话环境无 `MAC_SSH_PASSWORD`/`MAC_SSH_KEY`，无法登录 `mac@192.168.0.103`；不据此否定已有同版本原始日志 |

本次未在 Mac 上重新执行构建。根因判断依据是同版本真实编译器输出 + 源码语义核对，不是静态推演；无凭据只是无法增加一次复现，不改变证据有效性。未执行内容如实保留，不冒充已复现。

## 4. 失败机制（逐层）

1. `LegalWebView` 声明 `@Binding var loadFailed: Bool`（第 71 行）。在 `UIViewRepresentable` 实例方法中，裸名 `loadFailed` 是 `Bool`（wrapped value），不是 `Binding<Bool>`。
2. 第 83 行 `let binding = loadFailed` 推断类型为 `Bool`。
3. 第 84 行 `binding.wrappedValue = true` 对 `Bool` 访问不存在的成员 → Swift 前端类型检查失败。
4. 该错误与 iOS 14 部署目标、SDK 18.5、SPM 依赖或签名均无关；同一 frontend 批次其余主文件未见错误。
5. 正确的等价写法已在本文件出现：第 74 行 `Coordinator(loadFailed: $loadFailed)` 使用投影值。修复只需与既有意图一致：
   - 将第 83 行改为 `let binding = $loadFailed`（推荐，语义与第 74 行一致），或
   - 直接 `DispatchQueue.main.async { self.loadFailed = true }`（`Binding.wrappedValue` 的 setter 为非 mutating，可在转义闭包内自赋值）。
6. 修复不应改变“仅渲染随包 HTML、失败回退到错误卡片”的设计；无需改动 `Info.plist`、依赖或部署目标。

## 5. 竞争假设与排除状态

| 假设 | 判断 | 依据 |
|---|---|---|
| 产品源码缺陷（主假设） | **成立** | 编译器在明确源码行报类型错误；源码语义独立可验证 |
| 测试侧构建命令错误 | 已排除 | `generic/platform=iOS` + `CODE_SIGNING_ALLOWED=NO` 仅跳过签名，不改变 Swift 类型检查；错误为源码级 |
| Mac 上同步的是旧/不同源码 | 已排除 | 报告记录 pbxproj/`Package.swift`/`Info.plist` SHA-256 与仓库一致；缺陷行内容与 `b56ead1` 逐字一致 |
| Xcode 16.4 / Swift 6.1.2 特有兼容问题 | 已排除 | 构建使用 `-swift-version 5`；`Binding` 裸名求值为 wrapped value 是 Swift/SwiftUI 既有语义，不随该版本改变 |
| 环境/外部条件缺失导致失败 | 已排除 | Mac、Xcode、SDK、SPM 解析与 `swift test` 均已实际成功；失败点是 App target 源文件 |
| 测试脚本/证据自身错误 | 已排除 | 原始 log 为 Xcode 输出，含完整失败 frontend 命令与退出码 |
| 存在其他并发编译缺陷 | **未证实，保留** | 本次日志只出现 1 条错误；批量编译在首个失败主文件处终止，修复后是否暴露后续错误需新构建验证（属残余未知，不是已发现的第二缺陷） |

## 6. 影响范围

- 当前版本 App target 无法生成可安装 `.app`，所有依赖运行产物的验收项无法执行：
  - 首次启动隐私政策/服务条款同意 → 权限请求 → 主界面（原报告第 12 项）
  - 拒绝通知/蓝牙权限后的可见降级提示（第 13 项）
  - 三页签/主题/深色模式/空态导航的实际运行表现（第 14 项）
- 不影响的既有结论（同版本已实测通过，且不依赖 App 编译）：`xcodebuild -list` scheme 可见、Core 包 iOS 14/macOS 11 声明、宿主 `swift test` 21/21、CocoaMQTT 2.4.2 解析、部署目标 14.0 兼容、Info.plist/entitlements、xcconfig 身份注入、ATS 风险标注、静态 UI 结构。
- 未影响 Android/固件/网关/服务源码（与本分析无关）。

## 7. 责任边界与修复要求

- **可修改对象**：`ios/AiShouHu/Features/Legal/LegalDocumentView.swift`（工作项 `dengbei14/ios/project-scaffold/v1` 的实现产物），当前版本 HEAD `b7e0584` / iOS 树 `b56ead1`。
- **责任能力**：本工作项的实现角色（变更历史 `IMPLEMENTED`，产出 `artifacts/ios_implementation.md`）有权修改该源码；软件测试不修改产品实现，只提供复验。
- **修复边界**：仅修正 `Binding` 投影使用，不降低权限/ATS/部署目标要求，不更换依赖，不改设计。
- **复验目标（实现修复后由测试执行）**：
  1. 在同一 Mac 环境以原命令重跑 App target 构建，预期 `** BUILD SUCCEEDED **` 并产出 `.app`：
     `xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug -destination "generic/platform=iOS" -derivedDataPath /tmp/aishouhu_dd CODE_SIGNING_ALLOWED=NO build`
  2. 重新执行原报告第 12–14 项运行时验收（隐私同意、权限降级、三页签/主题/空态），需真实 App 运行观察，不以源码审阅替代。
  3. 回归确认原已通过的静态/工程项未因修复变化（scheme、Core `swift test`、Info.plist 键集合等）。
- 真机安装/签名属后续 `build-install` 工作项，本项不宣称通过。

## 8. 残余未知与最小区分实验

| 未确定项 | 现状 | 最小实验 |
|---|---|---|
| 修复后是否还有后续编译错误 | 未证实 | 按上述原命令完整构建一次；以新日志逐条归类 |
| 隐私/权限/三页签的运行时行为 | 未执行 | 构建成功后安装运行，按原报告第 12–14 项逐项观察并留证 |
| 真机签名/安装条件 | 未知 | 后续 `build-install` 项按实际 Team/证书/设备记录缺项 |

这些未知不用于把本结果升级为返工之外的结论；本结果仅针对已实证的编译缺陷。

## 9. 输入/路由观察（不改变本项判定）

- 本次解析到的 `failure_evidence` 为 `evidence/ios_scaffold_20261129/test_report.md`，与当前工作项一致，作为分析对象使用。
- 原验证报告第 1 节记录其解析到的 `subject` 为 `AndroidBuildArtifact: artifacts/android_build.md`，与实际验证对象不一致；本分析未复用该 Android 构建结论。
- 本轮“Operator recovery instruction”文本为“网络已恢复，重试当前 Android 构建”，与当前 iOS 脚手架工作项不匹配。该指令未被执行（本能力不评测 Android 构建项）；如需重试 Android 构建，应由对应工作项/能力处理。此处仅作为输入一致性观察记录，不影响本 iOS 失败归因。

## 10. 未修改声明

本次分析只读产品源码与既有证据，未修改 `ios/`、Android、固件、网关或服务源码；新增内容仅为本分析证据文件及 `file_manifest.txt` 条目。
