import Foundation

/// 帧长/对齐拒绝原因。语义与 IC-002 §6 的错误规则一一对应。
public enum GatewayFrameLayoutError: Error, Equatable {
    case emptyCiphertext
    case notBlockAligned(actualBytes: Int)
    case headerTooShort(actualBytes: Int)
    case noDevice
    case incomplete(expectedBytes: Int, actualBytes: Int)
}

/// 帧布局校验：只包含尺寸与边界，不做 AES 解密和字段换算（后续增量）。
///
/// 规则：
/// - 密文非空且长度为 16 的整数倍；
/// - 明文至少 16 B 头，偏移 6 为设备数 N；
/// - N == 0 不产生读数（GATEWAY_NO_DEVICE）；
/// - 明文长度必须 >= 16 * (1 + N)，不足为 READ_INCOMPLETE；
/// - 完整语义帧后有额外 16 B 尾块时只按 N 消费，不把尾块当设备。
public enum GatewayFrameLayout {
    public static let headerBytes = GatewayCapacity.headerBytes
    public static let deviceBlockBytes = GatewayCapacity.deviceBlockBytes
    public static let deviceCountOffset = 6

    /// 完整语义帧长度：16 B 头 + 每台设备 16 B。
    public static func expectedFrameBytes(deviceCount: Int) -> Int {
        return headerBytes + deviceBlockBytes * max(deviceCount, 0)
    }

    /// 密文长度检查（解密前）。
    public static func validateCiphertext(_ ciphertext: [UInt8]) -> GatewayFrameLayoutError? {
        if ciphertext.isEmpty {
            return .emptyCiphertext
        }
        if ciphertext.count % deviceBlockBytes != 0 {
            return .notBlockAligned(actualBytes: ciphertext.count)
        }
        return nil
    }

    /// 从已解密明文读取设备数 N。头不足 16 B 时返回 nil。
    public static func deviceCount(inPlaintext plaintext: [UInt8]) -> Int? {
        guard plaintext.count >= headerBytes else { return nil }
        return Int(plaintext[deviceCountOffset])
    }

    /// 明文完整性检查（解密后）。
    public static func validatePlaintext(_ plaintext: [UInt8]) -> GatewayFrameLayoutError? {
        guard plaintext.count >= headerBytes else {
            return .headerTooShort(actualBytes: plaintext.count)
        }
        let count = Int(plaintext[deviceCountOffset])
        if count == 0 {
            return .noDevice
        }
        let expected = expectedFrameBytes(deviceCount: count)
        if plaintext.count < expected {
            return .incomplete(expectedBytes: expected, actualBytes: plaintext.count)
        }
        return nil
    }

    /// 第 index 个设备块在明文中的范围（0 基）。
    public static func deviceBlockRange(index: Int) -> Range<Int> {
        let start = headerBytes + deviceBlockBytes * index
        return start..<(start + deviceBlockBytes)
    }

    /// 0xA1 绑定帧：[0xA1, count, sensor_id_1 … sensor_id_count]，count <= 9。
    /// 输入为已解析的 4 B 设备 ID 字节；不合法（空、超容量、ID 长度不为 4）返回 nil。
    public static func encodeBindFrame(sensorIds: [[UInt8]]) -> [UInt8]? {
        guard !sensorIds.isEmpty, sensorIds.count <= GatewayCapacity.maxBoundDevices else {
            return nil
        }
        var frame: [UInt8] = [GatewayCapacity.bindOpcode, UInt8(sensorIds.count)]
        for sensorId in sensorIds {
            guard sensorId.count == GatewayCapacity.sensorIdBytes else { return nil }
            frame.append(contentsOf: sensorId)
        }
        return frame
    }
}
