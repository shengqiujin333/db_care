import Foundation

/// MQTT 入站批量载荷的严格归因（移植 Android `telemetry/ReadingAttribution.kt`）。
///
/// 载荷 `<epoch_seconds>:<temp1,temp2,...>:<humi1,humi2,...>` 不含 device ID，
/// 只能按本地绑定顺序（`DeviceBook.all()`，与写网关 0xA1 的顺序同源）逐项归因。
/// 数量不一致、序列为空、数值非法或时间非法时**拒绝整批**，不产生任何读数。
public enum ReadingAttribution {
    public struct Reading: Equatable {
        public let devId: String
        public let temperature: Double
        public let humidity: Double

        public init(devId: String, temperature: Double, humidity: Double) {
            self.devId = devId
            self.temperature = temperature
            self.humidity = humidity
        }
    }

    public struct Batch: Equatable {
        public let timeSeconds: Int64
        public let readings: [Reading]

        public init(timeSeconds: Int64, readings: [Reading]) {
            self.timeSeconds = timeSeconds
            self.readings = readings
        }
    }

    public enum RejectionReason: String, Equatable {
        case invalidTime = "INVALID_TIME"
        case emptySeries = "EMPTY_SERIES"
        case invalidNumber = "INVALID_NUMBER"
        case countMismatch = "COUNT_MISMATCH"
        case noBoundDevice = "NO_BOUND_DEVICE"
    }

    public enum Result: Equatable {
        case success(Batch)
        case rejected(reason: RejectionReason, detail: String)

        public var batch: Batch? {
            if case .success(let batch) = self { return batch }
            return nil
        }

        public var rejection: (reason: RejectionReason, detail: String)? {
            if case .rejected(let reason, let detail) = self { return (reason, detail) }
            return nil
        }
    }

    /// 至少三段，只使用前三段（与 Android 允许尾段的兼容行为一致）。
    private static let requiredParts = 3

    public static func attribute(payload: String, boundSensorIds: [String]) -> Result {
        let parts = payload.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= requiredParts else {
            return .rejected(reason: .invalidTime, detail: "parts=\(parts.count) < \(requiredParts)")
        }

        let timeText = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
        guard let timeSeconds = Int64(timeText), timeSeconds > 0 else {
            return .rejected(reason: .invalidTime, detail: "time='\(parts[0])'")
        }

        guard let temperatures = parseSeries(parts[1]) else {
            return .rejected(reason: .invalidNumber, detail: "temperature series='\(parts[1])'")
        }
        guard let humidities = parseSeries(parts[2]) else {
            return .rejected(reason: .invalidNumber, detail: "humidity series='\(parts[2])'")
        }

        guard !temperatures.isEmpty, !humidities.isEmpty else {
            return .rejected(
                reason: .emptySeries,
                detail: "temps=\(temperatures.count), humis=\(humidities.count)"
            )
        }
        guard !boundSensorIds.isEmpty else {
            return .rejected(reason: .noBoundDevice, detail: "bound=0")
        }
        guard boundSensorIds.count == temperatures.count, temperatures.count == humidities.count else {
            return .rejected(
                reason: .countMismatch,
                detail: "bound=\(boundSensorIds.count), temps=\(temperatures.count), humis=\(humidities.count)"
            )
        }

        var readings: [Reading] = []
        readings.reserveCapacity(boundSensorIds.count)
        for index in boundSensorIds.indices {
            readings.append(
                Reading(
                    devId: boundSensorIds[index],
                    temperature: temperatures[index],
                    humidity: humidities[index]
                )
            )
        }
        return .success(Batch(timeSeconds: timeSeconds, readings: readings))
    }

    /// 空段返回空数组；任一项空白/非数值/非有限值返回 nil（整批拒绝）。
    private static func parseSeries(_ series: String) -> [Double]? {
        if series.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return []
        }
        var values: [Double] = []
        for token in series.split(separator: ",", omittingEmptySubsequences: false) {
            let text = token.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let value = Double(text), value.isFinite else { return nil }
            values.append(value)
        }
        return values
    }
}
