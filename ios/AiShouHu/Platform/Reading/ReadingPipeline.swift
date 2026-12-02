import AiShouHuCore
import Combine
import Foundation

/// 读数来源（同一管线处理 BLE 与 MQTT）。
enum ReadingSource: String {
    case ble
    case mqtt
}

/// 已归因的单条读数（报警/入库/上传共用）。
struct LocalReading: Equatable {
    let sensorId: String
    let timeSeconds: Int64
    let temperature: Double
    let humidity: Double
    let source: ReadingSource
}

/// 读数管线（本增量的共享入口）：
/// 1) 报警钩子（后续增量接入；必须在写库前查询历史基准）；
/// 2) 按守护门控写 `temperature`；
/// 3) 上传入队（门控在 `UploadCoordinator` 内：守护中 + registerphone 非空）；
/// 4) 更新卡片展示。
///
/// 任一步失败不影响其他步骤；不产生读数、不补零。
final class ReadingPipeline: ObservableObject {
    struct Dependencies {
        var guardActive: () -> Bool
        var storeReading: (String, Int64, Double, Double, Bool) -> StoreWriteOutcome
        var enqueueUpload: (String, Int64, Double, Double) -> Bool
        /// 报警判定/事件/副作用的接入点（`alarm-silence/v1` 实现；本增量留空）。
        var onReadingForAlarm: ((LocalReading) -> Void)?
    }

    @Published private(set) var readingsByDevice: [String: GatewayReadingDisplay] = [:]

    /// BLE 快照处理完后回调（用于 MQTT 整批转发；MQTT 入站不会再触发）。
    var onBLEReadings: ((GatewayDecodedSnapshot, Date) -> Void)?

    private var dependencies: Dependencies
    private var display = GatewayReadingDisplayStore()

    init(dependencies: Dependencies) {
        self.dependencies = dependencies
    }

    func ingest(snapshot: GatewayDecodedSnapshot, receivedAt: Date) {
        let time = Int64(receivedAt.timeIntervalSince1970)
        for reading in snapshot.readings {
            ingest(
                sensorId: reading.sensorId,
                timeSeconds: time,
                temperatureX10: reading.temperatureX10,
                humidityX10: reading.humidityX10,
                source: .ble
            )
        }
        onBLEReadings?(snapshot, receivedAt)
    }

    func ingest(batch: ReadingAttribution.Batch) {
        for reading in batch.readings {
            let temperatureX10 = Int((reading.temperature * 10).rounded())
            let humidityX10 = Int((reading.humidity * 10).rounded())
            ingest(
                sensorId: reading.devId,
                timeSeconds: batch.timeSeconds,
                temperatureX10: temperatureX10,
                humidityX10: humidityX10,
                source: .mqtt
            )
        }
    }

    /// 单条读数（BLE 与 MQTT 共用；时间语义由调用方提供）。
    func ingest(
        sensorId rawSensorId: String,
        timeSeconds: Int64,
        temperatureX10: Int,
        humidityX10: Int,
        source: ReadingSource
    ) {
        guard let sensorId = GatewayIdentity.normalizeSensorId(rawSensorId) else {
            AppLog.upload.warning("reading dropped: invalid sensor id")
            return
        }
        let temperature = Double(temperatureX10) / 10.0
        let humidity = Double(humidityX10) / 10.0

        dependencies.onReadingForAlarm?(
            LocalReading(
                sensorId: sensorId,
                timeSeconds: timeSeconds,
                temperature: temperature,
                humidity: humidity,
                source: source
            )
        )

        let guardActive = dependencies.guardActive()
        switch dependencies.storeReading(sensorId, timeSeconds, temperature, humidity, guardActive) {
        case .stored:
            break
        case .guardInactive:
            break
        case .failed(let message):
            AppLog.storage.warning("reading store failed: \(message)")
        }

        _ = dependencies.enqueueUpload(sensorId, timeSeconds, temperature, humidity)

        display.upsert(
            sensorId: sensorId,
            temperatureX10: temperatureX10,
            humidityX10: humidityX10,
            receivedAtUnixSeconds: timeSeconds
        )
        readingsByDevice = display.allReadings()
    }

    func discard(deviceId: String) {
        display.discard(sensorId: deviceId)
        readingsByDevice = display.allReadings()
    }

    func readings(for sensorIds: [String]) -> [GatewayReadingDisplay] {
        return display.readings(for: sensorIds)
    }

    func unknownReadings(boundSensorIds: [String]) -> [GatewayReadingDisplay] {
        return display.unknownReadings(boundSensorIds: boundSensorIds)
    }
}
