import XCTest
import Foundation
import AiShouHuCore

private func hexToBytes(_ text: String) -> [UInt8] {
    var out: [UInt8] = []
    var index = text.startIndex
    while index < text.endIndex {
        let next = text.index(index, offsetBy: 2)
        out.append(UInt8(text[index..<next], radix: 16)!)
        index = next
    }
    return out
}

/// Independent verification for `dengbei14/ios/ble-link/v1`, using only the delivered
/// public API plus independently generated AES-128/ECB ciphertext (test key, not the
/// product key). Written by the software-verification role.
final class IndependentBleTests: XCTestCase {

    // Test-only AES key. It is unrelated to the product/Android key.
    private let key: [UInt8] = [
        0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77,
        0x88, 0x99, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF
    ]

    // Ciphertext generated independently with OpenSSL AES-128-ECB/NoPadding over the
    // plaintext frames described by IC-002. Test key above; not the product key.
    private let cipherValidNegative = hexToBytes("4D37DAB4A52D1F9B7B9ED774C776FB7FC6DAB4F3E0DF5DDADD673BED11453628")
    private let cipherNoDevice = hexToBytes("07EF648ED4F10716ED04BBFEF8EE10D6")
    private let cipherAllPlaceholder = hexToBytes("498A60CD7E914EE65C21A6838C0AC8C7FDE4FBAE4A09E020EFF722969F83832BFDE4FBAE4A09E020EFF722969F83832B")
    private let cipherTailBlock = hexToBytes("4D37DAB4A52D1F9B7B9ED774C776FB7F093EAAA1FC3A132066D8510C9D59C9844E817E93B68F9648139C9A789EA1347E")
    private let cipherShortForN2 = hexToBytes("498A60CD7E914EE65C21A6838C0AC8C7AFC67CD3DA8FE052E3640946E8305953")
    private let cipherMixed = hexToBytes("67217F878AE553F434A94C06F66CB697FDE4FBAE4A09E020EFF722969F83832B093EAAA1FC3A132066D8510C9D59C984FDE4FBAE4A09E020EFF722969F83832B")
    private let cipherZeroValid = hexToBytes("4D37DAB4A52D1F9B7B9ED774C776FB7F31E6DFA7BACFA7966F3FFF2DE0A1CBEE")
    private let cipherTwoDevices = hexToBytes("498A60CD7E914EE65C21A6838C0AC8C757FD18CE4CB9BC9C0A591629343068A358D5F7B483A6D5FD735F648C6978CC1E")

    private func bindFailure(_ result: Result<[UInt8], GatewayBindList.Failure>) -> GatewayBindList.Failure? {
        if case .failure(let failure) = result { return failure }
        return nil
    }

    private func assertRefusal(
        _ decision: GatewayBatchForwarding.Decision,
        _ expected: GatewayBatchForwarding.Refusal,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(decision.refusal, Optional(expected), file: file, line: line)
    }

    // MARK: - AES

    func testAESDecryptsFIPSPublishedVector() throws {
        let fipsKey: [UInt8] = hexToBytes("000102030405060708090A0B0C0D0E0F")
        let fipsCipher: [UInt8] = hexToBytes("69C4E0D86A7B0430D8CDB78070B4C55A")
        let fipsPlain: [UInt8] = hexToBytes("00112233445566778899AABBCCDDEEFF")
        XCTAssertEqual(try AES128ECB.decryptECB(fipsCipher, key: fipsKey), fipsPlain)
        XCTAssertThrowsError(try AES128ECB.decryptECB([0x00], key: fipsKey))
        XCTAssertThrowsError(try AES128ECB.decryptECB(fipsCipher, key: [0x00]))
    }

    // MARK: - state_order

    func testValidFrameNegativeTemperatureAndBigEndian() throws {
        let outcome = GatewayReadEvaluator.evaluateReadCallback(cipherValidNegative, key: key)
        XCTAssertEqual(outcome.state, .dataOK)
        XCTAssertNil(outcome.reason)
        XCTAssertEqual(outcome.actualBytes, 32)
        XCTAssertEqual(outcome.expectedBytes, 32)
        let snapshot = try XCTUnwrap(outcome.snapshot)
        XCTAssertEqual(snapshot.gatewayIdHex, "0C:11:82:24:AB:CD")
        XCTAssertEqual(snapshot.deviceCount, 1)
        XCTAssertEqual(snapshot.placeholderCount, 0)
        let reading = try XCTUnwrap(snapshot.readings.first)
        XCTAssertEqual(reading.sensorId, "01020304")
        XCTAssertEqual(reading.temperatureX10, -50)
        XCTAssertEqual(reading.temperatureCelsius, -5.0, accuracy: 0.0001)
        XCTAssertEqual(reading.humidityX10, 600)
        XCTAssertEqual(reading.humidityPercent, 60.0, accuracy: 0.0001)
    }

    func testTwoDevicesAreDecodedInFrameOrder() throws {
        let outcome = GatewayReadEvaluator.evaluateReadCallback(cipherTwoDevices, key: key)
        XCTAssertEqual(outcome.state, .dataOK)
        let readings = try XCTUnwrap(outcome.snapshot?.readings)
        XCTAssertEqual(readings.map { $0.sensorId }, ["A1B2C3D4", "01020304"])
        XCTAssertEqual(readings[0].temperatureCelsius, 24.4, accuracy: 0.0001)
        XCTAssertEqual(readings[0].humidityPercent, 32.1, accuracy: 0.0001)
        XCTAssertEqual(readings[1].temperatureCelsius, -0.5, accuracy: 0.0001)
        XCTAssertEqual(readings[1].humidityPercent, 60.0, accuracy: 0.0001)
    }

    func testZeroDeviceCountIsGatewayNoDevice() {
        let outcome = GatewayReadEvaluator.evaluateReadCallback(cipherNoDevice, key: key)
        XCTAssertEqual(outcome.state, .gatewayNoDevice)
        XCTAssertNil(outcome.reason)
        XCTAssertNil(outcome.snapshot)
        XCTAssertEqual(outcome.expectedBytes, 16)
    }

    func testAllPlaceholderIsGatewayNoDataAndSkipped() throws {
        let outcome = GatewayReadEvaluator.evaluateReadCallback(cipherAllPlaceholder, key: key)
        XCTAssertEqual(outcome.state, .gatewayNoData)
        XCTAssertEqual(outcome.snapshot?.placeholderCount, 2)
        XCTAssertEqual(outcome.snapshot?.readings.isEmpty, true)
        XCTAssertEqual(outcome.snapshot?.deviceCount, 2)
    }

    func testTailBlockIsConsumedOnlyByDeviceCount() throws {
        let outcome = GatewayReadEvaluator.evaluateReadCallback(cipherTailBlock, key: key)
        XCTAssertEqual(outcome.state, .dataOK)
        XCTAssertEqual(outcome.actualBytes, 48)
        XCTAssertEqual(outcome.expectedBytes, 32)
        let readings = try XCTUnwrap(outcome.snapshot?.readings)
        XCTAssertEqual(readings.map { $0.sensorId }, ["01020304"], "尾块不得当作设备")
        XCTAssertEqual(try XCTUnwrap(readings.first).temperatureCelsius, 30.5, accuracy: 0.0001)
    }

    func testAlignedButShortForN2IsIncompleteLengthMismatch() {
        let outcome = GatewayReadEvaluator.evaluateReadCallback(cipherShortForN2, key: key)
        XCTAssertEqual(outcome.state, .readIncomplete)
        XCTAssertEqual(outcome.reason, .lengthMismatch)
        XCTAssertEqual(outcome.actualBytes, 32)
        XCTAssertEqual(outcome.expectedBytes, 48)
        XCTAssertNil(outcome.snapshot)
    }

    func testMixedPlaceholderAndValidBlocks() throws {
        let outcome = GatewayReadEvaluator.evaluateReadCallback(cipherMixed, key: key)
        XCTAssertEqual(outcome.state, .dataOK)
        XCTAssertEqual(outcome.snapshot?.placeholderCount, 2)
        XCTAssertEqual(outcome.snapshot?.deviceCount, 3)
        XCTAssertEqual(outcome.snapshot?.readings.map { $0.sensorId }, ["01020304"])
    }

    func testLegalBoundIdWithZeroValuesIsNotPlaceholder() throws {
        let outcome = GatewayReadEvaluator.evaluateReadCallback(cipherZeroValid, key: key)
        XCTAssertEqual(outcome.state, .dataOK)
        XCTAssertEqual(outcome.snapshot?.placeholderCount, 0)
        let reading = try XCTUnwrap(outcome.snapshot?.readings.first)
        XCTAssertEqual(reading.sensorId, "01020304")
        XCTAssertEqual(reading.temperatureCelsius, 0.0)
        XCTAssertEqual(reading.humidityPercent, 0.0)
    }

    func testReadCallbackAlignmentAndEmptyRules() {
        for size in [1, 15, 17, 20, 31] {
            let outcome = GatewayReadEvaluator.evaluateReadCallback(Array(repeating: 0xAA, count: size), key: key)
            XCTAssertEqual(outcome.state, .readIncomplete, "读回调 \(size) B 非对齐")
            XCTAssertNil(outcome.reason)
            XCTAssertEqual(outcome.actualBytes, size)
        }
        let empty = GatewayReadEvaluator.evaluateReadCallback([], key: key)
        XCTAssertEqual(empty.state, .readInvalid)
        XCTAssertNil(empty.reason)
        XCTAssertEqual(empty.actualBytes, 0)
    }

    func testDirectCiphertextRules() {
        let unaligned = GatewayReadEvaluator.evaluateDirectCiphertext(Array(repeating: 0x11, count: 15), key: key)
        XCTAssertEqual(unaligned.state, .readInvalid)
        XCTAssertEqual(unaligned.reason, .ciphertextNotAligned)
        let empty = GatewayReadEvaluator.evaluateDirectCiphertext([], key: key)
        XCTAssertEqual(empty.state, .readInvalid)
        XCTAssertEqual(empty.reason, .ciphertextNotAligned)
        let badKey = GatewayReadEvaluator.evaluateDirectCiphertext(cipherNoDevice, key: Array(repeating: 0, count: 15))
        XCTAssertEqual(badKey.state, .readInvalid)
        XCTAssertEqual(badKey.reason, .decryptFailed)
    }

    func testShortHeaderIsInvalidFrameTooShort() {
        let outcome = GatewayReadEvaluator.evaluatePlaintext(Array(repeating: 0, count: 8))
        XCTAssertEqual(outcome.state, .readInvalid)
        XCTAssertEqual(outcome.reason, .frameTooShort)
        XCTAssertNil(outcome.snapshot)
    }

    func testSixteenBitBoundaries() {
        XCTAssertEqual(GatewayReadEvaluator.u16be([0xFF, 0xFF], 0), 65535)
        XCTAssertEqual(GatewayReadEvaluator.u16be([0x02, 0x58], 0), 600)
        XCTAssertEqual(GatewayReadEvaluator.s16be([0x7F, 0xFF], 0), 32767)
        XCTAssertEqual(GatewayReadEvaluator.s16be([0x80, 0x00], 0), -32768)
        XCTAssertEqual(GatewayReadEvaluator.s16be([0xFF, 0xCE], 0), -50)
    }

    func testNoMtuStateExistsAndConnectingIsNotTerminal() {
        XCTAssertFalse(GatewayLinkState.allCases.contains { $0.rawValue.contains("MTU") })
        XCTAssertFalse(GatewayLinkState.connecting.isTerminal)
        for state in GatewayLinkState.allCases where state != .connecting {
            XCTAssertTrue(state.isTerminal)
        }
    }

    func testDiagnosticsLineHasRequiredFieldsAndNoSecrets() {
        let outcome = GatewayReadOutcome(
            state: .readIncomplete,
            reason: .lengthMismatch,
            snapshot: nil,
            actualBytes: 32,
            expectedBytes: 48,
            detail: "长度不足"
        )
        let diagnostics = GatewayReadDiagnostics.make(
            outcome: outcome,
            elapsedMilliseconds: 210,
            peripheralSuffix: "1A2B"
        )
        XCTAssertEqual(diagnostics.returnedBytes, 32)
        XCTAssertEqual(diagnostics.expectedBytes, 48)
        XCTAssertEqual(diagnostics.deviceCount, 0)
        XCTAssertEqual(diagnostics.reason, "LENGTH_MISMATCH")
        let line = diagnostics.logLine
        for token in ["link_state=READ_INCOMPLETE", "bytes=32", "expected=48", "devCount=0",
                      "placeholder=0", "elapsedMs=210", "id=1A2B"] {
            XCTAssertTrue(line.contains(token), "诊断行缺少 \(token)")
        }
        XCTAssertFalse(line.contains("cipher"), "诊断日志不得包含密文")
    }

    // MARK: - 0xA1 bind list

    func testBindListEncodingOrderAndDedupe() throws {
        let payload = try GatewayBindList.makePayload(deviceIds: ["A1B2C3D4", "01020304"]).get()
        XCTAssertEqual(payload, [0xA1, 0x02, 0xA1, 0xB2, 0xC3, 0xD4, 0x01, 0x02, 0x03, 0x04])
        let deduped = try GatewayBindList.makePayload(deviceIds: ["a1b2c3d4", "A1B2C3D4"]).get()
        XCTAssertEqual(deduped, [0xA1, 0x01, 0xA1, 0xB2, 0xC3, 0xD4], "重复 ID 去重且保留首次顺序")
    }

    func testBindListCapacityNineAndTen() throws {
        let nine = (1...9).map { String(format: "%08X", $0) }
        let payload = try GatewayBindList.makePayload(deviceIds: nine).get()
        XCTAssertEqual(payload.count, 2 + 4 * 9, "9 台单包 38 B")
        XCTAssertEqual(payload[1], 9)
        let ten = (1...10).map { String(format: "%08X", $0) }
        XCTAssertEqual(bindFailure(GatewayBindList.makePayload(deviceIds: ten)),
                       Optional(GatewayBindList.Failure.capacityExceeded))
        XCTAssertEqual(GatewayBindList.capacityState(boundCount: 10) ?? .gatewayUnset,
                       .bindingCapacityExceeded)
        XCTAssertNil(GatewayBindList.capacityState(boundCount: 9))
    }

    func testBindListInvalidAndEmpty() {
        XCTAssertEqual(bindFailure(GatewayBindList.makePayload(deviceIds: [])),
                       Optional(GatewayBindList.Failure.noBoundDevice))
        XCTAssertEqual(bindFailure(GatewayBindList.makePayload(deviceIds: ["ZZZZZZZZ"])),
                       Optional(GatewayBindList.Failure.invalidDeviceId))
        XCTAssertEqual(bindFailure(GatewayBindList.makePayload(deviceIds: ["0102030"])),
                       Optional(GatewayBindList.Failure.invalidDeviceId))
        XCTAssertTrue(GatewayBindList.fitsWriteLimit(payloadBytes: 10, maximumWriteValueLength: 10))
        XCTAssertFalse(GatewayBindList.fitsWriteLimit(payloadBytes: 11, maximumWriteValueLength: 10))
        XCTAssertFalse(GatewayBindList.fitsWriteLimit(payloadBytes: 0, maximumWriteValueLength: 10))
    }

    // MARK: - discovery ranking and scan phases

    func testCandidateRankingDedupAndDisplay() {
        let ranked = GatewayCandidateRanking.rank([
            GatewayCandidate(identifier: "BBBB", name: "b", rssi: -70, advertisesService: false),
            GatewayCandidate(identifier: "AAAA", name: "a", rssi: -80, advertisesService: true),
            GatewayCandidate(identifier: "CCCC", name: nil, rssi: -50, advertisesService: false),
            GatewayCandidate(identifier: "aaaa", name: "a2", rssi: -60, advertisesService: true)
        ])
        XCTAssertEqual(ranked.map { $0.identifier }, ["AAAA", "CCCC", "BBBB"],
                       "FFE0 优先 → RSSI 降序 → 标识升序；同标识去重保留 FFE0")
        XCTAssertEqual(ranked[0].name, "a2", "同标识同 FFE0 时保留更强的 RSSI 记录")
        XCTAssertEqual(GatewayCandidate(identifier: "AAAA-BBBB-CCCC-1234", name: nil,
                                        rssi: -60, advertisesService: true).identifierSuffix, "1234")
        XCTAssertEqual(GatewayCandidate(identifier: "AAAA-BBBB-CCCC-1234", name: nil,
                                        rssi: -60, advertisesService: true).displayName, "网关 1234")
        XCTAssertTrue(GatewayScanStatus.scanning(filteredByService: true).isScanning)
        XCTAssertEqual(GatewayScanStatus.permissionDenied.phase, .permissionDenied)
        XCTAssertEqual(GatewayScanStatus.bluetoothOff.phase, .bluetoothOff)
        XCTAssertEqual(GatewayScanStatus.scanFailed.phase, .scanFailed)
        XCTAssertEqual(GatewayDiscoveryPolicy.scanTimeoutSeconds, 10)
    }

    // MARK: - scheduler

    func testSchedulerPeriodicAndImmediateTriggers() {
        var scheduler = GatewayReadScheduler()
        XCTAssertTrue(scheduler.shouldRead(trigger: .periodic, now: 1_000))
        scheduler.markAttempt(now: 1_000)
        XCTAssertFalse(scheduler.shouldRead(trigger: .periodic, now: 1_179))
        XCTAssertTrue(scheduler.shouldRead(trigger: .periodic, now: 1_180))
        XCTAssertEqual(scheduler.secondsUntilNextPeriodicRead(now: 1_100), 80)
        for trigger in [GatewayReadTrigger.foreground, .gatewaySaved, .gatewayCleared,
                        .guardStarted, .manual] {
            XCTAssertTrue(trigger.isImmediate)
            XCTAssertTrue(scheduler.shouldRead(trigger: trigger, now: 1_001))
        }
        XCTAssertFalse(GatewayReadTrigger.periodic.isImmediate)
        scheduler.reset()
        XCTAssertTrue(scheduler.shouldRead(trigger: .periodic, now: 1_001))
    }

    // MARK: - batch forwarding

    func testBatchForwardingPayloadAndRefusals() throws {
        let readings = [
            BleDeviceReading(sensorId: "A1B2C3D4", humidityX10: 321, temperatureX10: 244),
            BleDeviceReading(sensorId: "01020304", humidityX10: 600, temperatureX10: -50)
        ]
        let decision = GatewayBatchForwarding.plan(
            readings: readings,
            boundOrder: ["A1B2C3D4", "01020304"],
            timeSeconds: 1_700_000_000
        )
        XCTAssertEqual(decision.payload, "1700000000:24.4,-5.0:32.1,60.0")

        assertRefusal(GatewayBatchForwarding.plan(readings: readings, boundOrder: [],
                                                  timeSeconds: 1), .noBoundDevice)
        assertRefusal(GatewayBatchForwarding.plan(readings: [readings[0]],
                                                  boundOrder: ["A1B2C3D4", "01020304"],
                                                  timeSeconds: 1), .countMismatch)
        assertRefusal(GatewayBatchForwarding.plan(
            readings: [BleDeviceReading(sensorId: "0A0B0C0D", humidityX10: 1, temperatureX10: 1)],
            boundOrder: ["01020304"], timeSeconds: 1), .unknownId)
        assertRefusal(GatewayBatchForwarding.plan(
            readings: [readings[0], readings[0]],
            boundOrder: ["A1B2C3D4", "01020304"], timeSeconds: 1), .duplicateId)
        assertRefusal(GatewayBatchForwarding.plan(
            readings: [readings[1], readings[0]],
            boundOrder: ["A1B2C3D4", "01020304"], timeSeconds: 1), .orderMismatch)
        assertRefusal(GatewayBatchForwarding.plan(readings: [], boundOrder: ["01020304"],
                                                  timeSeconds: 1, allPlaceholder: true), .allPlaceholder)
    }

    func testUnknownIdStaysLocalAndIsNotReattributed() throws {
        let outcome = GatewayReadEvaluator.evaluateReadCallback(cipherValidNegative, key: key)
        XCTAssertEqual(outcome.snapshot?.readings.first?.sensorId, "01020304")
        let refused = GatewayBatchForwarding.plan(
            readings: outcome.snapshot!.readings,
            boundOrder: ["A1B2C3D4"],
            timeSeconds: 1
        )
        assertRefusal(refused, .unknownId)
    }
}
