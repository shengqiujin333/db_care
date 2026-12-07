import Foundation

/// 一台设备的报警参数（每设备 → 全局 → 代码默认的值由调用方解析）。
public struct AlarmParameters: Equatable {
    public let temperatureDrop: Double
    public let humidityDrop: Double
    public let temperatureMax: Double
    public let temperatureMin: Double
    public let humidityMax: Double
    public let humidityMin: Double
    public let dropEnabled: Bool
    public let thresholdEnabled: Bool
    /// 普通报警的副作用开关（仅 DROP/THRESHOLD 生效；紧急报警不受其限制）。
    public let vibrationEnabled: Bool
    public let ringEnabled: Bool

    public init(
        temperatureDrop: Double,
        humidityDrop: Double,
        temperatureMax: Double,
        temperatureMin: Double,
        humidityMax: Double,
        humidityMin: Double,
        dropEnabled: Bool,
        thresholdEnabled: Bool,
        vibrationEnabled: Bool,
        ringEnabled: Bool
    ) {
        self.temperatureDrop = temperatureDrop
        self.humidityDrop = humidityDrop
        self.temperatureMax = temperatureMax
        self.temperatureMin = temperatureMin
        self.humidityMax = humidityMax
        self.humidityMin = humidityMin
        self.dropEnabled = dropEnabled
        self.thresholdEnabled = thresholdEnabled
        self.vibrationEnabled = vibrationEnabled
        self.ringEnabled = ringEnabled
    }
}

/// 下降判定的历史候选样本（Unix 秒 + 物理量）。
public struct AlarmSample: Equatable {
    public let timeSeconds: Int64
    public let temperature: Double
    public let humidity: Double

    public init(timeSeconds: Int64, temperature: Double, humidity: Double) {
        self.timeSeconds = timeSeconds
        self.temperature = temperature
        self.humidity = humidity
    }
}

/// 一次判定结果（不携带任何温湿度数值，避免被当作读数）。
public struct AlarmEvaluation: Equatable {
    public let outcome: AlarmOutcome
    public let message: String
    public let severity: AlarmSeverity
    /// 命中的下降窗口（分钟）；未命中下降为 nil。
    public let matchedWindowMinutes: Int?

    public init(
        outcome: AlarmOutcome,
        message: String,
        severity: AlarmSeverity,
        matchedWindowMinutes: Int? = nil
    ) {
        self.outcome = outcome
        self.message = message
        self.severity = severity
        self.matchedWindowMinutes = matchedWindowMinutes
    }

    /// 紧急报警不受 episode/开关/守护限制，每次判定都提醒。
    public var isEmergency: Bool {
        return outcome == .emergency
    }
}

/// 报警判定（移植 Android `telemetry/AlarmEvaluator.kt`）。
///
/// 规则：
/// - 紧急：`temperature > 65.0`（65.0 不触发），与开关无关，优先级最高；
/// - 阈值超限：`temp > max || temp < min || humi > max || humi < min`（严格比较，等于不触发）；
/// - 下降：对 5/10/15 分钟窗口各取 `[now-W-30min, now-W]` 内最新样本为基准；
///   `基准温度 - 当前温度 > tempDrop` 且 `基准湿度 - 当前湿度 > humiDrop`（严格、AND），任一窗口命中即 DROP；
/// - 两个开关都关 → `未设置报警`；只开一个只判该项；同时成立时阈值文案覆盖下降文案。
public enum AlarmEvaluator {
    public static let emergencyTemperatureCelsius = AlarmRules.emergencyTemperatureCelsius
    public static let dropWindowMinutes = AlarmRules.dropWindowMinutes
    public static let baselineSlackSeconds = Int64(AlarmRules.baselineSlackMinutes) * 60

    public static func evaluate(
        now: Int64,
        temperature: Double,
        humidity: Double,
        parameters: AlarmParameters,
        history: [AlarmSample],
        lookbackSlackSeconds: Int64 = baselineSlackSeconds
    ) -> AlarmEvaluation {
        // 紧急优先且与开关无关。
        if temperature.isFinite, temperature > emergencyTemperatureCelsius {
            return AlarmEvaluation(
                outcome: .emergency,
                message: AlarmOutcome.emergency.message,
                severity: .alarm
            )
        }

        if !parameters.dropEnabled && !parameters.thresholdEnabled {
            return AlarmEvaluation(
                outcome: .notConfigured,
                message: AlarmOutcome.notConfigured.message,
                severity: .normal
            )
        }

        let dropWindow = parameters.dropEnabled
            ? matchDropWindow(
                now: now,
                temperature: temperature,
                humidity: humidity,
                parameters: parameters,
                history: history,
                lookbackSlackSeconds: lookbackSlackSeconds
            )
            : nil

        let thresholdHit = parameters.thresholdEnabled
            && isThresholdExceeded(temperature: temperature, humidity: humidity, parameters: parameters)

        // 与 Android 一致：先下降、后超限；同时成立时超限文案覆盖下降文案。
        if thresholdHit {
            return AlarmEvaluation(
                outcome: .threshold,
                message: AlarmOutcome.threshold.message,
                severity: .warning
            )
        }
        if let dropWindow = dropWindow {
            return AlarmEvaluation(
                outcome: .drop,
                message: AlarmOutcome.drop.message,
                severity: .warning,
                matchedWindowMinutes: dropWindow
            )
        }
        return AlarmEvaluation(
            outcome: .none,
            message: AlarmOutcome.none.message,
            severity: .normal
        )
    }

    /// 返回命中的窗口（分钟）；无命中返回 nil。
    public static func matchDropWindow(
        now: Int64,
        temperature: Double,
        humidity: Double,
        parameters: AlarmParameters,
        history: [AlarmSample],
        lookbackSlackSeconds: Int64 = baselineSlackSeconds
    ) -> Int? {
        guard temperature.isFinite, humidity.isFinite else { return nil }
        for windowMinutes in dropWindowMinutes {
            let windowSeconds = Int64(windowMinutes) * 60
            let upperBound = now - windowSeconds
            let lowerBound = upperBound - lookbackSlackSeconds
            let baseline = history
                .filter { $0.temperature.isFinite && $0.humidity.isFinite }
                .filter { $0.timeSeconds >= lowerBound && $0.timeSeconds <= upperBound }
                .max { $0.timeSeconds < $1.timeSeconds }
            guard let baseline = baseline else { continue }
            let temperatureDropHit = baseline.temperature - temperature > parameters.temperatureDrop
            let humidityDropHit = baseline.humidity - humidity > parameters.humidityDrop
            if temperatureDropHit && humidityDropHit {
                return windowMinutes
            }
        }
        return nil
    }

    public static func isThresholdExceeded(
        temperature: Double,
        humidity: Double,
        parameters: AlarmParameters
    ) -> Bool {
        return temperature > parameters.temperatureMax
            || temperature < parameters.temperatureMin
            || humidity > parameters.humidityMax
            || humidity < parameters.humidityMin
    }
}
