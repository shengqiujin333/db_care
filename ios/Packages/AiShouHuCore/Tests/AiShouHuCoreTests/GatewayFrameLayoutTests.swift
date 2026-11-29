import XCTest
@testable import AiShouHuCore

final class GatewayFrameLayoutTests: XCTestCase {
    func testExpectedFrameBytes() {
        XCTAssertEqual(GatewayFrameLayout.expectedFrameBytes(deviceCount: 0), 16)
        XCTAssertEqual(GatewayFrameLayout.expectedFrameBytes(deviceCount: 1), 32)
        XCTAssertEqual(GatewayFrameLayout.expectedFrameBytes(deviceCount: 9), 160)
        XCTAssertLessThanOrEqual(
            GatewayFrameLayout.expectedFrameBytes(deviceCount: GatewayCapacity.maxBoundDevices),
            GatewayCapacity.characteristicMaxBytes
        )
        XCTAssertGreaterThan(
            GatewayFrameLayout.expectedFrameBytes(deviceCount: 10),
            GatewayCapacity.characteristicMaxBytes,
            "10 台设备需要 176 B，超出 FFE2 160 B 属性，必须按容量超限拒绝"
        )
    }

    func testCiphertextRejectsEmptyAndUnaligned() {
        XCTAssertEqual(GatewayFrameLayout.validateCiphertext([]), .emptyCiphertext)
        XCTAssertEqual(
            GatewayFrameLayout.validateCiphertext([UInt8](repeating: 0, count: 17)),
            .notBlockAligned(actualBytes: 17)
        )
        XCTAssertNil(GatewayFrameLayout.validateCiphertext([UInt8](repeating: 0, count: 32)))
    }

    func testPlaintextHeaderTooShort() {
        XCTAssertEqual(
            GatewayFrameLayout.validatePlaintext([UInt8](repeating: 0, count: 15)),
            .headerTooShort(actualBytes: 15)
        )
        XCTAssertNil(GatewayFrameLayout.deviceCount(inPlaintext: [UInt8](repeating: 0, count: 15)))
    }

    func testPlaintextZeroDeviceIsRejected() {
        var plaintext = [UInt8](repeating: 0, count: 32)
        plaintext[6] = 0
        XCTAssertEqual(GatewayFrameLayout.validatePlaintext(plaintext), .noDevice)
    }

    func testPlaintextIncompleteIsRejected() {
        var plaintext = [UInt8](repeating: 0, count: 32)
        plaintext[6] = 3
        XCTAssertEqual(
            GatewayFrameLayout.validatePlaintext(plaintext),
            .incomplete(expectedBytes: 64, actualBytes: 32)
        )
    }

    func testPlaintextAcceptsCompleteFrameAndIgnoresTrailingBlock() {
        var plaintext = [UInt8](repeating: 0, count: 32)
        plaintext[6] = 1
        XCTAssertNil(GatewayFrameLayout.validatePlaintext(plaintext))

        plaintext.append(contentsOf: [UInt8](repeating: 0xAA, count: 16))
        XCTAssertNil(
            GatewayFrameLayout.validatePlaintext(plaintext),
            "完整语义帧后的尾块按 N 消费，不作为设备"
        )
        XCTAssertEqual(GatewayFrameLayout.deviceBlockRange(index: 1), 32..<48)
    }

    func testBindFrameEncoding() {
        let frame = GatewayFrameLayout.encodeBindFrame(sensorIds: [[0x01, 0x02, 0x03, 0x04]])
        XCTAssertEqual(frame, [0xA1, 0x01, 0x01, 0x02, 0x03, 0x04])
        XCTAssertNil(GatewayFrameLayout.encodeBindFrame(sensorIds: []))
        XCTAssertNil(GatewayFrameLayout.encodeBindFrame(sensorIds: [[0x01, 0x02, 0x03]]))

        let nine = Array(repeating: [UInt8](repeating: 0x11, count: 4), count: 9)
        XCTAssertEqual(GatewayFrameLayout.encodeBindFrame(sensorIds: nine)?.count, 2 + 9 * 4)

        let ten = Array(repeating: [UInt8](repeating: 0x11, count: 4), count: 10)
        XCTAssertNil(GatewayFrameLayout.encodeBindFrame(sensorIds: ten), "容量上限 9 台")
    }
}
