import XCTest
@testable import AiShouHuCore

final class AlarmDomainTests: XCTestCase {
    func testSeverityAndMessageMapping() {
        XCTAssertEqual(AlarmOutcome.notConfigured.severity, .normal)
        XCTAssertEqual(AlarmOutcome.none.severity, .normal)
        XCTAssertEqual(AlarmOutcome.drop.severity, .warning)
        XCTAssertEqual(AlarmOutcome.threshold.severity, .warning)
        XCTAssertEqual(AlarmOutcome.emergency.severity, .alarm)

        XCTAssertEqual(AlarmOutcome.notConfigured.message, "未设置报警")
        XCTAssertEqual(AlarmOutcome.none.message, "无报警")
        XCTAssertEqual(AlarmOutcome.drop.message, "温度湿度下降报警")
        XCTAssertEqual(AlarmOutcome.threshold.message, "温湿度超限报警")
        XCTAssertEqual(AlarmOutcome.emergency.message, "紧急报警，温度超过65度，谨防火灾")
    }

    func testAlarmEventTypes() {
        XCTAssertNil(AlarmOutcome.none.eventType)
        XCTAssertFalse(AlarmOutcome.none.writesAlarmEvent)
        XCTAssertEqual(AlarmOutcome.drop.eventType, "drop")
        XCTAssertEqual(AlarmOutcome.threshold.eventType, "threshold")
        XCTAssertEqual(AlarmOutcome.emergency.eventType, "emergency")
    }

    func testRuleConstantsMatchDesign() {
        XCTAssertEqual(AlarmRules.emergencyTemperatureCelsius, 65.0)
        XCTAssertEqual(AlarmRules.dropWindowMinutes, [5, 10, 15])
        XCTAssertEqual(AlarmRules.baselineSlackMinutes, 30)
        XCTAssertEqual(AlarmRules.episodeFloorSeconds, 900)
        XCTAssertEqual(AlarmRules.episodeExpirySeconds, 86_400)
    }
}

final class BleObservationTests: XCTestCase {
    func testAllZeroDeviceBlockIsPlaceholder() {
        XCTAssertTrue(BlePlaceholder.isPlaceholder(deviceBlock: [UInt8](repeating: 0, count: 16)))
        XCTAssertTrue(BlePlaceholder.isPlaceholder(deviceBlock: [UInt8](repeating: 0, count: 8)))
        XCTAssertFalse(BlePlaceholder.isPlaceholder(deviceBlock: [UInt8](repeating: 0, count: 7)))
    }

    func testLegalZeroReadingIsNotPlaceholder() {
        // 合法绑定 ID 01020304，RH=0，T=0：是有效观测，不是占位。
        let block: [UInt8] = [0x01, 0x02, 0x03, 0x04, 0x00, 0x00, 0x00, 0x00] + [UInt8](repeating: 0x5A, count: 8)
        XCTAssertFalse(BlePlaceholder.isPlaceholder(deviceBlock: block))
    }

    func testReadingScalesOnce() {
        // IC-002 确定性向量：T=-5.0 ℃，RH=60.0% → 设备有效 8 B 01 02 03 04 02 58 FF CE
        let reading = BleDeviceReading(sensorId: "01020304", humidityX10: 0x0258, temperatureX10: -50)
        XCTAssertEqual(reading.temperatureCelsius, -5.0)
        XCTAssertEqual(reading.humidityPercent, 60.0)
    }
}

final class UploadPolicyTests: XCTestCase {
    func testPolicyConstants() {
        XCTAssertEqual(UploadPolicy.endpointPath, "/upload_data")
        XCTAssertEqual(UploadPolicy.maxBatchRows, 50)
        XCTAssertEqual(UploadPolicy.initialBackoffSeconds, 60)
        XCTAssertEqual(UploadPolicy.maxBackoffSeconds, 1_800)
        XCTAssertEqual(UploadPolicy.maxAttempts, 20)
        XCTAssertEqual(
            UploadPolicy.requestFieldNames,
            ["phone", "mac", "readings"],
            "HTTP 字段名不得改写"
        )
        XCTAssertEqual(
            UploadPolicy.readingFieldNames,
            ["devId", "time", "temperature", "humidity"]
        )
        XCTAssertEqual(UploadOutcome.allCases.count, 4)
    }
}
