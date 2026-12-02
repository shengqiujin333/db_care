import XCTest
@testable import AiShouHuCore

/// 上传编排：门控、幂等、取批、分类、退避、park/reset（IOS-UPL-01）。
final class UploadCoordinatorTests: XCTestCase {
    private var clock: Int64 = 1_000_000
    private var outboxStore: InMemoryUploadOutboxStore!
    private var outbox: UploadOutbox!
    private var transport: FakeUploadTransport!
    private var statusStore: MemoryUploadStatusStore!
    private var gate: FakeUploadGate!
    private var coordinator: UploadCoordinator!

    override func setUp() {
        super.setUp()
        clock = 1_000_000
        outboxStore = InMemoryUploadOutboxStore()
        outbox = UploadOutbox(store: outboxStore, now: { self.clock })
        transport = FakeUploadTransport()
        statusStore = MemoryUploadStatusStore()
        gate = FakeUploadGate()
        coordinator = makeCoordinator()
    }

    private func makeCoordinator() -> UploadCoordinator {
        return UploadCoordinator(
            outbox: outbox,
            transport: transport,
            gate: gate,
            statusStore: statusStore,
            now: { self.clock }
        )
    }

    func testGateClosedPreventsEnqueueAndUpload() {
        gate.guardActive = false
        gate.phone = "13800000000"
        XCTAssertFalse(coordinator.enqueue(deviceId: "01020304", time: 1, temperature: 20, humidity: 50))
        XCTAssertEqual(outbox.pendingCount(), 0)

        var cycle: UploadCycleResult?
        coordinator.uploadPendingOnce { cycle = $0 }
        XCTAssertEqual(cycle?.skipped, "gate_closed")
        XCTAssertTrue(transport.requests.isEmpty)
    }

    func testEmptyPhoneAlsoClosesGate() {
        gate.guardActive = true
        gate.phone = "   "
        XCTAssertFalse(coordinator.isGateOpen)
        XCTAssertFalse(coordinator.enqueue(deviceId: "01020304", time: 1, temperature: 20, humidity: 50))
        XCTAssertTrue(transport.requests.isEmpty)
    }

    func testAcceptedUploadDeletesRowsAndReportsOk() {
        gate.guardActive = true
        gate.phone = "13800000000"
        transport.nextResult = .http(status: 200)

        XCTAssertTrue(coordinator.enqueue(deviceId: "01020304", time: 1_700_000_000, temperature: 23.1, humidity: 36))
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertEqual(transport.requests.first?.readings.first?.devId, "01020304")
        XCTAssertEqual(outbox.pendingCount(), 0, "2xx 后删除已确认行")
        XCTAssertEqual(coordinator.currentSnapshot.lastStatus, "OK")
    }

    func testEnqueueIsIdempotentWhileRowIsStillPending() {
        gate.guardActive = true
        gate.phone = "13800000000"
        transport.nextResult = .networkFailure("timeout")

        XCTAssertTrue(coordinator.enqueue(deviceId: "01020304", time: 100, temperature: 20, humidity: 50))
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertEqual(outbox.pendingCount(), 1)

        // 未到期前重复入队：不新增行、不重复上传（幂等键仍在待发箱里）。
        XCTAssertFalse(coordinator.enqueue(deviceId: "01020304", time: 100, temperature: 99, humidity: 99))
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertEqual(outbox.pendingCount(), 1)
        XCTAssertEqual(outboxStore.row(deviceId: "01020304", time: 100)?.temperature, 20)
    }

    func testRetryableFailureBacksOffAndExcludesUntilDue() {
        gate.guardActive = true
        gate.phone = "13800000000"
        transport.nextResult = .networkFailure("timeout")

        XCTAssertTrue(coordinator.enqueue(deviceId: "01020304", time: 100, temperature: 20, humidity: 50))
        XCTAssertEqual(transport.requests.count, 1)
        let row = try? XCTUnwrap(outboxStore.row(deviceId: "01020304", time: 100))
        XCTAssertEqual(row?.attempts, 1)
        XCTAssertEqual(row?.nextAttemptAt, clock + 60)
        XCTAssertEqual(coordinator.currentSnapshot.lastStatus, "RETRYING")
        XCTAssertEqual(outbox.pendingCount(), 1, "可重试失败保留数据")

        var skipped: UploadCycleResult?
        coordinator.uploadPendingOnce { skipped = $0 }
        XCTAssertEqual(skipped?.skipped, "empty", "未到退避时间不取行")
        XCTAssertEqual(transport.requests.count, 1)
    }

    func testRetryAfterBackoffUsesSameKey() {
        gate.guardActive = true
        gate.phone = "13800000000"
        transport.nextResult = .networkFailure("timeout")
        _ = coordinator.enqueue(deviceId: "01020304", time: 100, temperature: 20, humidity: 50)

        clock += 60
        transport.nextResult = .http(status: 200)
        coordinator.triggerUpload()
        XCTAssertEqual(transport.requests.count, 2)
        XCTAssertEqual(transport.requests[1].readings.first?.time, 100, "重试沿用原键与原时间")
        XCTAssertEqual(outbox.pendingCount(), 0)
    }

    func testAuthRejectionParksRowsAndPausesGlobally() {
        gate.guardActive = true
        gate.phone = "13800000000"
        transport.nextResult = .http(status: 401)

        XCTAssertTrue(coordinator.enqueue(deviceId: "01020304", time: 100, temperature: 20, humidity: 50))
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertEqual(outbox.pendingCount(), 1, "401 保留数据")
        XCTAssertTrue(coordinator.isBlocked)
        let snapshot = coordinator.currentSnapshot
        XCTAssertEqual(snapshot.blockedReason, "AUTH_REJECTED")
        XCTAssertEqual(snapshot.blockedAt, clock)
        XCTAssertEqual(snapshot.lastStatus, "401")
        XCTAssertEqual(outboxStore.row(deviceId: "01020304", time: 100)?.attempts, UploadPolicy.maxAttempts)

        var blocked: UploadCycleResult?
        coordinator.uploadPendingOnce { blocked = $0 }
        XCTAssertEqual(blocked?.skipped, "blocked")
        XCTAssertEqual(transport.requests.count, 1, "阻塞期间不发请求")

        // 入队新数据仍允许，但不触发上传
        XCTAssertTrue(coordinator.enqueue(deviceId: "01020304", time: 200, temperature: 21, humidity: 51))
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertEqual(outbox.pendingCount(), 2)
    }

    func testRequestRejectionAlsoParksAndBlocks() {
        gate.guardActive = true
        gate.phone = "13800000000"
        transport.nextResult = .http(status: 400)
        _ = coordinator.enqueue(deviceId: "01020304", time: 100, temperature: 20, humidity: 50)
        XCTAssertEqual(coordinator.currentSnapshot.blockedReason, "REQUEST_REJECTED")
        XCTAssertTrue(coordinator.isBlocked)
    }

    func testManualRetryClearsBlockAndRestoresRows() {
        gate.guardActive = true
        gate.phone = "13800000000"
        transport.nextResult = .http(status: 403)
        _ = coordinator.enqueue(deviceId: "01020304", time: 100, temperature: 20, humidity: 50)
        XCTAssertTrue(coordinator.isBlocked)

        transport.nextResult = .http(status: 200)
        coordinator.retryBlockedNow()
        XCTAssertFalse(coordinator.isBlocked)
        XCTAssertEqual(coordinator.currentSnapshot.blockedReason, "")
        XCTAssertEqual(coordinator.currentSnapshot.lastStatus, "OK")
        XCTAssertEqual(outbox.pendingCount(), 0)
        XCTAssertEqual(transport.requests.count, 2)
    }

    func testBatchLimitIsFiftyRows() {
        gate.guardActive = true
        gate.phone = "13800000000"
        for index in 0..<51 {
            outbox.enqueue(deviceId: "01020304", time: Int64(index + 1), temperature: 20, humidity: 50)
        }
        transport.nextResult = .http(status: 200)
        var cycle: UploadCycleResult?
        coordinator.uploadPendingOnce { cycle = $0 }
        XCTAssertEqual(cycle?.uploaded, 50)
        XCTAssertEqual(transport.requests.first?.readings.count, 50)
        XCTAssertEqual(outbox.pendingCount(), 1)
    }

    func testTwentyAttemptsStopAutomaticRetry() {
        gate.guardActive = true
        gate.phone = "13800000000"
        transport.nextResult = .networkFailure("timeout")
        _ = coordinator.enqueue(deviceId: "01020304", time: 100, temperature: 20, humidity: 50)

        for _ in 0..<19 {
            clock = outboxStore.row(deviceId: "01020304", time: 100)?.nextAttemptAt ?? clock
            coordinator.triggerUpload()
        }
        XCTAssertEqual(outboxStore.row(deviceId: "01020304", time: 100)?.attempts, 20)
        let requestsBefore = transport.requests.count
        clock += 10_000
        coordinator.triggerUpload()
        XCTAssertEqual(transport.requests.count, requestsBefore, "达到 20 次后不再自动重试")
        XCTAssertEqual(outbox.pendingCount(), 1, "达到上限的行保留")

        transport.nextResult = .http(status: 200)
        coordinator.retryBlockedNow()
        XCTAssertEqual(outbox.pendingCount(), 0, "手动重试可恢复已到上限的行")
    }

    func testBlockedStateSurvivesNewCoordinatorInstance() {
        gate.guardActive = true
        gate.phone = "13800000000"
        transport.nextResult = .http(status: 401)
        _ = coordinator.enqueue(deviceId: "01020304", time: 100, temperature: 20, humidity: 50)

        let second = makeCoordinator()
        XCTAssertTrue(second.isBlocked)
        XCTAssertEqual(second.currentSnapshot.blockedReason, "AUTH_REJECTED")
        var skipped: UploadCycleResult?
        second.uploadPendingOnce { skipped = $0 }
        XCTAssertEqual(skipped?.skipped, "blocked")
    }

    func testBusyGuardPreventsConcurrentRequests() {
        gate.guardActive = true
        gate.phone = "13800000000"
        transport.autoComplete = false
        outbox.enqueue(deviceId: "01020304", time: 1, temperature: 20, humidity: 50)
        coordinator.uploadPendingOnce()
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertEqual(transport.pendingCompletion != nil, true)

        var skipped: UploadCycleResult?
        coordinator.uploadPendingOnce { skipped = $0 }
        XCTAssertEqual(skipped?.skipped, "busy")

        transport.finish(.http(status: 200))
        XCTAssertEqual(outbox.pendingCount(), 0)
    }
}

// MARK: - 测试替身

final class FakeUploadTransport: UploadTransport {
    var requests: [UploadRequest] = []
    var nextResult: UploadAttemptResult = .http(status: 200)
    var autoComplete = true
    private(set) var pendingCompletion: ((UploadAttemptResult) -> Void)?
    private(set) var cancelCount = 0

    func upload(_ request: UploadRequest, completion: @escaping (UploadAttemptResult) -> Void) {
        requests.append(request)
        if autoComplete {
            completion(nextResult)
        } else {
            pendingCompletion = completion
        }
    }

    func finish(_ result: UploadAttemptResult) {
        let completion = pendingCompletion
        pendingCompletion = nil
        completion?(result)
    }

    func cancel() {
        cancelCount += 1
    }
}

final class FakeUploadGate: UploadGate {
    var guardActive = false
    var phone = ""
    var gatewayMac = "A1B2C3D4E5F6"
}

final class MemoryUploadStatusStore: UploadStatusStore {
    private var snapshot = UploadStatusSnapshot()

    func loadStatus() -> UploadStatusSnapshot {
        return snapshot
    }

    func saveStatus(_ snapshot: UploadStatusSnapshot) {
        self.snapshot = snapshot
    }
}
