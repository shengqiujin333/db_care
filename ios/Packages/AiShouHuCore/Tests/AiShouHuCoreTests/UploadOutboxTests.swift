import XCTest
import SQLite3
@testable import AiShouHuCore

/// IOS-UPL-01 的本地待发箱面：幂等入队、到期取批、失败退避、park/reset 与降级。
final class UploadOutboxTests: XCTestCase {
    private var temp: TempDatabase!
    private var store: SQLiteStore!
    private var clock: Int64 = 1_000_000

    override func setUpWithError() throws {
        temp = try TempDatabase()
        store = try temp.openStore()
        clock = 1_000_000
    }

    override func tearDownWithError() throws {
        store = nil
        temp.remove()
        temp = nil
    }

    private func makeOutbox() -> UploadOutbox {
        let adapter = SQLiteUploadOutboxStore(store: store)
        return UploadOutbox(store: adapter, now: { self.clock })
    }

    func testEnqueueIsIdempotentPerDeviceAndTime() {
        let outbox = makeOutbox()
        XCTAssertTrue(outbox.enqueue(deviceId: "01020304", time: 100, temperature: 20.0, humidity: 50.0))
        XCTAssertFalse(outbox.enqueue(deviceId: "01020304", time: 100, temperature: 99.0, humidity: 99.0))
        XCTAssertEqual(outbox.pendingCount(), 1)

        let row = outbox.dueBatch().first
        XCTAssertEqual(row?.temperature, 20.0, "幂等入队不得改写既有行的值")
        XCTAssertEqual(row?.attempts, 0)
        XCTAssertEqual(row?.nextAttemptAt, 0)
        XCTAssertEqual(outbox.dueBatch().count, 1)
    }

    func testDueBatchRespectsLimitAndOrder() {
        let outbox = makeOutbox()
        XCTAssertTrue(outbox.enqueue(deviceId: "01020304", time: 300, temperature: 3.0, humidity: 3.0))
        XCTAssertTrue(outbox.enqueue(deviceId: "01020304", time: 100, temperature: 1.0, humidity: 1.0))
        XCTAssertTrue(outbox.enqueue(deviceId: "A1B2C3D4", time: 200, temperature: 2.0, humidity: 2.0))

        let batch = outbox.dueBatch(maxAttempts: UploadPolicy.maxAttempts, limit: 2)
        XCTAssertEqual(batch.map { $0.time }, [100, 200], "按 (next_attempt_at, time, device_id) 升序取批")
        XCTAssertEqual(outbox.pendingCount(), 3)
        XCTAssertTrue(outbox.dueBatch(maxAttempts: 20, limit: 0).isEmpty)
        XCTAssertTrue(outbox.dueBatch(maxAttempts: 0, limit: 10).isEmpty)
    }

    func testFailureIncrementsAttemptsAndBacksOff() throws {
        let outbox = makeOutbox()
        XCTAssertTrue(outbox.enqueue(deviceId: "01020304", time: 100, temperature: 20.0, humidity: 50.0))
        var row = try XCTUnwrap(outbox.dueBatch().first)

        let expectedBackoff: [Int64] = [60, 120, 240, 480, 960, 1_800, 1_800]
        for (index, backoff) in expectedBackoff.enumerated() {
            row = outbox.markFailed(row)
            XCTAssertEqual(row.attempts, index + 1)
            XCTAssertEqual(row.nextAttemptAt, clock + backoff, "第 \(index + 1) 次失败退避必须是 \(backoff) s")
            XCTAssertTrue(
                outbox.dueBatch().isEmpty,
                "退避未到期不得再次取到该行"
            )
            clock = row.nextAttemptAt
        }
        XCTAssertEqual(outbox.dueBatch().first?.attempts, 7)
    }

    func testAckRemovesRowAndKeepsOthers() throws {
        let outbox = makeOutbox()
        XCTAssertTrue(outbox.enqueue(deviceId: "01020304", time: 100, temperature: 20.0, humidity: 50.0))
        XCTAssertTrue(outbox.enqueue(deviceId: "01020304", time: 200, temperature: 21.0, humidity: 51.0))

        let row = try XCTUnwrap(outbox.dueBatch().first)
        outbox.ack(row)

        XCTAssertEqual(outbox.pendingCount(), 1)
        XCTAssertEqual(outbox.dueBatch().first?.time, 200)
        XCTAssertNil(store.outboxRow(deviceId: "01020304", time: 100))
    }

    func testParkKeepsRowAndResetRestoresManualRetry() throws {
        let outbox = makeOutbox()
        XCTAssertTrue(outbox.enqueue(deviceId: "01020304", time: 100, temperature: 20.0, humidity: 50.0))
        let row = try XCTUnwrap(outbox.dueBatch().first)

        outbox.park(row, maxAttempts: UploadPolicy.maxAttempts)
        XCTAssertEqual(outbox.pendingCount(), 1, "park 必须保留行")
        XCTAssertEqual(store.outboxRow(deviceId: "01020304", time: 100)?.attempts, UploadPolicy.maxAttempts)
        XCTAssertTrue(outbox.dueBatch().isEmpty, "达到上限的行不再自动重试")

        outbox.resetForManualRetry()
        XCTAssertEqual(store.outboxRow(deviceId: "01020304", time: 100)?.attempts, 0)
        XCTAssertEqual(store.outboxRow(deviceId: "01020304", time: 100)?.nextAttemptAt, 0)
        XCTAssertEqual(outbox.dueBatch().count, 1, "手动重试后恢复为可自动重试")
    }

    func testBackoffSequenceIsBoundedAtThirtyMinutes() {
        XCTAssertEqual(UploadPolicy.backoffSeconds(afterAttempt: 1), 60)
        XCTAssertEqual(UploadPolicy.backoffSeconds(afterAttempt: 2), 120)
        XCTAssertEqual(UploadPolicy.backoffSeconds(afterAttempt: 3), 240)
        XCTAssertEqual(UploadPolicy.backoffSeconds(afterAttempt: 4), 480)
        XCTAssertEqual(UploadPolicy.backoffSeconds(afterAttempt: 5), 960)
        XCTAssertEqual(UploadPolicy.backoffSeconds(afterAttempt: 6), 1_800)
        XCTAssertEqual(UploadPolicy.backoffSeconds(afterAttempt: 19), 1_800)
        XCTAssertEqual(UploadPolicy.maxAttempts, 20)
        XCTAssertEqual(UploadPolicy.maxBatchRows, 50)
    }

    func testMemoryStoreDegradesWhenInsertFails() {
        let store = InMemoryUploadOutboxStore()
        store.insertResult = false
        let outbox = UploadOutbox(store: store, now: { 1_000 })
        XCTAssertFalse(outbox.enqueue(deviceId: "01020304", time: 100, temperature: 20.0, humidity: 50.0))
        XCTAssertEqual(outbox.pendingCount(), 0)
        XCTAssertTrue(outbox.dueBatch().isEmpty)
    }

    func testMissingOutboxTableDegradesWithoutCrash() throws {
        var handle: OpaquePointer?
        guard sqlite3_open(temp.url.path, &handle) == SQLITE_OK, let handle = handle else {
            return XCTFail("测试辅助：无法打开数据库")
        }
        defer { sqlite3_close(handle) }
        XCTAssertEqual(
            sqlite3_exec(handle, "DROP TABLE \(SQLiteStore.tablePendingUploads)", nil, nil, nil),
            SQLITE_OK
        )

        let outbox = makeOutbox()
        XCTAssertFalse(outbox.enqueue(deviceId: "01020304", time: 100, temperature: 20.0, humidity: 50.0))
        XCTAssertTrue(outbox.dueBatch().isEmpty)
        XCTAssertEqual(outbox.pendingCount(), 0)
        outbox.resetForManualRetry()
        XCTAssertNil(store.outboxRow(deviceId: "01020304", time: 100))
    }
}
