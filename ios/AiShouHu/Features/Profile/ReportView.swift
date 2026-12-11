import AiShouHuCore
import SwiftUI

/// 报告页：展示缓存报告，支持手动重新生成；无设备时保留既有缓存/空态。
/// 后台定时与通知由后续增量接入；本页只使用真实数据库统计，不伪造 0 值。
struct ReportView: View {
    @EnvironmentObject private var appState: AppState

    @State private var generating = false
    @State private var message: String?
    @State private var cachedText = ""
    @State private var cachedTime = ""

    private func loadCache() {
        appState.report.refreshCache()
        cachedText = appState.preferences.string(forKey: ReportRules.cachedTextKey) ?? ""
        cachedTime = appState.preferences.string(forKey: ReportRules.cachedTimeKey) ?? ""
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BrandMetrics.spacingMD) {
                if cachedText.isEmpty {
                    BrandCard {
                        VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                            Text("暂无报告")
                                .font(BrandFont.title)
                                .foregroundColor(BrandPalette.onSurface)
                            Text("早起报告统计昨日 00:00–24:00 的温湿度与报警次数。点击下方按钮生成。")
                                .font(BrandFont.body)
                                .foregroundColor(BrandPalette.onSurfaceVariant)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } else {
                    BrandCard {
                        VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                            if !cachedTime.isEmpty {
                                Text("生成时间：\(cachedTime)")
                                    .font(BrandFont.caption)
                                    .foregroundColor(BrandPalette.onSurfaceVariant)
                            }
                            Text(cachedText)
                                .font(BrandFont.body)
                                .foregroundColor(BrandPalette.onSurface)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                Button(generating ? "生成中…" : (cachedText.isEmpty ? "生成报告" : "重新生成")) {
                    generate()
                }
                .disabled(generating)
                if let message = message {
                    Text(message)
                        .font(BrandFont.caption)
                        .foregroundColor(BrandPalette.warning)
                }
            }
            .padding(BrandMetrics.spacingMD)
        }
        .background(BrandPalette.surfaceVariant.opacity(0.35).edgesIgnoringSafeArea(.all))
        .navigationBarTitle("早起报告", displayMode: .inline)
        .onAppear {
            loadCache()
            if cachedText.isEmpty {
                generate()
            }
        }
    }

    private func generate() {
        guard !generating else { return }
        generating = true
        message = nil
        // 先让 SwiftUI 渲染“生成中…”并禁用按钮，再执行同步数据库统计。
        DispatchQueue.global().asyncAfter(deadline: .now() + 1.2) {
            DispatchQueue.main.async {
                appState.report.generateNow { text in
                    if let text = text {
                        cachedText = text
                        cachedTime = appState.preferences.string(forKey: ReportRules.cachedTimeKey) ?? ""
                    } else {
                        message = appState.report.lastMessage
                            ?? (appState.localData.devices.isEmpty ? "暂无设备数据。" : "报告生成失败，请稍后重试")
                    }
                    // 保留短暂可见的完成前进度，让用户/自动化观察到禁用态后恢复。
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                        generating = false
                    }
                }
            }
        }
    }
}
