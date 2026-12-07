import XCTest
@testable import AiShouHuCore

/// episode 持久化：损坏/过期清理、9 台淘汰、守护边界清理（只清 key 保留 floor）。
final class AlarmEpisodeStoreTests: XCTestCase {
    private var store: InMemoryKeyValueStore!
    private var episodes: AlarmEpisodeStore!
    private let now: Int64 = 1_700_000_000_000

    override func setUp() {
        super.setUp()
        store = InMemoryKeyValueStore()
        episodes = AlarmEpisodeStore(store: store)
    }

    private func state(key: String?, alarmed: Bool = false, last: Int64 = 0, updated: Int64? = nil) -> AlarmEpisodeTracker.State {
        return AlarmEpisodeTracker.State(
            episodeKey: key,
            episodeAlarmed: alarmed,
            lastSideEffectAt: last,
            updatedAt: updated ?? now
        )
    }

    func testLoadSaveRoundTrip() {
        let value = state(key: "THRESHOLD|234|358", alarmed: true, last: now - 1000)
        episodes.save(deviceId: "01020304", state: value)
        XCTAssertEqual(episodes.load(deviceId: "01020304", nowMilliseconds: now), value)
        XCTAssertEqual(store.string(forKey: "alarm_episode_01020304"), AlarmEpisodeTracker.encode(value))
    }

    func testCorruptedEntryIsRemovedAndTreatedAsEmpty() {
        store.setString("garbage", forKey: "alarm_episode_01020304")
        XCTAssertNil(episodes.load(deviceId: "01020304", nowMilliseconds: now))
        XCTAssertNil(store.string(forKey: "alarm_episode_01020304"))
    }

    func testExpiredEntryIsRemovedAndTreatedAsEmpty() {
        let old = state(key: "DROP|1|2", alarmed: true, last: now - 1, updated: now - 24 * 60 * 60 * 1000 - 1)
        episodes.save(deviceId: "01020304", state: old)
        XCTAssertNil(episodes.load(deviceId: "01020304", nowMilliseconds: now))
        XCTAssertNil(store.string(forKey: "alarm_episode_01020304"))
    }

    func testClearEpisodesResetsKeysButKeepsFloor() {
        episodes.save(
            deviceId: "01020304",
            state: state(key: "THRESHOLD|234|358", alarmed: true, last: now - 1000)
        )
        store.setString("broken", forKey: "alarm_episode_A1B2C3D4")

        let result = episodes.clearEpisodes(nowMilliseconds: now)
        XCTAssertEqual(result.cleared, 1)
        XCTAssertEqual(result.removed, 1)

        let cleared = episodes.load(deviceId: "01020304", nowMilliseconds: now)
        XCTAssertEqual(cleared?.episodeKey, nil)
        XCTAssertEqual(cleared?.episodeAlarmed, false)
        XCTAssertEqual(cleared?.lastSideEffectAt, now - 1000, "floor 保留")
        XCTAssertNil(store.string(forKey: "alarm_episode_A1B2C3D4"))
    }

    func testPrunesOldestWhenOverNineDevices() {
        for index in 0..<9 {
            let id = String(format: "%08X", index + 1)
            episodes.save(deviceId: id, state: state(key: "DROP|1|1", updated: now + Int64(index)))
        }
        XCTAssertEqual(episodes.allDeviceIds().count, 9)

        episodes.save(deviceId: "0000000A", state: state(key: "DROP|2|2", updated: now + 100))
        XCTAssertEqual(episodes.allDeviceIds().count, 9, "键数量有界")
        XCTAssertFalse(episodes.allDeviceIds().contains("00000001"), "最旧的一条被淘汰")
        XCTAssertTrue(episodes.allDeviceIds().contains("0000000A"))
    }

    func testCorruptedEntryIsPrunedFirst() {
        for index in 0..<9 {
            let id = String(format: "%08X", index + 1)
            episodes.save(deviceId: id, state: state(key: "DROP|1|1", updated: now + Int64(index)))
        }
        store.setString("broken", forKey: "alarm_episode_00000005")

        episodes.save(deviceId: "0000000A", state: state(key: "DROP|2|2", updated: now + 100))
        XCTAssertFalse(episodes.allDeviceIds().contains("00000005"))
        XCTAssertEqual(episodes.allDeviceIds().count, 9)
    }
}
