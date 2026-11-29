import Foundation

/// 网关 BLE GATT 标识（IC-002 §6）。与 Android 现有实现逐字一致，不得改写。
public enum GatewayGATT {
    public static let serviceUUID = "0000FFE0-0000-1000-8000-00805F9B34FB"
    public static let readCharacteristicUUID = "0000FFE2-0000-1000-8000-00805F9B34FB"
    public static let writeCharacteristicUUID = "0000FFE3-0000-1000-8000-00805F9B34FB"
}

/// 容量与帧尺寸（IC-002 §6）：FFE2 属性 160 B，因此完整快照最多 9 台设备。
public enum GatewayCapacity {
    public static let maxBoundDevices = 9
    public static let characteristicMaxBytes = 160
    public static let headerBytes = 16
    public static let deviceBlockBytes = 16
    public static let deviceValidBytes = 8

    /// 0xA1 绑定列表写入的操作码。
    public static let bindOpcode: UInt8 = 0xA1
    public static let sensorIdBytes = 4
}

/// 每轮读取必须落到其中之一的终态（设计 link_states）。
public enum GatewayLinkState: String, CaseIterable {
    case connecting = "CONNECTING"
    case dataOK = "DATA_OK"
    case gatewayNoData = "GATEWAY_NO_DATA"
    case gatewayNoDevice = "GATEWAY_NO_DEVICE"
    case readIncomplete = "READ_INCOMPLETE"
    case readInvalid = "READ_INVALID"
    case connectFailed = "CONNECT_FAILED"
    case gatewayUnset = "GATEWAY_UNSET"
    case bindingCapacityExceeded = "BINDING_CAPACITY_EXCEEDED"
    case permissionDenied = "PERMISSION_DENIED"
    case bluetoothOff = "BLUETOOTH_OFF"

    /// 是否为本轮读取的终态（CONNECTING 只允许是中间态）。
    public var isTerminal: Bool {
        return self != .connecting
    }
}
