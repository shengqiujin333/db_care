import XCTest
@testable import AiShouHuCore

final class GatewayIdentityTests: XCTestCase {
    func testSensorIdNormalization() {
        XCTAssertEqual(GatewayIdentity.normalizeSensorId(" 0c118224 "), "0C118224")
        XCTAssertNil(GatewayIdentity.normalizeSensorId("0C11822"), "7 位不是合法 ID")
        XCTAssertNil(GatewayIdentity.normalizeSensorId("0C1182240"), "9 位不是合法 ID")
        XCTAssertNil(GatewayIdentity.normalizeSensorId("0G118224"), "非 HEX 字符必须拒绝")
        XCTAssertNil(GatewayIdentity.normalizeSensorId(""))
    }

    func testSensorIdBytes() {
        XCTAssertEqual(GatewayIdentity.bytes(fromSensorId: "01020304"), [0x01, 0x02, 0x03, 0x04])
        XCTAssertNil(GatewayIdentity.bytes(fromSensorId: "0102030"))
    }

    func testGatewayPlatformCodeKeepsAndroidLeniency() {
        XCTAssertEqual(GatewayIdentity.normalizeGatewayPlatformCode(" 0200000000A1 "), "0200000000A1")
        XCTAssertNotNil(
            GatewayIdentity.normalizeGatewayPlatformCode("ABCDEFGHIJKL"),
            "当前 Android 只校验长度 12，不强制 HEX；iOS 不擅自收紧"
        )
        XCTAssertNil(GatewayIdentity.normalizeGatewayPlatformCode("0200000000A"))
        XCTAssertNil(GatewayIdentity.normalizeGatewayPlatformCode("0200000000A1B"))
    }

    func testSubscriptionOnlyBranch() {
        XCTAssertTrue(GatewayIdentity.isSubscriptionOnlyGateway("101000000001"))
        XCTAssertFalse(GatewayIdentity.isSubscriptionOnlyGateway("0200000000A1"))
    }
}
