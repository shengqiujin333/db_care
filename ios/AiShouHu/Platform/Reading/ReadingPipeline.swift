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

/// 读数管线（App 适配层）：
/// 把 BLE/MQTT 读数交给 Core 的 `ReadingProcessingPipeline`，顺序固定为
/// 基准 → 判定 → 卡片报警 → `alarm_events` → 守护门控入库 → 上传入队 → 卡片读数 → 普通副作用。
///
/// 本类实现 `AlarmPipelineEnvironment`，只做 SQLite/参数簿/报警控制器的转接；
/// 判定、episode 去重与顺序由 Core 单测覆盖。任一步失败不阻断其他步骤，不产生/不补零读数。
final class ReadingPipeline: ObservableObject, AlarmPipelineEnvironment {
    struct Dependencies {
        var guardActive: () -> Bool
        var storeReading: (String, Int64, Double, Double, Bool) -> StoreWriteOutcome
        var enqueueUpload: (String, Int64, Double, Double) -> Bool
        var alarmParameters: (String) -> AlarmParameters
        var baselineSamples: (String, Int64, Int64) -> [AlarmSample]
        var storeAlarmEvent: (String, AlarmEvaluation, Int64) -> Void
        var alarmEpisode: (String, Int64) -> AlarmEpisodeTracker.State?
        var saveAlarmEpisode: (String, AlarmEpisodeTracker.State) -> Void
        var fireAlarm: (String, AlarmEvaluation, AlarmParameters) -> Bool
        var setCardAlarm: (String, AlarmEvaluation) -> Void
        var nowMilliseconds: () -> Int64
        var log: (String) -> Void
    }

    @Published private(set) var readingsByDevice: [String: GatewayReadingDisplay] = [:]
    /// 每设备最近一次判定（用于卡片报警消息/严重级别；静音时清除，不删除 alarm_events）。
    @Published private(set) var alarmStates: [String: AlarmEvaluation] = [:]

    /// BLE 快照处理完后回调（用于 MQTT 整批转发；MQTT 入站不会再触发）。
    var onBLEReadings: ((GatewayDecodedSnapshot, Date) -> Void)?

    private var dependencies: Dependencies
    private var display = GatewayReadingDisplayStore()
    private lazy var processor = ReadingProcessingPipeline(environment: self)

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
        guard GatewayIdentity.normalizeSensorId(rawSensorId) != nil else {
            AppLog.upload.warning("reading dropped: invalid sensor id")
            return
        }
        let kind = ReadingSourceKind(rawValue: source.rawValue) ?? .ble
        _ = processor.process(
            deviceId: rawSensorId,
            temperature: Double(temperatureX10) / 10.0,
            humidity: Double(humidityX10) / 10.0,
            timeSeconds: timeSeconds,
            source: kind
        )
    }

    /// 启动时用 SQLite 的最新读数填充展示缓存；只展示已入库真实读数，不触发报警/上传。
    func hydrate(latest: [String: GatewayReadingDisplay]) {
        for (deviceId, reading) in latest {
            display.upsert(
                sensorId: deviceId,
                temperatureX10: reading.temperatureX10,
                humidityX10: reading.humidityX10,
                receivedAtUnixSeconds: reading.receivedAtUnixSeconds
            )
        }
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

    // MARK: - AlarmPipelineEnvironment

    func alarmParameters(deviceId: String) -> AlarmParameters {
        return dependencies.alarmParameters(deviceId)
    }

    func baselineSamples(deviceId: String, from: Int64, to: Int64) -> [AlarmSample] {
        return dependencies.baselineSamples(deviceId, from, to)
    }

    func setCardAlarm(deviceId: String, evaluation: AlarmEvaluation) {
        dependencies.setCardAlarm(deviceId, evaluation)
        if evaluation.severity == .normal {
            alarmStates.removeValue(forKey: deviceId)
        } else {
            alarmStates[deviceId] = evaluation
        }
    }

    /// 统一静音后清除全部卡片的报警消息/严重级别（不删除报警记录）。
    func clearCardAlarms() {
        guard !alarmStates.isEmpty else { return }
        alarmStates.removeAll()
    }

    func storeAlarmEvent(deviceId: String, evaluation: AlarmEvaluation, timeSeconds: Int64) {
        dependencies.storeAlarmEvent(deviceId, evaluation, timeSeconds)
    }

    func storeReading(
        deviceId: String,
        timeSeconds: Int64,
        temperature: Double,
        humidity: Double,
        guardActive: Bool
    ) {
        switch dependencies.storeReading(deviceId, timeSeconds, temperature, humidity, guardActive) {
        case .stored, .guardInactive:
            break
        case .failed(let message):
            AppLog.storage.warning("reading store failed: \(message)")
        }
    }

    func enqueueUpload(deviceId: String, timeSeconds: Int64, temperature: Double, humidity: Double) {
        _ = dependencies.enqueueUpload(deviceId, timeSeconds, temperature, humidity)
    }

    func setCardReading(deviceId: String, timeSeconds: Int64, temperature: Double, humidity: Double) {
        display.upsert(
            sensorId: deviceId,
            temperatureX10: Int((temperature * 10).rounded()),
            humidityX10: Int((humidity * 10).rounded()),
            receivedAtUnixSeconds: timeSeconds
        )
        readingsByDevice = display.allReadings()
    }

    func episodeState(deviceId: String, nowMilliseconds: Int64) -> AlarmEpisodeTracker.State? {
        return dependencies.alarmEpisode(deviceId, nowMilliseconds)
    }

    func saveEpisodeState(deviceId: String, state: AlarmEpisodeTracker.State) {
        dependencies.saveAlarmEpisode(deviceId, state)
    }

    func fireAlarm(deviceId: String, evaluation: AlarmEvaluation, emergency: Bool) -> Bool {
        let parameters = dependencies.alarmParameters(deviceId)
        return dependencies.fireAlarm(deviceId, evaluation, parameters)
    }

    var guardActive: Bool {
        return dependencies.guardActive()
    }

    func nowMilliseconds() -> Int64 {
        return dependencies.nowMilliseconds()
    }

    func log(_ message: String) {
        dependencies.log(message)
    }
}
