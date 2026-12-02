import XCTest
import SQLite3
import AiShouHuCore

/// Independent verification for `dengbei14/ios/local-data/v1`.
/// Uses only the delivered public API, plus a separate SQLite connection to
/// simulate a missing table. Written by the software-verification role.
final class IndependentLocalDataTests: XCTestCase {

    private let deviceA = "01020304"
    private let deviceB = "A1B2C3D4"

    // MARK: - helpers

    private final class RecordingStore: KeyValueStore {
        var strings: [String: String] = [:]
        var booleans: [String: Bool] = [:]
        var integers: [String: Int] = [:]

        func string(forKey key: String) -> String? { return strings[key] }
        func setString(_ value: String?, forKey key: String) {
            if let value = value { strings[key] = value } else { strings.removeValue(forKey: key) }
        }
        func bool(forKey key: String) -> Bool { return booleans[key] ?? false }
        func setBool(_ value: Bool, forKey key: String) { booleans[key] = value }
        func integer(forKey key: String) -> Int { return integers[key] ?? 0 }
        func setInteger(_ value: Int, forKey key: String) { integers[key] = value }
        func removeValue(forKey key: String) {
            strings.removeValue(forKey: key)
            booleans.removeValue(forKey: key)
            integers.removeValue(forKey: key)
        }
        func allKeys() -> [String] {
            return Array(Set(strings.keys).union(booleans.keys).union(integers.keys))
        }
        func contains(key: String) -> Bool {
            return strings[key] != nil || booleans[key] != nil || integers[key] != nil
        }
    }

    private func makeTempDatabase() throws -> (directory: URL, url: URL) {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("aishouhu-independent-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return (directory, directory.appendingPathComponent("bwtemperature_database1.sqlite"))
    }

    private func cleanUp(_ directory: URL) {
        try? FileManager.default.removeItem(at: directory)
    }

    private func dropTable(_ table: String, at url: URL) throws {
        var handle: OpaquePointer?
        guard sqlite3_open(url.path, &handle) == SQLITE_OK, let handle = handle else {
            throw NSError(domain: "independent", code: 1)
        }
        defer { sqlite3_close(handle) }
        let rc = sqlite3_exec(handle, "DROP TABLE \(table)", nil, nil, nil)
        XCTAssertEqual(rc, SQLITE_OK)
    }

    // MARK: - DeviceBook

    func testIDValidationAndNormalization() {
        XCTAssertEqual(DeviceBook.normalizeId("a1b2c3d4"), "A1B2C3D4")
        XCTAssertEqual(DeviceBook.normalizeId("  DEADBEEF\n"), "DEADBEEF")
        for bad in ["", "1234567", "123456789", "0x123456", "1234 678", "1234-678", "GGGGGGGG"] {
            XCTAssertNil(DeviceBook.normalizeId(bad), "必须拒绝非法 ID: \(bad)")
        }
    }

    func testNameValidationMatchesAndroidRules() {
        XCTAssertEqual(DeviceBook.normalizeName("大宝"), "大宝")
        XCTAssertEqual(DeviceBook.normalizeName("大宝贝"), "大宝贝")
        XCTAssertNil(DeviceBook.normalizeName("大宝贝儿"))
        XCTAssertNil(DeviceBook.normalizeName("大a"))
        XCTAssertNil(DeviceBook.normalizeName("a 宝"))
        XCTAssertEqual(DeviceBook.normalizeName("AbC123"), "abc123")
        XCTAssertEqual(DeviceBook.normalizeName("12345678"), "12345678")
        XCTAssertNil(DeviceBook.normalizeName("123456789"))
        XCTAssertNil(DeviceBook.normalizeName("a_b"))
        XCTAssertNil(DeviceBook.normalizeName(" "))
    }

    func testAddSortDuplicateAndCapacity() {
        let store = RecordingStore()
        let book = DeviceBook(store: store)

        XCTAssertEqual(book.add(id: "00000002", name: "b").entry, DeviceEntry(sensorId: "00000002", name: "b"))
        XCTAssertEqual(book.add(id: "00000001", name: "b").entry, DeviceEntry(sensorId: "00000001", name: "b"))
        XCTAssertEqual(book.add(id: "00000003", name: "A").entry, DeviceEntry(sensorId: "00000003", name: "a"))
        XCTAssertEqual(book.add(id: "00000004", name: "测试").entry, DeviceEntry(sensorId: "00000004", name: "测试"))
        XCTAssertEqual(book.all().map { $0.sensorId }, ["00000003", "00000001", "00000002", "00000004"],
                       "必须先按名称、同名再按 ID 升序")
        XCTAssertEqual(book.add(id: "00000001", name: "另一个"), .rejected(.duplicate))

        for index in 5...9 {
            XCTAssertNotNil(book.add(id: String(format: "0000000%X", index), name: "n\(index)").entry)
        }
        XCTAssertEqual(book.count(), 9)
        let tenth = book.add(id: "0000000A", name: "第十")
        XCTAssertEqual(tenth, .rejected(.capacityReached))
        XCTAssertTrue(tenth.failure?.message.contains("9") == true, "容量提示必须说明最多 9 台")
        XCTAssertEqual(book.count(), 9, "第 10 台不得写入")
    }

    func testDevicePersistenceThroughRealUserDefaults() {
        let suite = "AiShouHu.Independent.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else {
            return XCTFail("无法创建 UserDefaults suite")
        }
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let first = DeviceBook(defaults: defaults)
        XCTAssertNotNil(first.add(id: "aabbccdd", name: "卧室").entry)

        // New instance = simulated relaunch of the app process.
        let second = DeviceBook(defaults: defaults)
        XCTAssertEqual(second.all(), [DeviceEntry(sensorId: "AABBCCDD", name: "卧室")])
    }

    func testRegistryRemoveClearsDeviceParamsAndNotifiesImmediately() {
        let store = RecordingStore()
        let deviceBook = DeviceBook(store: store)
        let paramsBook = ParamsBook(store: store)
        let registry = DeviceRegistry(deviceBook: deviceBook, paramsBook: paramsBook)

        XCTAssertNotNil(registry.add(id: "01020304", name: "客厅").entry)
        XCTAssertNotNil(registry.add(id: "05060708", name: "次卧").entry)
        paramsBook.setDeviceValue("0.25", deviceId: "01020304", parameter: "humdrop")
        paramsBook.setDeviceValue("0.35", deviceId: "05060708", parameter: "humdrop")
        paramsBook.setGlobalValue("9", parameter: "guardtime")

        var removed: [DeviceEntry] = []
        registry.onDeviceRemoved = { removed.append($0) }

        XCTAssertEqual(registry.remove(id: "01020304")?.sensorId, "01020304")
        XCTAssertEqual(removed.map { $0.sensorId }, ["01020304"], "删除必须立即通知卡片墙移除")
        XCTAssertNil(deviceBook.name(forDeviceId: "01020304"))
        XCTAssertEqual(paramsBook.deviceOverrideKeys(deviceId: "01020304"), [])
        XCTAssertEqual(paramsBook.deviceValue(deviceId: "05060708", parameter: "humdrop"), "0.35")
        XCTAssertEqual(paramsBook.globalValue(parameter: "guardtime"), "9", "全局参数不得被删除设备清理")
        XCTAssertEqual(registry.devices().map { $0.sensorId }, ["05060708"])
        XCTAssertNil(registry.remove(id: "01020304"), "重复删除不重复回调")
        XCTAssertEqual(removed.count, 1)
    }

    func testAddingDeviceWritesNoGlobalOrPerDeviceParamSnapshot() {
        let store = RecordingStore()
        let paramsBook = ParamsBook(store: store)
        XCTAssertTrue(paramsBook.applyFirstRunDefaultsIfNeeded())
        let registry = DeviceRegistry(deviceBook: DeviceBook(store: store), paramsBook: paramsBook)
        let keysBefore = Set(store.allKeys())

        XCTAssertNotNil(registry.add(id: "01020304", name: "客厅").entry)

        XCTAssertEqual(Set(store.allKeys()).subtracting(keysBefore), [DeviceBook.mapKey],
                       "新增设备只能写设备映射，不得复制全局快照")
        XCTAssertFalse(paramsBook.hasAnyParams(deviceId: "01020304"))
        XCTAssertEqual(paramsBook.resolvedValue(deviceId: "01020304", parameter: .humidityDrop), "0.1")
    }

    // MARK: - ParamsBook

    func testParamsPrecedenceBlankFallbackAndCodeDefaults() {
        let store = RecordingStore()
        let book = ParamsBook(store: store)

        XCTAssertEqual(book.resolvedValue(deviceId: "01020304", parameter: .humidityDrop), "1", "代码默认 humdrop=1")
        XCTAssertEqual(book.resolvedValue(deviceId: "01020304", parameter: .delayAlarm), "8", "代码默认 delayalarm=8")

        book.setGlobalValue("0.5", parameter: "humdrop")
        XCTAssertEqual(book.resolvedValue(deviceId: "01020304", parameter: .humidityDrop), "0.5")

        book.setDeviceValue("0.2", deviceId: "01020304", parameter: "humdrop")
        XCTAssertEqual(book.resolvedValue(deviceId: "01020304", parameter: .humidityDrop), "0.2")
        XCTAssertEqual(book.resolvedValue(deviceId: "05060708", parameter: .humidityDrop), "0.5")

        book.setDeviceValue("   ", deviceId: "01020304", parameter: "tempdrop")
        XCTAssertEqual(book.resolvedValue(deviceId: "01020304", parameter: .temperatureDrop), "2",
                       "空白每设备值必须回退到全局/代码默认，不能当作 0")
        XCTAssertEqual(ParamsBook.deviceKey(deviceId: "A1B2C3D4", parameter: "humdrop"), "dev_A1B2C3D4_humdrop")
    }

    func testFirstRunDefaultsExactAndOnlyOnce() {
        let store = RecordingStore()
        let book = ParamsBook(store: store)
        XCTAssertTrue(book.applyFirstRunDefaultsIfNeeded())

        let expected = [
            "tempdrop": "2", "humdrop": "0.1", "tempmax": "35", "tempmin": "29",
            "hummax": "75", "hummin": "40", "guardtime": "8", "delayalarm": "10",
            "dengbeialarm": "1", "yuzhialarm": "1", "zhendongalarm": "1", "xianglingalarm": "1",
            "report_time": "07:00"
        ]
        for (key, value) in expected {
            XCTAssertEqual(book.globalValue(parameter: key), value, "首装默认值不符: \(key)")
        }
        book.setGlobalValue("5", parameter: "guardtime")
        XCTAssertFalse(book.applyFirstRunDefaultsIfNeeded(), "已首装不得重复写")
        XCTAssertEqual(book.globalValue(parameter: "guardtime"), "5", "不得覆盖用户值")

        XCTAssertEqual(ParameterDefaults.formReset,
                       ["tempdrop": "1", "humdrop": "4", "tempmax": "35", "tempmin": "29",
                        "hummax": "70", "hummin": "40", "guardtime": "8", "delayalarm": "5"],
                       "设定页默认按钮输入值必须为 1/4/35/29/70/40/8/5")
        XCTAssertEqual(ParameterDefaults.formReset.count, 8)
    }

    func testParamsCleanupOnlyForDeletedDevice() {
        let store = RecordingStore()
        let book = ParamsBook(store: store)
        book.setGlobalValue("8", parameter: "guardtime")
        book.setDeviceValue("0.1", deviceId: "01020304", parameter: "humdrop")
        book.setDeviceValue("40", deviceId: "01020304", parameter: "hummin")
        book.setDeviceValue("0.2", deviceId: "05060708", parameter: "humdrop")

        XCTAssertEqual(book.clearDevice(deviceId: "a1020304"), 0, "非法 ID 不得误删其他设备")
        XCTAssertEqual(book.clearDevice(deviceId: "01020304"), 2)
        XCTAssertFalse(book.hasAnyParams(deviceId: "01020304"))
        XCTAssertTrue(book.hasAnyParams(deviceId: "05060708"))
        XCTAssertEqual(book.globalValue(parameter: "guardtime"), "8")
    }

    // MARK: - Guard countdown

    func testMeasureStateEncodingAndRemainingWithoutSixtyTimesBug() {
        XCTAssertEqual(GuardState.stopped.rawValue, "starting")
        XCTAssertEqual(GuardState.running.rawValue, "stopping")
        XCTAssertEqual(GuardState(stored: "stopping"), .running)
        XCTAssertEqual(GuardState(stored: "starting"), .stopped)
        XCTAssertEqual(GuardState(stored: "unknown"), .stopped)
        XCTAssertEqual(GuardCountdown.measureStateKey, "measure_state")
        XCTAssertEqual(GuardCountdown.finishTimeKey, "finish_guard_time")

        let zone = TimeZone(secondsFromGMT: 8 * 3600)!
        let formatter = GuardCountdown.formatter(timeZone: zone)
        let now = formatter.date(from: "2026-12-02 22:00:00")!
        let finish = formatter.date(from: "2026-12-02 22:30:00")!
        XCTAssertEqual(GuardCountdown.remainingSeconds(finish: finish, now: now), 1_800)
        XCTAssertNotEqual(GuardCountdown.remainingSeconds(finish: finish, now: now), 108_000,
                          "不得复刻 Android 恢复路径约 60 倍放大")
        XCTAssertEqual(GuardCountdown.displayText(remainingSeconds: 1_800), "00:30:00")
    }

    func testGuardExpiryInvalidAndCrossDay() {
        let zone = TimeZone(secondsFromGMT: 8 * 3600)!
        let formatter = GuardCountdown.formatter(timeZone: zone)
        let now = formatter.date(from: "2026-12-02 23:30:00")!

        let start = GuardCountdown.startTransition(now: now, hours: 2, timeZone: zone)
        XCTAssertEqual(start?.state, .running)
        XCTAssertEqual(start?.finishTime, "2026-12-03 01:30:00", "跨日必须进位")
        let status = GuardCountdown.status(
            storedMeasureState: "stopping",
            storedFinishTime: start?.finishTime,
            now: now,
            timeZone: zone
        )
        XCTAssertEqual(status, .running(remainingSeconds: 7_200))

        XCTAssertEqual(
            GuardCountdown.status(storedMeasureState: "stopping",
                                  storedFinishTime: "2026-12-02 23:00:00",
                                  now: now, timeZone: zone),
            .expired(overdueSeconds: 1_800)
        )
        for bad in ["2026/12/02 22:00:00", "2026-02-30 10:00:00", "2026-12-02 24:00:00", "", "nope"] {
            XCTAssertNil(GuardCountdown.parse(bad, timeZone: zone), "必须拒绝非法时间: \(bad)")
            XCTAssertEqual(
                GuardCountdown.status(storedMeasureState: "stopping",
                                      storedFinishTime: bad, now: now, timeZone: zone),
                .invalidFinishTime(raw: bad)
            )
        }
        XCTAssertEqual(GuardCountdown.stopTransition(now: now, timeZone: zone).state, .stopped)
    }

    // MARK: - SQLite schema / storage

    func testSchemaMatchesDesignExactly() throws {
        let temp = try makeTempDatabase()
        defer { cleanUp(temp.directory) }
        let store = try SQLiteStore(url: temp.url)

        XCTAssertEqual(store.schemaVersionOnDisk, 3)
        XCTAssertEqual(SQLiteStore.databaseFileName, "bwtemperature_database1.sqlite")
        let tables = Set(store.tableNames())
        XCTAssertTrue(tables.isSuperset(of: ["temperature", "alarm_events", "pending_uploads"]))

        let temperature = try XCTUnwrap(store.schema(forTable: "temperature"))
        XCTAssertEqual(temperature.columns.map { $0.name }, ["time", "device_id", "temperature", "humidity"])
        XCTAssertEqual(temperature.columns.map { $0.type }, ["INTEGER", "TEXT", "REAL", "REAL"])
        XCTAssertEqual(temperature.columns.map { $0.primaryKeyOrder }, [1, 2, 0, 0])
        let tempIndex = try XCTUnwrap(temperature.indexes.first { $0.name == "idx_temperature_device" })
        XCTAssertEqual(tempIndex.columns, ["device_id", "time"])

        let alarms = try XCTUnwrap(store.schema(forTable: "alarm_events"))
        XCTAssertEqual(alarms.columns.map { $0.name }, ["id", "time", "device_id", "type", "message"])
        XCTAssertEqual(alarms.columns.map { $0.primaryKeyOrder }, [1, 0, 0, 0, 0])
        let alarmIndex = try XCTUnwrap(alarms.indexes.first { $0.name == "idx_alarm_device" })
        XCTAssertEqual(alarmIndex.columns, ["device_id", "time"])

        let pending = try XCTUnwrap(store.schema(forTable: "pending_uploads"))
        XCTAssertEqual(pending.columns.map { $0.name },
                       ["device_id", "time", "temperature", "humidity", "attempts", "next_attempt_at"])
        XCTAssertEqual(pending.columns.map { $0.primaryKeyOrder }, [1, 2, 0, 0, 0, 0])
        let pendingIndex = try XCTUnwrap(pending.indexes.first { $0.name == "idx_pending_uploads_next" })
        XCTAssertEqual(pendingIndex.columns, ["next_attempt_at"])
    }

    func testGuardGateIdempotencyAndReopenPersistence() throws {
        let temp = try makeTempDatabase()
        defer { cleanUp(temp.directory) }

        var first: SQLiteStore? = try SQLiteStore(url: temp.url)
        let gate = first!.storeReading(deviceId: deviceA, time: 100, temperature: 20.0, humidity: 50.0,
                                       guardActive: false)
        XCTAssertEqual(gate, .guardInactive)
        XCTAssertNil(first!.latestReading(deviceId: deviceA), "守护未运行不得写入")

        _ = first!.storeReading(deviceId: deviceA, time: 100, temperature: 20.0, humidity: 50.0, guardActive: true)
        _ = first!.storeReading(deviceId: deviceA, time: 100, temperature: 24.5, humidity: 61.0, guardActive: true)
        XCTAssertEqual(first!.samples(deviceId: deviceA, from: 0, to: 200).count, 1, "同 (time,device) 必须幂等")
        XCTAssertEqual(first!.latestReading(deviceId: deviceA)?.temperature, 24.5)
        first = nil

        // Reopen the same file (simulated relaunch) and verify persistence + v3.
        let reopened = try SQLiteStore(url: temp.url)
        XCTAssertEqual(reopened.schemaVersionOnDisk, 3)
        XCTAssertEqual(reopened.latestReading(deviceId: deviceA)?.temperature, 24.5)
        XCTAssertEqual(reopened.latestReading(deviceId: deviceA)?.humidity, 61.0)
    }

    func testEmptyQueriesReturnEmptyNotFakeZero() throws {
        let temp = try makeTempDatabase()
        defer { cleanUp(temp.directory) }
        let store = try SQLiteStore(url: temp.url)

        XCTAssertTrue(store.latestReadings().isEmpty)
        XCTAssertNil(store.latestReading(deviceId: deviceA))
        XCTAssertTrue(store.samples(deviceId: deviceA, from: 0, to: 1_000).isEmpty)
        XCTAssertNil(store.dailyStats(deviceId: deviceA, dayStart: 0, dayEnd: 1_000))
        XCTAssertTrue(store.sparkline(deviceId: deviceA).isEmpty)
        XCTAssertTrue(store.alarmEvents(deviceId: deviceA, from: 0, to: 1_000).isEmpty)
        XCTAssertTrue(store.allAlarmEvents(from: 0, to: 1_000).isEmpty)
        XCTAssertEqual(store.outboxCount(), 0)
        XCTAssertTrue(store.outboxDueRows(now: 1_000, maxAttempts: 20, limit: 10).isEmpty)
    }

    func testBaselineWindowAlarmQueriesDailyStatsAndSparkline() throws {
        let temp = try makeTempDatabase()
        defer { cleanUp(temp.directory) }
        let store = try SQLiteStore(url: temp.url)

        let now: Int64 = 1_700_000_000
        let window = 10
        let to = now - Int64(window * 60)
        let from = to - Int64(30 * 60)
        _ = store.storeReading(deviceId: deviceA, time: from - 1, temperature: 1, humidity: 1, guardActive: true)
        _ = store.storeReading(deviceId: deviceA, time: from, temperature: 2, humidity: 2, guardActive: true)
        _ = store.storeReading(deviceId: deviceA, time: to, temperature: 3, humidity: 3, guardActive: true)
        _ = store.storeReading(deviceId: deviceA, time: to + 1, temperature: 4, humidity: 4, guardActive: true)

        XCTAssertEqual(store.baselineSamples(deviceId: deviceA, now: now, windowMinutes: window).map { $0.time },
                       [from, to], "下降基线必须严格是 [now-W-30min, now-W]")
        XCTAssertTrue(store.baselineSamples(deviceId: deviceA, now: now, windowMinutes: 0).isEmpty)

        XCTAssertEqual(store.storeAlarmEvent(deviceId: deviceA, type: "drop", message: "温度湿度下降报警", time: 110),
                       .stored(rowId: 1))
        XCTAssertEqual(store.storeAlarmEvent(deviceId: deviceB, type: "emergency", message: "紧急报警，温度超过65度，谨防火灾", time: 120),
                       .stored(rowId: 2))
        XCTAssertEqual(store.alarmEvents(deviceId: deviceA, from: 0, to: 1_000).map { $0.type }, ["drop"])
        XCTAssertEqual(store.allAlarmEvents(from: 0, to: 1_000).map { $0.type }, ["drop", "emergency"])

        let stats = try XCTUnwrap(store.dailyStats(deviceId: deviceA, dayStart: 0, dayEnd: now))
        XCTAssertEqual(stats.count, 4)
        XCTAssertEqual(stats.minTemperature, 1)
        XCTAssertEqual(stats.maxTemperature, 4)
        XCTAssertEqual(stats.averageTemperature, 2.5, accuracy: 0.0001)

        for index in 1...35 {
            _ = store.storeReading(deviceId: deviceB, time: Int64(index), temperature: Double(index),
                                   humidity: 0, guardActive: true)
        }
        let points = store.sparkline(deviceId: deviceB, limit: 30)
        XCTAssertEqual(points.count, 30)
        XCTAssertEqual(points.first?.time, 6)
        XCTAssertEqual(points.last?.time, 35)
        XCTAssertEqual(points.map { $0.time }, points.map { $0.time }.sorted())
    }

    // MARK: - Outbox

    func testOutboxSQLiteIdempotencyBackoffParkAndReset() throws {
        let temp = try makeTempDatabase()
        defer { cleanUp(temp.directory) }
        let store = try SQLiteStore(url: temp.url)
        var clock: Int64 = 1_000_000
        let outbox = UploadOutbox(store: SQLiteUploadOutboxStore(store: store), now: { clock })

        XCTAssertTrue(outbox.enqueue(deviceId: deviceA, time: 100, temperature: 20, humidity: 50))
        XCTAssertFalse(outbox.enqueue(deviceId: deviceA, time: 100, temperature: 99, humidity: 99))
        XCTAssertTrue(outbox.enqueue(deviceId: deviceA, time: 200, temperature: 21, humidity: 51))
        XCTAssertEqual(outbox.pendingCount(), 2)

        let batch = outbox.dueBatch(maxAttempts: 20, limit: 50)
        XCTAssertEqual(batch.map { $0.time }, [100, 200])
        XCTAssertEqual(batch.first?.temperature, 20, "幂等入队不得改写既有行")

        var row = batch[0]
        let backoff: [Int64] = [60, 120, 240, 480, 960, 1800]
        for (index, seconds) in backoff.enumerated() {
            row = outbox.markFailed(row)
            XCTAssertEqual(row.attempts, index + 1)
            XCTAssertEqual(row.nextAttemptAt, clock + seconds)
            clock = row.nextAttemptAt - 1
            XCTAssertFalse(outbox.dueBatch().contains { $0.time == 100 },
                           "退避未到期不得取到该行")
            clock = row.nextAttemptAt
            XCTAssertTrue(outbox.dueBatch().contains { $0.time == 100 },
                          "按设计 next_attempt_at <= now 的边界必须可取")
        }
        // 最后一次退避尚未到期时，只应取到另一条从未失败的行。
        clock = row.nextAttemptAt - 1
        XCTAssertEqual(outbox.dueBatch().map { $0.time }, [200], "退避未到期的行必须被过滤")
        outbox.ack(row)
        XCTAssertEqual(outbox.pendingCount(), 1)

        let parked = outbox.dueBatch()[0]
        outbox.park(parked, maxAttempts: 20)
        XCTAssertEqual(store.outboxRow(deviceId: deviceA, time: 200)?.attempts, 20)
        XCTAssertTrue(outbox.dueBatch().isEmpty, "attempts >= 20 不再自动取批")
        outbox.resetForManualRetry()
        XCTAssertEqual(store.outboxRow(deviceId: deviceA, time: 200)?.attempts, 0)
        XCTAssertEqual(outbox.dueBatch().count, 1)
    }

    func testOutboxDegradesWhenPendingTableMissing() throws {
        let temp = try makeTempDatabase()
        defer { cleanUp(temp.directory) }
        let store = try SQLiteStore(url: temp.url)
        try dropTable("pending_uploads", at: temp.url)

        let outbox = UploadOutbox(store: SQLiteUploadOutboxStore(store: store), now: { 1_000 })
        XCTAssertFalse(outbox.enqueue(deviceId: deviceA, time: 100, temperature: 20, humidity: 50))
        XCTAssertTrue(outbox.dueBatch().isEmpty)
        XCTAssertEqual(outbox.pendingCount(), 0)
        outbox.resetForManualRetry()
        XCTAssertNil(store.outboxRow(deviceId: deviceA, time: 100))
    }

    func testAlarmOutcomeGatingMatchesDesign() {
        XCTAssertTrue(AlarmOutcome.drop.writesAlarmEvent)
        XCTAssertTrue(AlarmOutcome.threshold.writesAlarmEvent)
        XCTAssertTrue(AlarmOutcome.emergency.writesAlarmEvent)
        XCTAssertFalse(AlarmOutcome.none.writesAlarmEvent)
        XCTAssertFalse(AlarmOutcome.notConfigured.writesAlarmEvent)
        XCTAssertEqual(AlarmOutcome.drop.eventType, "drop")
        XCTAssertEqual(AlarmOutcome.threshold.eventType, "threshold")
        XCTAssertEqual(AlarmOutcome.emergency.eventType, "emergency")
        XCTAssertNil(AlarmOutcome.none.eventType)
    }
}
