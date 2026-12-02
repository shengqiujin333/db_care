import XCTest
@testable import AiShouHuCore

/// IOS-PRM-01：参数读取顺序、首装默认值、每设备覆盖与删除清理。
final class ParamsBookTests: XCTestCase {

    func testResolutionOrderDeviceThenGlobalThenCodeDefault() {
        let store = InMemoryKeyValueStore()
        let book = ParamsBook(store: store)

        // 全部缺失 → 代码默认
        XCTAssertEqual(book.resolvedValue(deviceId: "01020304", parameter: .humidityDrop), "1")

        // 仅全局 → 全局值
        book.setGlobalValue("0.5", parameter: DeviceParameter.humidityDrop.rawValue)
        XCTAssertEqual(book.resolvedValue(deviceId: "01020304", parameter: .humidityDrop), "0.5")
        XCTAssertEqual(book.resolvedValue(deviceId: nil, parameter: .humidityDrop), "0.5")

        // 每设备覆盖优先于全局
        book.setDeviceValue("0.2", deviceId: "01020304", parameter: DeviceParameter.humidityDrop.rawValue)
        XCTAssertEqual(book.resolvedValue(deviceId: "01020304", parameter: .humidityDrop), "0.2")
        XCTAssertEqual(
            book.resolvedValue(deviceId: "05060708", parameter: .humidityDrop),
            "0.5",
            "其他设备仍读全局"
        )

        // 删除每设备覆盖 → 回退全局
        book.removeDeviceValue(deviceId: "01020304", parameter: DeviceParameter.humidityDrop.rawValue)
        XCTAssertEqual(book.resolvedValue(deviceId: "01020304", parameter: .humidityDrop), "0.5")
    }

    func testKeysAreNamedLikeAndroidPerDeviceKeys() {
        XCTAssertEqual(
            ParamsBook.deviceKey(deviceId: "A1B2C3D4", parameter: "humdrop"),
            "dev_A1B2C3D4_humdrop"
        )
        let store = InMemoryKeyValueStore()
        let book = ParamsBook(store: store)
        book.setDeviceValue("0.3", deviceId: "A1B2C3D4", parameter: "humdrop")
        XCTAssertTrue(book.hasAnyParams(deviceId: "a1b2c3d4"), "小写输入也命中同一设备范围")
        XCTAssertEqual(book.deviceOverrideKeys(deviceId: "a1b2c3d4"), ["dev_A1B2C3D4_humdrop"])
        XCTAssertEqual(book.deviceValue(deviceId: "A1B2C3D4", parameter: "humdrop"), "0.3")
    }

    func testBlankValuesAreTreatedAsUnset() {
        let store = InMemoryKeyValueStore()
        let book = ParamsBook(store: store)
        book.setGlobalValue("   ", parameter: DeviceParameter.delayAlarm.rawValue)
        book.setDeviceValue("", deviceId: "01020304", parameter: DeviceParameter.delayAlarm.rawValue)

        XCTAssertNil(book.globalValue(parameter: DeviceParameter.delayAlarm.rawValue))
        XCTAssertNil(book.deviceValue(deviceId: "01020304", parameter: DeviceParameter.delayAlarm.rawValue))
        XCTAssertEqual(
            book.resolvedValue(deviceId: "01020304", parameter: .delayAlarm),
            "8",
            "空值必须回退到代码默认（8），而不是空串"
        )
    }

    func testFirstRunWritesDesignDefaultsOnce() {
        let store = InMemoryKeyValueStore()
        let book = ParamsBook(store: store)

        XCTAssertTrue(book.applyFirstRunDefaultsIfNeeded())
        XCTAssertTrue(store.contains(key: ParameterDefaults.firstRunFlagKey))

        XCTAssertEqual(book.globalValue(parameter: "tempdrop"), "2")
        XCTAssertEqual(book.globalValue(parameter: "humdrop"), "0.1")
        XCTAssertEqual(book.globalValue(parameter: "tempmax"), "35")
        XCTAssertEqual(book.globalValue(parameter: "tempmin"), "29")
        XCTAssertEqual(book.globalValue(parameter: "hummax"), "75")
        XCTAssertEqual(book.globalValue(parameter: "hummin"), "40")
        XCTAssertEqual(book.globalValue(parameter: "guardtime"), "8")
        XCTAssertEqual(book.globalValue(parameter: "delayalarm"), "10")
        XCTAssertEqual(book.globalValue(parameter: "dengbeialarm"), "1")
        XCTAssertEqual(book.globalValue(parameter: "yuzhialarm"), "1")
        XCTAssertEqual(book.globalValue(parameter: "zhendongalarm"), "1")
        XCTAssertEqual(book.globalValue(parameter: "xianglingalarm"), "1")
        XCTAssertEqual(book.globalValue(parameter: "report_time"), "07:00")

        // 第二次运行不得覆盖用户已改的值
        book.setGlobalValue("5", parameter: "guardtime")
        XCTAssertFalse(book.applyFirstRunDefaultsIfNeeded())
        XCTAssertEqual(book.globalValue(parameter: "guardtime"), "5")
    }

    func testDefaultTablesStayAlignedWithAndroidSource() {
        // 首装值来自 MainActivity.setupDefaultPreferences
        XCTAssertEqual(ParameterDefaults.firstRun["humdrop"], "0.1")
        XCTAssertEqual(ParameterDefaults.firstRun["delayalarm"], "10")
        XCTAssertEqual(ParameterDefaults.firstRun["hummax"], "75")
        // 代码兜底来自 DashboardFragment.loadCurrentValues
        XCTAssertEqual(ParameterDefaults.codeDefaults["humdrop"], "1")
        XCTAssertEqual(ParameterDefaults.codeDefaults["delayalarm"], "8")
        XCTAssertEqual(ParameterDefaults.codeDefault(for: .guardTime), "8")
        // 设定页「恢复默认」按钮只重置输入框：1/4/35/29/70/40/8/5
        XCTAssertEqual(ParameterDefaults.formReset["tempdrop"], "1")
        XCTAssertEqual(ParameterDefaults.formReset["humdrop"], "4")
        XCTAssertEqual(ParameterDefaults.formReset["tempmax"], "35")
        XCTAssertEqual(ParameterDefaults.formReset["tempmin"], "29")
        XCTAssertEqual(ParameterDefaults.formReset["hummax"], "70")
        XCTAssertEqual(ParameterDefaults.formReset["hummin"], "40")
        XCTAssertEqual(ParameterDefaults.formReset["guardtime"], "8")
        XCTAssertEqual(ParameterDefaults.formReset["delayalarm"], "5")
    }

    func testFormResetDoesNotWriteStorage() {
        let store = InMemoryKeyValueStore()
        let book = ParamsBook(store: store)
        _ = book.applyFirstRunDefaultsIfNeeded()
        let before = Set(store.allKeys())

        // 设定页「恢复默认」只产生输入值，不落盘。
        let inputs = ParameterDefaults.formReset
        XCTAssertEqual(inputs.count, 8)
        XCTAssertEqual(Set(store.allKeys()), before)
        XCTAssertEqual(book.globalValue(parameter: "humdrop"), "0.1")
    }

    func testClearDeviceOnlyRemovesThatDeviceKeys() {
        let store = InMemoryKeyValueStore()
        let book = ParamsBook(store: store)
        book.setGlobalValue("8", parameter: "guardtime")
        book.setDeviceValue("0.2", deviceId: "01020304", parameter: "humdrop")
        book.setDeviceValue("40", deviceId: "01020304", parameter: "hummin")
        book.setDeviceValue("0.3", deviceId: "05060708", parameter: "humdrop")

        XCTAssertEqual(book.clearDevice(deviceId: "01020304"), 2)
        XCTAssertFalse(book.hasAnyParams(deviceId: "01020304"))
        XCTAssertTrue(book.hasAnyParams(deviceId: "05060708"))
        XCTAssertEqual(book.globalValue(parameter: "guardtime"), "8")
        XCTAssertEqual(book.clearDevice(deviceId: "01020304"), 0, "重复清理为 0，不报错")
    }

    func testSwitchSemanticsMatchAndroidZeroOneStrings() {
        let book = ParamsBook(store: InMemoryKeyValueStore())
        XCTAssertTrue(book.isSwitchOn(deviceId: nil, parameter: .ringEnabled), "代码默认 1")
        book.setGlobalValue("0", parameter: DeviceParameter.ringEnabled.rawValue)
        XCTAssertFalse(book.isSwitchOn(deviceId: nil, parameter: .ringEnabled))
        book.setDeviceValue("1", deviceId: "01020304", parameter: DeviceParameter.ringEnabled.rawValue)
        XCTAssertTrue(book.isSwitchOn(deviceId: "01020304", parameter: .ringEnabled))
    }

    func testParamNamesAndUnitsAreUnchanged() {
        XCTAssertEqual(
            DeviceParameter.allCases.map { $0.rawValue },
            [
                "tempdrop", "humdrop", "tempmax", "tempmin", "hummax", "hummin",
                "guardtime", "delayalarm", "dengbeialarm", "yuzhialarm",
                "zhendongalarm", "xianglingalarm"
            ]
        )
        XCTAssertTrue(DeviceParameter.ringEnabled.isSwitch)
        XCTAssertFalse(DeviceParameter.guardTime.isSwitch)
    }
}
