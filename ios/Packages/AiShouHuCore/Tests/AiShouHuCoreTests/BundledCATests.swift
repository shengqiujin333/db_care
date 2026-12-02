import XCTest
@testable import AiShouHuCore

/// 随包 CA 解析（PEM/DER）与不降级约束。
final class BundledCATests: XCTestCase {
    /// 真实随包 CA（公开信任锚，CRLF 行尾，与 Android assets 逐字节一致）。
    private func bundledCA() throws -> Data {
        let url = try XCTUnwrap(
            Bundle.module.url(forResource: "jd-ca", withExtension: "crt", subdirectory: "Fixtures")
        )
        return try Data(contentsOf: url)
    }

    func testParsesBundledPemWithCRLFLineEndings() throws {
        let data = try bundledCA()
        XCTAssertTrue(String(data: data, encoding: .utf8)?.contains("\r\n") ?? false, "fixture 必须是 CRLF")
        let certificates = BundledCA.parse(data)
        XCTAssertEqual(certificates.count, 1, "CRLF PEM 必须解析出一张证书")
        XCTAssertEqual(
            SecCertificateCopySubjectSummary(certificates[0]) as String?,
            "Tiktok Root CA"
        )
    }

    func testParsesSamePemWithLFLineEndings() throws {
        let text = try XCTUnwrap(String(data: try bundledCA(), encoding: .utf8))
        let lf = text.replacingOccurrences(of: "\r\n", with: "\n")
        XCTAssertEqual(BundledCA.parse(Data(lf.utf8)).count, 1)
    }

    func testInvalidInputReturnsNoCertificatesInsteadOfFakeAnchor() {
        XCTAssertTrue(BundledCA.parse(Data("not a certificate".utf8)).isEmpty)
        XCTAssertTrue(BundledCA.parse(Data()).isEmpty)
        XCTAssertTrue(BundledCA.pemCertificates("").isEmpty)
        XCTAssertTrue(
            BundledCA.pemCertificates("-----BEGIN CERTIFICATE-----\nnot-base64!!\n-----END CERTIFICATE-----").isEmpty
        )
    }
}
