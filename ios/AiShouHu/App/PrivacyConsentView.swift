import Darwin
import SwiftUI
import UIKit

/// 首次启动的隐私政策/服务条款同意页。
/// 行为约束（设计 account.privacy）：
/// - 未同意前不请求通知/蓝牙权限；
/// - 同意后才进入主界面并请求权限；
/// - 不同意不进入主界面。iOS 没有受支持的“退出应用”API，按产品要求终止进程，
///   该实现风险记录在 ios/README.md。
struct PrivacyConsentView: View {
    @EnvironmentObject private var appState: AppState
    @State private var showDeclineNotice = false

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: BrandMetrics.spacingLG) {
                    header
                    consentText
                    legalLinks
                    actions
                    if showDeclineNotice {
                        Text("您需要同意隐私政策才能继续使用应用")
                            .font(BrandFont.body)
                            .foregroundColor(BrandPalette.error)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(BrandMetrics.spacingLG)
            }
            .background(BrandPalette.surface.edgesIgnoringSafeArea(.all))
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
            Text("爱守护")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundColor(BrandPalette.primary)
            Text("温湿度守护 · 老人关怀 / 婴儿房 / 储物环境")
                .font(BrandFont.body)
                .foregroundColor(BrandPalette.onSurfaceVariant)
        }
    }

    private var consentText: some View {
        VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
            Text("欢迎使用爱守护")
                .font(BrandFont.title)
                .foregroundColor(BrandPalette.onSurface)
            Text("在使用前，请阅读并同意《隐私政策》与《服务条款》。我们只收集实现温湿度监测、报警提醒与账号功能所必需的信息。")
                .font(BrandFont.body)
                .foregroundColor(BrandPalette.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
            Text("同意后，应用会申请通知权限（报警与早起报告提醒）与蓝牙权限（读取网关数据）。拒绝权限时会在界面显示可见的降级提示，不影响您查看已同意使用的基础界面。")
                .font(BrandFont.body)
                .foregroundColor(BrandPalette.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var legalLinks: some View {
        VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
            NavigationLink(destination: LegalDocumentView(document: .privacyPolicy)) {
                Text("《隐私政策》")
                    .font(BrandFont.body.weight(.semibold))
                    .foregroundColor(BrandPalette.primary)
            }
            NavigationLink(destination: LegalDocumentView(document: .termsOfService)) {
                Text("《服务条款》")
                    .font(BrandFont.body.weight(.semibold))
                    .foregroundColor(BrandPalette.primary)
            }
        }
    }

    private var actions: some View {
        VStack(spacing: BrandMetrics.spacingSM) {
            Button(action: { appState.acceptPrivacyPolicy() }) {
                Text("同意并继续")
                    .font(BrandFont.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(BrandPalette.primary)
                    .foregroundColor(BrandPalette.onPrimary)
                    .cornerRadius(8)
            }
            Button(action: decline) {
                Text("不同意")
                    .font(BrandFont.body)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
            }
            Text("不同意将退出应用，且不会请求任何系统权限。")
                .font(BrandFont.caption)
                .foregroundColor(BrandPalette.onSurfaceVariant)
        }
    }

    private func decline() {
        appState.declinePrivacyPolicy()
        showDeclineNotice = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            // 产品要求“不同意即退出”。iOS 无受支持的退出 API；此路径仅由用户显式点击触发。
            exit(0)
        }
    }
}
