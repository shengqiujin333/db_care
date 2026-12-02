import Foundation

public struct UploadCycleResult: Equatable {
    public let attempted: Int
    public let uploaded: Int
    public let failed: Int
    /// 未执行原因：gate_closed / blocked / busy / empty / empty_payload
    public let skipped: String?

    public init(attempted: Int, uploaded: Int, failed: Int, skipped: String?) {
        self.attempted = attempted
        self.uploaded = uploaded
        self.failed = failed
        self.skipped = skipped
    }
}

/// 上传门控：守护运行中且 `registerphone` 非空（与 Android `PrefsUploadGate` 一致）。
public protocol UploadGate: AnyObject {
    var guardActive: Bool { get }
    var phone: String { get }
    var gatewayMac: String { get }
}

public protocol UploadTransport: AnyObject {
    func upload(_ request: UploadRequest, completion: @escaping (UploadAttemptResult) -> Void)
    func cancel()
}

/// 云上传编排（移植 Android `CloudUploadRepository`）：
/// 门控 → 幂等入队 → 到期取批（≤50 行、attempts<20）→ 成功删除 / 可重试退避 / 永久拒绝 park+全局暂停。
/// 失败不抛出到界面，也不阻塞 BLE/MQTT/展示。
public final class UploadCoordinator {
    public enum Skip: String {
        case gateClosed = "gate_closed"
        case blocked
        case busy
        case empty
        case emptyPayload = "empty_payload"
    }

    private let outbox: UploadOutbox
    private let transport: UploadTransport
    private let gate: UploadGate
    private let statusStore: UploadStatusStore
    private let now: () -> Int64
    private let onChange: ((UploadStatusSnapshot) -> Void)?

    private let lock = NSLock()
    private var busy = false
    private var snapshot: UploadStatusSnapshot

    public init(
        outbox: UploadOutbox,
        transport: UploadTransport,
        gate: UploadGate,
        statusStore: UploadStatusStore,
        now: @escaping () -> Int64 = { Int64(Date().timeIntervalSince1970) },
        onChange: ((UploadStatusSnapshot) -> Void)? = nil
    ) {
        self.outbox = outbox
        self.transport = transport
        self.gate = gate
        self.statusStore = statusStore
        self.now = now
        self.onChange = onChange
        var loaded = statusStore.loadStatus()
        loaded.pendingCount = outbox.pendingCount()
        self.snapshot = loaded
    }

    public var isGateOpen: Bool {
        return gate.guardActive && !gate.phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var isBlocked: Bool {
        lock.lock()
        defer { lock.unlock() }
        return snapshot.isBlocked
    }

    public var currentSnapshot: UploadStatusSnapshot {
        let pending = outbox.pendingCount()
        lock.lock()
        snapshot.pendingCount = pending
        let copy = snapshot
        lock.unlock()
        return copy
    }

    /// 业务侧入口：门控通过后幂等入队；阻塞期间仍入队但不自动上传。
    @discardableResult
    public func enqueue(deviceId: String, time: Int64, temperature: Double, humidity: Double) -> Bool {
        guard isGateOpen else { return false }
        let enqueued = outbox.enqueue(
            deviceId: deviceId,
            time: time,
            temperature: temperature,
            humidity: humidity
        )
        publishSnapshotIfNeeded(triggerUploadWhenOpen: true)
        return enqueued
    }

    /// 触发一次上传（入队后 / 前台激活 / 网络恢复）。
    public func triggerUpload() {
        uploadPendingOnce(completion: nil)
    }

    /// 取一批到期行上传一次。`completion` 在结束（成功/失败/跳过）时回调，便于测试断言。
    public func uploadPendingOnce(completion: ((UploadCycleResult) -> Void)? = nil) {
        guard isGateOpen else {
            completion?(UploadCycleResult(attempted: 0, uploaded: 0, failed: 0, skipped: Skip.gateClosed.rawValue))
            return
        }
        lock.lock()
        if busy {
            lock.unlock()
            completion?(UploadCycleResult(attempted: 0, uploaded: 0, failed: 0, skipped: Skip.busy.rawValue))
            return
        }
        if snapshot.isBlocked {
            lock.unlock()
            completion?(UploadCycleResult(attempted: 0, uploaded: 0, failed: 0, skipped: Skip.blocked.rawValue))
            return
        }
        busy = true
        lock.unlock()
        runBatch(completion: completion)
    }

    /// 用户手动重试：清除阻塞、恢复被暂停的行（attempts→0），立即触发一次。
    public func retryBlockedNow(completion: ((UploadCycleResult) -> Void)? = nil) {
        lock.lock()
        snapshot.blockedReason = ""
        snapshot.blockedAt = 0
        snapshot.lastStatus = ""
        let snap = snapshot
        lock.unlock()
        statusStore.saveStatus(snap)
        onChange?(snap)
        outbox.resetForManualRetry(maxAttempts: UploadPolicy.maxAttempts)
        uploadPendingOnce(completion: completion)
    }

    /// 待发数刷新（界面进入时调用）。
    public func refreshPendingCount() -> UploadStatusSnapshot {
        return publishSnapshotIfNeeded(triggerUploadWhenOpen: false)
    }

    // MARK: - 内部

    private func runBatch(completion: ((UploadCycleResult) -> Void)?) {
        let batch = outbox.dueBatch(
            maxAttempts: UploadPolicy.maxAttempts,
            limit: UploadPolicy.maxBatchRows
        )
        guard !batch.isEmpty else {
            finishSkipped(.empty, completion: completion)
            return
        }
        guard let request = UploadPayloadBuilder.make(
            phone: gate.phone,
            mac: gate.gatewayMac,
            rows: batch
        ) else {
            finishSkipped(.emptyPayload, completion: completion)
            return
        }
        transport.upload(request) { [weak self] result in
            guard let self = self else { return }
            self.handle(result: result, batch: batch, completion: completion)
        }
    }

    private func handle(
        result: UploadAttemptResult,
        batch: [UploadOutboxRow],
        completion: ((UploadCycleResult) -> Void)?
    ) {
        let attemptAt = now()
        lock.lock()
        snapshot.lastAttemptAt = attemptAt
        var cycle = UploadCycleResult(attempted: batch.count, uploaded: 0, failed: 0, skipped: nil)
        switch result.outcome {
        case .accepted:
            for row in batch { outbox.ack(row) }
            snapshot.lastStatus = UploadStatusCodes.ok
            snapshot.blockedReason = ""
            snapshot.blockedAt = 0
            cycle = UploadCycleResult(attempted: batch.count, uploaded: batch.count, failed: 0, skipped: nil)
        case .retryable:
            for row in batch { outbox.markFailed(row) }
            snapshot.lastStatus = UploadStatusCodes.retrying
            cycle = UploadCycleResult(attempted: batch.count, uploaded: 0, failed: batch.count, skipped: nil)
        case .authRejected, .requestRejected:
            // 永久拒绝：保留全部行并暂停自动上传，直到用户手动重试。
            for row in batch { outbox.park(row) }
            snapshot.blockedReason = result.outcome == .authRejected
                ? UploadStatusCodes.authRejected
                : UploadStatusCodes.requestRejected
            snapshot.blockedAt = attemptAt
            snapshot.lastStatus = result.httpStatus.map(String.init) ?? ""
            cycle = UploadCycleResult(attempted: batch.count, uploaded: 0, failed: batch.count, skipped: nil)
        }
        snapshot.pendingCount = outbox.pendingCount()
        busy = false
        let snap = snapshot
        lock.unlock()
        statusStore.saveStatus(snap)
        onChange?(snap)
        completion?(cycle)
    }

    private func finishSkipped(_ reason: Skip, completion: ((UploadCycleResult) -> Void)?) {
        lock.lock()
        busy = false
        snapshot.pendingCount = outbox.pendingCount()
        let snap = snapshot
        lock.unlock()
        statusStore.saveStatus(snap)
        onChange?(snap)
        completion?(UploadCycleResult(attempted: 0, uploaded: 0, failed: 0, skipped: reason.rawValue))
    }

    @discardableResult
    private func publishSnapshotIfNeeded(triggerUploadWhenOpen: Bool) -> UploadStatusSnapshot {
        lock.lock()
        snapshot.pendingCount = outbox.pendingCount()
        let snap = snapshot
        let blocked = snapshot.isBlocked
        lock.unlock()
        statusStore.saveStatus(snap)
        onChange?(snap)
        if triggerUploadWhenOpen && !blocked && isGateOpen {
            triggerUpload()
        }
        return snap
    }
}
