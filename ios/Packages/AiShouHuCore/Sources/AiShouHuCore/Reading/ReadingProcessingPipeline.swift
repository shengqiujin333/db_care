import Foundation

/// 读数来源（BLE/MQTT/读取级夹具共用同一管线）。
public enum ReadingSourceKind: String, Equatable {
    case ble
    case mqtt
    case fixture
}

/// 读数管线所需的外部能力（由 App 适配 SQLite / 参数簿 / 上传 / 报警副作用）。
public protocol AlarmPipelineEnvironment: AnyObject {
    func alarmParameters(deviceId: String) -> AlarmParameters
    func baselineSamples(deviceId: String, from: Int64, to: Int64) -> [AlarmSample]
    func setCardAlarm(deviceId: String, evaluation: AlarmEvaluation)
    func storeAlarmEvent(deviceId: String, evaluation: AlarmEvaluation, timeSeconds: Int64)
    func storeReading(deviceId: String, timeSeconds: Int64, temperature: Double, humidity: Double, guardActive: Bool)
    func enqueueUpload(deviceId: String, timeSeconds: Int64, temperature: Double, humidity: Double)
    func setCardReading(deviceId: String, timeSeconds: Int64, temperature: Double, humidity: Double)
    func episodeState(deviceId: String, nowMilliseconds: Int64) -> AlarmEpisodeTracker.State?
    func saveEpisodeState(deviceId: String, state: AlarmEpisodeTracker.State)
    /// 产生报警副作用（音频/震动/通知）。返回 true 表示至少一项成功启动/投递。
    func fireAlarm(deviceId: String, evaluation: AlarmEvaluation, emergency: Bool) -> Bool
    var guardActive: Bool { get }
    func nowMilliseconds() -> Int64
    func log(_ message: String)
}

/// 读数处理管线（顺序为行为兼容面，不得调换）：
/// 1) 读取该设备参数；2) 取历史基准（不含本次）；3) 判定；4) 更新 UI 报警；
/// 5) 写 `alarm_events`（WARNING/ALARM）；6) 按守护门控写 `temperature`；
/// 7) 入上传待发箱；8) 更新卡片读数；9) 普通 episode 去重后产生副作用（紧急每次提醒）。
///
/// 并发/重入：整条管线在递归锁内串行，BLE/MQTT/夹具回调不会对同一 episode 双触发。
/// 任一步失败不跳过其他必需步骤（各步骤由环境实现自行容错）。
public final class ReadingProcessingPipeline {
    private let environment: AlarmPipelineEnvironment
    private let lock = NSRecursiveLock()

    public init(environment: AlarmPipelineEnvironment) {
        self.environment = environment
    }

    @discardableResult
    public func process(
        deviceId rawDeviceId: String,
        temperature: Double,
        humidity: Double,
        timeSeconds: Int64,
        source: ReadingSourceKind
    ) -> AlarmEvaluation? {
        lock.lock()
        defer { lock.unlock() }

        guard let deviceId = GatewayIdentity.normalizeSensorId(rawDeviceId) else {
            environment.log("reading dropped: invalid sensor id source=\(source.rawValue)")
            return nil
        }
        guard temperature.isFinite, humidity.isFinite else {
            environment.log("reading dropped: non-finite value source=\(source.rawValue)")
            return nil
        }

        let parameters = environment.alarmParameters(deviceId: deviceId)
        let widestWindow = Int64(AlarmEvaluator.dropWindowMinutes.max() ?? 15)
        let baselineFrom = timeSeconds - widestWindow * 60 - AlarmEvaluator.baselineSlackSeconds
        let history = environment.baselineSamples(deviceId: deviceId, from: baselineFrom, to: timeSeconds)

        let evaluation = AlarmEvaluator.evaluate(
            now: timeSeconds,
            temperature: temperature,
            humidity: humidity,
            parameters: parameters,
            history: history
        )

        environment.setCardAlarm(deviceId: deviceId, evaluation: evaluation)

        if evaluation.outcome.writesAlarmEvent, evaluation.outcome.eventType != nil {
            environment.storeAlarmEvent(deviceId: deviceId, evaluation: evaluation, timeSeconds: timeSeconds)
        }

        let guardActive = environment.guardActive
        environment.storeReading(
            deviceId: deviceId,
            timeSeconds: timeSeconds,
            temperature: temperature,
            humidity: humidity,
            guardActive: guardActive
        )
        if guardActive {
            environment.enqueueUpload(
                deviceId: deviceId,
                timeSeconds: timeSeconds,
                temperature: temperature,
                humidity: humidity
            )
        }
        environment.setCardReading(
            deviceId: deviceId,
            timeSeconds: timeSeconds,
            temperature: temperature,
            humidity: humidity
        )

        if evaluation.isEmergency {
            // 紧急：每次都提醒；不进入普通 episode，不更新 lastSideEffectAt。
            let fired = environment.fireAlarm(deviceId: deviceId, evaluation: evaluation, emergency: true)
            environment.log("emergency alarm fired=\(fired)")
            return evaluation
        }

        let nowMilliseconds = environment.nowMilliseconds()
        let decision = AlarmEpisodeTracker.onEvaluation(
            state: environment.episodeState(deviceId: deviceId, nowMilliseconds: nowMilliseconds),
            outcome: evaluation.outcome,
            temperatureX10: AlarmEpisodeTracker.quantizeX10(temperature),
            humidityX10: AlarmEpisodeTracker.quantizeX10(humidity),
            nowMilliseconds: nowMilliseconds,
            guardOn: guardActive
        )
        var persisted = decision.nextState

        if decision.fireSideEffect {
            if !parameters.vibrationEnabled && !parameters.ringEnabled {
                // 开关全 0：不产生副作用、不消耗 episode（下次同 key 仍可触发）。
                environment.log("ordinary alarm switches off; episode not consumed")
            } else {
                let fired = environment.fireAlarm(deviceId: deviceId, evaluation: evaluation, emergency: false)
                if fired {
                    persisted = AlarmEpisodeTracker.onSideEffectFired(
                        persisted,
                        nowMilliseconds: environment.nowMilliseconds()
                    )
                } else {
                    environment.log("all alarm side effects failed; episode not consumed")
                }
            }
        }

        environment.saveEpisodeState(deviceId: deviceId, state: persisted)
        environment.log(
            "alarm_episode dev=\(deviceId) reason=\(decision.reason.rawValue) " +
                "key=\(persisted.episodeKey ?? "-") fire=\(decision.fireSideEffect) " +
                "alarmed=\(persisted.episodeAlarmed)"
        )
        return evaluation
    }
}
