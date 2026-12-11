from pathlib import Path

p = Path('ios/AiShouHu/App/AppState.swift')
t = p.read_text(encoding='utf-8')

old = """    /// 当前页签（0=首页/卡片墙，1=设定，2=我的）；通知点击时切回首页。
    @Published var selectedTab: Int = 0
"""
new = """    /// 当前页签（0=首页/卡片墙，1=设定，2=我的）；通知点击时切回首页。
    @Published var selectedTab: Int = 0
    /// 报告通知点击后请求打开报告页（ProfileView 监听）。
    @Published var reportOpenRequested = false
"""
assert old in t
t = t.replace(old, new, 1)

old = """    let preferences: PreferencesStore
    let localData: LocalDataStore
    let alarms: AlarmController
"""
new = """    let preferences: PreferencesStore
    let localData: LocalDataStore
    let alarms: AlarmController
    let report: ReportCoordinator
"""
assert old in t
t = t.replace(old, new, 1)

old = """        let localData = LocalDataStore(keyValue: preferences.keyValueStore)
        self.localData = localData
"""
new = """        let localData = LocalDataStore(keyValue: preferences.keyValueStore)
        self.localData = localData
        let report = ReportCoordinator.shared
        self.report = report
        report.configure(localData: localData, preferences: preferences)
"""
assert old in t
t = t.replace(old, new, 1)

old = """        alarms.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
"""
new = """        alarms.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        report.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
"""
assert old in t
t = t.replace(old, new, 1)

old = """        alarms.onNotificationOpened = { [weak self] in
            self?.selectedTab = 0
        }
"""
new = """        alarms.onNotificationOpened = { [weak self] in
            self?.selectedTab = 0
        }
        report.onOpenReport = { [weak self] in
            self?.selectedTab = 2
            self?.reportOpenRequested = true
        }
"""
assert old in t
t = t.replace(old, new, 1)

old = """        upload.refresh()
        upload.trigger()
    }

    /// 进入后台：停 BLE 定时器与 MQTT（不承诺后台固定节拍）。
    func deactivateCloudServices() {
        gateway.deactivate()
        mqtt.deactivate()
    }
"""
new = """        upload.refresh()
        upload.trigger()
        report.onForeground()
    }

    /// 进入后台：停 BLE 定时器与 MQTT（不承诺后台固定节拍），并排定报告后台任务。
    func deactivateCloudServices() {
        gateway.deactivate()
        mqtt.deactivate()
        report.onBackground()
    }
"""
assert old in t
t = t.replace(old, new, 1)

p.write_text(t, encoding='utf-8', newline='\n')
print('AppState report wiring patched')
