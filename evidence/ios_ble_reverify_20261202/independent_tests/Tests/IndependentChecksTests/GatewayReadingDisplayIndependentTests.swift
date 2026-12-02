import XCTest
import AiShouHuCore

/// Independent checks for the repaired local-display path (D2):
/// decoded BLE readings are retained in memory, unknown IDs are kept but not
/// attributed, and text formatting matches the card rules.
final class GatewayReadingDisplayIndependentTests: XCTestCase {

    private func snapshot(_ readings: [BleDeviceReading], placeholders: Int = 0) -> GatewayDecodedSnapshot {
        return GatewayDecodedSnapshot(
            gatewayIdHex: "0C:11:82:24:AB:CD",
            deviceCount: readings.count + placeholders,
            readings: readings,
            placeholderCount: placeholders,
            actualBytes: 16 * (1 + readings.count + placeholders),
            expectedBytes: 16 * (1 + readings.count + placeholders)
        )
    }

    func testIngestKeepsLatestPerDeviceAndUpdatesReceiveTime() throws {
        var store = GatewayReadingDisplayStore()
        store.ingest(
            snapshot: snapshot([
                BleDeviceReading(sensorId: "01020304", humidityX10: 600, temperatureX10: -50),
                BleDeviceReading(sensorId: "A1B2C3D4", humidityX10: 321, temperatureX10: 244)
            ]),
            receivedAtUnixSeconds: 100
        )
        XCTAssertEqual(store.count, 2)
        let first = try XCTUnwrap(store.reading(for: "01020304"))
        XCTAssertEqual(first.receivedAtUnixSeconds, 100)
        XCTAssertEqual(first.temperatureCelsius, -5.0, accuracy: 0.0001)
        XCTAssertEqual(first.humidityPercent, 60.0, accuracy: 0.0001)

        // Same device, new receive time: overwrite (not a duplicate row).
        store.ingest(
            snapshot: snapshot([BleDeviceReading(sensorId: "01020304", humidityX10: 601, temperatureX10: -49)]),
            receivedAtUnixSeconds: 200
        )
        XCTAssertEqual(store.count, 2)
        let second = try XCTUnwrap(store.reading(for: "01020304"))
        XCTAssertEqual(second.receivedAtUnixSeconds, 200)
        XCTAssertEqual(second.temperatureCelsius, -4.9, accuracy: 0.0001)
    }

    func testBindingOrderUnknownSeparationAndDiscard() {
        var store = GatewayReadingDisplayStore()
        store.ingest(
            snapshot: snapshot([
                BleDeviceReading(sensorId: "A1B2C3D4", humidityX10: 321, temperatureX10: 244),
                BleDeviceReading(sensorId: "0A0B0C0D", humidityX10: 400, temperatureX10: 350),
                BleDeviceReading(sensorId: "01020304", humidityX10: 600, temperatureX10: -50)
            ]),
            receivedAtUnixSeconds: 300
        )
        let bound = ["01020304", "A1B2C3D4", "FFFFFFFF"]
        XCTAssertEqual(store.readings(for: bound).map { $0.sensorId }, ["01020304", "A1B2C3D4"],
                       "按绑定顺序返回，缺失设备跳过")
        XCTAssertEqual(store.unknownReadings(boundSensorIds: bound).map { $0.sensorId }, ["0A0B0C0D"],
                       "未知合法 ID 保留本地展示，不被归因")
        store.discard(sensorId: "01020304")
        XCTAssertNil(store.reading(for: "01020304"))
        XCTAssertEqual(store.count, 2)
        store.removeAll()
        XCTAssertEqual(store.count, 0)
    }

    func testTextFormattingMatchesCardRules() {
        let negative = GatewayReadingDisplay(sensorId: "01020304", temperatureX10: -50,
                                             humidityX10: 600, receivedAtUnixSeconds: 1)
        XCTAssertEqual(negative.temperatureText, "-5.0")
        XCTAssertEqual(negative.humidityText, "60")
        let positive = GatewayReadingDisplay(sensorId: "A1B2C3D4", temperatureX10: 244,
                                             humidityX10: 321, receivedAtUnixSeconds: 2)
        XCTAssertEqual(positive.temperatureText, "24.4")
        XCTAssertEqual(positive.humidityText, "32")
        let zero = GatewayReadingDisplay(sensorId: "0A0B0C0D", temperatureX10: 0,
                                         humidityX10: 0, receivedAtUnixSeconds: 3)
        XCTAssertEqual(zero.temperatureText, "0.0")
        XCTAssertEqual(zero.humidityText, "0")
    }
}
