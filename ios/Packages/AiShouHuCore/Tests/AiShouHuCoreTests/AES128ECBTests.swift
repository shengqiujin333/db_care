import XCTest
@testable import AiShouHuCore

/// AES-128/ECB/NoPadding 的公开测试向量（FIPS-197 附录 B/C.1）。
final class AES128ECBTests: XCTestCase {

    func testDecryptsFips197AppendixC1Vector() throws {
        let key: [UInt8] = [
            0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07,
            0x08, 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F
        ]
        let plaintext: [UInt8] = [
            0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77,
            0x88, 0x99, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF
        ]
        let ciphertext: [UInt8] = [
            0x69, 0xC4, 0xE0, 0xD8, 0x6A, 0x7B, 0x04, 0x30,
            0xD8, 0xCD, 0xB7, 0x80, 0x70, 0xB4, 0xC5, 0x5A
        ]

        XCTAssertEqual(try AES128ECB.decryptECB(ciphertext, key: key), plaintext)
        XCTAssertEqual(try AES128ECB.encryptECB(plaintext, key: key), ciphertext)
    }

    func testDecryptsFips197AppendixBVector() throws {
        let key: [UInt8] = [
            0x2B, 0x7E, 0x15, 0x16, 0x28, 0xAE, 0xD2, 0xA6,
            0xAB, 0xF7, 0x15, 0x88, 0x09, 0xCF, 0x4F, 0x3C
        ]
        let plaintext: [UInt8] = [
            0x32, 0x43, 0xF6, 0xA8, 0x88, 0x5A, 0x30, 0x8D,
            0x31, 0x31, 0x98, 0xA2, 0xE0, 0x37, 0x07, 0x34
        ]
        let ciphertext: [UInt8] = [
            0x39, 0x25, 0x84, 0x1D, 0x02, 0xDC, 0x09, 0xFB,
            0xDC, 0x11, 0x85, 0x97, 0x19, 0x6A, 0x0B, 0x32
        ]

        XCTAssertEqual(try AES128ECB.decryptECB(ciphertext, key: key), plaintext)
    }

    func testECBDecryptsEachBlockIndependently() throws {
        let key: [UInt8] = [
            0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07,
            0x08, 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F
        ]
        let blockA: [UInt8] = [
            0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77,
            0x88, 0x99, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF
        ]
        let blockB: [UInt8] = Array(repeating: 0x5A, count: 16)
        let cipherA = try AES128ECB.encryptECB(blockA, key: key)
        let cipherB = try AES128ECB.encryptECB(blockB, key: key)

        let decrypted = try AES128ECB.decryptECB(cipherA + cipherB, key: key)
        XCTAssertEqual(decrypted, blockA + blockB)
        XCTAssertEqual(try AES128ECB.decryptECB(cipherA, key: key), blockA)
    }

    func testRejectsInvalidKeyLength() {
        XCTAssertThrowsError(try AES128ECB.decryptECB(Array(repeating: 0, count: 16), key: Array(repeating: 0, count: 15))) {
            XCTAssertEqual($0 as? AES128ECB.AESError, .invalidKeyLength(actual: 15))
        }
        XCTAssertThrowsError(try AES128ECB.decryptECB(Array(repeating: 0, count: 16), key: Array(repeating: 0, count: 17)))
    }

    func testRejectsUnalignedAndEmptyCiphertext() {
        let key: [UInt8] = Array(repeating: 0x01, count: 16)
        XCTAssertThrowsError(try AES128ECB.decryptECB([], key: key)) {
            XCTAssertEqual($0 as? AES128ECB.AESError, .emptyInput)
        }
        XCTAssertThrowsError(try AES128ECB.decryptECB(Array(repeating: 0, count: 15), key: key)) {
            XCTAssertEqual($0 as? AES128ECB.AESError, .invalidBlockAlignment(actual: 15))
        }
    }
}
