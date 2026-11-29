import SwiftUI
import UIKit
import WebKit

/// 随包法律文本。资源为 Android assets 同源副本，保证两端口径一致；
/// 不联网加载，避免明文网络依赖。
enum LegalDocument: String, CaseIterable {
    case privacyPolicy
    case termsOfService

    var title: String {
        switch self {
        case .privacyPolicy:
            return "隐私政策"
        case .termsOfService:
            return "服务条款"
        }
    }

    var resourceName: String {
        switch self {
        case .privacyPolicy:
            return "privacy_policy"
        case .termsOfService:
            return "terms_of_service"
        }
    }

    var resourceExtension: String {
        return "html"
    }
}

struct LegalDocumentView: View {
    let document: LegalDocument
    @State private var loadFailed = false

    var body: some View {
        Group {
            if loadFailed {
                ScrollView {
                    BrandCard {
                        VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                            Text("无法打开\(document.title)")
                                .font(BrandFont.title)
                                .foregroundColor(BrandPalette.onSurface)
                            Text("随包法律文本资源缺失或无法读取。请反馈该问题后再继续使用。")
                                .font(BrandFont.body)
                                .foregroundColor(BrandPalette.onSurfaceVariant)
                        }
                    }
                    .padding(BrandMetrics.spacingMD)
                }
            } else {
                LegalWebView(
                    resourceName: document.resourceName,
                    resourceExtension: document.resourceExtension,
                    loadFailed: $loadFailed
                )
            }
        }
        .background(BrandPalette.surface.edgesIgnoringSafeArea(.all))
        .navigationBarTitle(document.title, displayMode: .inline)
    }
}

/// 本地 HTML 渲染。只允许读取随包资源所在目录。
struct LegalWebView: UIViewRepresentable {
    let resourceName: String
    let resourceExtension: String
    @Binding var loadFailed: Bool

    func makeCoordinator() -> Coordinator {
        return Coordinator(loadFailed: $loadFailed)
    }

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.backgroundColor = UIColor.clear
        webView.isOpaque = false
        webView.navigationDelegate = context.coordinator
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: resourceExtension) else {
            // 裸名 loadFailed 在实例方法中是 Bool 值，赋值需要通过投影得到 Binding。
            let binding = $loadFailed
            DispatchQueue.main.async { binding.wrappedValue = true }
            return webView
        }
        webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let loadFailed: Binding<Bool>

        init(loadFailed: Binding<Bool>) {
            self.loadFailed = loadFailed
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            loadFailed.wrappedValue = true
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            loadFailed.wrappedValue = true
        }
    }
}
