import Foundation
import Security

/// 随包 CA 解析：同时接受 PEM 与 DER（Android assets 的 `jd-ca.crt` 是单证书 PEM）。
/// 解析失败返回空数组；调用方必须因此拒绝连接，不能降级为系统信任或跳过校验。
public enum BundledCA {
    public static func parse(_ data: Data) -> [SecCertificate] {
        if let text = String(data: data, encoding: .utf8), text.contains("BEGIN CERTIFICATE") {
            return pemCertificates(text)
        }
        if let certificate = SecCertificateCreateWithData(nil, data as CFData) {
            return [certificate]
        }
        return []
    }

    public static func pemCertificates(_ pem: String) -> [SecCertificate] {
        var certificates: [SecCertificate] = []
        var collecting = false
        var base64 = ""
        // 注意：Swift 的 Character 把 CRLF 视为一个字符，直接按 "\n" 拆分对 CRLF 文件无效。
        // 随包 CA 是 CRLF（Android assets 原样复制），必须先归一化换行。
        let normalized = pem
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        for rawLine in normalized.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line == "-----BEGIN CERTIFICATE-----" {
                collecting = true
                base64 = ""
            } else if line == "-----END CERTIFICATE-----" {
                if collecting,
                   let der = Data(base64Encoded: base64, options: [.ignoreUnknownCharacters]),
                   let certificate = SecCertificateCreateWithData(nil, der as CFData) {
                    certificates.append(certificate)
                }
                collecting = false
                base64 = ""
            } else if collecting {
                base64 += line
            }
        }
        return certificates
    }
}
