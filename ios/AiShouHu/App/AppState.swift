import Combine
import Foundation

enum PrivacyConsentState: Equatable {
    case pending
    case accepted
    case declined
}

/// 应用级状态入口：隐私同意、权限，以及本地域（设备簿/参数/数据库/守护状态）。
/// 设备簿与参数的唯一写入入口是 `localData`，避免多个状态源。
final class AppState: ObservableObject {
    @Published private(set) var isPrivacyAccepted: Bool
    @Published private(set) var privacyConsent: PrivacyConsentState
    @Published private(set) var permissions = PermissionSnapshot()

    let preferences: PreferencesStore
    let localData: LocalDataStore

    private let permissionCoordinator = PermissionCoordinator()

    init(preferences: PreferencesStore = PreferencesStore()) {
        self.preferences = preferences
        self.localData = LocalDataStore(keyValue: preferences.keyValueStore)
        let accepted = preferences.bool(forKey: PreferencesKeys.privacyPolicyAccepted)
        self.isPrivacyAccepted = accepted
        self.privacyConsent = accepted ? .accepted : .pending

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
