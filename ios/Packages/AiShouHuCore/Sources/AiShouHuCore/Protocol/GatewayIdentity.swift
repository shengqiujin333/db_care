import Foundation

/// 设备 ID 与网关平台编码的规范化/校验。规则与当前 Android 源码一致。
public enum GatewayIdentity {
    public static let sensorIdLength = 8
    public static let gatewayPlatformCodeLength = 12

    private static let hexScalars = CharacterSet(charactersIn: "0123456789ABCDEF")

    /// 去除首尾空白后必须是 8 位 HEX，统一大写；其余返回 nil。
    public static func normalizeSensorId(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard trimmed.count == sensorIdLength else { return nil }
        guard trimmed.unicodeScalars.allSatisfy({ hexScalars.contains($0) }) else { return nil }
        return trimmed
    }

    public static func isValidSensorId(_ raw: String) -> Bool {
        return normalizeSensorId(raw) != nil
    }

    /// 8 位 HEX 设备 ID → 4 B 原始字节（大端书写顺序，不做数值转换）。
    public static func bytes(fromSensorId raw: String) -> [UInt8]? {
        guard let normalized = normalizeSensorId(raw) else { return nil }
        var bytes: [UInt8] = []
        var index = normalized.startIndex
        while index < normalized.endIndex {
            let next = normalized.index(index, offsetBy: 2)
            guard let byte = UInt8(normalized[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        return bytes.count == GatewayCapacity.sensorIdBytes ? bytes : nil
    }

    /// 网关平台编码：当前 Android 只校验长度 12（不强制 HEX）。
    /// iOS 保持同一宽容度，不擅自收紧线上已有身份。
    public static func normalizeGatewayPlatformCode(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == gatewayPlatformCodeLength else { return nil }
        return trimmed
    }

    /// 当前 Android 分支：平台编码以 “1010” 开头时只订阅 MQTT / 上传，不启动 BLE 轮询。
    public static func isSubscriptionOnlyGateway(_ platformCode: String) -> Bool {
        return platformCode.hasPrefix("1010")
    }
}
