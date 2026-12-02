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

    /// 第 n 次失败后的退避秒数：60 s 起，指数翻倍，上限 1800 s。
    /// 与设计 `upload.retry` 和 Android `CloudUploadRepository.Config` 一致。
    /// - Parameter attempt: 已经失败的次数（1 表示第一次失败）。
    public static func backoffSeconds(afterAttempt attempt: Int) -> Int64 {
        guard attempt > 1 else { return Int64(initialBackoffSeconds) }
        var value = Int64(initialBackoffSeconds)
        for _ in 1..<attempt {
            value *= 2
            if value >= Int64(maxBackoffSeconds) {
                return Int64(maxBackoffSeconds)
            }
        }
        return value
    }
}
