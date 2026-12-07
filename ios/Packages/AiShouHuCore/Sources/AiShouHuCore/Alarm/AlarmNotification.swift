import Foundation

/// 报警通知内容（与 Android `sendAlarmNotification` 的标题/正文规则一致）。
public struct AlarmNotificationContent: Equatable {
    public static let categoryIdentifier = "alarm"
    public static let stopActionIdentifier = "stop_alarm"

    public let identifier: String
    public let title: String
    public let body: String
    public let categoryIdentifier: String

    public init(deviceId: String, deviceName: String, message: String) {
        self.identifier = deviceId
        let trimmedName = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.title = trimmedName.isEmpty ? "[\(deviceId)] 报警" : "[\(trimmedName)] 报警"
        self.body = "\(message)\n设备: \(trimmedName.isEmpty ? deviceId : trimmedName)"
        self.categoryIdentifier = AlarmNotificationContent.categoryIdentifier
    }
}
