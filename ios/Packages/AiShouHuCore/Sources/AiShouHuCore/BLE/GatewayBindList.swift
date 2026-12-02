import Foundation

/// 0xA1 绑定列表写入（FFE3 单包，不分片）。
///
/// 格式：`[0xA1, count, sensor_id_1 (4B), …, sensor_id_count (4B)]`，`count <= 9`。
/// 绑定超过 9 台、ID 非法或为空时明确拒绝，不截断、不写部分列表。
/// 写入长度用 `CBPeripheral.maximumWriteValueLength(for:)` 检查（由调用方传入）。
public enum GatewayBindList {
    public static let maximumDevices = GatewayCapacity.maxBoundDevices
    public static let opcode = GatewayCapacity.bindOpcode

    public enum Failure: String, Equatable, Error {
        case noBoundDevice = "NO_BOUND_DEVICE"
        case capacityExceeded = "BINDING_CAPACITY_EXCEEDED"
        case invalidDeviceId = "INVALID_DEVICE_ID"
    }

    /// 生成单包载荷。重复 ID 去重且保留首次出现顺序（与 Android `distinct()` 一致）。
    public static func makePayload(deviceIds: [String]) -> Result<[UInt8], Failure> {
        var normalized: [String] = []
        var seen: Set<String> = []
        for raw in deviceIds {
            guard let id = GatewayIdentity.normalizeSensorId(raw) else {
                return .failure(.invalidDeviceId)
            }
            if seen.insert(id).inserted {
                normalized.append(id)
            }
        }
        guard !normalized.isEmpty else { return .failure(.noBoundDevice) }
        guard normalized.count <= maximumDevices else {
            return .failure(.capacityExceeded)
        }
        let bytes = normalized.compactMap { GatewayIdentity.bytes(fromSensorId: $0) }
        guard bytes.count == normalized.count else {
            return .failure(.invalidDeviceId)
        }
        guard let frame = GatewayFrameLayout.encodeBindFrame(sensorIds: bytes) else {
            return .failure(.invalidDeviceId)
        }
        return .success(frame)
    }

    /// 单包是否放得进当前写入类型允许的长度。
    public static func fitsWriteLimit(payloadBytes: Int, maximumWriteValueLength: Int) -> Bool {
        return payloadBytes > 0 && payloadBytes <= maximumWriteValueLength
    }

    /// 读之前的能力门：绑定超过 9 台时不得发起读取或写绑定列表。
    public static func capacityState(boundCount: Int) -> GatewayLinkState? {
        return boundCount > maximumDevices ? .bindingCapacityExceeded : nil
    }

    public static var capacityMessage: String {
        return "已绑定 \(maximumDevices) 台以上设备，网关单帧最多支持 \(maximumDevices) 台；请先删除多余设备"
    }
}
