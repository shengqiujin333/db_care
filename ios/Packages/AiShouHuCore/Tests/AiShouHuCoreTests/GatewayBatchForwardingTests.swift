import XCTest
@testable import AiShouHuCore

/// 整批转发归因矩阵（数量/未知 ID/重复/顺序/全占位）与载荷格式。
final class GatewayBatchForwardingTests: XCTestCase {
    private let deviceA = "01020304"
    private let deviceB = "A1B2C3D4"

    private func reading(_ id: String, _ temperatureX10: Int, _ humidityX10: Int) -> BleDeviceReading {
        return BleDeviceReading(sensorId: id, humidityX10: humidityX10, temperatureX10: temperatureX10)
    }

    func testForwardsWhenIdsAndOrderMatchBoundList() {
        let decision = GatewayBatchForwarding.plan(
            readings: [reading(deviceA, 300, 550), reading(deviceB, -50, 600)],
            boundOrder: [deviceA, deviceB],
            timeSeconds: 1_700_000_000
        )
        XCTAssertEqual(decision, .forward(payload: "1700000000:30.0,-5.0:55.0,60.0"))
    }

    func testRefusesWithoutBoundDevices() {
        XCTAssertEqual(
            GatewayBatchForwarding.plan(readings: [reading(deviceA, 300, 550)], boundOrder: [], timeSeconds: 1),
            .refuse(reason: .noBoundDevice)
        )
    }

    func testRefusesCountMismatch() {
        XCTAssertEqual(
            GatewayBatchForwarding.plan(readings: [reading(deviceA, 300, 550)], boundOrder: [deviceA, deviceB], timeSeconds: 1),
            .refuse(reason: .countMismatch)
        )
    }

    func testRefusesUnknownId() {
        XCTAssertEqual(
            GatewayBatchForwarding.plan(
                readings: [reading("0A0B0C0D", 300, 550)],
                boundOrder: [deviceA],
                timeSeconds: 1
            ),
            .refuse(reason: .unknownId)
        )
    }

    func testRefusesDuplicateIdEvenWhenBoundCountMatches() {
        // F14：绑定 2 台不同设备、注入两个同 ID 块 → 拒绝原因必须是 DUPLICATE_ID。
        XCTAssertEqual(
            GatewayBatchForwarding.plan(
                readings: [reading(deviceA, 300, 550), reading(deviceA, 310, 560)],
                boundOrder: [deviceA, deviceB],
                timeSeconds: 1
            ),
            .refuse(reason: .duplicateId)
        )
    }

    func testRefusesOrderMismatch() {
        XCTAssertEqual(
            GatewayBatchForwarding.plan(
                readings: [reading(deviceB, 300, 550), reading(deviceA, 310, 560)],
                boundOrder: [deviceA, deviceB],
                timeSeconds: 1
            ),
            .refuse(reason: .orderMismatch)
        )
    }

    func testRefusesAllPlaceholderBatch() {
        XCTAssertEqual(
            GatewayBatchForwarding.plan(readings: [], boundOrder: [deviceA], timeSeconds: 1, allPlaceholder: true),
            .refuse(reason: .allPlaceholder)
        )
        XCTAssertEqual(
            GatewayBatchForwarding.plan(readings: [], boundOrder: [deviceA], timeSeconds: 1, allPlaceholder: false),
            .refuse(reason: .countMismatch)
        )
    }

    func testBoundOrderIsNormalizedToUppercase() {
        let decision = GatewayBatchForwarding.plan(
            readings: [reading(deviceA, 300, 550)],
            boundOrder: ["01020304"],
            timeSeconds: 10
        )
        XCTAssertEqual(decision, .forward(payload: "10:30.0:55.0"))
    }

    func testInvalidBoundIdRefusesInsteadOfGuessing() {
        XCTAssertEqual(
            GatewayBatchForwarding.plan(
                readings: [reading(deviceA, 300, 550)],
                boundOrder: ["not-an-id"],
                timeSeconds: 1
            ),
            .refuse(reason: .noBoundDevice)
        )
    }

    func testX10FormattingAlwaysUsesOneDecimalAndDot() {
        XCTAssertEqual(GatewayBatchForwarding.formatX10(0), "0.0")
        XCTAssertEqual(GatewayBatchForwarding.formatX10(5), "0.5")
        XCTAssertEqual(GatewayBatchForwarding.formatX10(-50), "-5.0")
        XCTAssertEqual(GatewayBatchForwarding.formatX10(1_005), "100.5")
        XCTAssertFalse(GatewayBatchForwarding.formatX10(123).contains(","))
    }

    func testDecisionAccessors() {
        let forwarded = GatewayBatchForwarding.Decision.forward(payload: "1:2.0:3.0")
        XCTAssertEqual(forwarded.payload, "1:2.0:3.0")
        XCTAssertNil(forwarded.refusal)
        let refused = GatewayBatchForwarding.Decision.refuse(reason: .countMismatch)
        XCTAssertNil(refused.payload)
        XCTAssertEqual(refused.refusal, .countMismatch)
    }
}
