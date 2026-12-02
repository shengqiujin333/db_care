import XCTest
@testable import AiShouHuCore

/// 读数本地展示缓存（D2 修复）：合法未知 ID 保留展示、不归因、不按值去重。
final class GatewayReadingDisplayStoreTests: XCTestCase {

    private func snapshot(_ readings: [BleDeviceReading], deviceCount: Int? = nil) -> GatewayDecodedSnapshot {
        return GatewayDecodedSnapshot(
            gatewayIdHex: "0C:11:82:24:AB:CD",
            deviceCount: deviceCount ?? readings.count,
            readings: readings,
            placeholderCount: 0,
            actualBytes: 16 * (1 + (deviceCount ?? readings.count)),
            expectedBytes: 16 * (1 + (deviceCount ?? readings.count))
        )
    }

    func testIngestStoresLatestPerDevice() {
        var store = GatewayReadingDisplayStore()
        store.ingest(
            snapshot: snapshot([BleDeviceReading(sensorId: "01020304", humidityX10: 550, temperatureX10: 300)]),
            receivedAtUnixSeconds: 1_000
        )
        XCTAssertEqual(store.count, 1)
        let first = store.reading(for: "01020304")
        XCTAssertEqual(first?.temperatureCelsius, 30.0)
        XCTAssertEqual(first?.humidityPercent, 55.0)
        XCTAssertEqual(first?.receivedAtUnixSeconds, 1_000)

        store.ingest(
            snapshot: snapshot([BleDeviceReading(sensorId: "01020304", humidityX10: 560, temperatureX10: 310)]),
            receivedAtUnixSeconds: 1_180
        )
        let second = store.reading(for: "01020304")
        XCTAssertEqual(second?.temperatureX10, 310)
        XCTAssertEqual(second?.receivedAtUnixSeconds, 1_180)
        XCTAssertEqual(store.count, 1)
    }

    func testZeroValuesAreDisplayedAsValid() {
        var store = GatewayReadingDisplayStore()
        store.ingest(
            snapshot: snapshot([BleDeviceReading(sensorId: "01020304", humidityX10: 0, temperatureX10: 0)]),
            receivedAtUnixSeconds: 5
        )
        XCTAssertEqual(store.reading(for: "01020304")?.temperatureCelsius, 0.0)
        XCTAssertEqual(store.reading(for: "01020304")?.humidityPercent, 0.0)
    }

    func testUnknownIdIsKeptAndSeparatedFromBoundDevices() {
        var store = GatewayReadingDisplayStore()
        store.ingest(
            snapshot: snapshot([
                BleDeviceReading(sensorId: "01020304", humidityX10: 500, temperatureX10: 250),
                BleDeviceReading(sensorId: "0A0B0C0D", humidityX10: 400, temperatureX10: 350)
            ]),
            receivedAtUnixSeconds: 1_000
        )
        let bound = store.readings(for: ["01020304"])
        XCTAssertEqual(bound.map { $0.sensorId }, ["01020304"])

        let unknown = store.unknownReadings(boundSensorIds: ["01020304"])
        XCTAssertEqual(unknown.map { $0.sensorId }, ["0A0B0C0D"], "未知 ID 本地展示，不归因到绑定设备")
        XCTAssertEqual(unknown.first?.temperatureCelsius, 35.0)
    }

    func testBoundOrderIsPreservedForCards() {
        var store = GatewayReadingDisplayStore()
        store.ingest(
            snapshot: snapshot([
                BleDeviceReading(sensorId: "A1B2C3D4", humidityX10: 100, temperatureX10: 100),
                BleDeviceReading(sensorId: "01020304", humidityX10: 200, temperatureX10: 200)
            ]),
            receivedAtUnixSeconds: 1
        )
        XCTAssertEqual(store.readings(for: ["01020304", "A1B2C3D4"]).map { $0.sensorId }, ["01020304", "A1B2C3D4"])
        XCTAssertTrue(store.unknownReadings(boundSensorIds: ["01020304", "A1B2C3D4"]).isEmpty)
    }

    func testDiscardRemovesOnlyThatDevice() {
        var store = GatewayReadingDisplayStore()
        store.ingest(
            snapshot: snapshot([
                BleDeviceReading(sensorId: "01020304", humidityX10: 100, temperatureX10: 100),
                BleDeviceReading(sensorId: "0A0B0C0D", humidityX10: 200, temperatureX10: 200)
            ]),
            receivedAtUnixSeconds: 1
        )
        store.discard(sensorId: "01020304")
        XCTAssertNil(store.reading(for: "01020304"))
        XCTAssertEqual(store.count, 1)
        store.removeAll()
        XCTAssertEqual(store.count, 0)
    }

    func testEmptySnapshotChangesNothing() {
        var store = GatewayReadingDisplayStore()
        store.ingest(snapshot: snapshot([], deviceCount: 2), receivedAtUnixSeconds: 3)
        XCTAssertEqual(store.count, 0, "全占位/无有效块不产生展示读数")
    }

    func testDisplayTextFormatting() {
        let warm = GatewayReadingDisplay(
            sensorId: "01020304", temperatureX10: 305, humidityX10: 551, receivedAtUnixSeconds: 1
        )
        XCTAssertEqual(warm.temperatureText, "30.5")
        XCTAssertEqual(warm.humidityText, "55")

        let cold = GatewayReadingDisplay(
            sensorId: "01020304", temperatureX10: -50, humidityX10: 0, receivedAtUnixSeconds: 1
        )
        XCTAssertEqual(cold.temperatureText, "-5.0")
        XCTAssertEqual(cold.humidityText, "0")

        let zero = GatewayReadingDisplay(
            sensorId: "01020304", temperatureX10: 0, humidityX10: 0, receivedAtUnixSeconds: 1
        )
        XCTAssertEqual(zero.temperatureText, "0.0")
        XCTAssertEqual(zero.humidityText, "0")
    }
}
