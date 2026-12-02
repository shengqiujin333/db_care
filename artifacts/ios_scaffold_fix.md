# iOS 工程脚手架缺陷修复记录（IOS-SCAFFOLD-D01）

状态：已保存源码修复；**未在 Mac 上重新构建**（本会话无 Mac SSH 凭据），构建与运行时复测待独立验证。
工作项：`dengbei14/ios/project-scaffold/v1`（当前任务 `ios_implementation`）
修复执行能力：Android 集成调试（本次 Runtime 调用的 `android_repair` 节点）
修复时间基线：Git HEAD `cfc9ddf09d45c223d1eb14598b0fcb380fa955fe`；`ios/` 树最后一次变更 `b56ead1`

## 1. 原失败与复现基线

| 项 | 值 |
|---|---|
| 原验证报告 | `evidence/ios_scaffold_20261129/test_report.md`（`TEST_FAIL`，`failure_cause=MEASURED_DEFECT`） |
| 原失败分析 | `evidence/ios_scaffold_failure_analysis_20261129/triage.md`（`REPAIR_REQUIRED`） |
| 原始构建日志 | `evidence/ios_scaffold_20261129/xcodebuild_build_full.log` 第 105 行、第 179 行 |
| 失败命令 | `xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug -destination "generic/platform=iOS" -derivedDataPath /tmp/aishouhu_dd CODE_SIGNING_ALLOWED=NO build` |
| 失败原文 | `LegalDocumentView.swift:84:48: error: value of type 'Bool' has no member 'wrappedValue'`；退出码 65，`** BUILD FAILED **` |
| 复现次数 | 测试侧两次独立执行均复现（同版本、同命令） |

补充核对（本次，基于原始日志）：该日志内 `error:` 仅出现 1 次；失败前端命令以批处理方式一次性提交 App target 的 17 个源文件（`-c` 多文件 + 单 `-primary-file`，`-target arm64-apple-ios14.0`、`-swift-version 5`、SDK 18.5），因此该行是该批次唯一报告的类型错误，其余文件未报错。

## 2. 根因

`ios/AiShouHu/Features/Legal/LegalDocumentView.swift` 的 `LegalWebView` 声明 `@Binding var loadFailed: Bool`。在 `UIViewRepresentable` 实例方法的普通表达式位置，裸名 `loadFailed` 求值为被包装的 `Bool`（wrapped value），不是 `Binding<Bool>`：

```swift
let binding = loadFailed            // 推断为 Bool
DispatchQueue.main.async { binding.wrappedValue = true }   // Bool 无 wrappedValue → 编译错误
```

同文件 `makeCoordinator()` 已用投影 `$loadFailed`，说明正确写法本就在设计内，属局部写法错误，与 iOS 14 部署目标、SDK 版本、SPM 依赖、签名均无关。

## 3. 实际修改

- 文件：`ios/AiShouHu/Features/Legal/LegalDocumentView.swift`
- 位置：`makeUIView(context:)` 内 `Bundle.main.url(...)` 失败分支（第 83–85 行）
- 修改前 SHA-256：`b5a9ae391585395433bc81ecaeced1e684a3cb49bfc80838f14e2b82da6f5cfd`
- 修改后 SHA-256：`b7bb9dfd0e94ac5d8247f8cedc5639546330345187e0d9e0bb3deacfdaff9891`

```diff
         guard let url = Bundle.main.url(forResource: resourceName, withExtension: resourceExtension) else {
-            let binding = loadFailed
+            // 裸名 loadFailed 在实例方法中是 Bool 值，赋值需要通过投影得到 Binding。
+            let binding = $loadFailed
             DispatchQueue.main.async { binding.wrappedValue = true }
             return webView
         }
```

修复边界：

- 只修正 `Binding` 投影用法，保留“资源缺失时异步置 `loadFailed = true`、由父视图回退到错误卡片”的原设计与线程语义。
- 未改 `Info.plist`、entitlements、`Base.xcconfig`、部署目标 14.0、SPM 依赖与 `Package.resolved`、法律文本、UI 结构或任何验收要求。
- 未改 Android / 固件 / 网关 / 服务源码。
- 未新增任何文件到 App target，未引入测试入口或调试后门。

## 4. 本次自测与证据（如实分级）

已执行（Windows 宿主，静态）：

1. 定位唯一失败行并与原始日志逐字比对（`LegalDocumentView.swift:84`，列 48），确认工作区版本与失败版本一致（`git log -1 -- ios` = `b56ead1`，工作区修复前无差异）。
2. 全文检索 App 源码与 Core 包：`wrappedValue` 仅出现在第 84 行（原误用）与第 101/105 行（作用于 `Binding<Bool>` 存储属性），无同类误用残留；`rg` 结果见本次命令输出。
3. 交叉核对本文引用的品牌令牌（`BrandPalette`/`BrandMetrics`/`BrandFont`/`BrandCard`）均在 `Features/Components/BrandTheme.swift` 定义，无缺失符号。
4. 定向扫描 iOS 15+ 专有 API（`NavigationStack`、`foregroundStyle`、`.task`、`AsyncImage`、`.refreshable`、`Color(uiColor:)` 等）：App 源内无命中，未发现与 iOS 14 部署目标冲突的新增用法。

未执行（缺条件，明确记录）：

- **Mac 上的 `xcodebuild` 复构建未执行**。本会话 `mac@192.168.0.103` 无可用认证：`~/.ssh` 仅有 `known_hosts`，`ssh -o BatchMode=yes` 返回 `Permission denied (publickey,password,keyboard-interactive)`；环境变量中无 `MAC_SSH_PASSWORD`/`MAC_SSH_KEY`（原测试会话由操作者在环境中提供口令）。Windows 宿主无 Swift 工具链（`swift`/`swiftc` 不存在），无法本机替代编译。
- 因此本次**不宣称** `BUILD SUCCEEDED`、不宣称应用可安装、不宣称任何运行时用例通过。

## 5. 待独立复测项（交软件测试 / 后续构建项）

1. 在 Mac 上以原命令重跑 App target 构建，预期 `** BUILD SUCCEEDED **` 并产出 `.app`：
   `xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug -destination "generic/platform=iOS" -derivedDataPath /tmp/aishouhu_dd CODE_SIGNING_ALLOWED=NO build`
2. 原验证报告第 12–14 项运行时验收必须真机/运行观察：隐私同意 → 权限请求 → 主界面；拒绝通知/蓝牙权限后的可见降级提示；三页签/主题/深色模式/空态导航。
3. 回归确认修复未影响已通过项：`xcodebuild -list` 仍列出 `AiShouHu`/`AiShouHuCore` scheme；Core 包 `swift test` 仍 21/21；`Info.plist`/entitlements 键集合与 `Package.resolved` 未变（本次未触碰这些文件）。
4. 真机签名/安装属后续 `ios_build` 工作项，本记录不涉及。

残余未知：修复后是否暴露新的编译错误。依据原始日志“整批 17 个源文件仅 1 条错误”，风险较低但未证实，只能由上述新构建确认。

## 6. 索引同步

`ios/` 原生工程不在当前 CodeGraph 索引覆盖范围内（`artifacts/codegraph_mobile_index.md` 第 69–71 行记录“无原生 iOS 工程根、iOS 索引未就绪”），本次仅修改该未索引路径下的单个文件，未改动任何已索引源码，故无索引同步动作；本轮亦未新建索引（无用户授权）。查询确认方式：既有索引的已覆盖根（Android `dengbei_care`、固件、网关）本次无变更。

## 7. 路由与输入一致性观察（不改变本次交付）

- 当前运行在 Android 泳道（`android_repair` → `android_engineer.android_integration_debug`），而工作流同时存在 iOS 泳道节点 `ios_repair`（`ios_engineer.ios_integration_debug`）与 `ios_implement`；本项的 `IMPLEMENTED` 记录归在 `android_engineer.android_implementation`。本次按 Runtime 已下发的当前任务与“该项实现产物由本泳道产出”的事实完成修复；若规划意图是 iOS 泳道归属，请由 Runtime 更正派发，本记录不代替该决定。
- 本轮“Operator recovery instruction：网络已恢复，重试当前 Android 构建”与本工作项（iOS 脚手架）无关，未执行；Android 构建重试属 `android_release` 节点职责，需由其按当前候选重新执行，此处仅记录输入不一致。


## 8. 2026-12-02 复验结果（IOS-SCAFFOLD-D01 关闭）

修复后首次在 Mac 上完成的实测（环境 macOS 15.5 / Xcode 16.4 / iPhoneOS SDK 18.5，源码
`LegalDocumentView.swift` SHA-256 `b7bb9dfd…9891` = 修复版）：

| 复测项 | 结果 |
|---|---|
| 原失败命令（`/tmp/aishouhu_dd`、`CODE_SIGNING_ALLOWED=NO`） | 退出码 0，`BUILD SUCCEEDED`；日志确认 `LegalDocumentView.swift` 实际参与编译，0 error |
| 清空 DerivedData 干净重建 | 退出码 0，98 次 SwiftCompile，0 error |
| 法律文本运行时路径 | 模拟器 XCUITest 打开隐私政策/服务条款，均渲染正文，未落入“无法打开…”错误态 |
| 回归 | `xcodebuild -list` 仍列出 `AiShouHu`/`AiShouHuCore`；`swift test` 21/0（含干净重跑）；Info.plist/entitlements/`Package.resolved` 摘要未变 |

结论：原编译错误未复现，也未暴露新的编译错误。原始日志、截图与复现步骤见
`evidence/ios_scaffold_recheck_20261202/verification_report_20261202.md`。
残余边界：真机安装与签名分发未执行（iPhone 未连接、无签名身份），属后续 `ios_build` 工作项；
本记录不代替独立软件验证的最终判定。
