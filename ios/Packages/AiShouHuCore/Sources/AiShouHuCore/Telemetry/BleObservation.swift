import Foundation

/// 单台设备的有效观测。
/// 时间语义：BLE 为手机接收 Unix 秒，MQTT 为载荷首段 Unix 秒（由上层注入）。
public struct BleDeviceReading: Equatable {
    public let sensorId: String
    public let humidityX10: Int
    public let temperatureX10: Int

    public init(sensorId: String, humidityX10: Int, temperatureX10: Int) {
        self.sensorId = sensorId
        self.humidityX10 = humidityX10
        self.temperatureX10 = temperatureX10
    }

    /// 只缩放一次：设备块里的 x10 整数 → ℃。
    public var temperatureCelsius: Double {
        return Double(temperatureX10) / 10.0
    }

    /// 只缩放一次：设备块里的 x10 整数 → %RH。
    public var humidityPercent: Double {
        return Double(humidityX10) / 10.0
    }
}

/// 网关占位判定。
/// 设备块有效 8 B 全零（ID=00000000 且 RH=0 且 T=0）是网关“暂无传感器数据”，
/// 与“合法绑定 ID 下 0.0 ℃ / 0.0 %RH”不同，不能当成读数。
public enum BlePlaceholder {
    public static func isPlaceholder(deviceBlock: [UInt8]) -> Bool {
        guard deviceBlock.count >= GatewayCapacity.deviceValidBytes else { return false }
        return deviceBlock[0..<GatewayCapacity.deviceValidBytes].allSatisfy { $0 == 0 }
    }

    /// 仅 ID 为 00000000 的占位块（用于诊断区分）。
    public static func isZeroSensorId(deviceBlock: [UInt8]) -> Bool {
        guard deviceBlock.count >= GatewayCapacity.sensorIdBytes else { return false }
        return deviceBlock[0..<GatewayCapacity.sensorIdBytes].allSatisfy { $0 == 0 }
    }
}
