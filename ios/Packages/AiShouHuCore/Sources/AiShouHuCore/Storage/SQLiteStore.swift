import Foundation
import SQLite3

/// 一条温湿度读数（Unix 秒 + 真实采样时刻）。
public struct TemperatureReading: Equatable {
    public let deviceId: String
    public let time: Int64
    public let temperature: Double
    public let humidity: Double

    public init(deviceId: String, time: Int64, temperature: Double, humidity: Double) {
        self.deviceId = deviceId
        self.time = time
        self.temperature = temperature
        self.humidity = humidity
    }
}

/// 一条报警事件（`alarm_events` 行）。
public struct AlarmRecord: Equatable {
    public let id: Int64
    public let time: Int64
    public let deviceId: String
    public let type: String
    public let message: String

    public init(id: Int64, time: Int64, deviceId: String, type: String, message: String) {
        self.id = id
        self.time = time
        self.deviceId = deviceId
        self.type = type
        self.message = message
    }
}

/// 卡片 sparkline 的一个点（时间正序返回）。
public struct SparklinePoint: Equatable {
    public let time: Int64
    public let temperature: Double

    public init(time: Int64, temperature: Double) {
        self.time = time
        self.temperature = temperature
    }
}

/// 写入结果：不把失败伪装成成功。
public enum StoreWriteOutcome: Equatable {
    /// 已写入，附带 rowId。
    case stored(rowId: Int64)
    /// 守护未运行，按设计不写任何行（不是错误）。
    case guardInactive
    /// 数据库异常/缺表等；`message` 供日志，不抛出到 UI。
    case failed(message: String)
}

/// `PRAGMA table_info` 的一列。
public struct SQLiteColumn: Equatable {
    public let name: String
    public let type: String
    public let notNull: Bool
    public let defaultValue: String?
    /// 复合主键中的顺序（1 起）；0 表示非主键。
    public let primaryKeyOrder: Int
}

/// `PRAGMA index_list` / `index_info` 的一个索引。
public struct SQLiteIndex: Equatable {
    public let name: String
    public let unique: Bool
    public let columns: [String]
}

public struct SQLiteTableSchema: Equatable {
    public let columns: [SQLiteColumn]
    public let indexes: [SQLiteIndex]
}

public enum SQLiteStoreError: Error, CustomStringConvertible {
    case openFailed(String)
    case statementFailed(String)

    public var description: String {
        switch self {
        case .openFailed(let message):
            return "sqlite open failed: \(message)"
        case .statementFailed(let message):
            return "sqlite statement failed: \(message)"
        }
    }
}

/// SQLite v3 本地库（系统 libsqlite3，WAL）。
///
/// 三表与 Android `TemperatureDatabaseHelper`（DATABASE_VERSION = 3）逐列一致：
/// - `temperature(time, device_id, temperature, humidity)`，主键 `(time, device_id)`；
/// - `alarm_events(id AUTOINCREMENT, time, device_id, type, message)`；
/// - `pending_uploads(device_id, time, temperature, humidity, attempts, next_attempt_at)`，主键 `(device_id, time)`；
/// 索引 `idx_temperature_device(device_id, time)`、`idx_alarm_device(device_id, time)`、
/// `idx_pending_uploads_next(next_attempt_at)`。
///
/// iOS 新装直接建 v3：不读取 Android 数据库文件，也不做跨平台数据迁移。
/// 失败行为（设计 storage.failure_behavior）：读失败视为无数据，写失败返回 `.failed`，
/// 任何路径都不抛异常到 UI、不补零、不伪造读数。
public final class SQLiteStore {
    public static let databaseFileName = "bwtemperature_database1.sqlite"
    public static let schemaVersion = 3

    public static let tableTemperature = "temperature"
    public static let tableAlarmEvents = "alarm_events"
    public static let tablePendingUploads = "pending_uploads"

    public static let indexTemperatureDevice = "idx_temperature_device"
    public static let indexAlarmDevice = "idx_alarm_device"
    public static let indexPendingUploadsNext = "idx_pending_uploads_next"

    // 列名常量：SQL 与查询都从这里取，避免拼写漂移。
    public static let columnTime = "time"
    public static let columnDeviceId = "device_id"
    public static let columnTemperature = "temperature"
    public static let columnHumidity = "humidity"
    public static let columnAlarmId = "id"
    public static let columnAlarmType = "type"
    public static let columnAlarmMessage = "message"
    public static let columnAttempts = "attempts"
    public static let columnNextAttemptAt = "next_attempt_at"

    // MARK: - 建表语句

    public static let createTemperatureSQL =
        "CREATE TABLE IF NOT EXISTS " + tableTemperature + " (" +
        columnTime + " INTEGER, " +
        columnDeviceId + " TEXT, " +
        columnTemperature + " REAL, " +
        columnHumidity + " REAL, " +
        "PRIMARY KEY(" + columnTime + ", " + columnDeviceId + "))"

    public static let createAlarmEventsSQL =
        "CREATE TABLE IF NOT EXISTS " + tableAlarmEvents + " (" +
        columnAlarmId + " INTEGER PRIMARY KEY AUTOINCREMENT, " +
        columnTime + " INTEGER, " +
        columnDeviceId + " TEXT, " +
        columnAlarmType + " TEXT, " +
        columnAlarmMessage + " TEXT)"

    public static let createTemperatureIndexSQL =
        "CREATE INDEX IF NOT EXISTS " + indexTemperatureDevice +
        " ON " + tableTemperature + "(" + columnDeviceId + ", " + columnTime + ")"

    public static let createAlarmIndexSQL =
        "CREATE INDEX IF NOT EXISTS " + indexAlarmDevice +
        " ON " + tableAlarmEvents + "(" + columnDeviceId + ", " + columnTime + ")"

    public static let createPendingUploadsSQL =
        "CREATE TABLE IF NOT EXISTS " + tablePendingUploads + " (" +
        columnDeviceId + " TEXT, " +
        columnTime + " INTEGER, " +
        columnTemperature + " REAL, " +
        columnHumidity + " REAL, " +
        columnAttempts + " INTEGER DEFAULT 0, " +
        columnNextAttemptAt + " INTEGER DEFAULT 0, " +
        "PRIMARY KEY(" + columnDeviceId + ", " + columnTime + "))"

    public static let createPendingUploadsIndexSQL =
        "CREATE INDEX IF NOT EXISTS " + indexPendingUploadsNext +
        " ON " + tablePendingUploads + "(" + columnNextAttemptAt + ")"

    public static var createStatements: [String] {
        return [
            createTemperatureSQL,
            createAlarmEventsSQL,
            createTemperatureIndexSQL,
            createAlarmIndexSQL,
            createPendingUploadsSQL,
            createPendingUploadsIndexSQL
        ]
    }

    // MARK: - 读写语句（与 Android 同名 SQL 语义一致）

    public static let insertTemperatureSQL =
        "INSERT OR REPLACE INTO " + tableTemperature +
        " (" + columnTime + ", " + columnDeviceId + ", " + columnTemperature + ", " + columnHumidity + ") " +
        "VALUES (?, ?, ?, ?)"

    public static let insertAlarmSQL =
        "INSERT INTO " + tableAlarmEvents +
        " (" + columnTime + ", " + columnDeviceId + ", " + columnAlarmType + ", " + columnAlarmMessage + ") " +
        "VALUES (?, ?, ?, ?)"

    public static let latestReadingsSQL =
        "SELECT t." + columnDeviceId + ", t." + columnTime + ", t." + columnTemperature + ", t." + columnHumidity + " " +
        "FROM " + tableTemperature + " t " +
        "INNER JOIN (SELECT " + columnDeviceId + ", MAX(" + columnTime + ") AS max_time " +
        "FROM " + tableTemperature + " GROUP BY " + columnDeviceId + ") m " +
        "ON t." + columnDeviceId + " = m." + columnDeviceId + " AND t." + columnTime + " = m.max_time"

    public static let latestReadingForDeviceSQL =
        "SELECT " + columnDeviceId + ", " + columnTime + ", " + columnTemperature + ", " + columnHumidity + " " +
        "FROM " + tableTemperature + " WHERE " + columnDeviceId + " = ? " +
        "ORDER BY " + columnTime + " DESC LIMIT 1"

    public static let samplesInRangeSQL =
        "SELECT " + columnDeviceId + ", " + columnTime + ", " + columnTemperature + ", " + columnHumidity + " " +
        "FROM " + tableTemperature + " WHERE " + columnDeviceId + " = ? " +
        "AND " + columnTime + " BETWEEN ? AND ? ORDER BY " + columnTime + " ASC"

    public static let alarmsForDeviceSQL =
        "SELECT " + columnAlarmId + ", " + columnTime + ", " + columnDeviceId + ", " +
        columnAlarmType + ", " + columnAlarmMessage + " " +
        "FROM " + tableAlarmEvents + " WHERE " + columnDeviceId + " = ? " +
        "AND " + columnTime + " BETWEEN ? AND ? ORDER BY " + columnTime + " ASC"

    public static let allAlarmsSQL =
        "SELECT " + columnAlarmId + ", " + columnTime + ", " + columnDeviceId + ", " +
        columnAlarmType + ", " + columnAlarmMessage + " " +
        "FROM " + tableAlarmEvents + " WHERE " + columnTime + " BETWEEN ? AND ? " +
        "ORDER BY " + columnTime + " ASC"

    public static let dailyStatsSQL =
        "SELECT COUNT(*), " +
        "MIN(" + columnTemperature + "), MAX(" + columnTemperature + "), AVG(" + columnTemperature + "), " +
        "MIN(" + columnHumidity + "), MAX(" + columnHumidity + "), AVG(" + columnHumidity + ") " +
        "FROM " + tableTemperature + " WHERE " + columnDeviceId + " = ? " +
        "AND " + columnTime + " BETWEEN ? AND ?"

    public static let sparklineSQL =
        "SELECT " + columnTime + ", " + columnTemperature + " FROM " + tableTemperature + " " +
        "WHERE " + columnDeviceId + " = ? ORDER BY " + columnTime + " DESC LIMIT ?"

    public static let outboxInsertSQL =
        "INSERT OR IGNORE INTO " + tablePendingUploads +
        " (" + columnDeviceId + ", " + columnTime + ", " + columnTemperature + ", " + columnHumidity + ", " +
        columnAttempts + ", " + columnNextAttemptAt + ") VALUES (?, ?, ?, ?, 0, 0)"

    public static let outboxRowSQL =
        "SELECT " + columnDeviceId + ", " + columnTime + ", " + columnTemperature + ", " + columnHumidity + ", " +
        columnAttempts + ", " + columnNextAttemptAt + " FROM " + tablePendingUploads +
        " WHERE " + columnDeviceId + " = ? AND " + columnTime + " = ? LIMIT 1"

    public static let outboxDueSQL =
        "SELECT " + columnDeviceId + ", " + columnTime + ", " + columnTemperature + ", " + columnHumidity + ", " +
        columnAttempts + ", " + columnNextAttemptAt + " FROM " + tablePendingUploads +
        " WHERE " + columnNextAttemptAt + " <= ? AND " + columnAttempts + " < ? " +
        "ORDER BY " + columnNextAttemptAt + " ASC, " + columnTime + " ASC, " + columnDeviceId + " ASC LIMIT ?"

    public static let outboxCountSQL = "SELECT COUNT(*) FROM " + tablePendingUploads

    public static let outboxDeleteSQL =
        "DELETE FROM " + tablePendingUploads + " WHERE " + columnDeviceId + " = ? AND " + columnTime + " = ?"

    public static let outboxUpdateRetrySQL =
        "UPDATE " + tablePendingUploads + " SET " + columnAttempts + " = ?, " + columnNextAttemptAt + " = ? " +
        "WHERE " + columnDeviceId + " = ? AND " + columnTime + " = ?"

    public static let outboxResetSQL =
        "UPDATE " + tablePendingUploads + " SET " + columnAttempts + " = 0, " + columnNextAttemptAt + " = 0 " +
        "WHERE " + columnAttempts + " >= ?"

    // MARK: - 生命周期

    private var handle: OpaquePointer?
    private let url: URL

    /// 最近一次失败原因（成功路径为 nil）。只用于日志/证据，不参与业务判断。
    public private(set) var lastError: String?

    /// 打开（不存在则创建）数据库，并按 `PRAGMA user_version` 建/补 v3 结构。
    public init(url: URL) throws {
        self.url = url
        var opened: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let rc = sqlite3_open_v2(url.path, &opened, flags, nil)
        guard rc == SQLITE_OK, let database = opened else {
            let message = opened.map { String(cString: sqlite3_errmsg($0)) } ?? "rc=\(rc)"
            if let opened = opened {
                sqlite3_close_v2(opened)
            }
            throw SQLiteStoreError.openFailed(message)
        }
        self.handle = database
        do {
            try setupSchema()
        } catch {
            sqlite3_close_v2(database)
            self.handle = nil
            throw error
        }
    }

    deinit {
        if let handle = handle {
            sqlite3_close_v2(handle)
        }
    }

    public var databasePath: String {
        return url.path
    }

    /// 磁盘上的 `PRAGMA user_version`（v3 = 3）。
    public var schemaVersionOnDisk: Int {
        guard let statement = try? prepare("PRAGMA user_version") else { return -1 }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { return -1 }
        return Int(sqlite3_column_int(statement, 0))
    }

    private func setupSchema() throws {
        // WAL 打不开（例如只读介质）不影响后续语义判断；失败只记录。
        _ = execute("PRAGMA journal_mode=WAL")

        let version = schemaVersionOnDisk
        if version == 0 {
            for sql in SQLiteStore.createStatements {
                try executeOrThrow(sql)
            }
            try executeOrThrow("PRAGMA user_version = \(SQLiteStore.schemaVersion)")
        } else if version < SQLiteStore.schemaVersion {
            // 后续 iOS 版本升级：只补新的待发箱表，不改既有列语义与数据。
            try executeOrThrow(SQLiteStore.createPendingUploadsSQL)
            try executeOrThrow(SQLiteStore.createPendingUploadsIndexSQL)
            try executeOrThrow("PRAGMA user_version = \(SQLiteStore.schemaVersion)")
        }
    }

    // MARK: - 写入

    /// 存一条读数。守护未运行（`guardActive == false`）不写任何行。
    /// 同 `(time, device_id)` 由复合主键 + `INSERT OR REPLACE` 幂等。
    public func storeReading(
        deviceId: String,
        time: Int64,
        temperature: Double,
        humidity: Double,
        guardActive: Bool
    ) -> StoreWriteOutcome {
        guard guardActive else { return .guardInactive }
        guard let statement = try? prepare(SQLiteStore.insertTemperatureSQL) else {
            return .failed(message: lastError ?? "prepare failed")
        }
        defer { sqlite3_finalize(statement) }
        bindInt64(statement, 1, time)
        bindText(statement, 2, deviceId)
        bindDouble(statement, 3, temperature)
        bindDouble(statement, 4, humidity)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            return .failed(message: captureError())
        }
        let rowId = handle.map { sqlite3_last_insert_rowid($0) } ?? 0
        return .stored(rowId: rowId)
    }

    /// 存一条报警事件。每次 WARNING/ALARM 都追加一行（由调用方按 `AlarmOutcome.writesAlarmEvent` 决定）。
    public func storeAlarmEvent(
        deviceId: String,
        type: String,
        message: String,
        time: Int64
    ) -> StoreWriteOutcome {
        guard let statement = try? prepare(SQLiteStore.insertAlarmSQL) else {
            return .failed(message: lastError ?? "prepare failed")
        }
        defer { sqlite3_finalize(statement) }
        bindInt64(statement, 1, time)
        bindText(statement, 2, deviceId)
        bindText(statement, 3, type)
        bindText(statement, 4, message)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            return .failed(message: captureError())
        }
        let rowId = handle.map { sqlite3_last_insert_rowid($0) } ?? 0
        return .stored(rowId: rowId)
    }

    // MARK: - 读数查询

    /// 全部设备各自最新一条读数（卡片首屏）。无数据返回空字典，不返回 0 值行。
    public func latestReadings() -> [String: TemperatureReading] {
        guard let statement = try? prepare(SQLiteStore.latestReadingsSQL) else { return [:] }
        defer { sqlite3_finalize(statement) }
        var result: [String: TemperatureReading] = [:]
        while sqlite3_step(statement) == SQLITE_ROW {
            if let reading = reading(from: statement) {
                result[reading.deviceId] = reading
            }
        }
        return result
    }

    public func latestReading(deviceId: String) -> TemperatureReading? {
        guard let statement = try? prepare(SQLiteStore.latestReadingForDeviceSQL) else { return nil }
        defer { sqlite3_finalize(statement) }
        bindText(statement, 1, deviceId)
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return reading(from: statement)
    }

    /// 时间范围样本（含端点），时间升序。
    public func samples(deviceId: String, from: Int64, to: Int64) -> [TemperatureReading] {
        guard from <= to else { return [] }
        guard let statement = try? prepare(SQLiteStore.samplesInRangeSQL) else { return [] }
        defer { sqlite3_finalize(statement) }
        bindText(statement, 1, deviceId)
        bindInt64(statement, 2, from)
        bindInt64(statement, 3, to)
        var rows: [TemperatureReading] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            if let reading = reading(from: statement) {
                rows.append(reading)
            }
        }
        return rows
    }

    /// 下降判定基线窗口：`[now - W - 30min, now - W]`（设计 `alarm_evaluator`）。
    /// `windowMinutes <= 0` 返回空（不是兜底到 0 值样本）。
    public func baselineSamples(deviceId: String, now: Int64, windowMinutes: Int) -> [TemperatureReading] {
        guard let window = AlarmRules.baselineWindow(now: now, windowMinutes: windowMinutes) else {
            return []
        }
        return samples(deviceId: deviceId, from: window.from, to: window.to)
    }

    /// 最近 `limit` 条温度，返回时间正序（最早的在前）。
    public func sparkline(deviceId: String, limit: Int = 30) -> [SparklinePoint] {
        guard limit > 0 else { return [] }
        guard let statement = try? prepare(SQLiteStore.sparklineSQL) else { return [] }
        defer { sqlite3_finalize(statement) }
        bindText(statement, 1, deviceId)
        sqlite3_bind_int(statement, 2, Int32(limit))
        var points: [SparklinePoint] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let time = sqlite3_column_int64(statement, 0)
            let temperature = sqlite3_column_double(statement, 1)
            points.append(SparklinePoint(time: time, temperature: temperature))
        }
        points.reverse()
        return points
    }

    /// 单设备单日统计。无样本返回 nil（不构造 `0` 值统计）。
    public func dailyStats(deviceId: String, dayStart: Int64, dayEnd: Int64) -> DailyStats? {
        guard dayStart <= dayEnd else { return nil }
        guard let statement = try? prepare(SQLiteStore.dailyStatsSQL) else { return nil }
        defer { sqlite3_finalize(statement) }
        bindText(statement, 1, deviceId)
        bindInt64(statement, 2, dayStart)
        bindInt64(statement, 3, dayEnd)
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        let count = Int(sqlite3_column_int(statement, 0))
        guard count > 0 else { return nil }
        return DailyStats(
            deviceId: deviceId,
            count: count,
            minTemperature: sqlite3_column_double(statement, 1),
            maxTemperature: sqlite3_column_double(statement, 2),
            averageTemperature: sqlite3_column_double(statement, 3),
            minHumidity: sqlite3_column_double(statement, 4),
            maxHumidity: sqlite3_column_double(statement, 5),
            averageHumidity: sqlite3_column_double(statement, 6)
        )
    }

    // MARK: - 报警查询

    public func alarmEvents(deviceId: String, from: Int64, to: Int64) -> [AlarmRecord] {
        guard from <= to else { return [] }
        guard let statement = try? prepare(SQLiteStore.alarmsForDeviceSQL) else { return [] }
        defer { sqlite3_finalize(statement) }
        bindText(statement, 1, deviceId)
        bindInt64(statement, 2, from)
        bindInt64(statement, 3, to)
        return alarmRows(from: statement)
    }

    public func allAlarmEvents(from: Int64, to: Int64) -> [AlarmRecord] {
        guard from <= to else { return [] }
        guard let statement = try? prepare(SQLiteStore.allAlarmsSQL) else { return [] }
        defer { sqlite3_finalize(statement) }
        bindInt64(statement, 1, from)
        bindInt64(statement, 2, to)
        return alarmRows(from: statement)
    }

    // MARK: - 待发箱（与 UploadOutboxStore 语义一致；异常时降级返回值）

    /// 幂等插入；已存在或失败返回 false（不报告成功）。
    public func outboxInsert(_ row: UploadOutboxRow) -> Bool {
        if outboxRow(deviceId: row.deviceId, time: row.time) != nil {
            return false
        }
        guard let statement = try? prepare(SQLiteStore.outboxInsertSQL) else { return false }
        defer { sqlite3_finalize(statement) }
        bindText(statement, 1, row.deviceId)
        bindInt64(statement, 2, row.time)
        bindDouble(statement, 3, row.temperature)
        bindDouble(statement, 4, row.humidity)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            _ = captureError()
            return false
        }
        let changes = handle.map { sqlite3_changes($0) } ?? 0
        return changes > 0
    }

    public func outboxRow(deviceId: String, time: Int64) -> UploadOutboxRow? {
        guard let statement = try? prepare(SQLiteStore.outboxRowSQL) else { return nil }
        defer { sqlite3_finalize(statement) }
        bindText(statement, 1, deviceId)
        bindInt64(statement, 2, time)
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return outboxRow(from: statement)
    }

    public func outboxDueRows(now: Int64, maxAttempts: Int, limit: Int) -> [UploadOutboxRow] {
        guard maxAttempts > 0, limit > 0 else { return [] }
        guard let statement = try? prepare(SQLiteStore.outboxDueSQL) else { return [] }
        defer { sqlite3_finalize(statement) }
        bindInt64(statement, 1, now)
        sqlite3_bind_int(statement, 2, Int32(maxAttempts))
        sqlite3_bind_int(statement, 3, Int32(limit))
        var rows: [UploadOutboxRow] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            if let row = outboxRow(from: statement) {
                rows.append(row)
            }
        }
        return rows
    }

    public func outboxDelete(deviceId: String, time: Int64) {
        guard let statement = try? prepare(SQLiteStore.outboxDeleteSQL) else { return }
        defer { sqlite3_finalize(statement) }
        bindText(statement, 1, deviceId)
        bindInt64(statement, 2, time)
        if sqlite3_step(statement) != SQLITE_DONE {
            _ = captureError()
        }
    }

    public func outboxUpdateRetry(deviceId: String, time: Int64, attempts: Int, nextAttemptAt: Int64) {
        guard let statement = try? prepare(SQLiteStore.outboxUpdateRetrySQL) else { return }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(attempts))
        bindInt64(statement, 2, nextAttemptAt)
        bindText(statement, 3, deviceId)
        bindInt64(statement, 4, time)
        if sqlite3_step(statement) != SQLITE_DONE {
            _ = captureError()
        }
    }

    public func outboxCount() -> Int {
        guard let statement = try? prepare(SQLiteStore.outboxCountSQL) else { return 0 }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { return 0 }
        return Int(sqlite3_column_int(statement, 0))
    }

    public func outboxResetForManualRetry(maxAttempts: Int) {
        guard maxAttempts > 0 else { return }
        guard let statement = try? prepare(SQLiteStore.outboxResetSQL) else { return }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(maxAttempts))
        if sqlite3_step(statement) != SQLITE_DONE {
            _ = captureError()
        }
    }

    // MARK: - 结构自检（宿主测试与发布核查共用）

    /// 读取实际落盘结构：列（含主键顺序）与索引（含索引列顺序）。
    /// 表不存在时返回 nil（缺表不崩溃）。
    public func schema(forTable table: String) -> SQLiteTableSchema? {
        guard let columns = columns(inTable: table), !columns.isEmpty else {
            return nil
        }
        var indexes: [SQLiteIndex] = []
        for (name, unique) in indexList(inTable: table) {
            guard let indexColumns = indexColumns(name: name) else { continue }
            indexes.append(SQLiteIndex(name: name, unique: unique, columns: indexColumns))
        }
        return SQLiteTableSchema(columns: columns, indexes: indexes)
    }

    public func tableNames() -> [String] {
        guard let statement = try? prepare("SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name") else {
            return []
        }
        defer { sqlite3_finalize(statement) }
        var names: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            names.append(text(statement, 0))
        }
        return names
    }

    private func columns(inTable table: String) -> [SQLiteColumn]? {
        guard let statement = try? prepare("PRAGMA table_info('\(table)')") else { return nil }
        defer { sqlite3_finalize(statement) }
        var columns: [SQLiteColumn] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let defaultValue: String?
            if sqlite3_column_type(statement, 4) == SQLITE_NULL {
                defaultValue = nil
            } else {
                defaultValue = text(statement, 4)
            }
            columns.append(
                SQLiteColumn(
                    name: text(statement, 1),
                    type: text(statement, 2),
                    notNull: sqlite3_column_int(statement, 3) != 0,
                    defaultValue: defaultValue,
                    primaryKeyOrder: Int(sqlite3_column_int(statement, 5))
                )
            )
        }
        return columns
    }

    private func indexList(inTable table: String) -> [(String, Bool)] {
        guard let statement = try? prepare("PRAGMA index_list('\(table)')") else { return [] }
        defer { sqlite3_finalize(statement) }
        var indexes: [(String, Bool)] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            indexes.append((text(statement, 1), sqlite3_column_int(statement, 2) != 0))
        }
        return indexes
    }

    private func indexColumns(name: String) -> [String]? {
        guard let statement = try? prepare("PRAGMA index_info('\(name)')") else { return nil }
        defer { sqlite3_finalize(statement) }
        var columns: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            columns.append(text(statement, 2))
        }
        return columns
    }

    // MARK: - 行映射

    private func reading(from statement: OpaquePointer) -> TemperatureReading? {
        let deviceId = text(statement, 0)
        guard !deviceId.isEmpty else { return nil }
        return TemperatureReading(
            deviceId: deviceId,
            time: sqlite3_column_int64(statement, 1),
            temperature: sqlite3_column_double(statement, 2),
            humidity: sqlite3_column_double(statement, 3)
        )
    }

    private func alarmRows(from statement: OpaquePointer) -> [AlarmRecord] {
        var rows: [AlarmRecord] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            rows.append(
                AlarmRecord(
                    id: sqlite3_column_int64(statement, 0),
                    time: sqlite3_column_int64(statement, 1),
                    deviceId: text(statement, 2),
                    type: text(statement, 3),
                    message: text(statement, 4)
                )
            )
        }
        return rows
    }

    private func outboxRow(from statement: OpaquePointer) -> UploadOutboxRow? {
        let deviceId = text(statement, 0)
        guard !deviceId.isEmpty else { return nil }
        return UploadOutboxRow(
            deviceId: deviceId,
            time: sqlite3_column_int64(statement, 1),
            temperature: sqlite3_column_double(statement, 2),
            humidity: sqlite3_column_double(statement, 3),
            attempts: Int(sqlite3_column_int(statement, 4)),
            nextAttemptAt: sqlite3_column_int64(statement, 5)
        )
    }

    // MARK: - SQLite 底层

    private static let transientDestructor = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    @discardableResult
    private func execute(_ sql: String) -> Bool {
        guard let handle = handle else {
            lastError = "database not open"
            return false
        }
        var errorPointer: UnsafeMutablePointer<CChar>?
        let rc = sqlite3_exec(handle, sql, nil, nil, &errorPointer)
        guard rc == SQLITE_OK else {
            let message = errorPointer.map { String(cString: $0) } ?? String(cString: sqlite3_errmsg(handle))
            if let errorPointer = errorPointer {
                sqlite3_free(errorPointer)
            }
            lastError = message
            return false
        }
        return true
    }

    private func executeOrThrow(_ sql: String) throws {
        guard execute(sql) else {
            throw SQLiteStoreError.statementFailed(lastError ?? "unknown")
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        guard let handle = handle else {
            throw SQLiteStoreError.statementFailed("database not open")
        }
        var statement: OpaquePointer?
        let rc = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard rc == SQLITE_OK, let prepared = statement else {
            let message = String(cString: sqlite3_errmsg(handle))
            if let statement = statement {
                sqlite3_finalize(statement)
            }
            lastError = message
            throw SQLiteStoreError.statementFailed(message)
        }
        return prepared
    }

    private func bindText(_ statement: OpaquePointer, _ index: Int32, _ value: String) {
        sqlite3_bind_text(statement, index, value, -1, SQLiteStore.transientDestructor)
    }

    private func bindInt64(_ statement: OpaquePointer, _ index: Int32, _ value: Int64) {
        sqlite3_bind_int64(statement, index, value)
    }

    private func bindDouble(_ statement: OpaquePointer, _ index: Int32, _ value: Double) {
        sqlite3_bind_double(statement, index, value)
    }

    private func text(_ statement: OpaquePointer, _ index: Int32) -> String {
        guard let pointer = sqlite3_column_text(statement, index) else { return "" }
        return String(cString: pointer)
    }

    @discardableResult
    private func captureError() -> String {
        let message: String
        if let handle = handle {
            message = String(cString: sqlite3_errmsg(handle))
        } else {
            message = "database not open"
        }
        lastError = message
        return message
    }
}
