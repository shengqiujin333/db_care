import Foundation

/// 平台服务器常量（与 Android `cloud/CloudConfig.kt` 同值，唯一来源）。
///
/// 迁移事实来源 `服务器迁移记录.md`：EMQX `8883`（App 用 TLS）、HTTP 服务 `5000`（明文）。
/// 信任锚为随包 `jd-ca.crt`（从 Android assets 原样复制）；不修改证书、不降级 TLS。
public enum CloudConfig {
    public static let serverHost = "8.140.23.253"
    public static let mqttPort: UInt16 = 8883
    public static let httpPort = 5000
    public static let mqttBrokerURI = "ssl://8.140.23.253:8883"
    public static let httpBaseURL = "http://8.140.23.253:5000"
    public static let uploadPath = "/upload_data"

    public static let caResourceName = "jd-ca"
    public static let caResourceExtension = "crt"

    /// 与 Android `MqttConnectOptions.keepAliveInterval` 一致。
    public static let keepAliveSeconds: UInt16 = 20

    /// 上传单批上限（与 `UploadPolicy.maxBatchRows` 同值，避免两处定义）。
    public static let uploadBatchLimit = UploadPolicy.maxBatchRows

    public static let uploadContentType = "application/json"
    public static let requestTimeoutSeconds: TimeInterval = 30
    public static let resourceTimeoutSeconds: TimeInterval = 60
}

/// MQTT 分支与主题（与 Android `shouldPublishBle()` / `processMacAddr` 一致）。
public enum MqttRole: String, Equatable {
    /// 未配置平台编码：不发起连接（iOS 明确差异，见 IA-002 mqtt.no_assumptions）。
    case unconfigured
    /// 平台编码非空且不以 1010 开头：作为 BLE 批次发布者，不订阅。
    case publishBle
    /// 平台编码以 1010 开头：只订阅入站批次（不启动 BLE 轮询），发布状态/校准。
    case subscribe
}

public struct MqttTopics: Equatable {
    public let receivePrimary: String
    public let receiveHumidityLegacy: String
    public let receiveStatusLegacy: String
    public let publishBatch: String
    public let publishStatus: String
}

public enum MqttRouting {
    /// 平台编码来自 `mac_addr`（12 位，Android 只校验长度）。
    public static func normalizedPlatformCode(_ raw: String) -> String {
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func role(forPlatformCode raw: String) -> MqttRole {
        let code = normalizedPlatformCode(raw)
        if code.isEmpty {
            return .unconfigured
        }
        return code.hasPrefix("1010") ? .subscribe : .publishBle
    }

    /// `1010` 前缀的网关不启动 BLE 轮询（与 Android `shouldPublishBle()` 分支一致）。
    public static func blePollingEnabled(forPlatformCode raw: String) -> Bool {
        return role(forPlatformCode: raw) != .subscribe
    }

    public static func topics(forPlatformCode raw: String) -> MqttTopics? {
        let code = normalizedPlatformCode(raw)
        guard !code.isEmpty else { return nil }
        return MqttTopics(
            receivePrimary: "/\(code)/a/r0",
            receiveHumidityLegacy: "/\(code)/a/r1",
            receiveStatusLegacy: "/\(code)/a/s0",
            publishBatch: "/\(code)/a/r0",
            publishStatus: "/\(code)/a/s0"
        )
    }

    /// 每次启动生成新的随机 clientId（IA-002 mqtt.client_id）。
    public static func clientId(randomHex: String) -> String {
        let cleaned = randomHex.lowercased().filter { character in
            return ("0"..."9").contains(character) || ("a"..."f").contains(character)
        }
        let suffix = cleaned.isEmpty ? "000000000000" : String(cleaned.prefix(12))
        return "ios_" + suffix
    }

    public static func makeClientId() -> String {
        let hex = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        return clientId(randomHex: hex)
    }

    /// 用户名 = 平台编码；密码 = 平台编码 + 既有固定后缀（后缀来源为当前 Android 源码，
    /// 不在文档/日志/证据中回显）。未配置平台编码时返回 nil，不发起连接。
    public static func credentials(forPlatformCode raw: String) -> (username: String, password: String)? {
        let code = normalizedPlatformCode(raw)
        guard !code.isEmpty else { return nil }
        return (username: code, password: code + mqttPasswordSuffix)
    }

    /// Android MqtttService.publish_start_data 的初值（进程内尚未发生守护动作时）。
    public static let initialGuardAction = "0"

    /// 守护动作字段：启动 1.0、停止/到期 0.0（与 Android guardaction 一致）。
    public static func guardAction(running: Bool) -> String {
        return running ? "1.0" : "0.0"
    }

    /// 状态/校准主题载荷：镜像 Android 既有可观察行为，不新增控制主题。
    /// `<guardaction>,<epoch_seconds>,3.1,3.1,3.1,3.1,3.1,3.1,1,1`
    public static func statusPayload(guardAction: String, epochSeconds: Int64) -> String {
        return "\(guardAction),\(epochSeconds),3.1,3.1,3.1,3.1,3.1,3.1,1,1"
    }

    /// 与 Android `MqtttService` 中的固定后缀相同；不要写入日志/证据/文档。
    private static let mqttPasswordSuffix = "&^!A:z?"
}

/// MQTT 连接状态（可区分未配置/连接中/已联网/断网/认证失败/TLS 失败）。
public enum MqttConnectionState: String, CaseIterable, Equatable {
    case unconfigured
    case connecting
    case connected
    case disconnected
    case authFailed
    case tlsFailed
}

public struct MqttStatusSnapshot: Equatable {
    public var state: MqttConnectionState
    /// 不含凭据/口令的简短说明（TLS 阶段、CONNACK 结果、错误域名）。
    public var detail: String
    public var lastErrorStage: String?
    public var connAck: String?
    public var lastConnectedAt: Int64?

    public init(
        state: MqttConnectionState,
        detail: String,
        lastErrorStage: String? = nil,
        connAck: String? = nil,
        lastConnectedAt: Int64? = nil
    ) {
        self.state = state
        self.detail = detail
        self.lastErrorStage = lastErrorStage
        self.connAck = connAck
        self.lastConnectedAt = lastConnectedAt
    }

    public static let unconfigured = MqttStatusSnapshot(
        state: .unconfigured,
        detail: "未配置网关编码，未发起连接"
    )

    public var displayTitle: String {
        switch state {
        case .unconfigured:
            return "未配置"
        case .connecting:
            return "连接中"
        case .connected:
            return "已联网"
        case .disconnected:
            return "断网"
        case .authFailed:
            return "认证失败"
        case .tlsFailed:
            return "TLS 失败"
        }
    }
}
