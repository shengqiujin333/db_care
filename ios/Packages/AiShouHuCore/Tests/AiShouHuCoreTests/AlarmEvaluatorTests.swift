import XCTest
@testable import AiShouHuCore

/// 报警判定边界（与 Android AlarmEvaluator 对等）。
final class AlarmEvaluatorTests: XCTestCase {
    private func params(
        tempDrop: Double = 2,
        humiDrop: Double = 1,
        tempMax: Double = 35,
        tempMin: Double = 29,
        humiMax: Double = 75,
        humiMin: Double = 40,
        drop: Bool = true,
        threshold: Bool = true
    ) -> AlarmParameters {
        return AlarmParameters(
            temperatureDrop: tempDrop,
            humidityDrop: humiDrop,
            temperatureMax: tempMax,
            temperatureMin: tempMin,
            humidityMax: humiMax,
            humidityMin: humiMin,
            dropEnabled: drop,
            thresholdEnabled: threshold,
            vibrationEnabled: true,
            ringEnabled: true
        )
    }

    func testEmergencyIsStrictlyGreaterThan65() {
        // 关闭阈值/下降以单独验证紧急边界（65.0 不紧急，65.1 紧急）
        let at65 = AlarmEvaluator.evaluate(
            now: 1000, temperature: 65.0, humidity: 50,
            parameters: params(drop: false, threshold: false), history: []
        )
        XCTAssertEqual(at65.outcome, .notConfigured)

        let over = AlarmEvaluator.evaluate(
            now: 1000, temperature: 65.1, humidity: 50,
            parameters: params(drop: false, threshold: false), history: []
        )
        XCTAssertEqual(over.outcome, .emergency)
        XCTAssertEqual(over.message, "紧急报警，温度超过65度，谨防火灾")
        XCTAssertEqual(over.severity, .alarm)
    }

    func testEmergencyIgnoresSwitches() {
        let result = AlarmEvaluator.evaluate(
            now: 1000,
            temperature: 66,
            humidity: 50,
            parameters: params(drop: false, threshold: false),
            history: []
        )
        XCTAssertEqual(result.outcome, .emergency)
        XCTAssertEqual(result.severity, .alarm)
    }

    func testThresholdIsStrictAtBoundaries() {
        XCTAssertEqual(
            AlarmEvaluator.evaluate(now: 1, temperature: 35.0, humidity: 50, parameters: params(), history: []).outcome,
            .none
        )
        XCTAssertEqual(
            AlarmEvaluator.evaluate(now: 1, temperature: 29.0, humidity: 50, parameters: params(), history: []).outcome,
            .none
        )
        XCTAssertEqual(
            AlarmEvaluator.evaluate(now: 1, temperature: 30, humidity: 75.0, parameters: params(), history: []).outcome,
            .none
        )
        XCTAssertEqual(
            AlarmEvaluator.evaluate(now: 1, temperature: 30, humidity: 40.0, parameters: params(), history: []).outcome,
            .none
        )
        XCTAssertEqual(
            AlarmEvaluator.evaluate(now: 1, temperature: 35.1, humidity: 50, parameters: params(), history: []).outcome,
            .threshold
        )
        XCTAssertEqual(
            AlarmEvaluator.evaluate(now: 1, temperature: 30, humidity: 39.9, parameters: params(), history: []).outcome,
            .threshold
        )
    }

    func testBothSwitchesOffMeansNotConfigured() {
        let result = AlarmEvaluator.evaluate(
            now: 1,
            temperature: 90,
            humidity: 99,
            parameters: params(drop: false, threshold: false),
            history: [AlarmSample(timeSeconds: 0, temperature: 10, humidity: 10)]
        )
        // 90 > 65 仍是紧急（紧急与开关无关）；用非紧急值验证未设置。
        XCTAssertEqual(result.outcome, .emergency)

        let normal = AlarmEvaluator.evaluate(
            now: 1,
            temperature: 30,
            humidity: 50,
            parameters: params(drop: false, threshold: false),
            history: []
        )
        XCTAssertEqual(normal.outcome, .notConfigured)
        XCTAssertEqual(normal.message, "未设置报警")
        XCTAssertEqual(normal.severity, .normal)
    }

    func testDropWindowEdgesAndSlack() {
        let now: Int64 = 10_000
        let baselineAtUpper = AlarmSample(timeSeconds: now - 5 * 60, temperature: 34.5, humidity: 60)
        let hit = AlarmEvaluator.evaluate(
            now: now,
            temperature: 30,
            humidity: 50,
            parameters: params(),
            history: [baselineAtUpper]
        )
        XCTAssertEqual(hit.outcome, .drop)
        XCTAssertEqual(hit.matchedWindowMinutes, 5)
        XCTAssertEqual(hit.message, "温度湿度下降报警")

        // 上界之后（太新）不算基准
        let tooNew = AlarmEvaluator.evaluate(
            now: now,
            temperature: 30,
            humidity: 50,
            parameters: params(),
            history: [AlarmSample(timeSeconds: now - 5 * 60 + 1, temperature: 34.5, humidity: 60)]
        )
        XCTAssertEqual(tooNew.outcome, .none)

        // 下界（now-W-30min）含端点
        let atLower = AlarmEvaluator.evaluate(
            now: now,
            temperature: 30,
            humidity: 50,
            parameters: params(),
            history: [AlarmSample(timeSeconds: now - 5 * 60 - 30 * 60, temperature: 34.5, humidity: 60)]
        )
        XCTAssertEqual(atLower.outcome, .drop)

        // 超出最宽（15 分钟）窗口下界也不算基准
        let tooOld = AlarmEvaluator.evaluate(
            now: now,
            temperature: 30,
            humidity: 50,
            parameters: params(),
            history: [AlarmSample(timeSeconds: now - 15 * 60 - 30 * 60 - 1, temperature: 34.5, humidity: 60)]
        )
        XCTAssertEqual(tooOld.outcome, .none)
    }

    func testDropUsesLatestSampleInWindow() {
        let now: Int64 = 20_000
        let history = [
            AlarmSample(timeSeconds: now - 12 * 60, temperature: 40, humidity: 70), // 10 分钟窗口最新
            AlarmSample(timeSeconds: now - 7 * 60, temperature: 31, humidity: 51),  // 5 分钟窗口（无下降）
            AlarmSample(timeSeconds: now - 40 * 60, temperature: 50, humidity: 90)
        ]
        let result = AlarmEvaluator.evaluate(
            now: now,
            temperature: 30,
            humidity: 50,
            parameters: params(tempDrop: 2, humiDrop: 1),
            history: history
        )
        // 5 分钟窗口取 7 分钟前样本：下降 1/1，未超过阈值 → 不报警；
        // 10 分钟窗口取 12 分钟前：下降 10/20 → 命中 10 分钟。
        XCTAssertEqual(result.matchedWindowMinutes, 10)
        XCTAssertEqual(result.outcome, .drop)
    }

    func testDropRequiresBothTemperatureAndHumidity() {
        let now: Int64 = 10_000
        let baseline = AlarmSample(timeSeconds: now - 10 * 60, temperature: 40, humidity: 60)
        let loose = params(tempMax: 100, humiMax: 100)

        let onlyTemp = AlarmEvaluator.evaluate(
            now: now,
            temperature: 30,
            humidity: 59.5,
            parameters: loose,
            history: [baseline]
        )
        XCTAssertEqual(onlyTemp.outcome, .none)

        let onlyHumi = AlarmEvaluator.evaluate(
            now: now,
            temperature: 39,
            humidity: 50,
            parameters: loose,
            history: [baseline]
        )
        XCTAssertEqual(onlyHumi.outcome, .none)

        let both = AlarmEvaluator.evaluate(
            now: now,
            temperature: 30,
            humidity: 50,
            parameters: loose,
            history: [baseline]
        )
        XCTAssertEqual(both.outcome, .drop)
    }

    func testDropNeedsStrictlyGreaterThanThreshold() {
        let now: Int64 = 10_000
        // 基准 - 当前 == tempDrop/humiDrop（恰好等于阈值）不触发
        let exact = AlarmEvaluator.evaluate(
            now: now,
            temperature: 32,
            humidity: 55,
            parameters: params(tempDrop: 2, humiDrop: 1),
            history: [AlarmSample(timeSeconds: now - 10 * 60, temperature: 34, humidity: 56)]
        )
        XCTAssertEqual(exact.outcome, .none)
    }

    func testThresholdOverridesDropMessage() {
        let now: Int64 = 10_000
        let result = AlarmEvaluator.evaluate(
            now: now,
            temperature: 36,
            humidity: 50,
            parameters: params(tempDrop: 2, humiDrop: 1),
            history: [AlarmSample(timeSeconds: now - 10 * 60, temperature: 40, humidity: 60)]
        )
        XCTAssertEqual(result.outcome, .threshold)
        XCTAssertEqual(result.message, "温湿度超限报警")
        XCTAssertEqual(result.severity, .warning)
    }

    func testSingleSwitchOnlyEvaluatesThatRule() {
        let now: Int64 = 10_000
        let dropOnly = AlarmEvaluator.evaluate(
            now: now,
            temperature: 36,
            humidity: 50,
            parameters: params(drop: true, threshold: false),
            history: [AlarmSample(timeSeconds: now - 10 * 60, temperature: 40, humidity: 60)]
        )
        XCTAssertEqual(dropOnly.outcome, .drop)

        let thresholdOnly = AlarmEvaluator.evaluate(
            now: now,
            temperature: 30,
            humidity: 50,
            parameters: params(tempMax: 29.9, drop: false, threshold: true),
            history: [AlarmSample(timeSeconds: now - 10 * 60, temperature: 40, humidity: 60)]
        )
        XCTAssertEqual(thresholdOnly.outcome, .threshold)
    }

    func testNoBaselineMeansNoDropButThresholdStillApplies() {
        let now: Int64 = 10_000
        let result = AlarmEvaluator.evaluate(
            now: now,
            temperature: 30,
            humidity: 50,
            parameters: params(),
            history: []
        )
        XCTAssertEqual(result.outcome, .none)
    }

    func testNonFiniteHistoryIsIgnored() {
        let now: Int64 = 10_000
        let result = AlarmEvaluator.evaluate(
            now: now,
            temperature: 30,
            humidity: 50,
            parameters: params(),
            history: [
                AlarmSample(timeSeconds: now - 10 * 60, temperature: .nan, humidity: 60),
                AlarmSample(timeSeconds: now - 10 * 60, temperature: 40, humidity: .infinity)
            ]
        )
        XCTAssertEqual(result.outcome, .none)
    }
}
