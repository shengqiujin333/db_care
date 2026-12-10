import AiShouHuCore
import Combine
import Foundation

/// 本地域的统一入口：设备簿 / 参数簿 / SQLite v3 / 上传待发箱 / 守护状态编码。
///
/// 视图只观察这里，因此删除设备后卡片（含 sparkline 数据源）会立即消失。
/// iOS 明确差异：Android `removeDevice` 未接线，卡片会留到重启；iOS 删除即生效。
///
/// 本增量只做本地域与持久化：不产生读数、不写报警事件、不发送上传。
/// 数据库异常通过 `storageNotice` 可见，不会崩溃，也不会用 0 值/空行伪装数据。
final class LocalDataStore: ObservableObject {
    @Published private(set) var devices: [DeviceEntry] = []
    @Published private(set) var guardStatus: GuardStatus = .stopped
    /// 本地存储不可用时的可见说明（nil 表示正常）。
    @Published private(set) var storageNotice: String?

    private let keyValue: KeyValueStore

    let deviceBook: DeviceBook
    let paramsBook: ParamsBook
    let registry: DeviceRegistry
    /// 普通报警 episode 去重状态（`alarm_episode_<devId>`，每设备一条，最多 9 条）。
    let alarmEpisodes: AlarmEpisodeStore

    /// 守护状态变化通知（true=运行中，false=已停止）。
    /// 用于同步 MQTT 的 guardaction 与上传门控；到期由本地倒计时判定后同样通知。
    var onGuardStateChanged: ((Bool) -> Void)?

    /// 本地域发生变化（设备删除等）的外部通知。
    var onDeviceRemoved: ((String) -> Void)?

    private(set) var database: SQLiteStore?
    private(set) var outbox: UploadOutbox?

    init(keyValue: KeyValueStore = UserDefaultsKeyValueStore(defaults: .standard)) {
        self.keyValue = keyValue

        let deviceBook = DeviceBook(store: keyValue)
        let paramsBook = ParamsBook(store: keyValue)
        self.deviceBook = deviceBook
        self.paramsBook = paramsBook
        self.registry = DeviceRegistry(deviceBook: deviceBook, paramsBook: paramsBook)
        self.alarmEpisodes = AlarmEpisodeStore(store: keyValue, log: { message in
            AppLog.alarm.info("\(message, privacy: .public)")
        })

        // 首装写入设计列出的有效默认值；已写过则不动任何键。
        _ = paramsBook.applyFirstRunDefaultsIfNeeded()
        self.devices = deviceBook.all()

        registry.onDeviceRemoved = { [weak self] entry in
            guard let self = self else { return }
            // 卡片墙与 sparkline 都从 devices 派生：刷新后立即移除，无需等重启。
            self.devices = self.registry.devices()
            self.onDeviceRemoved?(entry.sensorId)
        }

        openDatabase()
        refreshGuardStatus()
    }

    // MARK: - 设备簿

    /// 新增设备。返回 `.rejected` 时界面展示对应提示（含第 10 台容量提示）。
    @discardableResult
    func addDevice(id: String, name: String) -> DeviceAddResult {
        let result = registry.add(id: id, name: name)
        devices = registry.devices()
        if let failure = result.failure {
            AppLog.storage.info("device add rejected: \(failure.rawValue)")
        }
        return result
    }

    /// 删除设备：映射 + 每设备参数 + 卡片（立即）。
    @discardableResult
    func removeDevice(id: String) -> Bool {
        let removed = registry.remove(id: id) != nil
        devices = registry.devices()
        return removed
    }

    func deviceName(for sensorId: String) -> String? {
        return devices.first { $0.sensorId == sensorId }?.displayName
    }

    // MARK: - 参数

    func parameter(_ parameter: DeviceParameter, deviceId: String? = nil) -> String {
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
            AppLog.alarm.warning("alarm event store failed: \(message)")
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

    /// 从 SQLite 读取每设备最新一条读数，转换为展示模型；没有数据返回空。
    func latestReadingDisplays() -> [String: GatewayReadingDisplay] {
        guard let database = database else { return [:] }
        var result: [String: GatewayReadingDisplay] = [:]
        for (deviceId, reading) in database.latestReadings() {
            result[deviceId] = GatewayReadingDisplay(
                sensorId: deviceId,
                temperatureX10: Int((reading.temperature * 10).rounded()),
                humidityX10: Int((reading.humidity * 10).rounded()),
                receivedAtUnixSeconds: reading.time
            )
        }
        return result
    }

    /// 生成昨日（本地 00:00–24:00）报告文本并写入缓存键；无设备返回 nil（保留既有缓存）。
    /// 统计/报警都来自真实数据库；无样本设备不构造 0 值统计。
    @discardableResult
    func generateAndCacheDailyReport(now: Date = Date()) -> String? {
        guard let database = database, !devices.isEmpty else { return nil }
        let calendar = Calendar.current
        let yesterdayStart = calendar.startOfDay(for: now.addingTimeInterval(-24 * 60 * 60))
        guard let yesterdayEnd = calendar.date(byAdding: .day, value: 1, to: yesterdayStart) else {
            return nil
        }
        let from = Int64(yesterdayStart.timeIntervalSince1970)
        let to = Int64(yesterdayEnd.timeIntervalSince1970)
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let dateText = dateFormatter.string(from: yesterdayStart)

        let inputs = devices.map { device -> ReportDeviceInput in
            let stats = database.dailyStats(deviceId: device.sensorId, dayStart: from, dayEnd: to)
            let types = database.alarmEvents(deviceId: device.sensorId, from: from, to: to).map { $0.type }
            return ReportDeviceInput(
                deviceId: device.sensorId,
                displayName: device.displayName,
                stats: stats,
                alarmTypes: types
            )
        }
        let text = DailyReportGenerator.generate(dateText: dateText, devices: inputs)
        let generatedFormatter = DateFormatter()
        generatedFormatter.locale = Locale(identifier: "en_US_POSIX")
        generatedFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        keyValue.setString(text, forKey: ReportRules.cachedTextKey)
        keyValue.setString(generatedFormatter.string(from: now), forKey: ReportRules.cachedTimeKey)
        return text
    }

    /// 近 24 小时报警记录（详情页展示真实记录，不伪称“无报警”）。
    func recentAlarmRecords(deviceId: String, now: Date = Date()) -> [AlarmRecord] {
        guard let database = database else { return [] }
        let end = Int64(now.timeIntervalSince1970)
        return database.alarmEvents(deviceId: deviceId, from: end - 24 * 60 * 60, to: end)
    }

    // MARK: - 守护

    /// 按存储值重算守护状态。
    /// - 到期：写 `measure_state=starting` + `finish_guard_time=now`，清除普通报警 episode 并由 AppState 静音；
    /// - 非法/缺失结束时间：按已停止处理并落库，保留实际原因到日志；
    /// - 跨日结束时间由完整日期解析，不受时分回绕影响。
    func refreshGuardStatus(now: Date = Date()) {
        let wasRunning = guardStatus.isRunning
        let status = GuardCountdown.status(
            storedMeasureState: keyValue.string(forKey: GuardCountdown.measureStateKey),
            storedFinishTime: keyValue.string(forKey: GuardCountdown.finishTimeKey),
            now: now
        )
        switch status {
        case .expired(let overdue):
            applyStop(at: now)
            guardStatus = .stopped
            clearAlarmEpisodes(now: now)
            AppLog.storage.info("guard expired overdue=\(overdue)")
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
        case .running, .stopped:
            guardStatus = status
        }
    }

    /// 启动守护：`measure_state=stopping` + `finish_guard_time=now+guardtime(小时)`。
    /// 守护时长非法/缺失时返回 false，不写入半成品状态。
    @discardableResult
    func startGuard(now: Date = Date()) -> Bool {
        let hoursText = paramsBook.resolvedValue(deviceId: nil, parameter: DeviceParameter.guardTime)
        guard
            let hours = Double(hoursText),
            hours.isFinite,
            hours >= 0,
            let transition = GuardCountdown.startTransition(now: now, hours: hours)
        else {
            return false
        }
        write(transition)
        guardStatus = GuardCountdown.status(
            storedMeasureState: GuardState.running.rawValue,
            storedFinishTime: transition.finishTime,
            now: now
        )
        clearAlarmEpisodes(now: now)
        onGuardStateChanged?(true)
        AppLog.storage.info("guard started")
        return true
    }

    /// 停止守护：`measure_state=starting` + `finish_guard_time=now`。
    func stopGuard(now: Date = Date()) {
        let wasRunning = guardStatus.isRunning
        applyStop(at: now)
        guardStatus = .stopped
        clearAlarmEpisodes(now: now)
        if wasRunning {
            onGuardStateChanged?(false)
        }
        AppLog.storage.info("guard stopped")
    }

    private func applyStop(at now: Date) {
        write(GuardCountdown.stopTransition(now: now))
    }

    private func write(_ transition: GuardTransition) {
        keyValue.setString(transition.state.rawValue, forKey: GuardCountdown.measureStateKey)
        keyValue.setString(transition.finishTime, forKey: GuardCountdown.finishTimeKey)
    }

    /// 按守护门控写入一条读数（数据库不可用时返回失败，不伪造成功）。
    func storeReading(
        deviceId: String,
        time: Int64,
        temperature: Double,
        humidity: Double,
        guardActive: Bool
    ) -> StoreWriteOutcome {
        guard let database = database else {
            return .failed(message: "database unavailable")
        }
        return database.storeReading(
            deviceId: deviceId,
            time: time,
            temperature: temperature,
            humidity: humidity,
            guardActive: guardActive
        )
    }

    // MARK: - 本地数据库

    private func openDatabase() {
        guard let url = LocalDataStore.databaseURL() else {
            database = nil
            outbox = nil
            storageNotice = "无法定位应用数据目录，本地读数库未启用"
            AppLog.storage.error("application support directory unavailable")
            return
        }
        do {
            let store = try SQLiteStore(url: url)
            database = store
            outbox = UploadOutbox(store: SQLiteUploadOutboxStore(store: store))
            storageNotice = nil
            AppLog.storage.info("sqlite v3 ready")
        } catch {
            database = nil
            outbox = nil
            storageNotice = "本地读数库不可用：\(error)"
            AppLog.storage.error("sqlite open failed")
        }
    }

    /// `Application Support/AiShouHu/bwtemperature_database1.sqlite`。
    /// 不使用 Android 数据库文件，也不做跨平台迁移。
    static func databaseURL() -> URL? {
        let manager = FileManager.default
        guard let base = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let directory = base.appendingPathComponent("AiShouHu", isDirectory: true)
        do {
            try manager.createDirectory(at: directory, withIntermediateDirectories: true, attributes: nil)
        } catch {
            return nil
        }
        return directory.appendingPathComponent(SQLiteStore.databaseFileName)
    }
}
