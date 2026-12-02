import XCTest
@testable import AiShouHuCore

/// 0xA1 单包编码、容量与写入长度判定。
final class GatewayBindListTests: XCTestCase {

    func testEncodesSinglePacketFormat() throws {
        let payload = try GatewayBindList.makePayload(deviceIds: ["01020304"]).get()
        XCTAssertEqual(payload, [0xA1, 1, 0x01, 0x02, 0x03, 0x04])
    }

    func testEncodesNineDevicesAndRejectsTen() throws {
        let nine = (1...9).map { String(format: "%08X", UInt32($0)) }
        let payload = try GatewayBindList.makePayload(deviceIds: nine).get()
        XCTAssertEqual(payload.count, 2 + 9 * 4)
        XCTAssertEqual(payload[0], 0xA1)
        XCTAssertEqual(payload[1], 9)
        XCTAssertEqual(Array(payload[2..<6]), [0x00, 0x00, 0x00, 0x01])
        XCTAssertEqual(Array(payload[(2 + 8 * 4)..<(2 + 9 * 4)]), [0x00, 0x00, 0x00, 0x09])

        let ten = (1...10).map { String(format: "%08X", UInt32($0)) }
        XCTAssertEqual(GatewayBindList.makePayload(deviceIds: ten), .failure(.capacityExceeded))
        XCTAssertEqual(GatewayBindList.capacityState(boundCount: 9), nil)
        XCTAssertEqual(GatewayBindList.capacityState(boundCount: 10), .bindingCapacityExceeded)
    }

    func testEmptyAndInvalidIdsAreRejected() {
        XCTAssertEqual(GatewayBindList.makePayload(deviceIds: []), .failure(.noBoundDevice))
        XCTAssertEqual(GatewayBindList.makePayload(deviceIds: ["0102030"]), .failure(.invalidDeviceId))
        XCTAssertEqual(GatewayBindList.makePayload(deviceIds: ["01020304", "ZZ020304"]), .failure(.invalidDeviceId))
    }

    func testDuplicatesAreDeduplicatedPreservingFirstOrder() throws {
        let payload = try GatewayBindList.makePayload(deviceIds: ["01020304", "01020304", "AABBCCDD"]).get()
        XCTAssertEqual(payload[0], 0xA1)
        XCTAssertEqual(payload[1], 2)
        XCTAssertEqual(payload.count, 2 + 2 * 4)
    }

    func testIdempotentNormalizationForLowercaseInput() throws {
        let payload = try GatewayBindList.makePayload(deviceIds: ["aabbccdd"]).get()
        XCTAssertEqual(payload, [0xA1, 1, 0xAA, 0xBB, 0xCC, 0xDD])
    }

    func testWriteLimitVerdictUsesActualMaximumWriteLength() {
        // 9 台设备：2 + 36 = 38 B。
        XCTAssertTrue(GatewayBindList.fitsWriteLimit(payloadBytes: 38, maximumWriteValueLength: 38))
        XCTAssertFalse(GatewayBindList.fitsWriteLimit(payloadBytes: 38, maximumWriteValueLength: 20))
        XCTAssertFalse(GatewayBindList.fitsWriteLimit(payloadBytes: 0, maximumWriteValueLength: 20))
    }
}
