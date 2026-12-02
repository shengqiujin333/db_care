import AiShouHuCore
import Combine
import Foundation

extension GatewayLinkState {
    /// 界面标题（不新增“离线”等推断状态）。
    var displayTitle: String {
        switch self {
        case .connecting:
            return "连接中"
        case .dataOK:
            return "已连接"
        case .gatewayNoData:
            return "网关无数据"
        case .gatewayNoDevice:
            return "网关无设备"
        case .readIncomplete:
            return "读取不完整"
        case .readInvalid:
            return "数据无效"
        case .connectFailed:
            return "连接失败"
        case .gatewayUnset:
            return "未绑定网关"
        case .bindingCapacityExceeded:
            return "设备超容量"
        case .permissionDenied:
            return "缺少蓝牙权限"
        case .bluetoothOff:
            return "蓝牙已关闭"
        }
    }
}

/// 网关链路的应用级入口：保存/清除外设身份、有界扫描、180 s 前台节拍与立即触发。
///
/// 读数消费边界：本增量只解码并交付 `GatewayDecodedSnapshot`（`onReadings`）。
/// 入库/报警/卡片展示由后续增量接入同一读数管线；这里不写库、不伪造读数。
final class GatewayCoordinator: ObservableObject {
    @Published private(set) var status: GatewayRuntimeStatus = .unset
    @Published private(set) var scan: GatewayScanStatus = .idle
    @Published private(set) var candidates: [GatewayCandidate] = []
    @Published private(set) var lastOutcome: GatewayReadOutcome?
    @Published private(set) var lastDiagnostics: GatewayReadDiagnostics?
    @Published private(set) var lastBindWrite: GatewayBindWriteResult = .notAttempted(reason: "尚未读取")
    @Published private(set) var lastReadAt: Date?
    @Published private(set) var capacityNotice: String?
    /// 解码后的本地展示读数（内存，不含报警/入库/上报）。
    @Published private(set) var readingsByDevice: [String: GatewayReadingDisplay] = [:]

    /// 解码后的整批读数（占位已跳过）。后续增量在这里接读数管线。
    var onReadings: ((GatewayDecodedSnapshot, Date) -> Void)?

    private let keyValue: KeyValueStore
    private let boundDeviceIds: () -> [String]
    /// 延迟创建：`CBCentralManager` 一旦创建就会触发蓝牙权限提示，
    /// 必须等到用户同意隐私政策后（`activate()`/扫描/读取）才创建。
    private var client: BleGatewayClient?
    private var scheduler = GatewayReadScheduler()
    private var displayStore = GatewayReadingDisplayStore()
    private var timer: Timer?
    private var isForeground = false

    init(
        keyValue: KeyValueStore = UserDefaultsKeyValueStore(defaults: .standard),
        boundDeviceIds: @escaping () -> [String] = { [] }
    ) {
        self.keyValue = keyValue
        self.boundDeviceIds = boundDeviceIds
        refreshCapacityNotice()
        if savedIdentifier == nil {
            status = .unset
        }
    }

    // MARK: - 保存的网关身份

    var savedIdentifier: String? {
        return nonBlank(keyValue.string(forKey: PreferencesKeys.gatewayPeripheralIdentifier))
    }

    var savedName: String? {
        return nonBlank(keyValue.string(forKey: PreferencesKeys.gatewayPeripheralName))
    }

    var savedDisplay: String {
        guard let identifier = savedIdentifier else { return "未绑定" }
        let suffix = identifier.count >= 4 ? String(identifier.suffix(4)) : identifier
        if let name = savedName {
            return name + "（…" + suffix + "）"
        }
        return "…" + suffix
    }

    // MARK: - 生命周期

    /// App 进入前台：启动 180 s 前台节拍并立即读一轮。
    func activate() {
        isForeground = true
        startForegroundTimer()
        refreshCapacityNotice()
        trigger(.foreground)
    }

    /// App 进入后台/失活：停止定时器并取消本轮（不承诺后台固定节拍）。
    func deactivate() {
        isForeground = false
        timer?.invalidate()
        timer = nil
        client?.suspend()
    }

    // MARK: - 扫描

    func startScan(expandSearch: Bool = false) {
        activeClient().startScan(filterByService: !expandSearch)
    }

    func stopScan() {
        client?.stopScan(reason: "用户取消")
    }

    /// 用户在候选列表中确认保存。持久化 `CBPeripheral.identifier`，不保存/使用 MAC。
    func save(candidate: GatewayCandidate) {
        keyValue.setString(candidate.identifier, forKey: PreferencesKeys.gatewayPeripheralIdentifier)
        keyValue.setString(candidate.name ?? "", forKey: PreferencesKeys.gatewayPeripheralName)
        client?.stopScan(reason: nil)
        scan = .finished
        candidates = []
        scheduler.reset()
        trigger(.gatewaySaved)
    }

    /// 清除网关身份：不回退任何默认 MAC/外设。
    func clear() {
        keyValue.setString(nil, forKey: PreferencesKeys.gatewayPeripheralIdentifier)
        keyValue.setString(nil, forKey: PreferencesKeys.gatewayPeripheralName)
        client?.suspend()
        scheduler.reset()
        lastOutcome = nil
        lastDiagnostics = nil
        lastReadAt = nil
        lastBindWrite = .notAttempted(reason: "已清除网关")
        candidates = []
        scan = .idle
        status = GatewayRuntimeStatus(
            state: .gatewayUnset,
            detail: "已清除蓝牙网关；不会回退任何默认地址",
            updatedAt: Date()
        )
    }

    // MARK: - 读取触发

    /// 立即触发（进入前台/保存/清除/启动守护/手动）或 180 s 周期读取。
    func trigger(_ trigger: GatewayReadTrigger) {
        refreshCapacityNotice()
        guard let identifier = savedIdentifier else {
            status = GatewayRuntimeStatus(state: .gatewayUnset, detail: "尚未绑定蓝牙网关", updatedAt: Date())
            return
        }
        if trigger == .periodic && !isForeground {
            return
        }
        let now = Int64(Date().timeIntervalSince1970)
        guard scheduler.shouldRead(trigger: trigger, now: now) else { return }
        scheduler.markAttempt(now: now)

        if let notice = capacityNotice {
            status = GatewayRuntimeStatus(state: .bindingCapacityExceeded, detail: notice, updatedAt: Date())
            return
        }
        activeClient().readRound(identifier: identifier)
    }

    func noteGuardStarted() {
        trigger(.guardStarted)
    }

    /// 设备被删除后清理其本地展示读数（卡片立即消失）。
    func discardReadings(deviceId: String) {
        displayStore.discard(sensorId: deviceId)
        readingsByDevice = displayStore.allReadings()
    }

    /// 已绑定设备的最新展示读数（按绑定顺序）。
    func readings(for sensorIds: [String]) -> [GatewayReadingDisplay] {
        return displayStore.readings(for: sensorIds)
    }

    /// 未绑定但网关上报过的合法 ID：本地展示，不参与整批转发。
    func unknownReadings(boundSensorIds: [String]) -> [GatewayReadingDisplay] {
        return displayStore.unknownReadings(boundSensorIds: boundSensorIds)
    }

    func refreshCapacityNotice() {
        let count = boundDeviceIds().count
        capacityNotice = count > GatewayCapacity.maxBoundDevices ? GatewayBindList.capacityMessage : nil
    }

    private func startForegroundTimer() {
        timer?.invalidate()
        let created = Timer.scheduledTimer(
            withTimeInterval: Double(GatewayReadScheduler.foregroundIntervalSeconds),
            repeats: true
        ) { [weak self] _ in
            self?.trigger(.periodic)
        }
        created.tolerance = 5
        timer = created
    }

    private func activeClient() -> BleGatewayClient {
        if let existing = client {
            existing.boundDeviceIds = boundDeviceIds
            return existing
        }
        let created = BleGatewayClient()
        created.delegate = self
        created.boundDeviceIds = boundDeviceIds
        client = created
        return created
    }

    private func nonBlank(_ value: String?) -> String? {
        guard let value = value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - BleGatewayClientDelegate

extension GatewayCoordinator: BleGatewayClientDelegate {
    func gatewayClient(_ client: BleGatewayClient, didChange status: GatewayRuntimeStatus) {
        if savedIdentifier == nil {
            // 未绑定时不把蓝牙关闭/权限拒绝抢成“链路状态”，设置页另行展示降级提示。
            self.status = .unset
            return
        }
        self.status = status
    }

    func gatewayClient(_ client: BleGatewayClient, didUpdateScan status: GatewayScanStatus) {
        scan = status
    }

    func gatewayClient(_ client: BleGatewayClient, didDiscover candidates: [GatewayCandidate]) {
        self.candidates = candidates
    }

    func gatewayClient(
        _ client: BleGatewayClient,
        didFinish outcome: GatewayReadOutcome,
        diagnostics: GatewayReadDiagnostics,
        receivedAt: Date
    ) {
        lastOutcome = outcome
        lastDiagnostics = diagnostics
        lastReadAt = receivedAt
        if let snapshot = outcome.snapshot {
            displayStore.ingest(
                snapshot: snapshot,
                receivedAtUnixSeconds: Int64(receivedAt.timeIntervalSince1970)
            )
            readingsByDevice = displayStore.allReadings()
            onReadings?(snapshot, receivedAt)
        }
    }

    func gatewayClient(_ client: BleGatewayClient, didWriteBindList result: GatewayBindWriteResult) {
        lastBindWrite = result
    }
}
