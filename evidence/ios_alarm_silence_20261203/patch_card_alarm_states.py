from pathlib import Path

# 1) ReadingPipeline: 记录最近一次判定用于卡片严重级别；静音时清除
p = Path('ios/AiShouHu/Platform/Reading/ReadingPipeline.swift')
t = p.read_text(encoding='utf-8')

old = """    @Published private(set) var readingsByDevice: [String: GatewayReadingDisplay] = [:]
"""
new = """    @Published private(set) var readingsByDevice: [String: GatewayReadingDisplay] = [:]
    /// 每设备最近一次判定（用于卡片报警消息/严重级别；静音时清除，不删除 alarm_events）。
    @Published private(set) var alarmStates: [String: AlarmEvaluation] = [:]
"""
assert old in t
t = t.replace(old, new, 1)

old = """    func setCardAlarm(deviceId: String, evaluation: AlarmEvaluation) {
        dependencies.setCardAlarm(deviceId, evaluation)
    }
"""
new = """    func setCardAlarm(deviceId: String, evaluation: AlarmEvaluation) {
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
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# 2) AlarmController: 静音成功后通知外部清理卡片状态
p = Path('ios/AiShouHu/Platform/Alarm/AlarmController.swift')
t = p.read_text(encoding='utf-8')

old = """    private let port = SystemAlarmSideEffectPort()
"""
new = """    /// 任一次静音（含通知动作）后回调，用于清除卡片的报警消息/严重级别。
    var onSilenced: (() -> Void)?

    private let port = SystemAlarmSideEffectPort()
"""
assert old in t
t = t.replace(old, new, 1)

old = """    func silence(_ reason: AlarmSilenceReason) {
        _ = core.silence(reason: reason)
        publish()
    }
"""
new = """    func silence(_ reason: AlarmSilenceReason) {
        _ = core.silence(reason: reason)
        publish()
        onSilenced?()
    }
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# 3) AppState: 接线 onSilenced
p = Path('ios/AiShouHu/App/AppState.swift')
t = p.read_text(encoding='utf-8')
old = """        let gateway = GatewayCoordinator(
"""
new = """        alarms.onSilenced = { [weak readings] in
            readings?.clearCardAlarms()
        }

        let gateway = GatewayCoordinator(
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# 4) HomeView: 卡片读取最近判定严重级别
p = Path('ios/AiShouHu/Features/Home/HomeView.swift')
t = p.read_text(encoding='utf-8')

old = """                                reading: readings[device.sensorId],
                                alarm: appState.alarms.activeAlarms[device.sensorId]
"""
new = """                                reading: readings[device.sensorId],
                                alarm: appState.alarms.activeAlarms[device.sensorId],
                                alarmState: appState.readings.alarmStates[device.sensorId]
"""
assert old in t
t = t.replace(old, new, 1)

old = """    var reading: GatewayReadingDisplay?
    var alarm: ActiveAlarm?

    init(
        name: String,
        sensorId: String,
        reading: GatewayReadingDisplay? = nil,
        alarm: ActiveAlarm? = nil
    ) {
        self.name = name
        self.sensorId = sensorId
        self.reading = reading
        self.alarm = alarm
    }
"""
new = """    var reading: GatewayReadingDisplay?
    var alarm: ActiveAlarm?
    var alarmState: AlarmEvaluation?

    init(
        name: String,
        sensorId: String,
        reading: GatewayReadingDisplay? = nil,
        alarm: ActiveAlarm? = nil,
        alarmState: AlarmEvaluation? = nil
    ) {
        self.name = name
        self.sensorId = sensorId
        self.reading = reading
        self.alarm = alarm
        self.alarmState = alarmState
    }

    private var effectiveSeverity: AlarmSeverity {
        return alarm?.severity ?? alarmState?.severity ?? .normal
    }

    private var alarmMessage: String? {
        return alarm?.message ?? alarmState?.message
    }
"""
assert old in t
t = t.replace(old, new, 1)

old = """                    SeverityChip(severity: alarm?.severity ?? .normal, hasReading: reading != nil)
"""
new = """                    SeverityChip(severity: effectiveSeverity, hasReading: reading != nil)
"""
assert old in t
t = t.replace(old, new, 1)

old = """                if let alarm = alarm {
                    Text(alarm.message)
                        .font(BrandFont.caption.weight(.semibold))
                        .foregroundColor(BrandPalette.error)
                        .fixedSize(horizontal: false, vertical: true)
                }
"""
new = """                if let message = alarmMessage, effectiveSeverity != .normal {
                    Text(message)
                        .font(BrandFont.caption.weight(.semibold))
                        .foregroundColor(effectiveSeverity == .alarm ? BrandPalette.error : BrandPalette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# 5) Core: 线程安全快照
p = Path('ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmSilenceController.swift')
t = p.read_text(encoding='utf-8')
old = """    public func activeAlarm(deviceId: String) -> ActiveAlarm? {
"""
new = """    /// 加锁读取当前状态（App 层镜像到 @Published 时使用，避免与读数线程并发读写字典）。
    public func snapshot() -> (activeAlarms: [String: ActiveAlarm], isRinging: Bool) {
        lock.lock()
        defer { lock.unlock() }
        return (activeAlarms, isRinging)
    }

    public func activeAlarm(deviceId: String) -> ActiveAlarm? {
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# 6) AlarmController.publish 使用快照
p = Path('ios/AiShouHu/Platform/Alarm/AlarmController.swift')
t = p.read_text(encoding='utf-8')
old = """    private func publish() {
        let alarms = core.activeAlarms
        let ringing = core.isRinging
"""
new = """    private func publish() {
        let snapshot = core.snapshot()
        let alarms = snapshot.activeAlarms
        let ringing = snapshot.isRinging
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

print('card alarm states wired')
