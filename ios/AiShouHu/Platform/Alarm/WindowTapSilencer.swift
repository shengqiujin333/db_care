import UIKit

/// 窗口级单击静音：`cancelsTouchesInView = false` 且允许与其他手势同时识别，
/// 因此不会吞掉卡片、按钮、导航或页签点击（与设计要求的根容器手势等价，但更可靠）。
final class WindowTapSilencer: NSObject, UIGestureRecognizerDelegate {
    static let shared = WindowTapSilencer()

    private weak var recognizer: UITapGestureRecognizer?
    private var onTap: (() -> Void)?

    /// 在窗口可用后调用（幂等）。回调在主线程。
    func install(onTap: @escaping () -> Void) {
        self.onTap = onTap
        attachWhenReady(attempts: 20)
    }

    /// 窗口可能尚未创建（SwiftUI onAppear 早于 key window）；短间隔重试，最多约 5 s。
    private func attachWhenReady(attempts: Int) {
        if let window = WindowTapSilencer.keyWindow() {
            attach(to: window)
            return
        }
        guard attempts > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.attachWhenReady(attempts: attempts - 1)
        }
    }

    private func attach(to window: UIWindow) {
        guard recognizer == nil else { return }
        let recognizer = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        recognizer.cancelsTouchesInView = false
        recognizer.delegate = self
        window.addGestureRecognizer(recognizer)
        self.recognizer = recognizer
    }

    @objc private func handleTap() {
        onTap?()
    }

    private static func keyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for scene in scenes {
            if let key = scene.windows.first(where: { $0.isKeyWindow }) {
                return key
            }
        }
        return scenes.first?.windows.first
    }

    // MARK: - UIGestureRecognizerDelegate

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        return true
    }
}
