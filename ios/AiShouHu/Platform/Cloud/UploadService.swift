import AiShouHuCore
import Foundation

/// `POST /upload_data` 的 URLSession 实现（明文 HTTP，ATS 例外仅用于既有服务）。
/// 不追加 Authorization/token/签名头；只按 HTTP 状态分类，不解析未证实的响应体。
final class UrlSessionUploadTransport: UploadTransport {
    private let session: URLSession
    private let baseURL: URL

    init(baseURL: URL = UrlSessionUploadTransport.defaultBaseURL, session: URLSession? = nil) {
        self.baseURL = baseURL
        if let session = session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = CloudConfig.requestTimeoutSeconds
            configuration.timeoutIntervalForResource = CloudConfig.resourceTimeoutSeconds
            configuration.waitsForConnectivity = false
            self.session = URLSession(configuration: configuration)
        }
    }

    /// DEBUG 下允许 `IOS-UPLOAD-BASE-URL` 指向本机桩；Release 构建不包含该分支。
    static var defaultBaseURL: URL {
        #if DEBUG
        if let override = ProcessInfo.processInfo.environment["IOS-UPLOAD-BASE-URL"],
           let url = URL(string: override) {
            return url
        }
        #endif
        return URL(string: CloudConfig.httpBaseURL) ?? URL(fileURLWithPath: "/")
    }

    func upload(_ request: UploadRequest, completion: @escaping (UploadAttemptResult) -> Void) {
        guard let url = URL(string: CloudConfig.uploadPath, relativeTo: baseURL) else {
            completion(.networkFailure("invalid_url"))
            return
        }
        guard let body = UploadPayloadBuilder.jsonData(request) else {
            completion(.networkFailure("payload_encoding_failed"))
            return
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue(CloudConfig.uploadContentType, forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = body

        let task = session.dataTask(with: urlRequest) { _, response, error in
            if let error = error {
                let nsError = error as NSError
                completion(.networkFailure("\(nsError.domain):\(nsError.code)"))
                return
            }
            guard let http = response as? HTTPURLResponse else {
                completion(.networkFailure("no_http_response"))
                return
            }
            completion(.http(status: http.statusCode))
        }
        task.resume()
    }

    func cancel() {
        session.getAllTasks { tasks in
            tasks.forEach { $0.cancel() }
        }
    }
}

private final class UploadGateAdapter: UploadGate {
    let guardActiveProvider: () -> Bool
    let phoneProvider: () -> String
    let gatewayMacProvider: () -> String

    init(guardActive: @escaping () -> Bool, phone: @escaping () -> String, gatewayMac: @escaping () -> String) {
        self.guardActiveProvider = guardActive
        self.phoneProvider = phone
        self.gatewayMacProvider = gatewayMac
    }

    var guardActive: Bool { return guardActiveProvider() }
    var phone: String { return phoneProvider() }
    var gatewayMac: String { return gatewayMacProvider() }
}

/// 上传服务（App 层）：组合 Core `UploadCoordinator` 与真实传输/门控/状态持久化。
final class UploadService: ObservableObject {
    @Published private(set) var snapshot: UploadStatusSnapshot
    @Published private(set) var unavailableReason: String?

    private let keyValue: KeyValueStore
    private var coordinator: UploadCoordinator?

    init(
        keyValue: KeyValueStore,
        outbox: UploadOutbox?,
        guardActive: @escaping () -> Bool,
        phone: @escaping () -> String,
        gatewayMac: @escaping () -> String
    ) {
        self.keyValue = keyValue
        let statusStore = KeyValueUploadStatusStore(store: keyValue)
        self.snapshot = statusStore.loadStatus()

        guard let outbox = outbox else {
            self.unavailableReason = "本地待发箱不可用（数据库异常），上传已停用"
            return
        }
        let gate = UploadGateAdapter(
            guardActive: guardActive,
            phone: phone,
            gatewayMac: gatewayMac
        )
        let coordinator = UploadCoordinator(
            outbox: outbox,
            transport: UrlSessionUploadTransport(),
            gate: gate,
            statusStore: statusStore,
            onChange: { [weak self] snapshot in
                DispatchQueue.main.async {
                    self?.snapshot = snapshot
                }
            }
        )
        self.coordinator = coordinator
        self.snapshot = coordinator.currentSnapshot
    }

    var pendingCount: Int {
        return snapshot.pendingCount
    }

    /// 读数入队（门控与幂等在 Core 内）。
    @discardableResult
    func enqueue(deviceId: String, time: Int64, temperature: Double, humidity: Double) -> Bool {
        guard let coordinator = coordinator else { return false }
        return coordinator.enqueue(
            deviceId: deviceId,
            time: time,
            temperature: temperature,
            humidity: humidity
        )
    }

    func trigger() {
        coordinator?.triggerUpload()
    }

    func retry() {
        coordinator?.retryBlockedNow()
    }

    func refresh() {
        guard let coordinator = coordinator else { return }
        snapshot = coordinator.refreshPendingCount()
    }
}
