import Foundation

/// HTTP 上传结果分类（设计 upload.classification）。
/// 分类实现与重试调度在后续增量，此处固定类型与常量，避免各层各自定义。
public enum UploadOutcome: String, CaseIterable {
    /// 2xx：仅表示 HTTP 受理，不等于服务端已持久化。
    case accepted
    /// 401/403：保留全部待发行并全局暂停自动上传。
    case authRejected
    /// 除 401/403/408/429 外的其他 4xx：保留并暂停自动重试。
    case requestRejected
    /// 408/429/5xx/超时/网络/解析异常：退避重试。
    case retryable
}

public enum UploadPolicy {
    public static let endpointPath = "/upload_data"
    public static let maxBatchRows = 50
    public static let initialBackoffSeconds = 60
    public static let maxBackoffSeconds = 1_800
    public static let maxAttempts = 20

    /// HTTP 只使用既有字段，不追加 Authorization/token/签名头。
    public static let requestFieldNames = ["phone", "mac", "readings"]
    public static let readingFieldNames = ["devId", "time", "temperature", "humidity"]
}
