import XCTest
@testable import AiShouHuCore

/// 上传状态持久化（与 Android 同名键）。
final class UploadStatusTests: XCTestCase {

    func testCodecRoundTripUsesAndroidKeyNames() {
        let store = InMemoryKeyValueStore()
        let codec = KeyValueUploadStatusStore(store: store)
        codec.saveStatus(
            UploadStatusSnapshot(
                pendingCount: 7,
                lastStatus: "RETRYING",
                blockedReason: "AUTH_REJECTED",
                blockedAt: 1_700_000_000,
                lastAttemptAt: 99
            )
        )
        XCTAssertEqual(store.integer(forKey: "upload_pending_count"), 7)
        XCTAssertEqual(store.string(forKey: "upload_last_status"), "RETRYING")
        XCTAssertEqual(store.string(forKey: "upload_blocked_reason"), "AUTH_REJECTED")
        XCTAssertEqual(store.integer(forKey: "upload_blocked_at"), 1_700_000_000)

        let loaded = codec.loadStatus()
        XCTAssertEqual(loaded.pendingCount, 7)
        XCTAssertEqual(loaded.lastStatus, "RETRYING")
        XCTAssertEqual(loaded.blockedReason, "AUTH_REJECTED")
        XCTAssertEqual(loaded.blockedAt, 1_700_000_000)
        XCTAssertEqual(loaded.lastAttemptAt, 0)
    }

    func testDefaultSnapshotIsNotBlocked() {
        let codec = KeyValueUploadStatusStore(store: InMemoryKeyValueStore())
        let snapshot = codec.loadStatus()
        XCTAssertEqual(snapshot.pendingCount, 0)
        XCTAssertEqual(snapshot.lastStatus, "")
        XCTAssertFalse(snapshot.isBlocked)
        XCTAssertEqual(snapshot.displayStatus, "尚无上传")
    }

    func testDisplayStatusIsExplicitAboutAcceptance() {
        XCTAssertEqual(UploadStatusSnapshot(pendingCount: 0, lastStatus: "OK").displayStatus, "HTTP 受理")
        XCTAssertEqual(UploadStatusSnapshot(pendingCount: 3, lastStatus: "RETRYING").displayStatus, "等待重试")
        XCTAssertEqual(
            UploadStatusSnapshot(pendingCount: 3, blockedReason: UploadStatusCodes.authRejected).displayStatus,
            "已被拒绝（认证/权限）"
        )
        XCTAssertEqual(
            UploadStatusSnapshot(pendingCount: 3, blockedReason: UploadStatusCodes.requestRejected).displayStatus,
            "已被拒绝（请求）"
        )
    }
}
