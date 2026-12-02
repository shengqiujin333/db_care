import Foundation
@testable import AiShouHuCore

/// 宿主测试用内存偏好存储（生产用 `UserDefaultsKeyValueStore`）。
final class InMemoryKeyValueStore: KeyValueStore {
    private var values: [String: Any] = [:]

    func string(forKey key: String) -> String? {
        return values[key] as? String
    }

    func setString(_ value: String?, forKey key: String) {
        if let value = value {
            values[key] = value
        } else {
            values.removeValue(forKey: key)
        }
    }

    func bool(forKey key: String) -> Bool {
        return (values[key] as? Bool) ?? false
    }

    func setBool(_ value: Bool, forKey key: String) {
        values[key] = value
    }

    func integer(forKey key: String) -> Int {
        return (values[key] as? Int) ?? 0
    }

    func setInteger(_ value: Int, forKey key: String) {
        values[key] = value
    }

    func removeValue(forKey key: String) {
        values.removeValue(forKey: key)
    }

    func allKeys() -> [String] {
        return Array(values.keys)
    }

    func contains(key: String) -> Bool {
        return values[key] != nil
    }

    /// 直接写入原始字符串，用于构造损坏 JSON 等异常输入。
    func setRawString(_ value: String, forKey key: String) {
        values[key] = value
    }
}

/// 宿主测试用内存待发箱存储（生产用 `SQLiteUploadOutboxStore`）。
final class InMemoryUploadOutboxStore: UploadOutboxStore {
    private(set) var rows: [String: UploadOutboxRow] = [:]
    private(set) var writes = 0
    var insertResult = true

    private func key(_ deviceId: String, _ time: Int64) -> String {
        return "\(deviceId)#\(time)"
    }

    func insertIfAbsent(_ row: UploadOutboxRow) -> Bool {
        writes += 1
        guard insertResult else { return false }
        let rowKey = key(row.deviceId, row.time)
        guard rows[rowKey] == nil else { return false }
        rows[rowKey] = UploadOutboxRow(
            deviceId: row.deviceId,
            time: row.time,
            temperature: row.temperature,
            humidity: row.humidity,
            attempts: 0,
            nextAttemptAt: 0
        )
        return true
    }

    func dueRows(now: Int64, maxAttempts: Int, limit: Int) -> [UploadOutboxRow] {
        return rows.values
            .filter { $0.nextAttemptAt <= now && $0.attempts < maxAttempts }
            .sorted { lhs, rhs in
                if lhs.nextAttemptAt != rhs.nextAttemptAt {
                    return lhs.nextAttemptAt < rhs.nextAttemptAt
                }
                if lhs.time != rhs.time {
                    return lhs.time < rhs.time
                }
                return lhs.deviceId < rhs.deviceId
            }
            .prefix(limit)
            .map { $0 }
    }

    func delete(deviceId: String, time: Int64) {
        rows.removeValue(forKey: key(deviceId, time))
    }

    func updateRetry(deviceId: String, time: Int64, attempts: Int, nextAttemptAt: Int64) {
        let rowKey = key(deviceId, time)
        guard let row = rows[rowKey] else { return }
        rows[rowKey] = row.with(attempts: attempts, nextAttemptAt: nextAttemptAt)
    }

    func count() -> Int {
        return rows.count
    }

    func resetForManualRetry(maxAttempts: Int) {
        for (rowKey, row) in rows where row.attempts >= maxAttempts {
            rows[rowKey] = row.with(attempts: 0, nextAttemptAt: 0)
        }
    }

    func row(deviceId: String, time: Int64) -> UploadOutboxRow? {
        return rows[key(deviceId, time)]
    }
}

/// 单测用的临时 SQLite 文件（每个用例独立目录，结束时删除）。
final class TempDatabase {
    private(set) var directory: URL
    private(set) var url: URL

    init() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        directory = root.appendingPathComponent("aishouhu-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: nil)
        url = directory.appendingPathComponent(SQLiteStore.databaseFileName)
    }

    func openStore() throws -> SQLiteStore {
        return try SQLiteStore(url: url)
    }

    func remove() {
        try? FileManager.default.removeItem(at: directory)
    }
}
