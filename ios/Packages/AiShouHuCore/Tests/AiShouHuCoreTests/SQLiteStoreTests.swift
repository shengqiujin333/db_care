import XCTest
import SQLite3
@testable import AiShouHuCore

/// IOS-DEV-01 / IOS-PRM-01 的存储面：v3 三表结构、幂等写入、范围查询与降级。
final class SQLiteStoreTests: XCTestCase {
    private var temp: TempDatabase!
    private var store: SQLiteStore!
    private let deviceA = "01020304"
    private let deviceB = "A1B2C3D4"

    override func setUpWithError() throws {
        temp = try TempDatabase()
        store = try temp.openStore()
    }

    override func tearDownWithError() throws {
        store = nil
        temp.remove()
        temp = nil
    }

    // MARK: - 结构

    func testSchemaMatchesAndroidV3() throws {
        XCTAssertEqual(store.schemaVersionOnDisk, 3)

        let tables = Set(store.tableNames())
        XCTAssertTrue(tables.contains(SQLiteStore.tableTemperature))
        XCTAssertTrue(tables.contains(SQLiteStore.tableAlarmEvents))
        XCTAssertTrue(tables.contains(SQLiteStore.tablePendingUploads))

        let temperature = try XCTUnwrap(store.schema(forTable: SQLiteStore.tableTemperature))
        XCTAssertEqual(temperature.columns.map { $0.name }, ["time", "device_id", "temperature", "humidity"])
        XCTAssertEqual(temperature.columns.map { $0.type }, ["INTEGER", "TEXT", "REAL", "REAL"])
        XCTAssertEqual(temperature.columns.map { $0.primaryKeyOrder }, [1, 2, 0, 0], "主键必须是 (time, device_id)")
        let temperatureIndex = try XCTUnwrap(
            temperature.indexes.first { $0.name == SQLiteStore.indexTemperatureDevice }
        )
        XCTAssertFalse(temperatureIndex.unique)
        XCTAssertEqual(temperatureIndex.columns, ["device_id", "time"])

        let alarms = try XCTUnwrap(store.schema(forTable: SQLiteStore.tableAlarmEvents))
        XCTAssertEqual(alarms.columns.map { $0.name }, ["id", "time", "device_id", "type", "message"])
        XCTAssertEqual(alarms.columns.map { $0.primaryKeyOrder }, [1, 0, 0, 0, 0])
        XCTAssertEqual(alarms.columns.first?.type, "INTEGER")
        let alarmIndex = try XCTUnwrap(alarms.indexes.first { $0.name == SQLiteStore.indexAlarmDevice })
        XCTAssertEqual(alarmIndex.columns, ["device_id", "time"])

        let pending = try XCTUnwrap(store.schema(forTable: SQLiteStore.tablePendingUploads))
        XCTAssertEqual(
            pending.columns.map { $0.name },
            ["device_id", "time", "temperature", "humidity", "attempts", "next_attempt_at"]
        )
        XCTAssertEqual(pending.columns.map { $0.primaryKeyOrder }, [1, 2, 0, 0, 0, 0], "主键必须是 (device_id, time)")
        XCTAssertEqual(pending.columns.first { $0.name == "attempts" }?.defaultValue, "0")
        XCTAssertEqual(pending.columns.first { $0.name == "next_attempt_at" }?.defaultValue, "0")
        let pendingIndex = try XCTUnwrap(
            pending.indexes.first { $0.name == SQLiteStore.indexPendingUploadsNext }
        )
        XCTAssertEqual(pendingIndex.columns, ["next_attempt_at"])
    }

    func testSchemaIsCreatedOnlyOncePerFile() throws {
        let reopened = try SQLiteStore(url: temp.url)
        XCTAssertEqual(reopened.schemaVersionOnDisk, 3)
        XCTAssertEqual(reopened.tableNames().filter { $0 == SQLiteStore.tableTemperature }.count, 1)
    }

    // MARK: - 写入与幂等

    func testGuardInactiveWritesNothing() {
        let outcome = store.storeReading(
            deviceId: deviceA,
            time: 1_700_000_000,
            temperature: 24.5,
            humidity: 55.0,
            guardActive: false
        )
        XCTAssertEqual(outcome, .guardInactive)
        XCTAssertNil(store.latestReading(deviceId: deviceA))
        XCTAssertTrue(store.samples(deviceId: deviceA, from: 0, to: 2_000_000_000).isEmpty)
    }

    func testSameTimeAndDeviceIsIdempotent() throws {
        let first = store.storeReading(
            deviceId: deviceA, time: 1_700_000_000, temperature: 20.0, humidity: 50.0, guardActive: true
        )
        guard case .stored = first else {
            return XCTFail("首次写入必须成功，实际 \(first)")
        }
        let second = store.storeReading(
            deviceId: deviceA, time: 1_700_000_000, temperature: 24.5, humidity: 61.0, guardActive: true
        )
        guard case .stored = second else {
            return XCTFail("幂等覆盖必须成功，实际 \(second)")
        }

        let rows = store.samples(deviceId: deviceA, from: 1_700_000_000, to: 1_700_000_000)
        XCTAssertEqual(rows.count, 1, "同一 (time, device_id) 不得出现两行")
        XCTAssertEqual(rows.first?.temperature, 24.5, "INSERT OR REPLACE 必须写入新值")
        XCTAssertEqual(rows.first?.humidity, 61.0)
    }

    func testLatestReadingPerDeviceUsesMaxTime() {
        XCTAssertEqual(store.storeReading(deviceId: deviceA, time: 100, temperature: 1.0, humidity: 10.0, guardActive: true), .stored(rowId: 1))
        XCTAssertEqual(store.storeReading(deviceId: deviceA, time: 300, temperature: 3.0, humidity: 30.0, guardActive: true), .stored(rowId: 2))
        XCTAssertEqual(store.storeReading(deviceId: deviceA, time: 200, temperature: 2.0, humidity: 20.0, guardActive: true), .stored(rowId: 3))
        XCTAssertEqual(store.storeReading(deviceId: deviceB, time: 150, temperature: 9.0, humidity: 90.0, guardActive: true), .stored(rowId: 4))

        let latest = store.latestReadings()
        XCTAssertEqual(latest.count, 2)
        XCTAssertEqual(latest[deviceA]?.time, 300)
        XCTAssertEqual(latest[deviceA]?.temperature, 3.0)
        XCTAssertEqual(latest[deviceB]?.time, 150)
    }

    func testEmptyDatabaseReturnsEmptyNotFakeZero() {
        XCTAssertTrue(store.latestReadings().isEmpty)
        XCTAssertNil(store.latestReading(deviceId: deviceA))
        XCTAssertTrue(store.samples(deviceId: deviceA, from: 0, to: 1_000).isEmpty)
        XCTAssertNil(store.dailyStats(deviceId: deviceA, dayStart: 0, dayEnd: 1_000))
        XCTAssertTrue(store.sparkline(deviceId: deviceA).isEmpty)
        XCTAssertTrue(store.alarmEvents(deviceId: deviceA, from: 0, to: 1_000).isEmpty)
        XCTAssertTrue(store.allAlarmEvents(from: 0, to: 1_000).isEmpty)
    }

    // MARK: - 查询

    func testSamplesInRangeAreInclusiveAndAscending() {
        _ = store.storeReading(deviceId: deviceA, time: 90, temperature: 9.0, humidity: 90.0, guardActive: true)
        _ = store.storeReading(deviceId: deviceA, time: 100, temperature: 10.0, humidity: 40.0, guardActive: true)
        _ = store.storeReading(deviceId: deviceA, time: 200, temperature: 20.0, humidity: 60.0, guardActive: true)
        _ = store.storeReading(deviceId: deviceA, time: 300, temperature: 30.0, humidity: 70.0, guardActive: true)
        _ = store.storeReading(deviceId: deviceB, time: 150, temperature: 15.0, humidity: 50.0, guardActive: true)

        let rows = store.samples(deviceId: deviceA, from: 100, to: 200)
        XCTAssertEqual(rows.map { $0.time }, [100, 200], "范围含端点且按时间升序")
        XCTAssertEqual(rows.map { $0.temperature }, [10.0, 20.0])
        XCTAssertTrue(store.samples(deviceId: deviceA, from: 200, to: 100).isEmpty, "倒置范围返回空")
    }

    func testDropBaselineWindowIsNowMinusWindowMinusThirtyMinutes() {
        let now: Int64 = 1_700_000_000
        let windowMinutes = 15
        let to = now - Int64(windowMinutes) * 60
        let from = to - Int64(AlarmRules.baselineSlackMinutes) * 60

        _ = store.storeReading(deviceId: deviceA, time: from - 1, temperature: 1.0, humidity: 1.0, guardActive: true)
        _ = store.storeReading(deviceId: deviceA, time: from, temperature: 2.0, humidity: 2.0, guardActive: true)
        _ = store.storeReading(deviceId: deviceA, time: to, temperature: 3.0, humidity: 3.0, guardActive: true)
        _ = store.storeReading(deviceId: deviceA, time: to + 1, temperature: 4.0, humidity: 4.0, guardActive: true)
        _ = store.storeReading(deviceId: deviceA, time: now, temperature: 5.0, humidity: 5.0, guardActive: true)

        let baseline = store.baselineSamples(deviceId: deviceA, now: now, windowMinutes: windowMinutes)
        XCTAssertEqual(baseline.map { $0.time }, [from, to], "窗口必须是 [now-W-30min, now-W]")
        XCTAssertTrue(store.baselineSamples(deviceId: deviceA, now: now, windowMinutes: 0).isEmpty)
        XCTAssertTrue(store.baselineSamples(deviceId: deviceA, now: now, windowMinutes: -5).isEmpty)
    }

    func testAlarmEventsAppendPerEventAndQueryByDeviceOrAll() {
        let first = store.storeAlarmEvent(deviceId: deviceA, type: "drop", message: "温度湿度下降报警", time: 1_000)
        let second = store.storeAlarmEvent(deviceId: deviceA, type: "threshold", message: "温湿度超限报警", time: 1_200)
        let third = store.storeAlarmEvent(deviceId: deviceB, type: "emergency", message: "紧急报警，温度超过65度，谨防火灾", time: 1_100)
        guard case .stored(let firstId) = first, case .stored(let secondId) = second, case .stored(let thirdId) = third else {
            return XCTFail("报警事件写入必须成功")
        }
        XCTAssertLessThan(firstId, secondId)
        XCTAssertLessThan(secondId, thirdId)

        let deviceRows = store.alarmEvents(deviceId: deviceA, from: 0, to: 2_000)
        XCTAssertEqual(deviceRows.map { $0.type }, ["drop", "threshold"], "两条 WARNING 各落一行且按时间升序")
        XCTAssertEqual(deviceRows.first?.message, "温度湿度下降报警")

        let all = store.allAlarmEvents(from: 0, to: 2_000)
        XCTAssertEqual(all.map { $0.deviceId }, [deviceA, deviceB, deviceA])
        XCTAssertTrue(store.alarmEvents(deviceId: deviceA, from: 1_100, to: 1_150).isEmpty)
    }

    func testDailyStatsNilWhenNoSamplesAndCorrectAggregates() throws {
        XCTAssertNil(store.dailyStats(deviceId: deviceA, dayStart: 1_000, dayEnd: 2_000))

        _ = store.storeReading(deviceId: deviceA, time: 1_100, temperature: 10.0, humidity: 40.0, guardActive: true)
        _ = store.storeReading(deviceId: deviceA, time: 1_200, temperature: 20.0, humidity: 60.0, guardActive: true)
        _ = store.storeReading(deviceId: deviceB, time: 1_300, temperature: 99.0, humidity: 99.0, guardActive: true)

        let stats = try XCTUnwrap(store.dailyStats(deviceId: deviceA, dayStart: 1_000, dayEnd: 2_000))
        XCTAssertEqual(stats.count, 2)
        XCTAssertEqual(stats.minTemperature, 10.0)
        XCTAssertEqual(stats.maxTemperature, 20.0)
        XCTAssertEqual(stats.averageTemperature, 15.0, accuracy: 0.0001)
        XCTAssertEqual(stats.minHumidity, 40.0)
        XCTAssertEqual(stats.maxHumidity, 60.0)
        XCTAssertEqual(stats.averageHumidity, 50.0, accuracy: 0.0001)

        XCTAssertNil(store.dailyStats(deviceId: deviceA, dayStart: 3_000, dayEnd: 4_000))
    }

    func testSparklineReturnsLatestThirtyInAscendingOrder() {
        for index in 1...35 {
            _ = store.storeReading(
                deviceId: deviceA,
                time: Int64(index) * 60,
                temperature: Double(index),
                humidity: Double(index),
                guardActive: true
            )
        }
        let points = store.sparkline(deviceId: deviceA, limit: 30)
        XCTAssertEqual(points.count, 30)
        XCTAssertEqual(points.first?.time, Int64(6 * 60), "取最近 30 条")
        XCTAssertEqual(points.last?.time, Int64(35 * 60))
        XCTAssertEqual(points.map { $0.time }, points.map { $0.time }.sorted(), "必须时间正序")
        XCTAssertTrue(store.sparkline(deviceId: deviceA, limit: 0).isEmpty)
    }

    // MARK: - 降级

    func testMissingTableDegradesWithoutCrash() throws {
        try drop(table: SQLiteStore.tableTemperature, at: temp.url)

        XCTAssertNil(store.schema(forTable: SQLiteStore.tableTemperature), "缺表不崩溃")
        XCTAssertTrue(store.samples(deviceId: deviceA, from: 0, to: 1_000).isEmpty)
        XCTAssertNil(store.latestReading(deviceId: deviceA))
        XCTAssertNil(store.dailyStats(deviceId: deviceA, dayStart: 0, dayEnd: 1_000))
        XCTAssertTrue(store.sparkline(deviceId: deviceA).isEmpty)

        guard case .failed = store.storeReading(
            deviceId: deviceA, time: 1, temperature: 1.0, humidity: 1.0, guardActive: true
        ) else {
            return XCTFail("缺表时写入必须报失败，不能伪造成功")
        }
        XCTAssertFalse(store.lastError?.isEmpty ?? true, "失败原因必须可记录")
    }

    func testOpenFailsCleanlyForMissingDirectory() {
        let missing = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("aishouhu-missing-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent(SQLiteStore.databaseFileName)
        XCTAssertThrowsError(try SQLiteStore(url: missing))
    }

    func testOpenFailsCleanlyForNonDatabaseFile() throws {
        let file = temp.directory.appendingPathComponent("not-a-database.sqlite")
        try Data("this is not sqlite".utf8).write(to: file)
        XCTAssertThrowsError(try SQLiteStore(url: file))
    }

    // MARK: - 工具

    private func drop(table: String, at url: URL) throws {
        var handle: OpaquePointer?
        guard sqlite3_open(url.path, &handle) == SQLITE_OK, let handle = handle else {
            return XCTFail("测试辅助：无法打开数据库 \(url.path)")
        }
        defer { sqlite3_close(handle) }
        let rc = sqlite3_exec(handle, "DROP TABLE \(table)", nil, nil, nil)
        XCTAssertEqual(rc, SQLITE_OK, "测试辅助：DROP TABLE 失败")
    }
}
