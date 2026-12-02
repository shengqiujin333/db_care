import Foundation

/// 待发箱一行。幂等键是 `(deviceId, time)`；`time` 是真实采样时间（Unix 秒），重试不重写。
public struct UploadOutboxRow: Equatable {
    public let deviceId: String
    public let time: Int64
    public let temperature: Double
    public let humidity: Double
    public let attempts: Int
    public let nextAttemptAt: Int64

    public init(
        deviceId: String,
        time: Int64,
        temperature: Double,
        humidity: Double,
        attempts: Int,
        nextAttemptAt: Int64
    ) {
        self.deviceId = deviceId
        self.time = time
        self.temperature = temperature
        self.humidity = humidity
        self.attempts = attempts
        self.nextAttemptAt = nextAttemptAt
    }

    public func with(attempts: Int, nextAttemptAt: Int64) -> UploadOutboxRow {
        return UploadOutboxRow(
            deviceId: deviceId,
            time: time,
            temperature: temperature,
            humidity: humidity,
            attempts: attempts,
            nextAttemptAt: nextAttemptAt
        )
    }
}

/// 待发箱底层存取。生产实现是 SQLite（`SQLiteUploadOutboxStore`），
/// 宿主测试可用内存实现替换，两者共享同一队列策略。
public protocol UploadOutboxStore: AnyObject {
    /// 幂等插入：已存在 `(deviceId, time)` 时返回 false 且不改动既有行。
    func insertIfAbsent(_ row: UploadOutboxRow) -> Bool

    /// 取 `next_attempt_at <= now` 且 `attempts < maxAttempts` 的到期行。
    func dueRows(now: Int64, maxAttempts: Int, limit: Int) -> [UploadOutboxRow]

    func delete(deviceId: String, time: Int64)

    func updateRetry(deviceId: String, time: Int64, attempts: Int, nextAttemptAt: Int64)

    func count() -> Int

    /// 暂停自动重试（永久拒绝时使用）：`attempts` 置为上限，行保留。
    func park(deviceId: String, time: Int64, maxAttempts: Int)

    /// 手动重试：把被暂停（`attempts >= maxAttempts`）的行恢复为可自动重试。
    func resetForManualRetry(maxAttempts: Int)
}

public extension UploadOutboxStore {
    func park(deviceId: String, time: Int64, maxAttempts: Int) {
        updateRetry(deviceId: deviceId, time: time, attempts: maxAttempts, nextAttemptAt: 0)
    }

    func resetForManualRetry(maxAttempts: Int) {}
}

/// 上传待发箱策略（纯逻辑，时间可注入）。
///
/// 与 Android `UploadOutbox` 对等：幂等入队、到期取批、成功删除、失败按
/// `attempts` / `next_attempt_at` 有界退避、park、手动 reset、pendingCount。
/// 存储异常由底层适配器降级（返回 false / 空批 / 0），策略层不崩溃。
public final class UploadOutbox {
    private let store: UploadOutboxStore
    private let nowProvider: () -> Int64

    public init(
        store: UploadOutboxStore,
        now: @escaping () -> Int64 = { Int64(Date().timeIntervalSince1970) }
    ) {
        self.store = store
        self.nowProvider = now
    }

    public var now: Int64 {
        return nowProvider()
    }

    /// 幂等入队：true 表示本次新入队；已存在返回 false（不产生重复行）。
    @discardableResult
    public func enqueue(deviceId: String, time: Int64, temperature: Double, humidity: Double) -> Bool {
        let row = UploadOutboxRow(
            deviceId: deviceId,
            time: time,
            temperature: temperature,
            humidity: humidity,
            attempts: 0,
            nextAttemptAt: 0
        )
        return store.insertIfAbsent(row)
    }

    /// 取一批到期行（`attempts >= maxAttempts` 的行不再自动重试，保留在待发箱）。
    public func dueBatch(
        maxAttempts: Int = UploadPolicy.maxAttempts,
        limit: Int = UploadPolicy.maxBatchRows
    ) -> [UploadOutboxRow] {
        guard maxAttempts > 0, limit > 0 else { return [] }
        return store.dueRows(now: nowProvider(), maxAttempts: maxAttempts, limit: limit)
    }

    /// 上传成功：删除该行。
    public func ack(_ row: UploadOutboxRow) {
        store.delete(deviceId: row.deviceId, time: row.time)
    }

    /// 上传失败：`attempts + 1`，并按 60→1800 s 指数退避推后下次尝试时间。
    @discardableResult
    public func markFailed(_ row: UploadOutboxRow) -> UploadOutboxRow {
        let attempts = row.attempts + 1
        let nextAttemptAt = nowProvider() + UploadPolicy.backoffSeconds(afterAttempt: attempts)
        store.updateRetry(
            deviceId: row.deviceId,
            time: row.time,
            attempts: attempts,
            nextAttemptAt: nextAttemptAt
        )
        return row.with(attempts: attempts, nextAttemptAt: nextAttemptAt)
    }

    public func pendingCount() -> Int {
        return store.count()
    }

    /// 永久拒绝（401/403 或不可重试 4xx）时暂停该行自动重试，行保留。
    public func park(
        _ row: UploadOutboxRow,
        maxAttempts: Int = UploadPolicy.maxAttempts
    ) {
        store.park(deviceId: row.deviceId, time: row.time, maxAttempts: maxAttempts)
    }

    /// 清除阻塞后恢复被暂停的行（批量，不改表结构）。
    public func resetForManualRetry(maxAttempts: Int = UploadPolicy.maxAttempts) {
        store.resetForManualRetry(maxAttempts: maxAttempts)
    }
}
