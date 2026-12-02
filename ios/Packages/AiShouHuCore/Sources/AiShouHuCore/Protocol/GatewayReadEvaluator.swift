import Foundation

/// 读取失败原因。`state_order` 契约只承诺终态码；reason 若暴露必须取以下固定值，
/// 未暴露不改变终态。读回调“空密文/非对齐”不套用这里的 reason（避免与 READ_INVALID 混淆）。
public enum GatewayReadReason: String, Equatable {
    case lengthMismatch = "LENGTH_MISMATCH"
    case frameTooShort = "FRAME_TOO_SHORT"
    case ciphertextNotAligned = "CIPHERTEXT_NOT_ALIGNED"
    case decryptFailed = "DECRYPT_FAILED"
}

/// 解码成功的聚合快照。占位块已跳过，`readings` 只含有效设备块（未知 ID 也保留）。
public struct GatewayDecodedSnapshot: Equatable {
    /// `0C:11:82:24:AB:CD` 形式（6 B 原字节序）。
    public let gatewayIdHex: String
    /// 帧头里的 N（可能大于有效读数数量）。
    public let deviceCount: Int
    public let readings: [BleDeviceReading]
    public let placeholderCount: Int
    /// 实际返回的密文字节数。
    public let actualBytes: Int
    /// 期望语义帧长 16 × (1 + N)。
    public let expectedBytes: Int

    public init(
        gatewayIdHex: String,
        deviceCount: Int,
        readings: [BleDeviceReading],
        placeholderCount: Int,
        actualBytes: Int,
        expectedBytes: Int
    ) {
        self.gatewayIdHex = gatewayIdHex
        self.deviceCount = deviceCount
        self.readings = readings
        self.placeholderCount = placeholderCount
        self.actualBytes = actualBytes
        self.expectedBytes = expectedBytes
    }
}

/// 一次 FFE2 读取回调（或直接解密/明文注入）的终态结果。
/// 每轮必须落到 `GatewayLinkState` 的终态之一；`CONNECTING` 只允许是中间态。
public struct GatewayReadOutcome: Equatable {
    public let state: GatewayLinkState
    public let reason: GatewayReadReason?
    public let snapshot: GatewayDecodedSnapshot?
    public let actualBytes: Int
    public let expectedBytes: Int?
    /// 供 UI/日志使用的简短说明，不含密文、密钥或账号。
    public let detail: String

    public init(
        state: GatewayLinkState,
        reason: GatewayReadReason?,
        snapshot: GatewayDecodedSnapshot?,
        actualBytes: Int,
        expectedBytes: Int?,
        detail: String
    ) {
        self.state = state
        self.reason = reason
        self.snapshot = snapshot
        self.actualBytes = actualBytes
        self.expectedBytes = expectedBytes
        self.detail = detail
    }

    public var isTerminal: Bool {
        return state.isTerminal
    }

    /// 有有效读数或“完整但无数据/无设备”都属于读取完成（可用于 0xA1 写入与结束本轮）。
    public var isCompletedRead: Bool {
        switch state {
        case .dataOK, .gatewayNoData, .gatewayNoDevice, .readIncomplete, .readInvalid:
            return true
        default:
            return false
        }
    }
}

/// FFE2 读取终态判定。严格按 IA-002 `state_order` 顺序执行，任一步失败即返回，
/// 不产生读数、不入库、不上传、不报警。
public enum GatewayReadEvaluator {
    public static let headerBytes = GatewayCapacity.headerBytes
    public static let blockBytes = GatewayCapacity.deviceBlockBytes
    public static let deviceCountOffset = 6

    /// 与当前 Android 相同的 16 B AES 密钥。只存在于二进制里：
    /// 不写入文档、日志、证据，也不作为公开 API 暴露。
    private static let applicationKey: [UInt8] = [
        0x91, 0x4E, 0x03, 0xB7, 0xC2, 0x5A, 0x88, 0x1D,
        0xF4, 0x60, 0x7B, 0x2E, 0xA9, 0x17, 0x6C, 0x55
    ]

    // MARK: - 入口

    /// 读回调路径（state_order 的前两步按读回调语义判定）。
    /// - 空密文 → READ_INVALID
    /// - 密文非 16 B 对齐 → READ_INCOMPLETE
    /// - 解密失败 → READ_INVALID（DECRYPT_FAILED）
    public static func evaluateReadCallback(_ ciphertext: [UInt8]) -> GatewayReadOutcome {
        return evaluateReadCallback(ciphertext, key: applicationKey)
    }

    public static func evaluateReadCallback(_ ciphertext: [UInt8], key: [UInt8]) -> GatewayReadOutcome {
        if ciphertext.isEmpty {
            return GatewayReadOutcome(
                state: .readInvalid,
                reason: nil,
                snapshot: nil,
                actualBytes: 0,
                expectedBytes: nil,
                detail: "空密文（0 B）"
            )
        }
        if ciphertext.count % blockBytes != 0 {
            return GatewayReadOutcome(
                state: .readIncomplete,
                reason: nil,
                snapshot: nil,
                actualBytes: ciphertext.count,
                expectedBytes: nil,
                detail: "读回调非 16 字节对齐（\(ciphertext.count) B）"
            )
        }
        guard let plaintext = try? AES128ECB.decryptECB(ciphertext, key: key) else {
            return GatewayReadOutcome(
                state: .readInvalid,
                reason: .decryptFailed,
                snapshot: nil,
                actualBytes: ciphertext.count,
                expectedBytes: nil,
                detail: "解密失败"
            )
        }
        return evaluatePlaintext(plaintext, actualBytes: ciphertext.count)
    }

    /// 直接解密路径（I-TEST cipher / 宿主直接调用）：密文非对齐是 READ_INVALID。
    public static func evaluateDirectCiphertext(_ ciphertext: [UInt8]) -> GatewayReadOutcome {
        return evaluateDirectCiphertext(ciphertext, key: applicationKey)
    }

    public static func evaluateDirectCiphertext(_ ciphertext: [UInt8], key: [UInt8]) -> GatewayReadOutcome {
        if ciphertext.isEmpty || ciphertext.count % blockBytes != 0 {
            return GatewayReadOutcome(
                state: .readInvalid,
                reason: .ciphertextNotAligned,
                snapshot: nil,
                actualBytes: ciphertext.count,
                expectedBytes: nil,
                detail: "密文未对齐（\(ciphertext.count) B）"
            )
        }
        guard let plaintext = try? AES128ECB.decryptECB(ciphertext, key: key) else {
            return GatewayReadOutcome(
                state: .readInvalid,
                reason: .decryptFailed,
                snapshot: nil,
                actualBytes: ciphertext.count,
                expectedBytes: nil,
                detail: "解密失败"
            )
        }
        return evaluatePlaintext(plaintext, actualBytes: ciphertext.count)
    }

    /// 明文路径（I-TEST plain / 宿主）：短头、N=0、长度不足、占位与有效块。
    public static func evaluatePlaintext(_ plaintext: [UInt8], actualBytes: Int? = nil) -> GatewayReadOutcome {
        let actual = actualBytes ?? plaintext.count
        guard plaintext.count >= headerBytes else {
            return GatewayReadOutcome(
                state: .readInvalid,
                reason: .frameTooShort,
                snapshot: nil,
                actualBytes: actual,
                expectedBytes: nil,
                detail: "明文不足 16 B 头（\(plaintext.count) B）"
            )
        }

        let deviceCount = Int(plaintext[deviceCountOffset])
        if deviceCount == 0 {
            return GatewayReadOutcome(
                state: .gatewayNoDevice,
                reason: nil,
                snapshot: nil,
                actualBytes: actual,
                expectedBytes: headerBytes,
                detail: "帧头 N=0（网关暂无设备）"
            )
        }

        let expected = headerBytes * (1 + deviceCount)
        guard plaintext.count >= expected else {
            return GatewayReadOutcome(
                state: .readIncomplete,
                reason: .lengthMismatch,
                snapshot: nil,
                actualBytes: actual,
                expectedBytes: expected,
                detail: "长度不足：actual=\(actual) expected=\(expected) devCount=\(deviceCount)"
            )
        }

        let gatewayIdHex = hexString(plaintext[0..<6], separator: ":")
        var readings: [BleDeviceReading] = []
        readings.reserveCapacity(deviceCount)
        var placeholderCount = 0
        var offset = headerBytes

        for _ in 0..<deviceCount {
            let block = Array(plaintext[offset..<(offset + blockBytes)])
            offset += blockBytes
            if BlePlaceholder.isPlaceholder(deviceBlock: block) {
                placeholderCount += 1
                continue
            }
            readings.append(
                BleDeviceReading(
                    sensorId: hexString(block[0..<GatewayCapacity.sensorIdBytes], separator: ""),
                    humidityX10: u16be(block, 4),
                    temperatureX10: s16be(block, 6)
                )
            )
        }
        // 尾部多余块（协议栈读满）只按 N 消费，不当作设备。

        let snapshot = GatewayDecodedSnapshot(
            gatewayIdHex: gatewayIdHex,
            deviceCount: deviceCount,
            readings: readings,
            placeholderCount: placeholderCount,
            actualBytes: actual,
            expectedBytes: expected
        )
        if readings.isEmpty {
            return GatewayReadOutcome(
                state: .gatewayNoData,
                reason: nil,
                snapshot: snapshot,
                actualBytes: actual,
                expectedBytes: expected,
                detail: "全部 \(deviceCount) 个设备块为占位"
            )
        }
        return GatewayReadOutcome(
            state: .dataOK,
            reason: nil,
            snapshot: snapshot,
            actualBytes: actual,
            expectedBytes: expected,
            detail: "有效 \(readings.count) 台 / 占位 \(placeholderCount) 台"
        )
    }

    // MARK: - 工具

    public static func u16be(_ bytes: [UInt8], _ offset: Int) -> Int {
        guard offset >= 0, offset + 1 < bytes.count else { return 0 }
        return (Int(bytes[offset]) << 8) | Int(bytes[offset + 1])
    }

    public static func s16be(_ bytes: [UInt8], _ offset: Int) -> Int {
        let raw = u16be(bytes, offset)
        return (raw & 0x8000) != 0 ? raw - 0x10000 : raw
    }

    public static func hexString(_ bytes: ArraySlice<UInt8>, separator: String) -> String {
        return bytes.map { String(format: "%02X", $0) }.joined(separator: separator)
    }
}

/// 每轮一行的诊断记录（不含密文/密钥/账号）。
public struct GatewayReadDiagnostics: Equatable {
    public let state: String
    public let returnedBytes: Int
    public let expectedBytes: Int?
    public let deviceCount: Int
    public let placeholderCount: Int
    public let reason: String?
    public let elapsedMilliseconds: Int
    public let peripheralSuffix: String

    public init(
        state: String,
        returnedBytes: Int,
        expectedBytes: Int?,
        deviceCount: Int,
        placeholderCount: Int,
        reason: String?,
        elapsedMilliseconds: Int,
        peripheralSuffix: String
    ) {
        self.state = state
        self.returnedBytes = returnedBytes
        self.expectedBytes = expectedBytes
        self.deviceCount = deviceCount
        self.placeholderCount = placeholderCount
        self.reason = reason
        self.elapsedMilliseconds = elapsedMilliseconds
        self.peripheralSuffix = peripheralSuffix
    }

    public static func make(
        outcome: GatewayReadOutcome,
        elapsedMilliseconds: Int,
        peripheralSuffix: String
    ) -> GatewayReadDiagnostics {
        return GatewayReadDiagnostics(
            state: outcome.state.rawValue,
            returnedBytes: outcome.actualBytes,
            expectedBytes: outcome.expectedBytes,
            deviceCount: outcome.snapshot?.deviceCount ?? 0,
            placeholderCount: outcome.snapshot?.placeholderCount ?? 0,
            reason: outcome.reason?.rawValue,
            elapsedMilliseconds: max(elapsedMilliseconds, 0),
            peripheralSuffix: peripheralSuffix
        )
    }

    public var logLine: String {
        let expected = expectedBytes.map(String.init) ?? "-"
        let reasonText = reason ?? "-"
        return "link_state=\(state) bytes=\(returnedBytes) expected=\(expected) " +
            "devCount=\(deviceCount) placeholder=\(placeholderCount) " +
            "reason=\(reasonText) elapsedMs=\(elapsedMilliseconds) id=\(peripheralSuffix)"
    }
}
