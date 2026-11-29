import Foundation

/// 核心包基线标识。仅用于实现与测试记录，不参与任何线上协议。
public enum CoreBaseline {
    public static let version = "0.1.0"

    /// 设计 IA-001 规定的分层目录：协议 / 遥测 / 域 / 报表 / 上传策略。
    public static let layers = ["protocol", "telemetry", "domain", "report", "upload"]

    /// Package.swift 的平台声明应与下列最低版本一致；若后续被迫提高，
    /// 必须先在设计与产品记录中说明，不能在实现里默默提高。
    public static let minimumIOSMajor = 14
    public static let minimumMacOSMajor = 11
}
