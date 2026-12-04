import XCTest
import Foundation
import Security
import AiShouHuCore

/// Independent verification for dengbei14/ios/mqtt-upload/v1.
/// Uses only the delivered public Core API plus local fakes for transport/outbox/gate.
final class CloudIndependentTests: XCTestCase {

    // MARK: - fakes

    final class FakeKV: KeyValueStore {
        var strings: [String: String] = [:]
        var booleans: [String: Bool] = [:]
        var integers: [String: Int] = [:]

        func string(forKey key: String) -> String? { strings[key] }
        func setString(_ value: String?, forKey key: String) {
            if let value = value { strings[key] = value } else { strings.removeValue(forKey: key) }
        }
        func bool(forKey key: String) -> Bool { booleans[key] ?? false }
        func setBool(_ value: Bool, forKey key: String) { booleans[key] = value }
        func integer(forKey key: String) -> Int { integers[key] ?? 0 }
        func setInteger(_ value: Int, forKey key: String) { integers[key] = value }
        func removeValue(forKey key: String) {
            strings.removeValue(forKey: key); booleans.removeValue(forKey: key); integers.removeValue(forKey: key)
        }
        func allKeys() -> [String] { Array(Set(strings.keys).union(booleans.keys).union(integers.keys)) }
        func contains(key: String) -> Bool {
            strings[key] != nil || booleans[key] != nil || integers[key] != nil
        }
    }

    final class FakeOutboxStore: UploadOutboxStore {
        var rows: [String: UploadOutboxRow] = [:]
        private func key(_ deviceId: String, _ time: Int64) -> String { "\(deviceId)#\(time)" }

        func insertIfAbsent(_ row: UploadOutboxRow) -> Bool {
            let k = key(row.deviceId, row.time)
            if rows[k] != nil { return false }
            rows[k] = UploadOutboxRow(deviceId: row.deviceId, time: row.time,
                                      temperature: row.temperature, humidity: row.humidity,
                                      attempts: 0, nextAttemptAt: 0)
            return true
        }
        func dueRows(now: Int64, maxAttempts: Int, limit: Int) -> [UploadOutboxRow] {
            rows.values
                .filter { $0.nextAttemptAt <= now && $0.attempts < maxAttempts }
                .sorted { lhs, rhs in
                    if lhs.nextAttemptAt != rhs.nextAttemptAt { return lhs.nextAttemptAt < rhs.nextAttemptAt }
                    if lhs.time != rhs.time { return lhs.time < rhs.time }
                    return lhs.deviceId < rhs.deviceId
                }
                .prefix(limit).map { $0 }
        }
        func delete(deviceId: String, time: Int64) { rows.removeValue(forKey: key(deviceId, time)) }
        func updateRetry(deviceId: String, time: Int64, attempts: Int, nextAttemptAt: Int64) {
            let k = key(deviceId, time)
            guard let row = rows[k] else { return }
            rows[k] = row.with(attempts: attempts, nextAttemptAt: nextAttemptAt)
        }
        func count() -> Int { rows.count }
        func park(deviceId: String, time: Int64, maxAttempts: Int) {
            updateRetry(deviceId: deviceId, time: time, attempts: maxAttempts, nextAttemptAt: 0)
        }
        func resetForManualRetry(maxAttempts: Int) {
            for (k, row) in rows where row.attempts >= maxAttempts {
                rows[k] = row.with(attempts: 0, nextAttemptAt: 0)
            }
        }
        func row(deviceId: String, time: Int64) -> UploadOutboxRow? { rows[key(deviceId, time)] }
    }

    final class FakeGate: UploadGate {
        var guardActive = true
        var phone = "10000000000"
        var gatewayMac = "TESTMAC00001"
    }

    final class FakeTransport: UploadTransport {
        var results: [UploadAttemptResult] = []
        var requests: [UploadRequest] = []
        var hold = false
        var pending: ((UploadAttemptResult) -> Void)?

        func upload(_ request: UploadRequest, completion: @escaping (UploadAttemptResult) -> Void) {
            requests.append(request)
            if hold {
                pending = completion
            } else {
                let result = results.isEmpty ? UploadAttemptResult.networkFailure("no_result") : results.removeFirst()
                completion(result)
            }
        }
        func cancel() {}
        func finish(_ result: UploadAttemptResult) {
            let block = pending
            pending = nil
            hold = false
            block?(result)
        }
    }

    private var clock: Int64 = 1_000_000

    private func makeHarness() -> (UploadCoordinator, UploadOutbox, FakeOutboxStore, FakeGate, FakeTransport, FakeKV) {
        clock = 1_000_000
        let store = FakeOutboxStore()
        let outbox = UploadOutbox(store: store, now: { self.clock })
        let kv = FakeKV()
        let statusStore = KeyValueUploadStatusStore(store: kv)
        let gate = FakeGate()
        let transport = FakeTransport()
        let coordinator = UploadCoordinator(
            outbox: outbox,
            transport: transport,
            gate: gate,
            statusStore: statusStore,
            now: { self.clock }
        )
        return (coordinator, outbox, store, gate, transport, kv)
    }

    // MARK: - MQTT routing / constants

    func testMqttRolesAndBranch() {
        XCTAssertEqual(MqttRouting.role(forPlatformCode: ""), .unconfigured)
        XCTAssertEqual(MqttRouting.role(forPlatformCode: "   "), .unconfigured)
        XCTAssertEqual(MqttRouting.role(forPlatformCode: "A1B2C3D4E5F6"), .publishBle)
        XCTAssertEqual(MqttRouting.role(forPlatformCode: "1010AABBCCDD"), .subscribe)
        XCTAssertEqual(MqttRouting.role(forPlatformCode: " 1010AABBCCDD "), .subscribe)
        XCTAssertEqual(MqttRouting.role(forPlatformCode: "1011AABBCCDD"), .publishBle)
        XCTAssertFalse(MqttRouting.blePollingEnabled(forPlatformCode: "1010AABBCCDD"))
        XCTAssertTrue(MqttRouting.blePollingEnabled(forPlatformCode: "A1B2C3D4E5F6"))
        XCTAssertTrue(MqttRouting.blePollingEnabled(forPlatformCode: ""))
    }

    func testTopicsAndClientId() throws {
        let topics = try XCTUnwrap(MqttRouting.topics(forPlatformCode: "A1B2C3D4E5F6"))
        XCTAssertEqual(topics.receivePrimary, "/A1B2C3D4E5F6/a/r0")
        XCTAssertEqual(topics.receiveHumidityLegacy, "/A1B2C3D4E5F6/a/r1")
        XCTAssertEqual(topics.receiveStatusLegacy, "/A1B2C3D4E5F6/a/s0")
        XCTAssertEqual(topics.publishBatch, "/A1B2C3D4E5F6/a/r0")
        XCTAssertEqual(topics.publishStatus, "/A1B2C3D4E5F6/a/s0")
        XCTAssertNil(MqttRouting.topics(forPlatformCode: " "))

        let id1 = MqttRouting.makeClientId()
        let id2 = MqttRouting.makeClientId()
        XCTAssertTrue(id1.hasPrefix("ios_"))
        XCTAssertEqual(id1.count, 16)
        XCTAssertNotEqual(id1, id2)
        XCTAssertEqual(MqttRouting.clientId(randomHex: "0123456789ABCDEF"), "ios_0123456789ab")
    }

    func testCredentialsFollowAndroidRuleWithoutEchoingSecret() throws {
        let credentials = try XCTUnwrap(MqttRouting.credentials(forPlatformCode: "A1B2C3D4E5F6"))
        XCTAssertEqual(credentials.username, "A1B2C3D4E5F6")
        XCTAssertTrue(credentials.password.hasPrefix("A1B2C3D4E5F6"))
        XCTAssertGreaterThan(credentials.password.count, credentials.username.count)
        XCTAssertNil(MqttRouting.credentials(forPlatformCode: ""))
    }

    func testStatusPayloadAndConstants() {
        XCTAssertEqual(
            MqttRouting.statusPayload(guardAction: "1.0", epochSeconds: 1_700_000_000_000),
            "1.0,1700000000000,3.1,3.1,3.1,3.1,3.1,3.1,1,1"
        )
        // F1 regression (independent of the implementation's own test):
        // Android publish_start_data initial value is "0"; expiry/stop is "0.0".
        XCTAssertEqual(MqttRouting.initialGuardAction, "0")
        XCTAssertEqual(MqttRouting.guardAction(running: true), "1.0")
        XCTAssertEqual(MqttRouting.guardAction(running: false), "0.0")
        XCTAssertEqual(
            MqttRouting.statusPayload(
                guardAction: MqttRouting.initialGuardAction,
                epochSeconds: 1_700_000_000_000
            ),
            "0,1700000000000,3.1,3.1,3.1,3.1,3.1,3.1,1,1"
        )
        XCTAssertEqual(
            MqttRouting.statusPayload(
                guardAction: MqttRouting.guardAction(running: false),
                epochSeconds: 1_700_000_000_000
            ),
            "0.0,1700000000000,3.1,3.1,3.1,3.1,3.1,3.1,1,1"
        )
        XCTAssertEqual(CloudConfig.serverHost, "8.140.23.253")
        XCTAssertEqual(CloudConfig.mqttPort, 8883)
        XCTAssertEqual(CloudConfig.httpPort, 5000)
        XCTAssertEqual(CloudConfig.mqttBrokerURI, "ssl://8.140.23.253:8883")
        XCTAssertEqual(CloudConfig.httpBaseURL, "http://8.140.23.253:5000")
        XCTAssertEqual(CloudConfig.uploadPath, "/upload_data")
        XCTAssertEqual(CloudConfig.keepAliveSeconds, 20)
        XCTAssertEqual(CloudConfig.uploadBatchLimit, 50)
    }

    func testConnectionStatesAreDistinguishable() {
        XCTAssertEqual(MqttStatusSnapshot.unconfigured.displayTitle, "未配置")
        XCTAssertEqual(MqttStatusSnapshot(state: .connecting, detail: "").displayTitle, "连接中")
        XCTAssertEqual(MqttStatusSnapshot(state: .connected, detail: "").displayTitle, "已联网")
        XCTAssertEqual(MqttStatusSnapshot(state: .disconnected, detail: "").displayTitle, "断网")
        XCTAssertEqual(MqttStatusSnapshot(state: .authFailed, detail: "").displayTitle, "认证失败")
        XCTAssertEqual(MqttStatusSnapshot(state: .tlsFailed, detail: "").displayTitle, "TLS 失败")
    }

    // MARK: - inbound attribution

    func testAttributionValidAndTrailingSegment() throws {
        let result = ReadingAttribution.attribute(
            payload: "1700000000:23.1,24.2:50,60:ignored-tail",
            boundSensorIds: ["01020304", "A1B2C3D4"]
        )
        let batch = try XCTUnwrap(result.batch)
        XCTAssertEqual(batch.timeSeconds, 1_700_000_000)
        XCTAssertEqual(batch.readings.map { $0.devId }, ["01020304", "A1B2C3D4"])
        XCTAssertEqual(batch.readings[0].temperature, 23.1, accuracy: 0.0001)
        XCTAssertEqual(batch.readings[1].humidity, 60.0, accuracy: 0.0001)
        XCTAssertNil(result.rejection)
    }

    func testAttributionRejectsInvalidBatches() {
        let bound = ["01020304", "A1B2C3D4"]
        let bad = [
            "1700000000:23.1",
            "0:23.1,24.2:50,60",
            "-5:23.1,24.2:50,60",
            "abc:23.1,24.2:50,60",
            "1700000000::50,60",
            "1700000000:23.1,24.2:50",
            "1700000000:23.1,nan:50,60",
            "1700000000:23.1,inf:50,60",
            "1700000000:23.1,24.2:50,",
            "1700000000:23.1,24.2,25.3:50,60"
        ]
        for payload in bad {
            let result = ReadingAttribution.attribute(payload: payload, boundSensorIds: bound)
            XCTAssertNil(result.batch, "非法载荷必须整批拒绝: \(payload)")
            XCTAssertNotNil(result.rejection)
        }
        let noBound = ReadingAttribution.attribute(payload: "1700000000:23.1:50", boundSensorIds: [])
        XCTAssertNotNil(noBound.rejection)
        XCTAssertEqual(noBound.rejection?.reason, .noBoundDevice)
    }

    func testAttributionKeepsBoundOrderAndDoesNotReindex() throws {
        let result = ReadingAttribution.attribute(
            payload: "1700000000:1.5,2.5:10,20",
            boundSensorIds: ["A1B2C3D4", "01020304"]
        )
        let batch = try XCTUnwrap(result.batch)
        XCTAssertEqual(batch.readings.map { $0.devId }, ["A1B2C3D4", "01020304"])
        XCTAssertEqual(batch.readings[0].temperature, 1.5, accuracy: 0.0001)
        XCTAssertEqual(batch.readings[1].temperature, 2.5, accuracy: 0.0001)
    }

    // MARK: - upload payload / classification

    func testUploadPayloadFieldsAndNoAuth() throws {
        let rows = [
            UploadOutboxRow(deviceId: "A1B2C3D4", time: 1_700_000_000, temperature: -5.0,
                            humidity: 60.0, attempts: 0, nextAttemptAt: 0)
        ]
        let request = try XCTUnwrap(UploadPayloadBuilder.make(phone: "10000000000", mac: "TESTMAC00001", rows: rows))
        XCTAssertEqual(request.phone, "10000000000")
        XCTAssertEqual(request.mac, "TESTMAC00001")
        XCTAssertEqual(request.readings.first?.devId, "A1B2C3D4")
        XCTAssertEqual(request.readings.first?.time, 1_700_000_000)
        XCTAssertEqual(request.readings.first?.temperature, -5.0)
        XCTAssertEqual(request.readings.first?.humidity, 60.0)

        let json = try XCTUnwrap(UploadPayloadBuilder.jsonString(request))
        XCTAssertTrue(json.contains("\"phone\""))
        XCTAssertTrue(json.contains("\"mac\""))
        XCTAssertTrue(json.contains("\"readings\""))
        XCTAssertTrue(json.contains("\"devId\""))
        XCTAssertTrue(json.contains("\"time\""))
        XCTAssertTrue(json.contains("\"temperature\""))
        XCTAssertTrue(json.contains("\"humidity\""))
        XCTAssertFalse(json.lowercased().contains("authorization"))
        XCTAssertFalse(json.lowercased().contains("token"))
        XCTAssertNil(UploadPayloadBuilder.make(phone: "x", mac: "y", rows: []))
    }

    func testUploadResultClassificationMatrix() {
        let accepted = [200, 201, 204, 299]
        for status in accepted {
            XCTAssertEqual(UploadResultClassifier.classify(statusCode: status), .accepted, "2xx")
        }
        XCTAssertEqual(UploadResultClassifier.classify(statusCode: 401), .authRejected)
        XCTAssertEqual(UploadResultClassifier.classify(statusCode: 403), .authRejected)
        for status in [400, 404, 409, 422] {
            XCTAssertEqual(UploadResultClassifier.classify(statusCode: status), .requestRejected)
        }
        for status in [408, 429, 500, 503, 599] {
            XCTAssertEqual(UploadResultClassifier.classify(statusCode: status), .retryable)
        }
        XCTAssertEqual(UploadResultClassifier.classify(statusCode: nil), .retryable)
        XCTAssertEqual(UploadResultClassifier.classify(statusCode: 301), .retryable)
    }

    func testBackoffAndLimits() {
        XCTAssertEqual(UploadPolicy.maxBatchRows, 50)
        XCTAssertEqual(UploadPolicy.maxAttempts, 20)
        let expected: [Int64] = [60, 120, 240, 480, 960, 1800, 1800]
        for (index, value) in expected.enumerated() {
            XCTAssertEqual(UploadPolicy.backoffSeconds(afterAttempt: index + 1), value)
        }
        XCTAssertEqual(UploadPolicy.backoffSeconds(afterAttempt: 20), 1800)
    }

    // MARK: - upload coordinator

    func testGateClosedSkipsEnqueueAndUpload() {
        let (coordinator, _, _, gate, transport, _) = makeHarness()
        gate.guardActive = false
        XCTAssertFalse(coordinator.enqueue(deviceId: "01020304", time: 1, temperature: 20, humidity: 50))
        coordinator.uploadPendingOnce()
        XCTAssertTrue(transport.requests.isEmpty)
        gate.guardActive = true
        gate.phone = "   "
        XCTAssertFalse(coordinator.enqueue(deviceId: "01020304", time: 1, temperature: 20, humidity: 50))
        coordinator.uploadPendingOnce()
        XCTAssertTrue(transport.requests.isEmpty)
    }

    func testAcceptedUploadDeletesAndReportsHTTPSemantics() {
        let (coordinator, _, store, _, transport, _) = makeHarness()
        transport.results = [.http(status: 200)]
        XCTAssertTrue(coordinator.enqueue(deviceId: "01020304", time: 100, temperature: 23.1, humidity: 50))
        XCTAssertEqual(store.count(), 0)
        let snapshot = coordinator.currentSnapshot
        XCTAssertEqual(snapshot.pendingCount, 0)
        XCTAssertEqual(snapshot.lastStatus, UploadStatusCodes.ok)
        XCTAssertEqual(snapshot.displayStatus, "HTTP 受理")
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertEqual(transport.requests[0].phone, "10000000000")
        XCTAssertEqual(transport.requests[0].readings.first?.devId, "01020304")
    }

    func testRetryableBackoffAndDueBoundary() {
        let (coordinator, _, store, _, transport, _) = makeHarness()
        transport.hold = true
        XCTAssertTrue(coordinator.enqueue(deviceId: "01020304", time: 100, temperature: 20, humidity: 50))
        XCTAssertEqual(transport.requests.count, 1)
        transport.finish(.http(status: 503))
        let row = store.row(deviceId: "01020304", time: 100)
        XCTAssertEqual(row?.attempts, 1)
        XCTAssertEqual(row?.nextAttemptAt, clock + 60)
        XCTAssertEqual(coordinator.currentSnapshot.displayStatus, "等待重试")
        clock += 59
        XCTAssertTrue(store.dueRows(now: clock, maxAttempts: 20, limit: 50).isEmpty)
        clock += 1
        XCTAssertEqual(store.dueRows(now: clock, maxAttempts: 20, limit: 50).count, 1)
    }

    func testAuthRejectedParksAndBlocksThenManualRetry() {
        let (coordinator, _, store, _, transport, kv) = makeHarness()
        transport.hold = true
        XCTAssertTrue(coordinator.enqueue(deviceId: "01020304", time: 100, temperature: 20, humidity: 50))
        transport.finish(.http(status: 401))
        XCTAssertEqual(store.row(deviceId: "01020304", time: 100)?.attempts, 20)
        let blocked = coordinator.currentSnapshot
        XCTAssertEqual(blocked.blockedReason, UploadStatusCodes.authRejected)
        XCTAssertTrue(blocked.isBlocked)
        XCTAssertEqual(blocked.lastStatus, "401")
        XCTAssertEqual(blocked.pendingCount, 1)
        XCTAssertEqual(blocked.displayStatus, "已被拒绝（认证/权限）")
        XCTAssertEqual(kv.string(forKey: UploadStatusKeys.blockedReason), UploadStatusCodes.authRejected)

        // Blocked: enqueue is still accepted locally but must not trigger a send.
        let requestsBefore = transport.requests.count
        XCTAssertTrue(coordinator.enqueue(deviceId: "01020304", time: 200, temperature: 21, humidity: 51))
        XCTAssertEqual(transport.requests.count, requestsBefore)
        coordinator.uploadPendingOnce()
        XCTAssertEqual(transport.requests.count, requestsBefore)
        XCTAssertEqual(coordinator.currentSnapshot.pendingCount, 2)

        // New instance sees the persisted block and pending count.
        let statusStore = KeyValueUploadStatusStore(store: kv)
        let outbox = UploadOutbox(store: store, now: { self.clock })
        let gate = FakeGate()
        let transport2 = FakeTransport()
        transport2.results = [.http(status: 200)]
        let second = UploadCoordinator(outbox: outbox, transport: transport2, gate: gate,
                                       statusStore: statusStore, now: { self.clock })
        XCTAssertTrue(second.currentSnapshot.isBlocked)
        XCTAssertEqual(second.currentSnapshot.pendingCount, 2)

        // Manual retry clears the block, resets attempts and uploads the due rows.
        second.retryBlockedNow()
        XCTAssertFalse(second.currentSnapshot.isBlocked)
        XCTAssertEqual(store.count(), 0)
        XCTAssertEqual(transport2.requests.count, 1)
        XCTAssertEqual(second.currentSnapshot.lastStatus, UploadStatusCodes.ok)
    }

    func testRequestRejectedBlocks() {
        let (coordinator, _, store, _, transport, _) = makeHarness()
        transport.hold = true
        XCTAssertTrue(coordinator.enqueue(deviceId: "01020304", time: 100, temperature: 20, humidity: 50))
        transport.finish(.http(status: 400))
        XCTAssertEqual(store.row(deviceId: "01020304", time: 100)?.attempts, 20)
        XCTAssertEqual(coordinator.currentSnapshot.blockedReason, UploadStatusCodes.requestRejected)
        XCTAssertEqual(coordinator.currentSnapshot.displayStatus, "已被拒绝（请求）")
    }

    func testBatchLimitFifty() {
        let (coordinator, _, store, _, transport, _) = makeHarness()
        transport.hold = true
        // First enqueue starts a held round; the rest are queued locally.
        XCTAssertTrue(coordinator.enqueue(deviceId: "A1B2C3D4", time: 1, temperature: 20, humidity: 50))
        for index in 2...55 {
            _ = coordinator.enqueue(deviceId: "A1B2C3D4", time: Int64(index), temperature: 20, humidity: 50)
        }
        transport.finish(.http(status: 503))
        XCTAssertEqual(store.count(), 55)

        transport.results = [.http(status: 200)]
        transport.hold = false
        clock += 60
        coordinator.uploadPendingOnce()
        XCTAssertEqual(transport.requests.count, 2)
        XCTAssertEqual(transport.requests[1].readings.count, 50, "单批最多 50 行")
        XCTAssertEqual(store.count(), 5)
    }

    func testBusyPreventsConcurrentUpload() {
        let (coordinator, _, _, _, transport, _) = makeHarness()
        transport.hold = true
        XCTAssertTrue(coordinator.enqueue(deviceId: "01020304", time: 100, temperature: 20, humidity: 50))
        var skipped: String?
        coordinator.uploadPendingOnce { skipped = $0.skipped }
        XCTAssertEqual(skipped, UploadCoordinator.Skip.busy.rawValue)
        transport.finish(.http(status: 200))
        XCTAssertEqual(coordinator.currentSnapshot.pendingCount, 0)
    }

    func testUploadStatusKeysAndDisplay() {
        XCTAssertEqual(UploadStatusKeys.blockedReason, "upload_blocked_reason")
        XCTAssertEqual(UploadStatusKeys.blockedAt, "upload_blocked_at")
        XCTAssertEqual(UploadStatusKeys.lastStatus, "upload_last_status")
        XCTAssertEqual(UploadStatusKeys.pendingCount, "upload_pending_count")
        let kv = FakeKV()
        let store = KeyValueUploadStatusStore(store: kv)
        var snapshot = UploadStatusSnapshot(pendingCount: 3, lastStatus: "OK",
                                            blockedReason: "", blockedAt: 0, lastAttemptAt: 0)
        store.saveStatus(snapshot)
        snapshot = store.loadStatus()
        XCTAssertEqual(snapshot.pendingCount, 3)
        XCTAssertEqual(snapshot.lastStatus, "OK")
        XCTAssertEqual(snapshot.displayStatus, "HTTP 受理")
        let blocked = UploadStatusSnapshot(pendingCount: 1, lastStatus: "403",
                                           blockedReason: UploadStatusCodes.authRejected,
                                           blockedAt: 123, lastAttemptAt: 0)
        XCTAssertTrue(blocked.isBlocked)
        XCTAssertEqual(blocked.displayStatus, "已被拒绝（认证/权限）")
        XCTAssertEqual(UploadStatusSnapshot().displayStatus, "尚无上传")
    }

    // MARK: - CA

    private func repoRootFromTestFile() -> URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { url.deleteLastPathComponent() }
        return url
    }

    func testBundledCAParsesRealCRLFDERAndGarbage() throws {
        let caURL = repoRootFromTestFile().appendingPathComponent("ios/AiShouHu/Resources/jd-ca.crt")
        let pemData = try Data(contentsOf: caURL)
        XCTAssertEqual(pemData.count, 1512, "随包 CA 必须与 Android assets 同字节")
        let pemCertificates = BundledCA.parse(pemData)
        XCTAssertEqual(pemCertificates.count, 1)

        let text = String(data: pemData, encoding: .utf8) ?? ""
        let crlf = text.replacingOccurrences(of: "\n", with: "\r\n")
        XCTAssertEqual(BundledCA.pemCertificates(crlf).count, 1, "CRLF PEM 必须解析")

        let der = SecCertificateCopyData(pemCertificates[0]) as Data
        XCTAssertEqual(BundledCA.parse(der).count, 1, "DER 必须解析")
        XCTAssertTrue(BundledCA.parse(Data("not a certificate".utf8)).isEmpty)
        XCTAssertTrue(BundledCA.parse(Data()).isEmpty)
    }

    // MARK: - BLE batch forwarding used by the MQTT publisher

    func testBatchForwardingRefusalMatrixAndPayload() throws {
        let a = BleDeviceReading(sensorId: "A1B2C3D4", humidityX10: 321, temperatureX10: 244)
        let b = BleDeviceReading(sensorId: "01020304", humidityX10: 600, temperatureX10: -50)
        let forwarded = GatewayBatchForwarding.plan(readings: [a, b], boundOrder: ["A1B2C3D4", "01020304"],
                                                   timeSeconds: 1_700_000_000)
        XCTAssertEqual(forwarded.payload, "1700000000:24.4,-5.0:32.1,60.0")

        XCTAssertEqual(GatewayBatchForwarding.plan(readings: [a], boundOrder: [], timeSeconds: 1).refusal,
                       .noBoundDevice)
        XCTAssertEqual(GatewayBatchForwarding.plan(readings: [a], boundOrder: ["A1B2C3D4", "01020304"],
                                                   timeSeconds: 1).refusal, .countMismatch)
        XCTAssertEqual(GatewayBatchForwarding.plan(
            readings: [BleDeviceReading(sensorId: "0A0B0C0D", humidityX10: 1, temperatureX10: 1)],
            boundOrder: ["A1B2C3D4"], timeSeconds: 1).refusal, .unknownId)
        XCTAssertEqual(GatewayBatchForwarding.plan(readings: [a, a], boundOrder: ["A1B2C3D4", "01020304"],
                                                   timeSeconds: 1).refusal, .duplicateId)
        XCTAssertEqual(GatewayBatchForwarding.plan(readings: [b, a], boundOrder: ["A1B2C3D4", "01020304"],
                                                   timeSeconds: 1).refusal, .orderMismatch)
        XCTAssertEqual(GatewayBatchForwarding.plan(readings: [], boundOrder: ["A1B2C3D4"],
                                                   timeSeconds: 1, allPlaceholder: true).refusal, .allPlaceholder)
        XCTAssertEqual(GatewayBatchForwarding.formatX10(244), "24.4")
        XCTAssertEqual(GatewayBatchForwarding.formatX10(-50), "-5.0")
        XCTAssertEqual(GatewayBatchForwarding.formatX10(0), "0.0")
    }
}
