import AiShouHuCore
import CoreBluetooth
import Foundation

/// 一轮 BLE 的运行时状态（展示用）。`state` 只用 Core 定义的终态码。
struct GatewayRuntimeStatus: Equatable {
    let state: GatewayLinkState
    let detail: String
    let updatedAt: Date?

    init(state: GatewayLinkState, detail: String, updatedAt: Date?) {
        self.state = state
        self.detail = detail
        self.updatedAt = updatedAt
    }

    static let unset = GatewayRuntimeStatus(state: .gatewayUnset, detail: "尚未绑定蓝牙网关", updatedAt: nil)
}

/// 0xA1 绑定列表写入结果。无响应写只表示“已交给系统发送”，不宣称网关已确认。
enum GatewayBindWriteResult: Equatable {
    case notAttempted(reason: String)
    case sentWithResponse(bytes: Int)
    case sentWithoutResponse(bytes: Int)
    case rejected(reason: String)
    case failed(reason: String)

    var summary: String {
        switch self {
        case .notAttempted(let reason):
            return "未写入：" + reason
        case .sentWithResponse(let bytes):
            return "已写入 \(bytes) B（有响应确认）"
        case .sentWithoutResponse(let bytes):
            return "已发送 \(bytes) B（无响应确认）"
        case .rejected(let reason):
            return "写入被拒绝：" + reason
        case .failed(let reason):
            return "写入失败：" + reason
        }
    }
}

protocol BleGatewayClientDelegate: AnyObject {
    func gatewayClient(_ client: BleGatewayClient, didChange status: GatewayRuntimeStatus)
    func gatewayClient(_ client: BleGatewayClient, didUpdateScan status: GatewayScanStatus)
    func gatewayClient(_ client: BleGatewayClient, didDiscover candidates: [GatewayCandidate])
    func gatewayClient(
        _ client: BleGatewayClient,
        didFinish outcome: GatewayReadOutcome,
        diagnostics: GatewayReadDiagnostics,
        receivedAt: Date
    )
    func gatewayClient(_ client: BleGatewayClient, didWriteBindList result: GatewayBindWriteResult)
}

/// CoreBluetooth 网关链路：有界扫描 → 连接 FFE0 → 读 FFE2 → 解密/解码终态 → 0xA1 写 FFE3。
///
/// 约束：
/// - iOS 不 requestMtu，也不存在 `MTU_TOO_SMALL` 终态；只按实际 `characteristic.value` 长度判定；
/// - 不使用 MAC 地址（iOS 不提供），连接身份是 `CBPeripheral.identifier`；
/// - 不自动连接：保存动作由界面显式触发；
/// - 每轮读取回调后都落终态并尝试一次绑定列表写入；连接失败/读取回调未发生不写；
/// - 所有回调在主队列执行，定时器与委托回调在取消后可安全重入。
final class BleGatewayClient: NSObject {
    weak var delegate: BleGatewayClientDelegate?

    /// 当前绑定设备（8 位大写 HEX，按 name→id 顺序）。每轮写入前读取一次。
    var boundDeviceIds: () -> [String] = { [] }

    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var readCharacteristic: CBCharacteristic?
    private var writeCharacteristic: CBCharacteristic?

    private var scanWorkItem: DispatchWorkItem?
    private var connectWorkItem: DispatchWorkItem?
    private var readWorkItem: DispatchWorkItem?
    private var writeWorkItem: DispatchWorkItem?

    private var isScanning = false
    private var isConnecting = false
    private var isReading = false
    private var roundActive = false
    private var pendingIdentifier: String?
    private var readStartedAt: Date?
    private var pendingWriteBytes = 0
    private var lastReportedState: GatewayLinkState?

    /// 冷启动时 `CBCentralManager` 初始为 `.unknown/.resetting`；此期间的扫描/读取必须排队，
    /// 等 `poweredOn` 后再执行，不能误报为“蓝牙已关闭”（真机实测缺陷 D3）。
    private enum PendingAction {
        case scan(filterByService: Bool)
        case read(identifier: String)
    }

    private var pendingAction: PendingAction?
    private var pendingActionTimeout: DispatchWorkItem?

    private var discoveredPeripherals: [String: CBPeripheral] = [:]
    private var discoveredCandidates: [String: GatewayCandidate] = [:]

    private let serviceUUID = CBUUID(string: GatewayGATT.serviceUUID)
    private let readUUID = CBUUID(string: GatewayGATT.readCharacteristicUUID)
    private let writeUUID = CBUUID(string: GatewayGATT.writeCharacteristicUUID)

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    var isBluetoothUsable: Bool {
        guard let central = central else { return false }
        return central.state == .poweredOn
    }

    // MARK: - 扫描

    /// 有界扫描：`filterByService == true` 只按 FFE0 过滤，false 为“扩大搜索”。
    func startScan(filterByService: Bool) {
        guard let central = central else {
            delegate?.gatewayClient(self, didUpdateScan: .scanFailed)
            return
        }
        switch central.state {
        case .poweredOn:
            performScan(filterByService: filterByService)
        case .unauthorized:
            delegate?.gatewayClient(self, didUpdateScan: .permissionDenied)
        case .poweredOff:
            delegate?.gatewayClient(self, didUpdateScan: .bluetoothOff)
        case .unsupported:
            delegate?.gatewayClient(self, didUpdateScan: .scanFailed)
        case .resetting, .unknown:
            pendingAction = .scan(filterByService: filterByService)
            delegate?.gatewayClient(self, didUpdateScan: .scanning(filteredByService: filterByService))
            schedulePendingActionTimeout()
        @unknown default:
            delegate?.gatewayClient(self, didUpdateScan: .scanFailed)
        }
    }

    private func performScan(filterByService: Bool) {
        guard let central = central else {
            delegate?.gatewayClient(self, didUpdateScan: .scanFailed)
            return
        }
        stopScan(reason: nil, report: false)
        discoveredPeripherals.removeAll()
        discoveredCandidates.removeAll()
        isScanning = true
        delegate?.gatewayClient(self, didDiscover: [])
        delegate?.gatewayClient(self, didUpdateScan: .scanning(filteredByService: filterByService))

        let services: [CBUUID]? = filterByService ? [serviceUUID] : nil
        central.scanForPeripherals(
            withServices: services,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
        AppLog.ble.info("scan started filterByFfe0=\(filterByService)")

        let workItem = DispatchWorkItem { [weak self] in
            self?.finishScan(reason: "扫描超时（10 秒）")
        }
        scanWorkItem = workItem
        DispatchQueue.main.asyncAfter(
            deadline: .now() + GatewayDiscoveryPolicy.scanTimeoutSeconds,
            execute: workItem
        )
    }

    /// 用户取消 / 页面销毁 / 进入后台。
    func stopScan(reason: String?) {
        stopScan(reason: reason, report: true)
    }

    private func stopScan(reason: String?, report: Bool) {
        if let action = pendingAction, case .scan = action {
            pendingAction = nil
            pendingActionTimeout?.cancel()
            pendingActionTimeout = nil
        }
        scanWorkItem?.cancel()
        scanWorkItem = nil
        guard isScanning else {
            if report && reason != nil {
                delegate?.gatewayClient(self, didUpdateScan: .finished)
            }
            return
        }
        isScanning = false
        central?.stopScan()
        if report {
            delegate?.gatewayClient(self, didUpdateScan: .finished)
            AppLog.ble.info("scan stopped reason=\(reason ?? "-")")
        }
    }

    private func finishScan(reason: String) {
        guard isScanning else { return }
        scanWorkItem?.cancel()
        scanWorkItem = nil
        isScanning = false
        central?.stopScan()
        delegate?.gatewayClient(self, didUpdateScan: .finished)
        AppLog.ble.info("scan finished reason=\(reason)")
    }

    // MARK: - 连接与读取

    /// 一轮读取。`identifier` 为保存的 `CBPeripheral.identifier.uuidString`。
    func readRound(identifier: String) {
        guard let central = central else {
            report(.connectFailed, "蓝牙不可用")
            return
        }
        switch central.state {
        case .poweredOn:
            performReadRound(identifier: identifier)
        case .unauthorized:
            report(.permissionDenied, "蓝牙权限未授予")
        case .poweredOff:
            report(.bluetoothOff, "蓝牙未开启")
        case .unsupported:
            report(.bluetoothOff, "当前设备不支持蓝牙")
        case .resetting, .unknown:
            pendingAction = .read(identifier: identifier)
            report(.connecting, "正在等待蓝牙就绪…")
            schedulePendingActionTimeout()
        @unknown default:
            report(.connectFailed, "蓝牙状态未知")
        }
    }

    private func performReadRound(identifier: String) {
        guard let central = central else {
            report(.connectFailed, "蓝牙不可用")
            return
        }
        if let capacity = GatewayBindList.capacityState(boundCount: boundDeviceIds().count) {
            report(capacity, GatewayBindList.capacityMessage)
            return
        }

        stopScan(reason: nil, report: false)
        cancelPendingTimers()
        disconnectCurrentPeripheral()
        roundActive = true
        readStartedAt = nil
        isConnecting = true
        isReading = false
        pendingIdentifier = identifier

        guard let uuid = UUID(uuidString: identifier) else {
            report(.connectFailed, "保存的网关标识无效，请重新扫描")
            roundActive = false
            isConnecting = false
            return
        }
        let target = discoveredPeripherals[identifier.uppercased()]
            ?? discoveredPeripherals[identifier]
            ?? central.retrievePeripherals(withIdentifiers: [uuid]).first
        guard let target = target else {
            report(.connectFailed, "系统未找到该外设，请重新扫描并保存")
            roundActive = false
            isConnecting = false
            return
        }

        peripheral = target
        target.delegate = self
        report(.connecting, "正在连接网关 \(suffix(identifier))…")
        central.connect(target, options: nil)

        let workItem = DispatchWorkItem { [weak self] in
            guard let self = self, self.isConnecting else { return }
            self.report(.connectFailed, "连接超时（\(Int(GatewayDiscoveryPolicy.connectionTimeoutSeconds)) 秒）")
            self.finishRound()
        }
        connectWorkItem = workItem
        DispatchQueue.main.asyncAfter(
            deadline: .now() + GatewayDiscoveryPolicy.connectionTimeoutSeconds,
            execute: workItem
        )
    }

    /// 取消当前轮（进入后台/页面销毁/清除网关）。不改写终态。
    func suspend() {
        stopScan(reason: nil, report: false)
        cancelPendingAction()
        cancelPendingTimers()
        disconnectCurrentPeripheral()
        let wasConnecting = lastReportedState == .connecting
        roundActive = false
        isConnecting = false
        isReading = false
        if wasConnecting {
            // 不残留 CONNECTING：被系统挂起/用户离开页面时落一个可识别终态。
            report(.readIncomplete, "本轮已取消（应用进入后台或离开页面）")
        }
    }

    private func beginRead() {
        guard let peripheral = peripheral, let characteristic = readCharacteristic else { return }
        isReading = true
        readStartedAt = Date()
        peripheral.readValue(for: characteristic)
        let workItem = DispatchWorkItem { [weak self] in
            guard let self = self, self.isReading else { return }
            self.isReading = false
            let outcome = GatewayReadOutcome(
                state: .readIncomplete,
                reason: nil,
                snapshot: nil,
                actualBytes: 0,
                expectedBytes: nil,
                detail: "读取超时（\(Int(GatewayDiscoveryPolicy.readTimeoutSeconds)) 秒，未收到 FFE2 回调）"
            )
            self.publish(outcome: outcome)
            self.finishRound()
        }
        readWorkItem = workItem
        DispatchQueue.main.asyncAfter(
            deadline: .now() + GatewayDiscoveryPolicy.readTimeoutSeconds,
            execute: workItem
        )
    }

    // MARK: - 0xA1 绑定列表

    private func writeBindListAfterRead() {
        guard let peripheral = peripheral, let characteristic = writeCharacteristic else {
            delegate?.gatewayClient(self, didWriteBindList: .notAttempted(reason: "缺少 FFE3 写入特征"))
            finishRound()
            return
        }
        let ids = boundDeviceIds()
        if GatewayBindList.capacityState(boundCount: ids.count) != nil {
            report(.bindingCapacityExceeded, GatewayBindList.capacityMessage)
            delegate?.gatewayClient(self, didWriteBindList: .rejected(reason: "绑定超过 9 台，不写入"))
            finishRound()
            return
        }
        switch GatewayBindList.makePayload(deviceIds: ids) {
        case .failure(let failure):
            let reason: String
            switch failure {
            case .noBoundDevice:
                reason = "没有绑定设备"
            case .capacityExceeded:
                reason = "绑定超过 9 台"
            case .invalidDeviceId:
                reason = "设备 ID 非法"
            }
            delegate?.gatewayClient(self, didWriteBindList: .notAttempted(reason: reason))
            finishRound()
        case .success(let payload):
            let properties = characteristic.properties
            let type: CBCharacteristicWriteType
            if properties.contains(.write) {
                type = .withResponse
            } else if properties.contains(.writeWithoutResponse) {
                type = .withoutResponse
            } else {
                delegate?.gatewayClient(self, didWriteBindList: .rejected(reason: "FFE3 不支持写入"))
                finishRound()
                return
            }

            let limit = peripheral.maximumWriteValueLength(for: type)
            guard GatewayBindList.fitsWriteLimit(payloadBytes: payload.count, maximumWriteValueLength: limit) else {
                delegate?.gatewayClient(
                    self,
                    didWriteBindList: .rejected(reason: "需要 \(payload.count) B，当前写入类型上限 \(limit) B")
                )
                finishRound()
                return
            }

            if type == .withResponse {
                let workItem = DispatchWorkItem { [weak self] in
                    guard let self = self else { return }
                    self.delegate?.gatewayClient(self, didWriteBindList: .failed(reason: "写入超时"))
                    self.finishRound()
                }
                writeWorkItem = workItem
                DispatchQueue.main.asyncAfter(
                    deadline: .now() + GatewayDiscoveryPolicy.writeTimeoutSeconds,
                    execute: workItem
                )
            }
            peripheral.writeValue(Data(payload), for: characteristic, type: type)
            pendingWriteBytes = payload.count
            AppLog.ble.info("bind list write type=\(type == .withResponse ? "withResponse" : "withoutResponse") bytes=\(payload.count) limit=\(limit)")

            if type == .withoutResponse {
                // 无响应写没有回调：只记录“已发送”，不宣称网关已确认。
                delegate?.gatewayClient(self, didWriteBindList: .sentWithoutResponse(bytes: payload.count))
                finishRound()
            }
        }
    }

    // MARK: - 轮次收尾

    private func publish(outcome: GatewayReadOutcome) {
        let elapsed = readStartedAt.map { Int(Date().timeIntervalSince($0) * 1000) } ?? 0
        let suffixText = pendingIdentifier.map { suffix($0) } ?? "-"
        let diagnostics = GatewayReadDiagnostics.make(
            outcome: outcome,
            elapsedMilliseconds: elapsed,
            peripheralSuffix: suffixText
        )
        report(outcome.state, outcome.detail)
        AppLog.ble.info("\(diagnostics.logLine)")
        delegate?.gatewayClient(self, didFinish: outcome, diagnostics: diagnostics, receivedAt: Date())
    }

    private func report(_ state: GatewayLinkState, _ detail: String) {
        lastReportedState = state
        delegate?.gatewayClient(
            self,
            didChange: GatewayRuntimeStatus(state: state, detail: detail, updatedAt: Date())
        )
    }

    private func finishRound() {
        cancelPendingTimers()
        roundActive = false
        isConnecting = false
        isReading = false
        readStartedAt = nil
        if let peripheral = self.peripheral {
            let identifier = self.pendingIdentifier ?? peripheral.identifier.uuidString
            AppLog.ble.info("round finished id=\(self.suffix(identifier))")
        }
        disconnectCurrentPeripheral()
    }

    private func cancelPendingTimers() {
        connectWorkItem?.cancel()
        connectWorkItem = nil
        readWorkItem?.cancel()
        readWorkItem = nil
        writeWorkItem?.cancel()
        writeWorkItem = nil
    }

    // MARK: - 蓝牙就绪前的排队

    private func schedulePendingActionTimeout() {
        pendingActionTimeout?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self = self, let action = self.pendingAction else { return }
            self.pendingAction = nil
            switch action {
            case .scan:
                self.delegate?.gatewayClient(self, didUpdateScan: .scanFailed)
                AppLog.ble.info("pending scan timed out before central poweredOn")
            case .read:
                self.report(.readIncomplete, "蓝牙状态未就绪（10 秒超时）")
                AppLog.ble.info("pending read timed out before central poweredOn")
            }
        }
        pendingActionTimeout = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: workItem)
    }

    private func cancelPendingAction() {
        pendingAction = nil
        pendingActionTimeout?.cancel()
        pendingActionTimeout = nil
    }

    private func performPendingAction() {
        pendingActionTimeout?.cancel()
        pendingActionTimeout = nil
        guard let action = pendingAction else { return }
        pendingAction = nil
        switch action {
        case .scan(let filterByService):
            performScan(filterByService: filterByService)
        case .read(let identifier):
            performReadRound(identifier: identifier)
        }
    }

    /// 状态变为不可用/无权限时，把排队中的动作落成一个明确终态。
    private func failPendingAction(
        readState: GatewayLinkState,
        detail: String,
        scanStatus: GatewayScanStatus
    ) {
        let action = pendingAction
        cancelPendingAction()
        switch action {
        case .scan:
            delegate?.gatewayClient(self, didUpdateScan: scanStatus)
        case .read, .none:
            report(readState, detail)
        }
    }

    private func disconnectCurrentPeripheral() {
        guard let peripheral = peripheral else { return }
        peripheral.delegate = nil
        if central?.state == .poweredOn {
            central?.cancelPeripheralConnection(peripheral)
        }
        self.peripheral = nil
        readCharacteristic = nil
        writeCharacteristic = nil
    }

    private func suffix(_ identifier: String) -> String {
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count >= 4 ? String(trimmed.suffix(4)) : trimmed
    }
}

// MARK: - CBCentralManagerDelegate

extension BleGatewayClient: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            AppLog.ble.info("central poweredOn")
            // 冷启动：执行排队中的扫描/读取，而不是让它们以“蓝牙关闭”结束。
            performPendingAction()
        case .unauthorized:
            failPendingAction(
                readState: .permissionDenied,
                detail: "蓝牙权限未授予",
                scanStatus: .permissionDenied
            )
            suspend()
        case .poweredOff:
            failPendingAction(
                readState: .bluetoothOff,
                detail: "蓝牙未开启",
                scanStatus: .bluetoothOff
            )
            suspend()
        case .unsupported:
            failPendingAction(
                readState: .bluetoothOff,
                detail: "当前设备不支持蓝牙",
                scanStatus: .scanFailed
            )
            suspend()
        case .resetting, .unknown:
            break
        @unknown default:
            break
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        guard isScanning else { return }
        let identifier = peripheral.identifier.uuidString
        discoveredPeripherals[identifier] = peripheral

        let advertisedServices = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let advertises = advertisedServices.contains(serviceUUID)
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
        let candidate = GatewayCandidate(
            identifier: identifier,
            name: name,
            rssi: RSSI.intValue,
            advertisesService: advertises
        )
        discoveredCandidates[identifier] = candidate
        delegate?.gatewayClient(
            self,
            didDiscover: GatewayCandidateRanking.rank(Array(discoveredCandidates.values))
        )
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard roundActive else { return }
        report(.connectFailed, "连接失败：\(error?.localizedDescription ?? "未知原因")")
        finishRound()
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard roundActive else {
            central.cancelPeripheralConnection(peripheral)
            return
        }
        connectWorkItem?.cancel()
        connectWorkItem = nil
        isConnecting = false
        peripheral.discoverServices([serviceUUID])
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard roundActive else { return }
        if isReading {
            isReading = false
            let outcome = GatewayReadOutcome(
                state: .readIncomplete,
                reason: nil,
                snapshot: nil,
                actualBytes: 0,
                expectedBytes: nil,
                detail: "读取过程中连接断开：\(error?.localizedDescription ?? "未知原因")"
            )
            publish(outcome: outcome)
        } else if isConnecting {
            isConnecting = false
            report(.connectFailed, "连接被断开：\(error?.localizedDescription ?? "未知原因")")
        }
        finishRound()
    }
}

// MARK: - CBPeripheralDelegate

extension BleGatewayClient: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard roundActive else { return }
        if let error = error {
            report(.connectFailed, "服务发现失败：\(error.localizedDescription)")
            finishRound()
            return
        }
        guard let service = peripheral.services?.first(where: { $0.uuid == serviceUUID }) else {
            report(.connectFailed, "网关未提供 FFE0 服务")
            finishRound()
            return
        }
        peripheral.discoverCharacteristics([readUUID, writeUUID], for: service)
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        guard roundActive else { return }
        if let error = error {
            report(.connectFailed, "特征发现失败：\(error.localizedDescription)")
            finishRound()
            return
        }
        let characteristics = service.characteristics ?? []
        readCharacteristic = characteristics.first { $0.uuid == readUUID }
        writeCharacteristic = characteristics.first { $0.uuid == writeUUID }
        guard readCharacteristic != nil else {
            report(.connectFailed, "网关缺少 FFE2 读取特征")
            finishRound()
            return
        }
        beginRead()
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard roundActive, characteristic.uuid == readUUID else { return }
        readWorkItem?.cancel()
        readWorkItem = nil
        isReading = false

        if let error = error {
            let outcome = GatewayReadOutcome(
                state: .readIncomplete,
                reason: nil,
                snapshot: nil,
                actualBytes: characteristic.value?.count ?? 0,
                expectedBytes: nil,
                detail: "读取失败：\(error.localizedDescription)"
            )
            publish(outcome: outcome)
            writeBindListAfterRead()
            return
        }

        let bytes = [UInt8](characteristic.value ?? Data())
        let outcome = GatewayReadEvaluator.evaluateReadCallback(bytes)
        publish(outcome: outcome)
        // 读取回调已经发生：成功/占位/拒绝都按当前绑定列表写一次。
        writeBindListAfterRead()
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard characteristic.uuid == writeUUID else { return }
        writeWorkItem?.cancel()
        writeWorkItem = nil
        if let error = error {
            delegate?.gatewayClient(
                self,
                didWriteBindList: .failed(reason: error.localizedDescription)
            )
        } else {
            delegate?.gatewayClient(self, didWriteBindList: .sentWithResponse(bytes: pendingWriteBytes))
        }
        pendingWriteBytes = 0
        finishRound()
    }
}
