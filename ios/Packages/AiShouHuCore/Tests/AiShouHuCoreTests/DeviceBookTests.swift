import XCTest
@testable import AiShouHuCore

/// IOS-DEV-01：设备簿校验、容量、排序、删除清理与持久化。
final class DeviceBookTests: XCTestCase {

    func testIdMustBeExactlyEightHexAndUppercased() {
        XCTAssertEqual(DeviceBook.normalizeId("a1b2c3d4"), "A1B2C3D4")
        XCTAssertEqual(DeviceBook.normalizeId(" 01020304 "), "01020304")
        XCTAssertEqual(DeviceBook.normalizeId("DEADBEEF"), "DEADBEEF")

        XCTAssertNil(DeviceBook.normalizeId("0102030"), "7 位必须拒绝")
        XCTAssertNil(DeviceBook.normalizeId("010203040"), "9 位必须拒绝")
        XCTAssertNil(DeviceBook.normalizeId("0102030G"), "非 HEX 必须拒绝")
        XCTAssertNil(DeviceBook.normalizeId("0x01020304"), "带前缀必须拒绝")
        XCTAssertNil(DeviceBook.normalizeId("01 20304"), "内部空格必须拒绝")
        XCTAssertNil(DeviceBook.normalizeId("01-02-0304"), "分隔符必须拒绝")
        XCTAssertNil(DeviceBook.normalizeId(""), "空串必须拒绝")
    }

    func testHanNameAllowsAtMostThreeCharacters() {
        XCTAssertEqual(DeviceBook.normalizeName("大宝"), "大宝")
        XCTAssertEqual(DeviceBook.normalizeName("大宝贝"), "大宝贝")
        XCTAssertEqual(DeviceBook.normalizeName(" 大宝 "), "大宝")
        XCTAssertNil(DeviceBook.normalizeName("大宝贝儿"), "4 个汉字必须拒绝")
        XCTAssertNil(DeviceBook.normalizeName("大a"), "中英混合必须拒绝")
        XCTAssertNil(DeviceBook.normalizeName("大 宝"), "含空格必须拒绝")
        XCTAssertNil(DeviceBook.normalizeName("大，宝"), "含符号必须拒绝")
    }

    func testLatinNameIsLowercasedAndLimitedToOneToEight() {
        XCTAssertEqual(DeviceBook.normalizeName("AB"), "ab")
        XCTAssertEqual(DeviceBook.normalizeName("A1b2C3d4"), "a1b2c3d4")
        XCTAssertEqual(DeviceBook.normalizeName("a"), "a")
        XCTAssertEqual(DeviceBook.normalizeName("12345678"), "12345678")
        XCTAssertNil(DeviceBook.normalizeName("123456789"), "9 位英数必须拒绝")
        XCTAssertNil(DeviceBook.normalizeName("ab c"), "含空格必须拒绝")
        XCTAssertNil(DeviceBook.normalizeName("ab-c"), "含符号必须拒绝")
        XCTAssertNil(DeviceBook.normalizeName("名字abc"), "中英混合必须拒绝")
        XCTAssertNil(DeviceBook.normalizeName("  "), "纯空白必须拒绝")
    }

    func testAddStoresUppercaseIdAndNormalizedLatinName() {
        let store = InMemoryKeyValueStore()
        let book = DeviceBook(store: store)

        let result = book.add(id: "a1b2c3d4", name: "Kids")
        XCTAssertEqual(result, .added(DeviceEntry(sensorId: "A1B2C3D4", name: "kids")))
        XCTAssertEqual(book.count(), 1)
        XCTAssertTrue(book.contains(id: "a1b2c3d4"))
        XCTAssertEqual(book.name(forDeviceId: "A1B2C3D4"), "kids")
    }

    func testDuplicateIdIsRejectedEvenWithDifferentName() {
        let book = DeviceBook(store: InMemoryKeyValueStore())
        XCTAssertNotNil(book.add(id: "01020304", name: "客厅").entry)
        XCTAssertEqual(book.add(id: "01020304", name: "卧室"), .rejected(.duplicate))
        XCTAssertEqual(book.add(id: "01020304", name: "客厅"), .rejected(.duplicate))
        XCTAssertEqual(book.count(), 1)
    }

    func testInvalidInputsAreRejectedWithDistinctReasons() {
        let book = DeviceBook(store: InMemoryKeyValueStore())
        XCTAssertEqual(book.add(id: "0102030", name: "客厅"), .rejected(.invalidId))
        XCTAssertEqual(book.add(id: "01020304", name: "客厅客厅客厅客厅"), .rejected(.invalidName))
        XCTAssertEqual(book.count(), 0)
    }

    func testNinthDeviceAcceptedAndTenthRejectedWithCapacityMessage() {
        let book = DeviceBook(store: InMemoryKeyValueStore())
        for index in 0..<9 {
            let id = String(format: "%08X", UInt32(index + 1))
            XCTAssertNotNil(book.add(id: id, name: "n\(index + 1)").entry, "第 \(index + 1) 台必须接受")
        }
        XCTAssertEqual(book.count(), 9)
        XCTAssertTrue(book.isAtCapacity)

        let tenth = book.add(id: "0000000A", name: "第十")
        XCTAssertEqual(tenth, .rejected(.capacityReached))
        XCTAssertEqual(tenth.failure?.message.contains("9"), true)
        XCTAssertEqual(book.count(), 9)
    }

    func testDevicesSortedByDisplayNameThenId() {
        let book = DeviceBook(store: InMemoryKeyValueStore())
        XCTAssertNotNil(book.add(id: "00000002", name: "b").entry)
        XCTAssertNotNil(book.add(id: "00000001", name: "b").entry)
        XCTAssertNotNil(book.add(id: "00000003", name: "a").entry)
        XCTAssertNotNil(book.add(id: "00000004", name: "测试").entry)

        let ordered = book.all().map { $0.sensorId }
        XCTAssertEqual(ordered, ["00000003", "00000001", "00000002", "00000004"])
    }

    func testRemoveReturnsEntryAndIsIdempotent() {
        let book = DeviceBook(store: InMemoryKeyValueStore())
        XCTAssertNotNil(book.add(id: "01020304", name: "客厅").entry)

        XCTAssertEqual(book.remove(id: "01020304"), DeviceEntry(sensorId: "01020304", name: "客厅"))
        XCTAssertNil(book.remove(id: "01020304"))
        XCTAssertEqual(book.remove(id: "not-an-id"), nil)
        XCTAssertEqual(book.count(), 0)
    }

    func testStoredJsonSurvivesNewBookInstance() {
        let store = InMemoryKeyValueStore()
        let first = DeviceBook(store: store)
        XCTAssertNotNil(first.add(id: "AABBCCDD", name: "大宝").entry)

        let second = DeviceBook(store: store)
        XCTAssertEqual(second.all(), [DeviceEntry(sensorId: "AABBCCDD", name: "大宝")])
        XCTAssertEqual(second.count(), 1)
    }

    func testClearRemovesAllDevices() {
        let book = DeviceBook(store: InMemoryKeyValueStore())
        XCTAssertNotNil(book.add(id: "00000001", name: "a").entry)
        XCTAssertNotNil(book.add(id: "00000002", name: "b").entry)
        XCTAssertTrue(book.clear())
        XCTAssertEqual(book.count(), 0)
        XCTAssertEqual(book.all(), [])
    }

    func testCorruptedJsonFallsBackToEmptyAndStaysWritable() {
        let store = InMemoryKeyValueStore()
        store.setRawString("{ this is not json", forKey: DeviceBook.mapKey)
        let book = DeviceBook(store: store)

        XCTAssertEqual(book.all(), [], "损坏 JSON 必须按空处理，不能崩溃")
        XCTAssertNotNil(book.add(id: "01020304", name: "客厅").entry, "损坏后仍可新增并覆盖为合法 JSON")
        XCTAssertEqual(book.all(), [DeviceEntry(sensorId: "01020304", name: "客厅")])
    }

    func testNonStringValuesAreIgnored() {
        let store = InMemoryKeyValueStore()
        store.setRawString("{\"A1B2C3D4\": 5, \"01020304\": \"ok\"}", forKey: DeviceBook.mapKey)
        let book = DeviceBook(store: store)
        XCTAssertEqual(book.all(), [DeviceEntry(sensorId: "01020304", name: "ok")])
    }

    // MARK: - 删除清理（参数 + 卡片）

    func testRegistryRemoveClearsDeviceParamsAndNotifiesCardCleanup() {
        let store = InMemoryKeyValueStore()
        let deviceBook = DeviceBook(store: store)
        let paramsBook = ParamsBook(store: store)
        let registry = DeviceRegistry(deviceBook: deviceBook, paramsBook: paramsBook)

        XCTAssertNotNil(registry.add(id: "01020304", name: "客厅").entry)
        XCTAssertNotNil(registry.add(id: "05060708", name: "卧室").entry)
        paramsBook.setDeviceValue("0.3", deviceId: "01020304", parameter: DeviceParameter.humidityDrop.rawValue)
        paramsBook.setDeviceValue("0.4", deviceId: "05060708", parameter: DeviceParameter.humidityDrop.rawValue)
        paramsBook.setGlobalValue("6", parameter: DeviceParameter.guardTime.rawValue)

        var removedEntries: [DeviceEntry] = []
        registry.onDeviceRemoved = { removedEntries.append($0) }

        XCTAssertEqual(registry.remove(id: "01020304")?.sensorId, "01020304")
        XCTAssertEqual(removedEntries, [DeviceEntry(sensorId: "01020304", name: "客厅")], "卡片必须立即移除")
        XCTAssertEqual(paramsBook.deviceOverrideKeys(deviceId: "01020304"), [])
        XCTAssertEqual(
            paramsBook.deviceOverrideKeys(deviceId: "05060708"),
            ["dev_05060708_humdrop"],
            "其他设备参数不受影响"
        )
        XCTAssertEqual(paramsBook.globalValue(parameter: DeviceParameter.guardTime.rawValue), "6", "全局参数不清")
        XCTAssertEqual(registry.devices().map { $0.sensorId }, ["05060708"])
        XCTAssertNil(registry.remove(id: "01020304"), "重复删除不回调")
        XCTAssertEqual(removedEntries.count, 1)
    }

    func testAddingDeviceDoesNotCopyGlobalParamsIntoDeviceScope() {
        let store = InMemoryKeyValueStore()
        let paramsBook = ParamsBook(store: store)
        _ = paramsBook.applyFirstRunDefaultsIfNeeded()
        let registry = DeviceRegistry(deviceBook: DeviceBook(store: store), paramsBook: paramsBook)
        let paramsBefore = Set(store.allKeys().filter { $0 != DeviceBook.mapKey })

        XCTAssertNotNil(registry.add(id: "01020304", name: "客厅").entry)

        XCTAssertFalse(paramsBook.hasAnyParams(deviceId: "01020304"), "iOS 不写每设备快照（Android 会复制全局值）")
        XCTAssertEqual(
            Set(store.allKeys().filter { $0 != DeviceBook.mapKey }),
            paramsBefore,
            "新增设备只改设备映射键，不改任何全局/每设备参数键"
        )
        XCTAssertEqual(
            paramsBook.resolvedValue(deviceId: "01020304", parameter: DeviceParameter.humidityDrop),
            "0.1",
            "未设每设备值时读到首装全局默认值"
        )
    }
}
