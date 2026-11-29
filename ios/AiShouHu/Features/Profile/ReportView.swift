import AiShouHuCore
import SwiftUI

/// 报告页（基线壳）：只显示已缓存报告；没有缓存时给出明确空态。
/// 生成、后台调度与通知由后续增量接入，这里不生成伪报告，也不写入缓存键。
struct ReportView: View {
    @EnvironmentObject private var appState: AppState

    private var cachedText: String {
        return appState.preferences.string(forKey: ReportRules.cachedTextKey) ?? ""
    }

    private var cachedTime: String {
        return appState.preferences.string(forKey: ReportRules.cachedTimeKey) ?? ""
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
                            Text("早起报告统计昨日 00:00–24:00 的温湿度与报警次数；生成与通知将在后续增量接入。")
                                .font(BrandFont.body)
                                .foregroundColor(BrandPalette.onSurfaceVariant)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } else {
                    BrandCard {
                        VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                            Text(ReportRules.title)
                                .font(BrandFont.title)
                                .foregroundColor(BrandPalette.onSurface)
                            if !cachedTime.isEmpty {
                                Text("生成时间：\(cachedTime)")
                                    .font(BrandFont.caption)
                                    .foregroundColor(BrandPalette.onSurfaceVariant)
                            }
                            Text(cachedText)
                                .font(BrandFont.body)
                                .foregroundColor(BrandPalette.onSurface)
                        }
                    }
                }
            }
            .padding(BrandMetrics.spacingMD)
        }
        .background(BrandPalette.surfaceVariant.opacity(0.35).edgesIgnoringSafeArea(.all))
        .navigationBarTitle("早起报告", displayMode: .inline)
    }
}
