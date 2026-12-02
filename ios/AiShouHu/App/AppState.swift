import Combine
import Foundation

enum PrivacyConsentState: Equatable {
    case pending
    case accepted
    case declined
}

/// 应用级状态入口：隐私同意、权限、本地域（设备簿/参数/数据库/守护状态）与 BLE 网关链路。
/// 设备簿与参数的唯一写入入口是 `localData`；网关连接身份的入口是 `gateway`。
final class AppState: ObservableObject {
    @Published private(set) var isPrivacyAccepted: Bool
    @Published private(set) var privacyConsent: PrivacyConsentState
    @Published private(set) var permissions = PermissionSnapshot()

    let preferences: PreferencesStore
    let localData: LocalDataStore
    let gateway: GatewayCoordinator

    private let permissionCoordinator = PermissionCoordinator()
    private var cancellables: Set<AnyCancellable> = []

    init(preferences: PreferencesStore = PreferencesStore()) {
        self.preferences = preferences
        let localData = LocalDataStore(keyValue: preferences.keyValueStore)
        self.localData = localData
        let gateway = GatewayCoordinator(
            keyValue: preferences.keyValueStore,
            boundDeviceIds: { localData.devices.map { $0.sensorId } }
        )
        self.gateway = gateway
        // 删除设备时同步清理该设备的本地展示读数（卡片立即消失）。
        localData.onDeviceRemoved = { [weak gateway] sensorId in
            gateway?.discardReadings(deviceId: sensorId)
        }
        let accepted = preferences.bool(forKey: PreferencesKeys.privacyPolicyAccepted)
        self.isPrivacyAccepted = accepted
        self.privacyConsent = accepted ? .accepted : .pending

        // 视图通过 @EnvironmentObject 只观察 AppState；这里转发嵌套状态的变化，
        // 否则 localData/gateway 的 @Published 更新不会触发界面刷新（实测缺陷 D1）。
        localData.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        gateway.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        permissionCoordinator.onChange = { [weak self] snapshot in
            self?.permissions = snapshot
        }
    }

    /// 同意隐私政策后：
    /// 1) 先落库同意状态；
    /// 2) 才允许请求通知/蓝牙权限。
    func acceptPrivacyPolicy() {
        preferences.set(true, forKey: PreferencesKeys.privacyPolicyAccepted)
        isPrivacyAccepted = true
        privacyConsent = .accepted
        AppLog.privacy.info("privacy policy accepted")
        permissionCoordinator.start()
        // 蓝牙权限提示由 CBCentralManager 创建触发，必须在同意之后才启动网关循环。
        gateway.activate()
    }

    /// 不同意：不请求任何权限，由界面按产品要求退出。
    func declinePrivacyPolicy() {
        isPrivacyAccepted = false
        privacyConsent = .declined
        AppLog.privacy.info("privacy policy declined")
    }

    /// 已同意后（例如从系统设置返回）刷新权限状态。
    func refreshPermissions() {
        guard isPrivacyAccepted else { return }
        permissionCoordinator.refresh()
    }
}
