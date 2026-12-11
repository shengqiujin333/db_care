import Foundation
import os

/// 结构化日志入口。
/// 约束：日志与证据中不得出现 AES 密钥、MQTT 口令、CA 私钥、完整手机号。
enum AppLog {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.jinyuni.aishouhu"

    static let lifecycle = Logger(subsystem: subsystem, category: "lifecycle")
    static let privacy = Logger(subsystem: subsystem, category: "privacy")
    static let permissions = Logger(subsystem: subsystem, category: "permissions")
    static let ui = Logger(subsystem: subsystem, category: "ui")
    static let diagnostics = Logger(subsystem: subsystem, category: "diagnostics")
    static let storage = Logger(subsystem: subsystem, category: "storage")
    static let ble = Logger(subsystem: subsystem, category: "ble")
    static let mqtt = Logger(subsystem: subsystem, category: "mqtt")
    static let upload = Logger(subsystem: subsystem, category: "upload")
    static let alarm = Logger(subsystem: subsystem, category: "alarm")
    static let report = Logger(subsystem: subsystem, category: "report")
}
