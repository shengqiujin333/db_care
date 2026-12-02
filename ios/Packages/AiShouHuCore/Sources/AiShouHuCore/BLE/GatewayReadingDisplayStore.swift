import Foundation

/// 本地展示用的一条读数（BLE 解码后、未经报警/入库管线）。
/// 时间语义：BLE 为手机**接收**时刻（Unix 秒），不是传感器时钟。
public struct GatewayReadingDisplay: Equatable, Identifiable {
    public let sensorId: String
    public let temperatureX10: Int
    public let humidityX10: Int
    public let receivedAtUnixSeconds: Int64

    public init(sensorId: String, temperatureX10: Int, humidityX10: Int, receivedAtUnixSeconds: Int64) {
        self.sensorId = sensorId
        self.temperatureX10 = temperatureX10
        self.humidityX10 = humidityX10
        self.receivedAtUnixSeconds = receivedAtUnixSeconds
    }

    public var id: String {
        return sensorId
    }

    public var temperatureCelsius: Double {
        return Double(temperatureX10) / 10.0
    }

    public var humidityPercent: Double {
        return Double(humidityX10) / 10.0
    }

    /// 界面文本：温度固定一位小数（负温保留符号）。
    public var temperatureText: String {
        return String(format: "%.1f", temperatureCelsius)
    }

    /// 界面文本：湿度取整（与 Android 卡片一致）。
    public var humidityText: String {
        return String(format: "%.0f", humidityPercent)
    }
}

/// 读数展示缓存（内存，纯逻辑）。
///
/// 边界：本类型只服务“本地展示”，不写 SQLite、不参与报警/上传。
/// 占位块已由 `GatewayReadEvaluator` 跳过；合法未知 ID 也保留（不做归因、不改名）。
/// 同设备后到的读数覆盖先到的；不同接收时刻的同值读数仍是两次观测（不按值去重）。
public struct GatewayReadingDisplayStore {
    private var rows: [String: GatewayReadingDisplay]

    public init() {
        self.rows = [:]
    }

    public var count: Int {
        return rows.count
    }

    public mutating func ingest(snapshot: GatewayDecodedSnapshot, receivedAtUnixSeconds: Int64) {
        for reading in snapshot.readings {
            rows[reading.sensorId] = GatewayReadingDisplay(
                sensorId: reading.sensorId,
                temperatureX10: reading.temperatureX10,
                humidityX10: reading.humidityX10,
                receivedAtUnixSeconds: receivedAtUnixSeconds
            )
        }
    }

    /// 单条更新（BLE/MQTT 共用的读数管线逐条调用）。
    public mutating func upsert(
        sensorId: String,
        temperatureX10: Int,
        humidityX10: Int,
        receivedAtUnixSeconds: Int64
    ) {
        rows[sensorId] = GatewayReadingDisplay(
            sensorId: sensorId,
            temperatureX10: temperatureX10,
            humidityX10: humidityX10,
            receivedAtUnixSeconds: receivedAtUnixSeconds
        )
    }

    public func reading(for sensorId: String) -> GatewayReadingDisplay? {
        return rows[sensorId]
    }

    /// 按给定绑定顺序返回（用于卡片墙）。
    public func readings(for sensorIds: [String]) -> [GatewayReadingDisplay] {
        return sensorIds.compactMap { rows[$0] }
    }

    /// 不在绑定列表中的合法读数（陌生 ID）：本地展示但不参与整批转发。
    public func unknownReadings(boundSensorIds: [String]) -> [GatewayReadingDisplay] {
        let bound = Set(boundSensorIds)
        return rows.values
            .filter { !bound.contains($0.sensorId) }
            .sorted { $0.sensorId < $1.sensorId }
    }

    public func allReadings() -> [String: GatewayReadingDisplay] {
        return rows
    }

    public mutating func discard(sensorId: String) {
        rows.removeValue(forKey: sensorId)
    }

    public mutating func removeAll() {
        rows.removeAll()
    }
}
