from pathlib import Path

p = Path('ios/AiShouHu/App/AppState.swift')
t = p.read_text(encoding='utf-8')

old = """    let preferences: PreferencesStore
    let localData: LocalDataStore
    let readings: ReadingPipeline
    let upload: UploadService
    let gateway: GatewayCoordinator
    let mqtt: MqttCloudClient
"""
new = """    let preferences: PreferencesStore
    let localData: LocalDataStore
    let alarms: AlarmController
    let readings: ReadingPipeline
    let upload: UploadService
    let gateway: GatewayCoordinator
    let mqtt: MqttCloudClient
"""
assert old in t
t = t.replace(old, new, 1)

old = """        let readings = ReadingPipeline(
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
                onReadingForAlarm: nil
            )
        )
        self.readings = readings
"""
new = """        let alarms = AlarmController()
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
                log: { message in AppLog.alarm.info("\\(message, privacy: .public)") }
            )
        )
        self.readings = readings
"""
assert old in t
t = t.replace(old, new, 1)

old = """        localData.onDeviceRemoved = { [weak readings] sensorId in
            readings?.discard(deviceId: sensorId)
        }
"""
new = """        localData.onDeviceRemoved = { [weak readings, weak alarms] sensorId in
            readings?.discard(deviceId: sensorId)
            alarms?.discard(deviceId: sensorId)
        }
"""
assert old in t
t = t.replace(old, new, 1)

old = """        // 守护状态变化（手动启停、到期、非法结束时间）：同步 MQTT 守护动作与上传门控。
        localData.onGuardStateChanged = { [weak self] running in
            self?.guardStateChanged(running: running)
        }
"""
new = """        // 守护状态变化（手动启停、到期、非法结束时间）：同步 MQTT 守护动作、上传门控与静音。
        localData.onGuardStateChanged = { [weak self] running in
            self?.guardStateChanged(running: running)
        }
"""
assert old in t
t = t.replace(old, new, 1)

old = """    /// 守护状态变化：镜像 Android 的 guardaction 与上传门控。
    func guardStateChanged(running: Bool) {
        mqtt.noteGuardAction(MqttRouting.guardAction(running: running))
        if running {
            upload.trigger()
        }
    }
"""
new = """    /// 守护状态变化：镜像 Android 的 guardaction 与上传门控；
    /// 守护停止/到期统一走静音入口（不撤回通知、不删除报警记录）。
    func guardStateChanged(running: Bool) {
        mqtt.noteGuardAction(MqttRouting.guardAction(running: running))
        if running {
            upload.trigger()
        } else {
            alarms.silence(.guardStopped)
        }
    }
"""
assert old in t
t = t.replace(old, new, 1)

p.write_text(t, encoding='utf-8')
print('AppState patched')
