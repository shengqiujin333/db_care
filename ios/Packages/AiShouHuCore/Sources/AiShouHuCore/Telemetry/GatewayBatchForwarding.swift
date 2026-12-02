import Foundation

/// 一次成功读取的整批转发计划（MQTT 载荷），对等 Android `BleBatchForwarding`。
///
/// 规则（IC-002 §7）：
/// - 整批不可拆：数量与当前绑定集合一致、ID 均已知、无重复、顺序逐项一致才转发；
/// - 载荷 `<epoch_seconds>:<temps csv>:<humis csv>`，温度在前、逗号分隔、无空格、
///   小数点固定 `.`、无逐项 devId；
/// - 拒绝只影响转发，本地处理不受影响。
public enum GatewayBatchForwarding {
    public enum Refusal: String, Equatable {
        case noBoundDevice = "NO_BOUND_DEVICE"
        case countMismatch = "COUNT_MISMATCH"
        case unknownId = "UNKNOWN_ID"
        case duplicateId = "DUPLICATE_ID"
        case orderMismatch = "ORDER_MISMATCH"
        case allPlaceholder = "ALL_PLACEHOLDER"
    }

    public enum Decision: Equatable {
        case forward(payload: String)
        case refuse(reason: Refusal)

        public var payload: String? {
            if case .forward(let payload) = self { return payload }
            return nil
        }

        public var refusal: Refusal? {
            if case .refuse(let reason) = self { return reason }
            return nil
        }
    }

    public static func plan(
        readings: [BleDeviceReading],
        boundOrder: [String],
        timeSeconds: Int64,
        allPlaceholder: Bool = false
    ) -> Decision {
        let bound = boundOrder.compactMap { GatewayIdentity.normalizeSensorId($0) }
        guard !bound.isEmpty, bound.count == boundOrder.count else {
            return .refuse(reason: .noBoundDevice)
        }
        guard !readings.isEmpty else {
            return .refuse(reason: allPlaceholder ? .allPlaceholder : .countMismatch)
        }
        guard readings.count == bound.count else {
            return .refuse(reason: .countMismatch)
        }

        let ids = readings.compactMap { GatewayIdentity.normalizeSensorId($0.sensorId) }
        guard ids.count == readings.count else {
            return .refuse(reason: .unknownId)
        }
        guard Set(ids).count == ids.count else {
            return .refuse(reason: .duplicateId)
        }
        guard ids.allSatisfy({ bound.contains($0) }) else {
            return .refuse(reason: .unknownId)
        }
        guard ids == bound else {
            return .refuse(reason: .orderMismatch)
        }

        let temperatures = readings.map { formatX10($0.temperatureX10) }.joined(separator: ",")
        let humidities = readings.map { formatX10($0.humidityX10) }.joined(separator: ",")
        return .forward(payload: "\(timeSeconds):\(temperatures):\(humidities)")
    }

    /// 0.1 单位整数 → 固定一位小数（负值保留符号，小数点固定为 `.`）。
    public static func formatX10(_ value: Int) -> String {
        return String(format: "%.1f", Double(value) / 10.0)
    }
}
