import XCTest
@testable import AiShouHuCore

/// 基线占位断言：确认核心包可被 macOS 上的 swift test 加载，
/// 且平台/分层声明未被默默提高或改写。
final class ScaffoldTests: XCTestCase {
    func testCoreBaselineIsDeclared() {
        XCTAssertFalse(CoreBaseline.version.isEmpty)
        XCTAssertEqual(CoreBaseline.minimumIOSMajor, 14)
        XCTAssertEqual(CoreBaseline.minimumMacOSMajor, 11)
    }

    func testCoreLayersMatchDesign() {
        XCTAssertEqual(CoreBaseline.layers, ["protocol", "telemetry", "domain", "report", "upload"])
    }

    func testLinkStatesAreTerminalExceptConnecting() {
        XCTAssertFalse(GatewayLinkState.connecting.isTerminal)
        for state in GatewayLinkState.allCases where state != .connecting {
            XCTAssertTrue(state.isTerminal, "\(state.rawValue) 必须是终态")
        }
    }
}
