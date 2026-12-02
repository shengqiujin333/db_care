import Foundation

/// 扫描候选。iOS 用系统外设标识连接，不使用 MAC 地址（iOS 不提供 MAC）。
public struct GatewayCandidate: Equatable, Identifiable {
    /// `CBPeripheral.identifier.uuidString`（大写 UUID 字符串）。
    public let identifier: String
    public let name: String?
    public let rssi: Int
    /// 广播里是否包含 FFE0 服务。
    public let advertisesService: Bool

    public init(identifier: String, name: String?, rssi: Int, advertisesService: Bool) {
        self.identifier = identifier
        self.name = name
        self.rssi = rssi
        self.advertisesService = advertisesService
    }

    public var id: String {
        return identifier
    }

    /// 界面上展示的“标识后 4 位”。
    public var identifierSuffix: String {
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 4 else { return trimmed }
        return String(trimmed.suffix(4))
    }

    public var displayName: String {
        if let name = name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        return "网关 " + identifierSuffix
    }
}

/// 候选去重与排序（对等 Android `GatewayIdentity.rank`，但身份是系统外设标识而不是 MAC）：
/// FFE0 优先 → RSSI 降序 → 标识升序；同一标识保留“含 FFE0 优先、其次信号更强”的一条。
public enum GatewayCandidateRanking {
    public static func rank(_ candidates: [GatewayCandidate]) -> [GatewayCandidate] {
        var byIdentifier: [String: GatewayCandidate] = [:]
        var order: [String] = []
        for candidate in candidates {
            let key = candidate.identifier.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard !key.isEmpty else { continue }
            let normalized = GatewayCandidate(
                identifier: key,
                name: candidate.name,
                rssi: candidate.rssi,
                advertisesService: candidate.advertisesService
            )
            guard let existing = byIdentifier[key] else {
                byIdentifier[key] = normalized
                order.append(key)
                continue
            }
            if normalized.advertisesService != existing.advertisesService {
                byIdentifier[key] = normalized.advertisesService ? normalized : existing
            } else if normalized.rssi > existing.rssi {
                byIdentifier[key] = normalized
            }
        }
        return byIdentifier.values.sorted { lhs, rhs in
            if lhs.advertisesService != rhs.advertisesService {
                return lhs.advertisesService && !rhs.advertisesService
            }
            if lhs.rssi != rhs.rssi {
                return lhs.rssi > rhs.rssi
            }
            return lhs.identifier < rhs.identifier
        }
    }
}

/// 扫描阶段（可区分蓝牙关闭/权限拒绝/扫描失败/正常结束）。
public enum GatewayScanPhase: String, Equatable {
    case idle
    case scanningFiltered
    case scanningUnfiltered
    case finished
    case permissionDenied
    case bluetoothOff
    case scanFailed
}

public struct GatewayScanStatus: Equatable {
    public let phase: GatewayScanPhase
    public let message: String

    public init(phase: GatewayScanPhase, message: String) {
        self.phase = phase
        self.message = message
    }

    public var isScanning: Bool {
        return phase == .scanningFiltered || phase == .scanningUnfiltered
    }

    public static let idle = GatewayScanStatus(phase: .idle, message: "尚未开始扫描")

    public static func scanning(filteredByService: Bool) -> GatewayScanStatus {
        return GatewayScanStatus(
            phase: filteredByService ? .scanningFiltered : .scanningUnfiltered,
            message: filteredByService
                ? "正在搜索附近网关（按 FFE0 过滤，最多 10 秒）…"
                : "正在扩大搜索（不过滤，最多 10 秒）…"
        )
    }

    public static let finished = GatewayScanStatus(phase: .finished, message: "扫描结束（未自动连接）")
    public static let permissionDenied = GatewayScanStatus(
        phase: .permissionDenied,
        message: "缺少蓝牙权限：请在系统设置中允许蓝牙后重试"
    )
    public static let bluetoothOff = GatewayScanStatus(
        phase: .bluetoothOff,
        message: "蓝牙未开启：请打开系统蓝牙后重试"
    )
    public static let scanFailed = GatewayScanStatus(
        phase: .scanFailed,
        message: "扫描失败：请稍后重试"
    )
}

/// 有界扫描参数与超时原因（10 秒上限，可切换到不过滤）。
public enum GatewayDiscoveryPolicy {
    public static let scanTimeoutSeconds: Double = 10
    public static let connectionTimeoutSeconds: Double = 12
    public static let readTimeoutSeconds: Double = 8
    public static let writeTimeoutSeconds: Double = 5
}
