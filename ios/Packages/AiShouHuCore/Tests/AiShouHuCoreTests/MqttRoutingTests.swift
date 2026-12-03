import XCTest
@testable import AiShouHuCore

/// MQTT 连接参数、分支、主题与状态载荷（IOS-MQTT-01 的纯逻辑面）。
final class MqttRoutingTests: XCTestCase {

    func testRoleFollowsAndroidBranchRule() {
        XCTAssertEqual(MqttRouting.role(forPlatformCode: ""), .unconfigured)
        XCTAssertEqual(MqttRouting.role(forPlatformCode: "   "), .unconfigured)
        XCTAssertEqual(MqttRouting.role(forPlatformCode: "A1B2C3D4E5F6"), .publishBle)
        XCTAssertEqual(MqttRouting.role(forPlatformCode: "1010AABBCCDD"), .subscribe)
        XCTAssertEqual(MqttRouting.role(forPlatformCode: " 1010AABBCCDD "), .subscribe)
        XCTAssertEqual(MqttRouting.role(forPlatformCode: "1011AABBCCDD"), .publishBle)
    }

    func testBlePollingDisabledOnlyForSubscribeRole() {
        XCTAssertFalse(MqttRouting.blePollingEnabled(forPlatformCode: "1010AABBCCDD"))
        XCTAssertTrue(MqttRouting.blePollingEnabled(forPlatformCode: "A1B2C3D4E5F6"))
        XCTAssertTrue(MqttRouting.blePollingEnabled(forPlatformCode: ""))
    }

    func testTopicsMatchAndroid() {
        let topics = MqttRouting.topics(forPlatformCode: "A1B2C3D4E5F6")
        XCTAssertEqual(topics?.receivePrimary, "/A1B2C3D4E5F6/a/r0")
        XCTAssertEqual(topics?.receiveHumidityLegacy, "/A1B2C3D4E5F6/a/r1")
        XCTAssertEqual(topics?.receiveStatusLegacy, "/A1B2C3D4E5F6/a/s0")
        XCTAssertEqual(topics?.publishBatch, "/A1B2C3D4E5F6/a/r0")
        XCTAssertEqual(topics?.publishStatus, "/A1B2C3D4E5F6/a/s0")
        XCTAssertNil(MqttRouting.topics(forPlatformCode: " "))
    }

    func testCredentialsUsePlatformCodeAndFixedSuffix() throws {
        let credentials = try XCTUnwrap(MqttRouting.credentials(forPlatformCode: "A1B2C3D4E5F6"))
        XCTAssertEqual(credentials.username, "A1B2C3D4E5F6")
        XCTAssertTrue(credentials.password.hasPrefix("A1B2C3D4E5F6"))
        XCTAssertGreaterThan(credentials.password.count, "A1B2C3D4E5F6".count)
        XCTAssertNil(MqttRouting.credentials(forPlatformCode: ""))
    }

    func testClientIdIsRandomLookingAndIosPrefixed() {
        let first = MqttRouting.clientId(randomHex: "0123456789ABCDEF")
        XCTAssertEqual(first, "ios_0123456789ab")
        XCTAssertEqual(MqttRouting.clientId(randomHex: "zz"), "ios_000000000000")
        let generated = MqttRouting.makeClientId()
        XCTAssertTrue(generated.hasPrefix("ios_"))
        XCTAssertEqual(generated.count, 16)
        XCTAssertNotEqual(generated, MqttRouting.makeClientId())
    }

    func testGuardActionMatchesAndroidInitialAndToggleValues() {
        XCTAssertEqual(MqttRouting.initialGuardAction, "0")
        XCTAssertEqual(MqttRouting.guardAction(running: true), "1.0")
        XCTAssertEqual(MqttRouting.guardAction(running: false), "0.0")
        XCTAssertEqual(
            MqttRouting.statusPayload(guardAction: MqttRouting.initialGuardAction, epochSeconds: 7),
            "0,7,3.1,3.1,3.1,3.1,3.1,3.1,1,1"
        )
        XCTAssertEqual(
            MqttRouting.statusPayload(guardAction: MqttRouting.guardAction(running: false), epochSeconds: 7),
            "0.0,7,3.1,3.1,3.1,3.1,3.1,3.1,1,1"
        )
    }

    func testStatusPayloadMirrorsAndroidShape() {
        XCTAssertEqual(
            MqttRouting.statusPayload(guardAction: "1.0", epochSeconds: 1_700_000_000),
            "1.0,1700000000,3.1,3.1,3.1,3.1,3.1,3.1,1,1"
        )
        XCTAssertEqual(
            MqttRouting.statusPayload(guardAction: "", epochSeconds: 5),
            ",5,3.1,3.1,3.1,3.1,3.1,3.1,1,1"
        )
    }

    func testCloudEndpointConstantsAreUnchanged() {
        XCTAssertEqual(CloudConfig.serverHost, "8.140.23.253")
        XCTAssertEqual(CloudConfig.mqttPort, 8883)
        XCTAssertEqual(CloudConfig.httpPort, 5000)
        XCTAssertEqual(CloudConfig.mqttBrokerURI, "ssl://8.140.23.253:8883")
        XCTAssertEqual(CloudConfig.httpBaseURL, "http://8.140.23.253:5000")
        XCTAssertEqual(CloudConfig.uploadPath, "/upload_data")
        XCTAssertEqual(CloudConfig.keepAliveSeconds, 20)
        XCTAssertEqual(CloudConfig.uploadBatchLimit, 50)
    }

    func testStatusTitlesAreDistinguishable() {
        XCTAssertEqual(MqttStatusSnapshot.unconfigured.displayTitle, "未配置")
        XCTAssertEqual(MqttStatusSnapshot(state: .connecting, detail: "").displayTitle, "连接中")
        XCTAssertEqual(MqttStatusSnapshot(state: .connected, detail: "").displayTitle, "已联网")
        XCTAssertEqual(MqttStatusSnapshot(state: .disconnected, detail: "").displayTitle, "断网")
        XCTAssertEqual(MqttStatusSnapshot(state: .authFailed, detail: "").displayTitle, "认证失败")
        XCTAssertEqual(MqttStatusSnapshot(state: .tlsFailed, detail: "").displayTitle, "TLS 失败")
    }
}
