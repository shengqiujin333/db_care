import AVFoundation
import SwiftUI
import UIKit

/// 扫码页：使用 AVFoundation 读取二维码/条码，只把字符串交回调用方。
/// 相机权限拒绝时显示可见降级提示，不崩溃。
struct CodeScannerView: View {
    @Environment(\.presentationMode) private var presentationMode
    @State private var permissionDenied = false

    let onCode: (String) -> Void

    var body: some View {
        Group {
            if permissionDenied {
                VStack(spacing: BrandMetrics.spacingMD) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 36))
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                    Text("需要您提供相机权限，才可以扫描二维码")
                        .font(BrandFont.body)
                        .foregroundColor(BrandPalette.onSurface)
                        .multilineTextAlignment(.center)
                    Button("打开系统设置") {
                        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                        UIApplication.shared.open(url, options: [:], completionHandler: nil)
                    }
                    .foregroundColor(BrandPalette.primary)
                }
                .padding(BrandMetrics.spacingLG)
            } else {
                ScannerControllerRepresentable(
                    onCode: { code in
                        onCode(code)
                        presentationMode.wrappedValue.dismiss()
                    },
                    onDenied: {
                        permissionDenied = true
                    }
                )
                .ignoresSafeArea()
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.8), lineWidth: 2)
                        .frame(width: 240, height: 160)
                )
                .overlay(
                    Text("请将二维码放入框内扫描")
                        .font(BrandFont.caption)
                        .foregroundColor(.white)
                        .padding(8)
                        .background(Color.black.opacity(0.5))
                        .cornerRadius(8)
                        .padding(.bottom, 40),
                    alignment: .bottom
                )
            }
        }
        .navigationBarTitle("扫描", displayMode: .inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("关闭") {
                    presentationMode.wrappedValue.dismiss()
                }
            }
        }
    }
}

private struct ScannerControllerRepresentable: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    let onDenied: () -> Void

    func makeUIViewController(context: Context) -> ScannerViewController {
        let controller = ScannerViewController()
        controller.onCode = onCode
        controller.onDenied = onDenied
        return controller
    }

    func updateUIViewController(_ uiViewController: ScannerViewController, context: Context) {}
}

private final class ScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: ((String) -> Void)?
    var onDenied: (() -> Void)?

    private let session = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var hasDelivered = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        requestPermission()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if session.isRunning {
            session.stopRunning()
        }
    }

    private func requestPermission() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.configureSession()
                    } else {
                        self?.onDenied?()
                    }
                }
            }
        default:
            DispatchQueue.main.async { [weak self] in
                self?.onDenied?()
            }
        }
    }

    private func configureSession() {
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            onDenied?()
            return
        }
        session.beginConfiguration()
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else {
            session.commitConfiguration()
            onDenied?()
            return
        }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
        output.metadataObjectTypes = [.qr, .ean13, .ean8, .code128, .code39, .code93, .upce, .pdf417]
        session.commitConfiguration()

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        previewLayer = layer
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.session.startRunning()
        }
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard !hasDelivered,
              let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = object.stringValue else { return }
        hasDelivered = true
        session.stopRunning()
        onCode?(value)
    }
}
