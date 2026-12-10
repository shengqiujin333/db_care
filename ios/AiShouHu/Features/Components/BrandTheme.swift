import AiShouHuCore
import SwiftUI

/// 品牌色板：与 Android res/values/colors.xml 同名同值（品牌温暖青绿 + 暖琥珀）。
/// 颜色来自 Assets.xcassets 的 colorset，按 light/dark 外观提供基础适配。
enum BrandPalette {
    static let primary = Color("BrandPrimary")
    static let onPrimary = Color("BrandOnPrimary")
    static let primaryVariant = Color("BrandPrimaryVariant")
    static let secondary = Color("BrandSecondary")
    static let onSecondary = Color("BrandOnSecondary")
    static let surface = Color("BrandSurface")
    static let surfaceVariant = Color("BrandSurfaceVariant")
    static let onSurface = Color("BrandOnSurface")
    static let onSurfaceVariant = Color("BrandOnSurfaceVariant")
    static let error = Color("BrandError")
    static let warning = Color("BrandWarning")
    static let ok = Color("BrandOK")
    /// 图表湿度线青绿色（iOS 14 无 Color.teal）。
    static let chartHumidity = Color(red: 0.0, green: 0.55, blue: 0.55)
}

/// 4dp 网格 / 卡片圆角 / 间距，与 Android dimens.xml 一致。
enum BrandMetrics {
    static let spacingXS: CGFloat = 4
    static let spacingSM: CGFloat = 8
    static let spacingMD: CGFloat = 16
    static let spacingLG: CGFloat = 24
    static let spacingXL: CGFloat = 32

    static let cardRadius: CGFloat = 12
    static let cardPadding: CGFloat = 16
    static let cardMarginH: CGFloat = 12
    static let cardMarginV: CGFloat = 8
}

/// 字号：headline 24 / title 18 / body 14 / caption 12 / 卡片大字号 28。
enum BrandFont {
    static let headline = Font.system(size: 24, weight: .semibold)
    static let title = Font.system(size: 18, weight: .semibold)
    static let body = Font.system(size: 14, weight: .regular)
    static let caption = Font.system(size: 12, weight: .regular)
    static let headlineCard = Font.system(size: 28, weight: .bold, design: .rounded)
}

/// 统一卡片容器：surface 背景 + 12 pt 圆角 + 16 pt 内边距。
struct BrandCard<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(BrandMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(BrandPalette.surface)
            .cornerRadius(BrandMetrics.cardRadius)
            .overlay(
                RoundedRectangle(cornerRadius: BrandMetrics.cardRadius)
                    .stroke(BrandPalette.surfaceVariant, lineWidth: 1)
            )
    }
}

/// 设备状态 chip：未收到 / 正常 / 警告 / 紧急。
/// 明确不提供“离线”：数据龄不用于推断在线/离线。
struct SeverityChip: View {
    let severity: AlarmSeverity
    let hasReading: Bool

    private var title: String {
        if !hasReading { return "未收到" }
        switch severity {
        case .normal: return "正常"
        case .warning: return "警告"
        case .alarm: return "紧急"
        }
    }

    private var tint: Color {
        if !hasReading { return BrandPalette.onSurfaceVariant }
        switch severity {
        case .normal: return BrandPalette.ok
        case .warning: return BrandPalette.warning
        case .alarm: return BrandPalette.error
        }
    }

    var body: some View {
        Text(title)
            .font(BrandFont.caption.weight(.semibold))
            .padding(.horizontal, BrandMetrics.spacingSM)
            .padding(.vertical, BrandMetrics.spacingXS)
            .foregroundColor(tint)
            .background(tint.opacity(0.12))
            .cornerRadius(20)
    }
}

/// 可见降级提示条（权限被拒 / 蓝牙关闭 / 未配置）。
struct InlineNotice: View {
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: BrandMetrics.spacingSM) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(BrandPalette.warning)
            VStack(alignment: .leading, spacing: BrandMetrics.spacingXS) {
                Text(message)
                    .font(BrandFont.caption)
                    .foregroundColor(BrandPalette.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                if let actionTitle = actionTitle, let action = action {
                    Button(actionTitle, action: action)
                        .font(BrandFont.caption.weight(.semibold))
                        .foregroundColor(BrandPalette.primary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(BrandMetrics.spacingSM)
        .background(BrandPalette.secondary.opacity(0.12))
        .cornerRadius(8)
    }
}
