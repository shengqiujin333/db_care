import Foundation

/// 上传状态键（与 Android `PrefsUploadGate` 同名，不改变既有键语义）。
public enum UploadStatusKeys {
    public static let blockedReason = "upload_blocked_reason"
    public static let blockedAt = "upload_blocked_at"
    public static let lastStatus = "upload_last_status"
    public static let pendingCount = "upload_pending_count"
}

public enum UploadStatusCodes {
    public static let ok = "OK"
    public static let retrying = "RETRYING"
    public static let authRejected = "AUTH_REJECTED"
    public static let requestRejected = "REQUEST_REJECTED"
}

/// 上传状态快照（持久化字段与 Android 同名；`lastAttemptAt` 仅内存）。
public struct UploadStatusSnapshot: Equatable {
    public var pendingCount: Int
    /// "" / "OK" / "RETRYING"，被拒时为 HTTP 状态码字符串（与 Android 一致）。
    public var lastStatus: String
    /// "" / "AUTH_REJECTED" / "REQUEST_REJECTED"
    public var blockedReason: String
    public var blockedAt: Int64
    public var lastAttemptAt: Int64

    public init(
        pendingCount: Int = 0,
        lastStatus: String = "",
        blockedReason: String = "",
        blockedAt: Int64 = 0,
        lastAttemptAt: Int64 = 0
    ) {
        self.pendingCount = pendingCount
        self.lastStatus = lastStatus
        self.blockedReason = blockedReason
        self.blockedAt = blockedAt
        self.lastAttemptAt = lastAttemptAt
    }

    public var isBlocked: Bool {
        return !blockedReason.isEmpty
    }

    public var displayStatus: String {
        if isBlocked {
            if blockedReason == UploadStatusCodes.authRejected {
                return "已被拒绝（认证/权限）"
            }
            return "已被拒绝（请求）"
        }
        switch lastStatus {
        case UploadStatusCodes.ok:
            return "HTTP 受理"
        case UploadStatusCodes.retrying:
            return "等待重试"
        case "":
            return "尚无上传"
        default:
            return lastStatus
        }
    }
}

public protocol UploadStatusStore: AnyObject {
    func loadStatus() -> UploadStatusSnapshot
    func saveStatus(_ snapshot: UploadStatusSnapshot)
}

/// 偏好存储实现：写入与 Android 同名的四个键。
public final class KeyValueUploadStatusStore: UploadStatusStore {
    private let store: KeyValueStore

    public init(store: KeyValueStore) {
        self.store = store
    }

    public func loadStatus() -> UploadStatusSnapshot {
        return UploadStatusSnapshot(
            pendingCount: store.integer(forKey: UploadStatusKeys.pendingCount),
            lastStatus: store.string(forKey: UploadStatusKeys.lastStatus) ?? "",
            blockedReason: store.string(forKey: UploadStatusKeys.blockedReason) ?? "",
            blockedAt: Int64(store.integer(forKey: UploadStatusKeys.blockedAt)),
            lastAttemptAt: 0
        )
    }

    public func saveStatus(_ snapshot: UploadStatusSnapshot) {
        store.setInteger(snapshot.pendingCount, forKey: UploadStatusKeys.pendingCount)
        store.setString(snapshot.lastStatus, forKey: UploadStatusKeys.lastStatus)
        store.setString(snapshot.blockedReason, forKey: UploadStatusKeys.blockedReason)
        store.setInteger(Int(snapshot.blockedAt), forKey: UploadStatusKeys.blockedAt)
    }
}
