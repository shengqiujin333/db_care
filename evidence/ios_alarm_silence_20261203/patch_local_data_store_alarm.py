from pathlib import Path

p = Path('ios/AiShouHu/Platform/Storage/LocalDataStore.swift')
t = p.read_text(encoding='utf-8')

old = """    let deviceBook: DeviceBook
    let paramsBook: ParamsBook
    let registry: DeviceRegistry
"""
new = """    let deviceBook: DeviceBook
    let paramsBook: ParamsBook
    let registry: DeviceRegistry
    /// 普通报警 episode 去重状态（`alarm_episode_<devId>`，每设备一条，最多 9 条）。
    let alarmEpisodes: AlarmEpisodeStore
"""
assert old in t
t = t.replace(old, new, 1)

old = """        self.registry = DeviceRegistry(deviceBook: deviceBook, paramsBook: paramsBook)
"""
new = """        self.registry = DeviceRegistry(deviceBook: deviceBook, paramsBook: paramsBook)
        self.alarmEpisodes = AlarmEpisodeStore(store: keyValue, log: { message in
            AppLog.alarm.info("\\(message, privacy: .public)")
        })
"""
assert old in t
t = t.replace(old, new, 1)

# 参数 + 报警域适配方法（插在参数小节之后）
old = """    func parameter(_ parameter: DeviceParameter, deviceId: String? = nil) -> String {
        return paramsBook.resolvedValue(deviceId: deviceId, parameter: parameter)
    }
"""
new = """    func parameter(_ parameter: DeviceParameter, deviceId: String? = nil) -> String {
        return paramsBook.resolvedValue(deviceId: deviceId, parameter: parameter)
    }

    /// 每设备 → 全局 → 代码默认解析出的报警参数。
    /// 数值缺失/非法回退到代码默认；开关按 `== "1"` 判定（与 Android 一致）。
    func alarmParameters(deviceId: String) -> AlarmParameters {
        func numeric(_ parameter: DeviceParameter, fallback: Double) -> Double {
            let text = paramsBook.resolvedValue(deviceId: deviceId, parameter: parameter)
            guard let value = Double(text), value.isFinite else { return fallback }
            return value
        }
        func flag(_ parameter: DeviceParameter) -> Bool {
            return paramsBook.isSwitchOn(deviceId: deviceId, parameter: parameter)
        }
        return AlarmParameters(
            temperatureDrop: numeric(.temperatureDrop, fallback: 2),
            humidityDrop: numeric(.humidityDrop, fallback: 1),
            temperatureMax: numeric(.temperatureMax, fallback: 35),
            temperatureMin: numeric(.temperatureMin, fallback: 29),
            humidityMax: numeric(.humidityMax, fallback: 75),
            humidityMin: numeric(.humidityMin, fallback: 40),
            dropEnabled: flag(.dropAlarmEnabled),
            thresholdEnabled: flag(.thresholdAlarmEnabled),
            vibrationEnabled: flag(.vibrationEnabled),
            ringEnabled: flag(.ringEnabled)
        )
    }

    /// 下降判定的历史基准（时间正序）；数据库不可用时返回空（按“无基准”处理，不补零）。
    func baselineAlarmSamples(deviceId: String, from: Int64, to: Int64) -> [AlarmSample] {
        guard let database = database else { return [] }
        return database.samples(deviceId: deviceId, from: from, to: to)
            .map { AlarmSample(timeSeconds: $0.time, temperature: $0.temperature, humidity: $0.humidity) }
            .sorted { $0.timeSeconds < $1.timeSeconds }
    }

    func storeAlarmEvent(deviceId: String, evaluation: AlarmEvaluation, time: Int64) {
        guard let database = database else {
            AppLog.alarm.warning("alarm event dropped: database unavailable")
            return
        }
        guard let type = evaluation.outcome.eventType else { return }
        switch database.storeAlarmEvent(deviceId: deviceId, type: type, message: evaluation.message, time: time) {
        case .stored:
            break
        case .guardInactive:
            break
        case .failed(let message):
            AppLog.alarm.warning("alarm event store failed: \\(message)")
        }
    }

    func alarmEpisode(deviceId: String, nowMilliseconds: Int64) -> AlarmEpisodeTracker.State? {
        return alarmEpisodes.load(deviceId: deviceId, nowMilliseconds: nowMilliseconds)
    }

    func saveAlarmEpisode(deviceId: String, state: AlarmEpisodeTracker.State) {
        alarmEpisodes.save(deviceId: deviceId, state: state)
    }

    /// 显式守护会话边界（启动/停止/到期/非法结束时间）：清除 key/alarmed，保留 900 s floor。
    func clearAlarmEpisodes(now: Date = Date()) {
        let nowMilliseconds = Int64(now.timeIntervalSince1970 * 1000)
        alarmEpisodes.clearEpisodes(nowMilliseconds: nowMilliseconds)
    }

    /// 近 24 小时报警记录（详情页展示真实记录，不伪称“无报警”）。
    func recentAlarmRecords(deviceId: String, now: Date = Date()) -> [AlarmRecord] {
        guard let database = database else { return [] }
        let end = Int64(now.timeIntervalSince1970)
        return database.alarmEvents(deviceId: deviceId, from: end - 24 * 60 * 60, to: end)
    }
"""
assert old in t
t = t.replace(old, new, 1)

# 守护边界：启动成功 → 清除 episode
old = """        onGuardStateChanged?(true)
        AppLog.storage.info("guard started")
        return true
"""
new = """        clearAlarmEpisodes(now: now)
        onGuardStateChanged?(true)
        AppLog.storage.info("guard started")
        return true
"""
assert old in t
t = t.replace(old, new, 1)

# 停止守护 → 清除 episode
old = """        applyStop(at: now)
        guardStatus = .stopped
        if wasRunning {
            onGuardStateChanged?(false)
        }
        AppLog.storage.info("guard stopped")
"""
new = """        applyStop(at: now)
        guardStatus = .stopped
        clearAlarmEpisodes(now: now)
        if wasRunning {
            onGuardStateChanged?(false)
        }
        AppLog.storage.info("guard stopped")
"""
assert old in t
t = t.replace(old, new, 1)

# 到期 / 非法结束时间 → 停止语义，清除 episode
old = """        case .expired(let overdue):
            applyStop(at: now)
            guardStatus = .stopped
            AppLog.storage.info("guard expired overdue=\\(overdue)")
            if wasRunning {
                // 与 Android 一致：到期走停止动作，状态帧 guardaction 变为 0.0。
                onGuardStateChanged?(false)
            }
        case .invalidFinishTime:
            applyStop(at: now)
            guardStatus = .stopped
            AppLog.storage.info("guard finish time invalid; treated as stopped")
            if wasRunning {
                onGuardStateChanged?(false)
            }
"""
new = """        case .expired(let overdue):
            applyStop(at: now)
            guardStatus = .stopped
            clearAlarmEpisodes(now: now)
            AppLog.storage.info("guard expired overdue=\\(overdue)")
            if wasRunning {
                // 与 Android 一致：到期走停止动作，状态帧 guardaction 变为 0.0。
                onGuardStateChanged?(false)
            }
        case .invalidFinishTime:
            applyStop(at: now)
            guardStatus = .stopped
            clearAlarmEpisodes(now: now)
            AppLog.storage.info("guard finish time invalid; treated as stopped")
            if wasRunning {
                onGuardStateChanged?(false)
            }
"""
assert old in t
t = t.replace(old, new, 1)

p.write_text(t, encoding='utf-8')
print('LocalDataStore patched')
