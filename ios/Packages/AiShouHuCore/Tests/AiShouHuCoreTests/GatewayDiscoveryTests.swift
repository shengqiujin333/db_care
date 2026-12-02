import XCTest
@testable import AiShouHuCore

/// IOS-GW-01 的纯逻辑面：候选去重/排序/展示，以及 180 s 前台节拍。
final class GatewayDiscoveryTests: XCTestCase {

    // MARK: - 候选排序

    func testRanksFfe0FirstThenRssiThenIdentifier() {
        let candidates = [
            GatewayCandidate(identifier: "11111111-0000-0000-0000-00000000000C", name: "C", rssi: -40, advertisesService: false),
            GatewayCandidate(identifier: "22222222-0000-0000-0000-00000000000B", name: "B", rssi: -70, advertisesService: true),
            GatewayCandidate(identifier: "33333333-0000-0000-0000-00000000000A", name: "A", rssi: -50, advertisesService: true),
            GatewayCandidate(identifier: "44444444-0000-0000-0000-00000000000D", name: nil, rssi: -30, advertisesService: false)
        ]
        let ranked = GatewayCandidateRanking.rank(candidates)
        XCTAssertEqual(ranked.map { $0.name ?? "-" }, ["A", "B", "-", "C"])
        XCTAssertEqual(ranked.first?.advertisesService, true)
    }

    func testDuplicatesPreferServiceThenStrongerRssi() {
        let identifier = "AAAA1111-0000-0000-0000-00000000A1B2"
        let candidates = [
            GatewayCandidate(identifier: identifier, name: "old", rssi: -80, advertisesService: false),
            GatewayCandidate(identifier: identifier.lowercased(), name: "weak", rssi: -60, advertisesService: false),
            GatewayCandidate(identifier: identifier, name: "strong", rssi: -55, advertisesService: false),
            GatewayCandidate(identifier: identifier, name: "withService", rssi: -90, advertisesService: true)
        ]
        let ranked = GatewayCandidateRanking.rank(candidates)
        XCTAssertEqual(ranked.count, 1)
        XCTAssertEqual(ranked.first?.name, "withService", "含 FFE0 优先于信号强弱")
        XCTAssertEqual(ranked.first?.identifier, identifier)
    }

    func testEmptyIdentifierIsIgnored() {
        let ranked = GatewayCandidateRanking.rank([
            GatewayCandidate(identifier: "   ", name: "x", rssi: -40, advertisesService: true)
        ])
        XCTAssertTrue(ranked.isEmpty)
    }

    func testDisplayNameAndSuffix() {
        let named = GatewayCandidate(
            identifier: "0F1E2D3C-4B5A-6978-8796-A5B4C3D2E1F0",
            name: "客厅网关",
            rssi: -50,
            advertisesService: true
        )
        XCTAssertEqual(named.displayName, "客厅网关")
        XCTAssertEqual(named.identifierSuffix, "E1F0")

        let unnamed = GatewayCandidate(
            identifier: "0F1E2D3C-4B5A-6978-8796-A5B4C3D2E1F0",
            name: "   ",
            rssi: -50,
            advertisesService: true
        )
        XCTAssertEqual(unnamed.displayName, "网关 E1F0")
    }

    func testScanStatusesAreDistinguishable() {
        XCTAssertTrue(GatewayScanStatus.scanning(filteredByService: true).isScanning)
        XCTAssertEqual(GatewayScanStatus.scanning(filteredByService: true).phase, .scanningFiltered)
        XCTAssertEqual(GatewayScanStatus.scanning(filteredByService: false).phase, .scanningUnfiltered)
        XCTAssertEqual(GatewayScanStatus.bluetoothOff.phase, .bluetoothOff)
        XCTAssertEqual(GatewayScanStatus.permissionDenied.phase, .permissionDenied)
        XCTAssertEqual(GatewayScanStatus.scanFailed.phase, .scanFailed)
        XCTAssertFalse(GatewayScanStatus.finished.isScanning)
        XCTAssertNotEqual(GatewayScanStatus.bluetoothOff.message, GatewayScanStatus.permissionDenied.message)
    }

    // MARK: - 180 s 节拍

    func testPeriodicReadIsBoundedTo180Seconds() {
        var scheduler = GatewayReadScheduler()
        XCTAssertTrue(scheduler.shouldRead(trigger: .periodic, now: 1_000), "首次没有历史，立即读取")
        scheduler.markAttempt(now: 1_000)

        XCTAssertFalse(scheduler.shouldRead(trigger: .periodic, now: 1_179))
        XCTAssertFalse(scheduler.shouldRead(trigger: .periodic, now: 1_180 - 1))
        XCTAssertTrue(scheduler.shouldRead(trigger: .periodic, now: 1_180))
        XCTAssertTrue(scheduler.shouldRead(trigger: .periodic, now: 1_181))
        XCTAssertEqual(scheduler.secondsUntilNextPeriodicRead(now: 1_100), 80)
    }

    func testImmediateTriggersIgnoreInterval() {
        var scheduler = GatewayReadScheduler()
        scheduler.markAttempt(now: 1_000)
        for trigger in GatewayReadTrigger.allCases where trigger.isImmediate {
            XCTAssertTrue(scheduler.shouldRead(trigger: trigger, now: 1_001), "\(trigger.rawValue) 必须立即读取")
        }
        XCTAssertFalse(GatewayReadTrigger.periodic.isImmediate)
    }

    func testResetAndIntervalOverride() {
        var scheduler = GatewayReadScheduler(intervalSeconds: 60)
        scheduler.markAttempt(now: 500)
        XCTAssertFalse(scheduler.shouldRead(trigger: .periodic, now: 559))
        XCTAssertTrue(scheduler.shouldRead(trigger: .periodic, now: 560))
        scheduler.reset()
        XCTAssertTrue(scheduler.shouldRead(trigger: .periodic, now: 561))
        XCTAssertEqual(GatewayReadScheduler.foregroundIntervalSeconds, 180)
    }

    func testBackgroundIsNotPromisedByScheduler() {
        // 调度器不感知前后台；后台固定节拍由系统决定。这里固定记录前台 180 s 契约。
        XCTAssertEqual(GatewayReadScheduler.foregroundIntervalSeconds, 180)
        XCTAssertEqual(GatewayDiscoveryPolicy.scanTimeoutSeconds, 10)
        XCTAssertEqual(GatewayDiscoveryPolicy.connectionTimeoutSeconds, 12)
        XCTAssertEqual(GatewayDiscoveryPolicy.readTimeoutSeconds, 8)
    }
}
