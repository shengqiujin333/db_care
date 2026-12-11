import AiShouHuCore
import Combine
import Foundation

enum PrivacyConsentState: Equatable {
    case pending
    case accepted
    case declined
}

/// 应用级状态入口：隐私同意、权限、本地域、读数管线、BLE 网关、MQTT 与云上传。
/// 视图只观察 `AppState`；嵌套对象的 `objectWillChange` 在这里统一转发（否则界面不刷新）。
final class AppState: ObservableObject {
    @Published private(set) var isPrivacyAccepted: Bool
    @Published private(set) var privacyConsent: PrivacyConsentState
    @Published private(set) var permissions = PermissionSnapshot()
    /// 当前页签（0=首页/卡片墙，1=设定，2=我的）；通知点击时切回首页。
    @Published var selectedTab: Int = 0
    /// 报告通知点击后请求打开报告页（ProfileView 监听）。
    @Published var reportOpenRequested = false

    let preferences: PreferencesStore
    let localData: LocalDataStore
    let alarms: AlarmController
    let report: ReportCoordinator
    let readings: ReadingPipeline
    let upload: UploadService
    let gateway: GatewayCoordinator
    let mqtt: MqttCloudClient

    private let permissionCoordinator = PermissionCoordinator()
    private var cancellables: Set<AnyCancellable> = []

    init(preferences: PreferencesStore = PreferencesStore()) {
        self.preferences = preferences
        let localData = LocalDataStore(keyValue: preferences.keyValueStore)
        self.localData = localData
        let report = ReportCoordinator.shared
        self.report = report
        report.configure(localData: localData, preferences: preferences)

        let upload = UploadService(
            keyValue: preferences.keyValueStore,
            outbox: localData.outbox,
            guardActive: { localData.guardStatus.isRunning },
            phone: { preferences.string(forKey: PreferencesKeys.registerPhone) ?? "" },
            gatewayMac: { preferences.string(forKey: PreferencesKeys.gatewayPlatformCode) ?? "" }
        )
        self.upload = upload

        let alarms = AlarmController()
        self.alarms = alarms

        let readings = ReadingPipeline(
            dependencies: ReadingPipeline.Dependencies(
                guardActive: { localData.guardStatus.isRunning },
                storeReading: { deviceId, time, temperature, humidity, guardActive in
                    localData.storeReading(
                        deviceId: deviceId,
                        time: time,
                        temperature: temperature,
                        humidity: humidity,
                        guardActive: guardActive
                    )
                },
                enqueueUpload: { deviceId, time, temperature, humidity in
                    upload.enqueue(
                        deviceId: deviceId,
                        time: time,
                        temperature: temperature,
                        humidity: humidity
                    )
                },
                alarmParameters: { deviceId in localData.alarmParameters(deviceId: deviceId) },
                baselineSamples: { deviceId, from, to in
                    localData.baselineAlarmSamples(deviceId: deviceId, from: from, to: to)
                },
                storeAlarmEvent: { deviceId, evaluation, time in
                    localData.storeAlarmEvent(deviceId: deviceId, evaluation: evaluation, time: time)
                },
                alarmEpisode: { deviceId, nowMilliseconds in
                    localData.alarmEpisode(deviceId: deviceId, nowMilliseconds: nowMilliseconds)
                },
                saveAlarmEpisode: { deviceId, state in
                    localData.saveAlarmEpisode(deviceId: deviceId, state: state)
                },
                fireAlarm: { deviceId, evaluation, parameters in
                    alarms.fire(
                        deviceId: deviceId,
                        deviceName: localData.deviceName(for: deviceId) ?? deviceId,
                        evaluation: evaluation,
                        parameters: parameters
                    )
                },
                setCardAlarm: { _, _ in
                    // 报警状态由 AlarmController 统一镜像；卡片从 alarms.activeAlarms 读取。
                },
                nowMilliseconds: { Int64(Date().timeIntervalSince1970 * 1000) },
                log: { message in AppLog.alarm.info("\(message, privacy: .public)") }
            )
        )
        self.readings = readings
        readings.hydrate(latest: localData.latestReadingDisplays())

        alarms.onSilenced = { [weak readings] in
            readings?.clearCardAlarms()
        }

        let gateway = GatewayCoordinator(
            keyValue: preferences.keyValueStore,
            boundDeviceIds: { localData.devices.map { $0.sensorId } }
        )
        gateway.gatewayPlatformCode = {
            return preferences.string(forKey: PreferencesKeys.gatewayPlatformCode) ?? ""
        }
        gateway.onReadings = { [weak readings] snapshot, receivedAt in
            readings?.ingest(snapshot: snapshot, receivedAt: receivedAt)
        }
        self.gateway = gateway

        let mqtt = MqttCloudClient()
        self.mqtt = mqtt
        mqtt.onInboundBatch = { [weak readings] batch in
            readings?.ingest(batch: batch)
        }
        readings.onBLEReadings = { [weak mqtt] snapshot, receivedAt in
            mqtt?.publishBleBatch(snapshot, receivedAt: receivedAt)
        }

        // 删除设备时同步清理其展示读数（卡片立即消失）。
        localData.onDeviceRemoved = { [weak readings, weak alarms] sensorId in
            readings?.discard(deviceId: sensorId)
            alarms?.discard(deviceId: sensorId)
        }

        let accepted = preferences.bool(forKey: PreferencesKeys.privacyPolicyAccepted)
        self.isPrivacyAccepted = accepted
        self.privacyConsent = accepted ? .accepted : .pending

        // 视图通过 @EnvironmentObject 只观察 AppState；转发嵌套状态变化。
        localData.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        gateway.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        readings.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        upload.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        mqtt.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        alarms.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        report.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        // 守护状态变化（手动启停、到期、非法结束时间）：同步 MQTT 守护动作、上传门控与静音。
        localData.onGuardStateChanged = { [weak self] running in
            self?.guardStateChanged(running: running)
        }

        permissionCoordinator.onChange = { [weak self] snapshot in
            self?.permissions = snapshot
        }

        // 通知点击路由必须在全部存储属性初始化后接线（避免 init 未完成捕获 self）。
        alarms.onNotificationOpened = { [weak self] in
            self?.selectedTab = 0
        }
        report.onOpenReport = { [weak self] in
            self?.selectedTab = 2
            self?.reportOpenRequested = true
        }
    }

    /// 同意隐私政策后：
    /// 1) 先落库同意状态；
    /// 2) 才允许请求通知/蓝牙权限；
    /// 3) 启动网关循环、MQTT 与上传。
    func acceptPrivacyPolicy() {
        preferences.set(true, forKey: PreferencesKeys.privacyPolicyAccepted)
        isPrivacyAccepted = true
        privacyConsent = .accepted
        AppLog.privacy.info("privacy policy accepted")
        permissionCoordinator.start()
        activateCloudServices()
    }

    /// 不同意：不请求任何权限，由界面按产品要求退出。
    func declinePrivacyPolicy() {
        isPrivacyAccepted = false
        privacyConsent = .declined
        AppLog.privacy.info("privacy policy declined")
    }

    /// 已同意后（例如从系统设置返回）刷新权限状态。
    func refreshPermissions() {
        guard isPrivacyAccepted else { return }
        permissionCoordinator.refresh()
    }

    /// 前台/同意后启动各链路（幂等）。
    func activateCloudServices() {
        guard isPrivacyAccepted else { return }
        localData.refreshGuardStatus()
        gateway.activate()
        refreshMqtt()
        upload.refresh()
        upload.trigger()
        report.onForeground()
    }

    /// 进入后台：停 BLE 定时器与 MQTT（不承诺后台固定节拍），并排定报告后台任务。
    func deactivateCloudServices() {
        gateway.deactivate()
        mqtt.deactivate()
        report.onBackground()
    }

    /// 网关平台编码变化（用户保存/清除）后重配 MQTT，并让 BLE 重新判断 1010 分支。
    func refreshMqtt() {
        let code = preferences.string(forKey: PreferencesKeys.gatewayPlatformCode) ?? ""
        mqtt.configure(
            gatewayPlatformCode: code,
            boundSensorIds: { self.localData.devices.map { $0.sensorId } }
        )
        if isPrivacyAccepted {
            mqtt.activate()
        }
        upload.trigger()
    }

    /// 守护状态变化：镜像 Android 的 guardaction 与上传门控；
    /// 守护停止/到期统一走静音入口（不撤回通知、不删除报警记录）。
    func guardStateChanged(running: Bool) {
        mqtt.noteGuardAction(MqttRouting.guardAction(running: running))
        if running {
            upload.trigger()
        } else {
            alarms.silence(.guardStopped)
        }
    }
}
