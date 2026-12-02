import XCTest
@testable import AiShouHuCore

/// IOS-RD-F02..F14 / F19 的宿主侧终态矩阵（state_order 顺序）。
final class GatewayReadEvaluatorTests: XCTestCase {
    /// 测试专用密钥（与产品密钥无关）。
    private let testKey: [UInt8] = [
        0x10, 0x32, 0x54, 0x76, 0x98, 0xBA, 0xDC, 0xFE,
        0x01, 0x23, 0x45, 0x67, 0x89, 0xAB, 0xCD, 0xEF
    ]

    // MARK: - 帧构造

    private func header(deviceCount: Int) -> [UInt8] {
        var bytes: [UInt8] = [0x0C, 0x11, 0x82, 0x24, 0xAB, 0xCD, UInt8(deviceCount)]
        bytes.append(contentsOf: Array(repeating: 0x00, count: 9))
        return bytes
    }

    private func deviceBlock(sensorId: String, temperatureX10: Int, humidityX10: Int) -> [UInt8] {
        let idBytes = Array(GatewayIdentity.bytes(fromSensorId: sensorId) ?? [0, 0, 0, 0])
        let t = UInt16(bitPattern: Int16(truncatingIfNeeded: temperatureX10))
        let h = UInt16(bitPattern: Int16(truncatingIfNeeded: humidityX10))
        var block = idBytes
        block.append(UInt8(h >> 8))
        block.append(UInt8(h & 0xFF))
        block.append(UInt8(t >> 8))
        block.append(UInt8(t & 0xFF))
        block.append(contentsOf: Array(repeating: 0x00, count: 8))
        return block
    }

    private func placeholderBlock() -> [UInt8] {
        return Array(repeating: 0x00, count: 16)
    }

    private func ciphertext(from plaintext: [UInt8]) throws -> [UInt8] {
        return try AES128ECB.encryptECB(plaintext, key: testKey)
    }

    private func outcomeForPlaintext(_ plaintext: [UInt8]) throws -> GatewayReadOutcome {
        return GatewayReadEvaluator.evaluateReadCallback(try ciphertext(from: plaintext), key: testKey)
    }

    // MARK: - F02 / F03 / F19：空输入、N=0、全占位

    func testF19EmptyCiphertextIsReadInvalidWithoutReason() {
        let outcome = GatewayReadEvaluator.evaluateReadCallback([], key: testKey)
        XCTAssertEqual(outcome.state, .readInvalid)
        XCTAssertNil(outcome.reason, "读回调空密文不套用 CIPHERTEXT_NOT_ALIGNED")
        XCTAssertNil(outcome.snapshot)
        XCTAssertEqual(outcome.actualBytes, 0)
        XCTAssertTrue(outcome.isTerminal)
    }

    func testF02ZeroDeviceCountIsGatewayNoDevice() throws {
        let outcome = try outcomeForPlaintext(header(deviceCount: 0))
        XCTAssertEqual(outcome.state, .gatewayNoDevice)
        XCTAssertNil(outcome.reason)
        XCTAssertNil(outcome.snapshot)
        XCTAssertEqual(outcome.expectedBytes, 16)
    }

    func testF03AllPlaceholderIsGatewayNoDataAndSkipsBlocks() throws {
        let plaintext = header(deviceCount: 2) + placeholderBlock() + placeholderBlock()
        let outcome = try outcomeForPlaintext(plaintext)
        XCTAssertEqual(outcome.state, .gatewayNoData)
        XCTAssertEqual(outcome.snapshot?.placeholderCount, 2)
        XCTAssertEqual(outcome.snapshot?.readings.isEmpty, true)
        XCTAssertEqual(outcome.snapshot?.deviceCount, 2)
    }

    // MARK: - F04 / F06 / F07 / F09 / F10：长度与对齐

    func testF04ReadCallbackUnalignedIsReadIncomplete() {
        for size in [17, 20, 31] {
            let outcome = GatewayReadEvaluator.evaluateReadCallback(Array(repeating: 0xAA, count: size), key: testKey)
            XCTAssertEqual(outcome.state, .readIncomplete, "读回调 \(size) B 非对齐")
            XCTAssertNil(outcome.reason)
            XCTAssertEqual(outcome.actualBytes, size)
        }
    }

    func testF06ShortHeaderIsReadInvalid() {
        let outcome = GatewayReadEvaluator.evaluatePlaintext(Array(repeating: 0x00, count: 8))
        XCTAssertEqual(outcome.state, .readInvalid)
        XCTAssertEqual(outcome.reason, .frameTooShort)
        XCTAssertNil(outcome.snapshot)
    }

    func testF07HeaderOnlyWithDeviceCountOneIsIncompleteMismatch() throws {
        let outcome = try outcomeForPlaintext(header(deviceCount: 1))
        XCTAssertEqual(outcome.state, .readIncomplete)
        XCTAssertEqual(outcome.reason, .lengthMismatch)
        XCTAssertEqual(outcome.expectedBytes, 32)
        XCTAssertEqual(outcome.actualBytes, 16)
        XCTAssertNil(outcome.snapshot)
    }

    func testF09DirectDecryptUnalignedIsReadInvalidNotIncomplete() {
        let outcome = GatewayReadEvaluator.evaluateDirectCiphertext(Array(repeating: 0x11, count: 15), key: testKey)
        XCTAssertEqual(outcome.state, .readInvalid)
        XCTAssertEqual(outcome.reason, .ciphertextNotAligned)
        XCTAssertEqual(GatewayReadEvaluator.evaluateDirectCiphertext([], key: testKey).reason, .ciphertextNotAligned)
    }

    func testF05DirectDecryptWithInvalidKeyIsDecryptFailed() {
        let ciphertext: [UInt8] = Array(repeating: 0x22, count: 16)
        let outcome = GatewayReadEvaluator.evaluateDirectCiphertext(ciphertext, key: Array(repeating: 0, count: 15))
        XCTAssertEqual(outcome.state, .readInvalid)
        XCTAssertEqual(outcome.reason, .decryptFailed)
    }

    func testF10AlignedButShortForDeviceCountTwoIsIncompleteMismatch() {
        // N=2 需要 48 B，实际只有 32 B（16 对齐但不足）。
        let plaintext = header(deviceCount: 2) + deviceBlock(sensorId: "01020304", temperatureX10: 300, humidityX10: 550)
        let outcome = GatewayReadEvaluator.evaluatePlaintext(plaintext, actualBytes: 32)
        XCTAssertEqual(outcome.state, .readIncomplete)
        XCTAssertEqual(outcome.reason, .lengthMismatch, "iOS 不产生 MTU_TOO_SMALL")
        XCTAssertEqual(outcome.expectedBytes, 48)
        XCTAssertEqual(outcome.actualBytes, 32)
    }

    // MARK: - F08 / F11 / F12：有效帧、负温、合法 0.0

    func testF08TailBlockIsIgnoredAndOnlyDeviceCountConsumed() throws {
        let valid = deviceBlock(sensorId: "01020304", temperatureX10: 244, humidityX10: 321)
        let tail = deviceBlock(sensorId: "AABBCCDD", temperatureX10: 999, humidityX10: 999)
        let outcome = try outcomeForPlaintext(header(deviceCount: 1) + valid + tail)
        XCTAssertEqual(outcome.state, .dataOK)
        XCTAssertEqual(outcome.snapshot?.deviceCount, 1)
        XCTAssertEqual(outcome.snapshot?.readings.count, 1)
        XCTAssertEqual(outcome.snapshot?.readings.first?.sensorId, "01020304")
        XCTAssertEqual(outcome.snapshot?.readings.first?.temperatureX10, 244)
        XCTAssertEqual(outcome.expectedBytes, 32)
        XCTAssertEqual(outcome.actualBytes, 48)
    }

    func testF11NegativeTemperatureIsPreservedAndScaledOnce() throws {
        let block = deviceBlock(sensorId: "01020304", temperatureX10: -50, humidityX10: 600)
        let outcome = try outcomeForPlaintext(header(deviceCount: 1) + block)
        let reading = try XCTUnwrap(outcome.snapshot?.readings.first)
        XCTAssertEqual(reading.temperatureX10, -50)
        XCTAssertEqual(reading.temperatureCelsius, -5.0, accuracy: 0.0001)
        XCTAssertEqual(reading.humidityPercent, 60.0, accuracy: 0.0001)
    }

    func testF12BoundIdWithZeroValuesIsValidNotPlaceholder() throws {
        let block = deviceBlock(sensorId: "01020304", temperatureX10: 0, humidityX10: 0)
        let outcome = try outcomeForPlaintext(header(deviceCount: 1) + block)
        XCTAssertEqual(outcome.state, .dataOK)
        XCTAssertEqual(outcome.snapshot?.placeholderCount, 0)
        let reading = try XCTUnwrap(outcome.snapshot?.readings.first)
        XCTAssertEqual(reading.sensorId, "01020304")
        XCTAssertEqual(reading.temperatureCelsius, 0.0)
        XCTAssertEqual(reading.humidityPercent, 0.0)
    }

    func testPlaceholderAndValidBlocksAreMixed() throws {
        let plaintext = header(deviceCount: 3)
            + placeholderBlock()
            + deviceBlock(sensorId: "01020304", temperatureX10: 305, humidityX10: 551)
            + placeholderBlock()
        let outcome = try outcomeForPlaintext(plaintext)
        XCTAssertEqual(outcome.state, .dataOK)
        XCTAssertEqual(outcome.snapshot?.placeholderCount, 2)
        XCTAssertEqual(outcome.snapshot?.readings.map { $0.sensorId }, ["01020304"])
    }

    func testF13UnknownButValidIdIsKeptLocally() throws {
        let block = deviceBlock(sensorId: "0A0B0C0D", temperatureX10: 350, humidityX10: 400)
        let outcome = try outcomeForPlaintext(header(deviceCount: 1) + block)
        XCTAssertEqual(outcome.state, .dataOK)
        XCTAssertEqual(outcome.snapshot?.readings.first?.sensorId, "0A0B0C0D", "未知 ID 不归因到其他设备，也不丢弃")
    }

    func testGatewayIdIsColonHexOfFirstSixBytes() throws {
        let outcome = try outcomeForPlaintext(header(deviceCount: 1) + placeholderBlock())
        XCTAssertEqual(outcome.snapshot?.gatewayIdHex, "0C:11:82:24:AB:CD")
    }

    // MARK: - 边界与诊断

    func testSignedSixteenBitBoundaries() {
        XCTAssertEqual(GatewayReadEvaluator.s16be([0x7F, 0xFF], 0), 32767)
        XCTAssertEqual(GatewayReadEvaluator.s16be([0x80, 0x00], 0), -32768)
        XCTAssertEqual(GatewayReadEvaluator.s16be([0xFF, 0xCE], 0), -50)
        XCTAssertEqual(GatewayReadEvaluator.u16be([0x01, 0x2C], 0), 300)
        XCTAssertEqual(GatewayReadEvaluator.u16be([0xFF, 0xFF], 0), 65535)
    }

    func testDiagnosticsLineContainsStateBytesCountsAndIdentifierSuffix() {
        let outcome = GatewayReadOutcome(
            state: .readIncomplete,
            reason: .lengthMismatch,
            snapshot: nil,
            actualBytes: 32,
            expectedBytes: 48,
            detail: "长度不足"
        )
        let diagnostics = GatewayReadDiagnostics.make(outcome: outcome, elapsedMilliseconds: 210, peripheralSuffix: "1A2B")
        XCTAssertEqual(diagnostics.state, "READ_INCOMPLETE")
        XCTAssertEqual(diagnostics.returnedBytes, 32)
        XCTAssertEqual(diagnostics.expectedBytes, 48)
        XCTAssertEqual(diagnostics.reason, "LENGTH_MISMATCH")
        XCTAssertEqual(diagnostics.peripheralSuffix, "1A2B")

        let line = diagnostics.logLine
        XCTAssertTrue(line.contains("link_state=READ_INCOMPLETE"))
        XCTAssertTrue(line.contains("bytes=32"))
        XCTAssertTrue(line.contains("expected=48"))
        XCTAssertTrue(line.contains("elapsedMs=210"))
        XCTAssertTrue(line.contains("id=1A2B"))
        XCTAssertFalse(line.contains("91 4E 03 B7"), "日志不得出现密钥")
    }

    func testEveryOutcomeIsTerminal() throws {
        let outcomes = [
            GatewayReadEvaluator.evaluateReadCallback([], key: testKey),
            try outcomeForPlaintext(header(deviceCount: 0)),
            try outcomeForPlaintext(header(deviceCount: 1) + placeholderBlock()),
            try outcomeForPlaintext(header(deviceCount: 1) + placeholderBlock() + placeholderBlock())
        ]
        for outcome in outcomes {
            XCTAssertTrue(outcome.isTerminal)
            XCTAssertNotEqual(outcome.state, .connecting)
        }
    }
}
