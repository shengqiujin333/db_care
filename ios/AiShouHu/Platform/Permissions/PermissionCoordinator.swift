import CoreBluetooth
import Foundation
import UserNotifications

/// 权限快照。只描述系统实际状态，不推断“应该能用”。
struct PermissionSnapshot: Equatable {
    enum NotificationStatus: String {
        case unknown
        case authorized
        case denied
        case provisional
        case ephemeral
    }

    var notification: NotificationStatus = .unknown
    var bluetoothAuthorization: CBManagerAuthorization = .notDetermined
    /// nil 表示未知（蓝牙尚未初始化或系统暂时不可判定）。
    var bluetoothPoweredOn: Bool?

    var notificationDenied: Bool {
        return notification == .denied
    }

    var bluetoothDenied: Bool {
        return bluetoothAuthorization == .denied || bluetoothAuthorization == .restricted
    }

    var bluetoothOff: Bool {
        return bluetoothPoweredOn == false
    }
}

/// 通知授权：首次进入主界面时请求一次；拒绝后不反复弹系统弹窗。
enum NotificationAuthorization {
    static func requestIfNeeded(completion: @escaping (PermissionSnapshot.NotificationStatus) -> Void) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            if settings.authorizationStatus == .notDetermined {
                center.requestAuthorization(options: [.alert, .sound, .badge]) { _, error in
                    if let error = error {
                        AppLog.permissions.error(
                            "notification authorization error: \(error.localizedDescription, privacy: .public)"
                        )
                    }
                    AppLog.permissions.info("notification authorization completed")
                    currentStatus(completion: completion)
                }
            } else {
                let mapped = map(settings.authorizationStatus)
                DispatchQueue.main.async { completion(mapped) }
            }
        }
    }

    static func currentStatus(completion: @escaping (PermissionSnapshot.NotificationStatus) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let mapped = map(settings.authorizationStatus)
            DispatchQueue.main.async { completion(mapped) }
        }
    }

    private static func map(_ status: UNAuthorizationStatus) -> PermissionSnapshot.NotificationStatus {
        switch status {
        case .notDetermined:
            return .unknown
        case .denied:
            return .denied
        case .authorized:
            return .authorized
        case .provisional:
            return .provisional
        case .ephemeral:
            return .ephemeral
        @unknown default:
            return .unknown
        }
    }
}

/// 权限编排：
/// - 仅在隐私政策被同意后调用；
/// - 通知权限走 UNUserNotificationCenter；
/// - 蓝牙权限由 CoreBluetooth 首次访问触发（Info.plist 的 NSBluetoothAlwaysUsageDescription）；
/// - 状态变化回调到主线程，供界面显示可见降级提示。
final class PermissionCoordinator: NSObject, CBCentralManagerDelegate {
    var onChange: ((PermissionSnapshot) -> Void)?

    private var snapshot = PermissionSnapshot()
    private var central: CBCentralManager?
    private var isStarted = false

    func start() {
        guard !isStarted else { return }
        isStarted = true

        NotificationAuthorization.requestIfNeeded { [weak self] status in
            guard let self = self else { return }
            self.snapshot.notification = status
            self.publish()
        }

        // 创建 central 会触发系统蓝牙授权提示（未决定时）。BLE 读取链路本身由后续增量实现。
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func refresh() {
        NotificationAuthorization.currentStatus { [weak self] status in
            guard let self = self else { return }
            self.snapshot.notification = status
            self.publish()
        }
        guard let central = central else { return }
        snapshot.bluetoothAuthorization = CBCentralManager.authorization
        snapshot.bluetoothPoweredOn = poweredOn(from: central.state)
        publish()
    }

    private func publish() {
        let value = snapshot
        DispatchQueue.main.async { [weak self] in
            self?.onChange?(value)
        }
    }

    private func poweredOn(from state: CBManagerState) -> Bool? {
        switch state {
        case .poweredOn:
            return true
        case .poweredOff:
            return false
        case .unauthorized:
            return nil
        case .unsupported:
            return false
        case .unknown, .resetting:
            return nil
        @unknown default:
            return nil
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        snapshot.bluetoothAuthorization = CBCentralManager.authorization
        snapshot.bluetoothPoweredOn = poweredOn(from: central.state)
        publish()
    }
}
