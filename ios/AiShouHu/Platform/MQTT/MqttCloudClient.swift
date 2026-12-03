import AiShouHuCore
import CocoaMQTT
import Foundation
import Security

/// CocoaMQTT 3.1.1 网关通道（与 Android `MqtttService` 的 topic/载荷/分支一致）。
///
/// 约束：
/// - `ssl://8.140.23.253:8883`，TLS 1.2，信任锚为随包 `jd-ca.crt`；不关闭/放宽证书校验，
///   CA 不可用时拒绝连接（不退化为系统信任）；
/// - 用户名 = `mac_addr`，密码 = `mac_addr` + 既有固定后缀（不写入日志/证据）；
/// - keepalive 20、QoS1、cleanSession、每次启动随机 clientId、自动重连；
/// - 平台编码为空 → 不连接（`unconfigured`）；`1010` 前缀 → 仅订阅，不发布 BLE 批次；
/// - 发布分支不订阅、订阅分支不发布 BLE 批次（二选一）；离线时最多保留最近 1 批。
final class MqttCloudClient: NSObject, ObservableObject {
    @Published private(set) var status: MqttStatusSnapshot = .unconfigured

    /// 入站批量归因成功后的回调（交给同一读数管线）。
    var onInboundBatch: ((ReadingAttribution.Batch) -> Void)?

    private var client: CocoaMQTT?
    private var platformCode = ""
    private var topics: MqttTopics?
    private var role: MqttRole = .unconfigured
    private var boundSensorIds: () -> [String] = { [] }
    private var lastInboundEpoch: Int64?
    private var pendingBatchPayload: String?
    private var guardAction = MqttRouting.initialGuardAction
    private var isActive = false
    private var didConnectOnce = false

    // MARK: - 配置与生命周期

    /// 每次激活/配置变化时调用。`gatewayPlatformCode` 来自 `mac_addr`。
    func configure(gatewayPlatformCode: String, boundSensorIds: @escaping () -> [String]) {
        let code = MqttRouting.normalizedPlatformCode(gatewayPlatformCode)
        self.boundSensorIds = boundSensorIds
        guard code != platformCode else { return }
        teardown()
        platformCode = code
        role = MqttRouting.role(forPlatformCode: code)
        topics = MqttRouting.topics(forPlatformCode: code)
        lastInboundEpoch = nil
        pendingBatchPayload = nil
        if role == .unconfigured {
            status = .unconfigured
        }
    }

    func activate() {
        isActive = true
        guard role != .unconfigured, topics != nil else {
            status = .unconfigured
            return
        }
        if client == nil {
            setUpClient()
        }
        connectIfNeeded()
    }

    func deactivate() {
        isActive = false
        client?.autoReconnect = false
        client?.disconnect()
        if status.state == .connected || status.state == .connecting {
            status = MqttStatusSnapshot(
                state: .disconnected,
                detail: "应用进入后台，MQTT 已断开",
                lastErrorStage: status.lastErrorStage,
                connAck: status.connAck,
                lastConnectedAt: status.lastConnectedAt
            )
        }
    }

    func noteGuardAction(_ action: String) {
        guardAction = action
    }

    /// 把一次 BLE 读取的整批有效读数按当前绑定顺序转发。
    func publishBleBatch(_ snapshot: GatewayDecodedSnapshot, receivedAt: Date) {
        guard isActive, role == .publishBle, let topics = topics else { return }
        let plan = GatewayBatchForwarding.plan(
            readings: snapshot.readings,
            boundOrder: boundSensorIds(),
            timeSeconds: Int64(receivedAt.timeIntervalSince1970),
            allPlaceholder: snapshot.readings.isEmpty && snapshot.deviceCount > 0
        )
        switch plan {
        case .forward(let payload):
            if publish(payload, topic: topics.publishBatch) {
                pendingBatchPayload = nil
            } else {
                // 离线只保留最近 1 批（有界），连接成功后补发一次。
                pendingBatchPayload = payload
                AppLog.mqtt.info("offline: keep latest BLE batch (bounded=1)")
            }
        case .refuse(let reason):
            AppLog.mqtt.info("BLE batch not forwarded reason=\(reason.rawValue)")
        }
    }

    // MARK: - 私有

    private func setUpClient() {
        guard let credentials = MqttRouting.credentials(forPlatformCode: platformCode) else {
            status = .unconfigured
            return
        }
        guard let caData = MqttCloudClient.loadBundledCA() else {
            status = MqttStatusSnapshot(
                state: .tlsFailed,
                detail: "随包 CA 缺失，已拒绝连接（不降级证书校验）",
                lastErrorStage: "tls"
            )
            return
        }
        let certificates = BundledCA.parse(caData)
        guard !certificates.isEmpty else {
            status = MqttStatusSnapshot(
                state: .tlsFailed,
                detail: "随包 CA 无法解析，已拒绝连接（不降级证书校验）",
                lastErrorStage: "tls"
            )
            return
        }

        let mqtt = CocoaMQTT(
            clientID: MqttRouting.makeClientId(),
            host: CloudConfig.serverHost,
            port: CloudConfig.mqttPort
        )
        mqtt.username = credentials.username
        mqtt.password = credentials.password
        mqtt.keepAlive = CloudConfig.keepAliveSeconds
        mqtt.cleanSession = true
        mqtt.enableSSL = true
        mqtt.autoReconnect = true
        mqtt.autoReconnectTimeInterval = 10
        mqtt.maxAutoReconnectTimeInterval = 120
        mqtt.tlsServerName = CloudConfig.serverHost
        mqtt.trustedServerCertificates = certificates
        // 只信任随包 CA，不使用系统信任库（证书固定，不放宽校验）。
        mqtt.usesSystemTrustStore = false
        mqtt.delegate = self
        client = mqtt
    }

    private func connectIfNeeded() {
        guard isActive, let client = client else { return }
        guard client.connState != .connected && client.connState != .connecting else { return }
        didConnectOnce = false
        // 前台重试时重新打开自动重连（认证失败后曾临时关闭）。
        client.autoReconnect = true
        status = MqttStatusSnapshot(
            state: .connecting,
            detail: "TLS 连接 \(CloudConfig.serverHost):\(CloudConfig.mqttPort)…",
            lastErrorStage: nil,
            connAck: nil,
            lastConnectedAt: status.lastConnectedAt
        )
        if !client.connect(timeout: 20) {
            status = MqttStatusSnapshot(
                state: .disconnected,
                detail: "连接未能启动",
                lastErrorStage: "socket"
            )
        }
    }

    private func teardown() {
        client?.autoReconnect = false
        client?.disconnect()
        client?.delegate = nil
        client = nil
    }

    @discardableResult
    private func publish(_ payload: String, topic: String) -> Bool {
        guard let client = client, client.connState == .connected else { return false }
        // CocoaMQTT 2.4.2：QoS0 返回 0，QoS1/2 返回 1...65535，队列满返回 -1（源码注释）。
        let messageId = client.publish(topic, withString: payload, qos: .qos1, retained: false)
        guard messageId >= 0 else {
            AppLog.mqtt.error("publish rejected locally topic=\(topic)")
            return false
        }
        return true
    }

    private func publishStatus(epochMilliseconds: Int64) {
        guard role == .subscribe, let topics = topics else { return }
        let payload = MqttRouting.statusPayload(guardAction: guardAction, epochSeconds: epochMilliseconds)
        _ = publish(payload, topic: topics.publishStatus)
    }

    private func handleInbound(_ message: CocoaMQTTMessage) {
        guard let topics = topics, message.topic == topics.receivePrimary else { return }
        let payload = message.string ?? ""
        var batchTime: Int64?
        switch ReadingAttribution.attribute(payload: payload, boundSensorIds: boundSensorIds()) {
        case .rejected(let reason, let detail):
            AppLog.mqtt.warning("inbound batch rejected reason=\(reason.rawValue) detail=\(detail)")
        case .success(let batch):
            batchTime = batch.timeSeconds
            if lastInboundEpoch != batch.timeSeconds {
                lastInboundEpoch = batch.timeSeconds
                onInboundBatch?(batch)
            } else {
                AppLog.mqtt.info("inbound batch skipped: duplicate epoch")
            }
        }
        // 镜像 Android 既有行为：每收到一条 /a/ 消息都发布状态/校准帧（毫秒时间）。
        let nowMilliseconds = Int64(Date().timeIntervalSince1970 * 1000)
        _ = batchTime
        publishStatus(epochMilliseconds: nowMilliseconds)
    }

    /// CONNACK 之前的断开分类：TLS/证书错误才算 `tlsFailed`；
    /// 网络不可达/超时/连接被拒属于普通断网（`disconnected`），不冒充 TLS 失败。
    static func classifyDisconnect(_ error: NSError?) -> (state: MqttConnectionState, stage: String) {
        guard let error = error else {
            return (.disconnected, "socket")
        }
        if error.domain == NSOSStatusErrorDomain {
            return (.tlsFailed, "tls")
        }
        if error.domain == "kCFErrorDomainCFNetwork" || error.domain == "NSURLErrorDomain" {
            if error.code <= -9800 && error.code >= -9899 {
                return (.tlsFailed, "tls")
            }
            return (.disconnected, "socket")
        }
        return (.disconnected, "socket")
    }

    /// CocoaMQTT 的回调在其内部 event loop 队列上；所有状态/管线更新切回主线程。
    private func runOnMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread {
            block()
        } else {
            DispatchQueue.main.async(execute: block)
        }
    }

    private static func loadBundledCA() -> Data? {
        guard
            let url = Bundle.main.url(
                forResource: CloudConfig.caResourceName,
                withExtension: CloudConfig.caResourceExtension
            )
        else {
            return nil
        }
        return try? Data(contentsOf: url)
    }
}

// MARK: - CocoaMQTTDelegate

extension MqttCloudClient: CocoaMQTTDelegate {
    func mqtt(_ mqtt: CocoaMQTT, didConnectAck ack: CocoaMQTTConnAck) {
        runOnMain { [weak self] in
            self?.handleConnectAck(ack)
        }
    }

    private func handleConnectAck(_ ack: CocoaMQTTConnAck) {
        switch ack {
        case .accept:
            didConnectOnce = true
            status = MqttStatusSnapshot(
                state: .connected,
                detail: "已联网（TLS 完成，CONNACK accept）",
                lastErrorStage: nil,
                connAck: "accept",
                lastConnectedAt: Int64(Date().timeIntervalSince1970)
            )
            if role == .publishBle, let topics = topics, let pending = pendingBatchPayload {
                if publish(pending, topic: topics.publishBatch) {
                    pendingBatchPayload = nil
                }
            }
            if role == .subscribe, let topics = topics {
                client?.subscribe(topics.receivePrimary, qos: .qos1)
            }
        case .badUsernameOrPassword, .notAuthorized:
            // 认证失败：停止自动重连，避免对 broker 反复无效认证。
            client?.autoReconnect = false
            status = MqttStatusSnapshot(
                state: .authFailed,
                detail: "MQTT 认证失败（CONNACK \(ack.description)）",
                lastErrorStage: "connack",
                connAck: ack.description
            )
        default:
            status = MqttStatusSnapshot(
                state: .disconnected,
                detail: "MQTT 连接被拒绝（CONNACK \(ack.description)）",
                lastErrorStage: "connack",
                connAck: ack.description
            )
        }
    }

    func mqtt(_ mqtt: CocoaMQTT, didPublishMessage message: CocoaMQTTMessage, id: UInt16) {
        AppLog.mqtt.info("published topic=\(message.topic) qos=\(message.qos.rawValue) bytes=\(message.payload.count)")
    }

    func mqtt(_ mqtt: CocoaMQTT, didPublishAck id: UInt16) {
        AppLog.mqtt.info("publish ack id=\(id)")
    }

    func mqtt(_ mqtt: CocoaMQTT, didReceiveMessage message: CocoaMQTTMessage, id: UInt16) {
        runOnMain { [weak self] in
            self?.handleInbound(message)
        }
    }

    func mqtt(_ mqtt: CocoaMQTT, didSubscribeTopics success: NSDictionary, failed: [String]) {
        if failed.isEmpty {
            AppLog.mqtt.info("subscribed topics=\(success.count)")
        } else {
            AppLog.mqtt.warning("subscribe failed count=\(failed.count)")
        }
    }

    func mqtt(_ mqtt: CocoaMQTT, didUnsubscribeTopics topics: [String]) {
        AppLog.mqtt.info("unsubscribed count=\(topics.count)")
    }

    func mqttDidPing(_ mqtt: CocoaMQTT) {}

    func mqttDidReceivePong(_ mqtt: CocoaMQTT) {}

    func mqttDidDisconnect(_ mqtt: CocoaMQTT, withError err: Error?) {
        runOnMain { [weak self] in
            self?.handleDisconnect(err)
        }
    }

    private func handleDisconnect(_ err: Error?) {
        if !isActive {
            return
        }
        if case .authFailed = status.state {
            return
        }
        let nsError = err.map { $0 as NSError }
        let failure = MqttCloudClient.classifyDisconnect(nsError)
        let detail: String
        if let nsError = nsError {
            detail = "连接断开：\(nsError.domain) \(nsError.code)"
        } else {
            detail = didConnectOnce ? "连接已断开" : "连接失败（未收到 CONNACK）"
        }
        status = MqttStatusSnapshot(
            state: failure.state,
            detail: detail,
            lastErrorStage: failure.stage,
            connAck: status.connAck,
            lastConnectedAt: status.lastConnectedAt
        )
        AppLog.mqtt.warning("disconnected stage=\(failure.stage) domain=\(nsError?.domain ?? "-") code=\(nsError?.code ?? -1)")
    }
}
