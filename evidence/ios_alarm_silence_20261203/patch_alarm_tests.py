from pathlib import Path

p = Path('ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmEvaluatorTests.swift')
t = p.read_text(encoding='utf-8')

# 1) 紧急边界：关闭阈值以隔离紧急判定
old = """        let at65 = AlarmEvaluator.evaluate(now: 1000, temperature: 65.0, humidity: 50, parameters: params(), history: [])
        XCTAssertEqual(at65.outcome, .none)

        let over = AlarmEvaluator.evaluate(now: 1000, temperature: 65.1, humidity: 50, parameters: params(), history: [])"""
new = """        // 关闭阈值/下降以单独验证紧急边界（65.0 不紧急，65.1 紧急）
        let at65 = AlarmEvaluator.evaluate(
            now: 1000, temperature: 65.0, humidity: 50,
            parameters: params(drop: false, threshold: false), history: []
        )
        XCTAssertEqual(at65.outcome, .none)

        let over = AlarmEvaluator.evaluate(
            now: 1000, temperature: 65.1, humidity: 50,
            parameters: params(drop: false, threshold: false), history: []
        )"""
assert old in t
t = t.replace(old, new, 1)

# 2) tooOld 必须超出所有窗口（15 分钟窗口下界 now-2700）
old = """        // 下界之外不算基准
        let tooOld = AlarmEvaluator.evaluate(
            now: now,
            temperature: 30,
            humidity: 50,
            parameters: params(),
            history: [AlarmSample(timeSeconds: now - 5 * 60 - 30 * 60 - 1, temperature: 34.5, humidity: 60)]
        )"""
new = """        // 超出最宽（15 分钟）窗口下界也不算基准
        let tooOld = AlarmEvaluator.evaluate(
            now: now,
            temperature: 30,
            humidity: 50,
            parameters: params(),
            history: [AlarmSample(timeSeconds: now - 15 * 60 - 30 * 60 - 1, temperature: 34.5, humidity: 60)]
        )"""
assert old in t
t = t.replace(old, new, 1)

# 3) 下降判定隔离阈值规则
old = """    func testDropRequiresBothTemperatureAndHumidity() {
        let now: Int64 = 10_000
        let baseline = AlarmSample(timeSeconds: now - 10 * 60, temperature: 40, humidity: 60)
"""
new = """    func testDropRequiresBothTemperatureAndHumidity() {
        let now: Int64 = 10_000
        let baseline = AlarmSample(timeSeconds: now - 10 * 60, temperature: 40, humidity: 60)
        let loose = params(tempMax: 100, humiMax: 100)
"""
assert old in t
t = t.replace(old, new, 1)
t = t.replace("""            parameters: params(tempDrop: 2, humiDrop: 1),
            history: [baseline]
        )
        XCTAssertEqual(onlyTemp.outcome, .none)""",
"""            parameters: loose,
            history: [baseline]
        )
        XCTAssertEqual(onlyTemp.outcome, .none)""", 1)
t = t.replace("""            parameters: params(tempDrop: 2, humiDrop: 1),
            history: [baseline]
        )
        XCTAssertEqual(onlyHumi.outcome, .none)""",
"""            parameters: loose,
            history: [baseline]
        )
        XCTAssertEqual(onlyHumi.outcome, .none)""", 1)
t = t.replace("""            parameters: params(tempDrop: 2, humiDrop: 1),
            history: [baseline]
        )
        XCTAssertEqual(both.outcome, .drop)""",
"""            parameters: loose,
            history: [baseline]
        )
        XCTAssertEqual(both.outcome, .drop)""", 1)

p.write_text(t, encoding='utf-8')

q = Path('ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/ReadingProcessingPipelineTests.swift')
s = q.read_text(encoding='utf-8')
old = """            episodeKey: "THRESHOLD|360|500",
            episodeAlarmed: true,
            lastSideEffectAt: 500,
            updatedAt: 500
        )"""
new = """            episodeKey: "THRESHOLD|360|500",
            episodeAlarmed: true,
            lastSideEffectAt: 500,
            updatedAt: environment.nowMs
        )"""
assert old in s
s = s.replace(old, new, 1)
q.write_text(s, encoding='utf-8')
print('patched')
