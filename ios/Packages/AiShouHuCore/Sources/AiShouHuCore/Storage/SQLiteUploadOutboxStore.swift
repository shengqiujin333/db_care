import Foundation

/// 待发箱的 SQLite 适配器（生产实现）。
///
/// 所有操作经由 `SQLiteStore` 的容错入口：表缺失或数据库异常时返回安全默认值
/// （false / 空批 / 0），不抛到调用方、不伪造成功。表结构由 v3 建表语句建立，
/// 本适配器不改表、不加列。
public final class SQLiteUploadOutboxStore: UploadOutboxStore {
    private let store: SQLiteStore

    public init(store: SQLiteStore) {
        self.store = store
    }

    public func insertIfAbsent(_ row: UploadOutboxRow) -> Bool {
        return store.outboxInsert(row)
    }

    public func dueRows(now: Int64, maxAttempts: Int, limit: Int) -> [UploadOutboxRow] {
        return store.outboxDueRows(now: now, maxAttempts: maxAttempts, limit: limit)
    }

    public func delete(deviceId: String, time: Int64) {
        store.outboxDelete(deviceId: deviceId, time: time)
    }

    public func updateRetry(deviceId: String, time: Int64, attempts: Int, nextAttemptAt: Int64) {
        store.outboxUpdateRetry(
            deviceId: deviceId,
            time: time,
            attempts: attempts,
            nextAttemptAt: nextAttemptAt
        )
    }

    public func count() -> Int {
        return store.outboxCount()
    }

    public func park(deviceId: String, time: Int64, maxAttempts: Int) {
        store.outboxUpdateRetry(deviceId: deviceId, time: time, attempts: maxAttempts, nextAttemptAt: 0)
    }

    public func resetForManualRetry(maxAttempts: Int) {
        store.outboxResetForManualRetry(maxAttempts: maxAttempts)
    }
}
