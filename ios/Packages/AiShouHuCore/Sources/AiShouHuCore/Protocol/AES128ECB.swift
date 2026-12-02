import Foundation

/// AES-128 / ECB / NoPadding 的纯 Swift 实现（只用于解密网关聚合帧）。
///
/// 为什么自带实现：CryptoKit 不提供 ECB，CommonCrypto 在 SwiftPM 里需要额外模块映射，
/// 项目约束又不允许引入第三方库。实现只在 `GatewayReadEvaluator` 内部使用，并用
/// FIPS-197 附录 C 的公开测试向量验证；密钥不出现在日志/证据/设计文档中。
///
/// 注意：ECB 无填充、无完整性校验，这是既有设备的线上协议，不能替换成 CBC/GCM。
public enum AES128ECB {
    public enum AESError: Error, Equatable {
        case invalidKeyLength(actual: Int)
        case invalidBlockAlignment(actual: Int)
        case emptyInput
    }

    public static let blockBytes = 16
    public static let keyBytes = 16

    /// 解密任意 16 B 对齐的密文（ECB 逐块）。
    public static func decryptECB(_ ciphertext: [UInt8], key: [UInt8]) throws -> [UInt8] {
        guard key.count == keyBytes else {
            throw AESError.invalidKeyLength(actual: key.count)
        }
        guard !ciphertext.isEmpty else {
            throw AESError.emptyInput
        }
        guard ciphertext.count % blockBytes == 0 else {
            throw AESError.invalidBlockAlignment(actual: ciphertext.count)
        }

        let roundKeys = expandKey(key)
        var output: [UInt8] = []
        output.reserveCapacity(ciphertext.count)
        var offset = 0
        while offset < ciphertext.count {
            let block = Array(ciphertext[offset..<(offset + blockBytes)])
            output.append(contentsOf: decryptBlock(block, roundKeys: roundKeys))
            offset += blockBytes
        }
        return output
    }

    /// 加密（仅用于宿主测试构造输入与往返校验；产品路径不需要）。
    static func encryptECB(_ plaintext: [UInt8], key: [UInt8]) throws -> [UInt8] {
        guard key.count == keyBytes else {
            throw AESError.invalidKeyLength(actual: key.count)
        }
        guard !plaintext.isEmpty else {
            throw AESError.emptyInput
        }
        guard plaintext.count % blockBytes == 0 else {
            throw AESError.invalidBlockAlignment(actual: plaintext.count)
        }

        let roundKeys = expandKey(key)
        var output: [UInt8] = []
        output.reserveCapacity(plaintext.count)
        var offset = 0
        while offset < plaintext.count {
            let block = Array(plaintext[offset..<(offset + blockBytes)])
            output.append(contentsOf: encryptBlock(block, roundKeys: roundKeys))
            offset += blockBytes
        }
        return output
    }

    // MARK: - 轮函数

    private static func encryptBlock(_ block: [UInt8], roundKeys: [[UInt8]]) -> [UInt8] {
        var state = block
        addRoundKey(&state, roundKeys[0])
        for round in 1...9 {
            subBytes(&state)
            shiftRows(&state)
            mixColumns(&state)
            addRoundKey(&state, roundKeys[round])
        }
        subBytes(&state)
        shiftRows(&state)
        addRoundKey(&state, roundKeys[10])
        return state
    }

    private static func decryptBlock(_ block: [UInt8], roundKeys: [[UInt8]]) -> [UInt8] {
        var state = block
        addRoundKey(&state, roundKeys[10])
        var round = 9
        while round >= 1 {
            invShiftRows(&state)
            invSubBytes(&state)
            addRoundKey(&state, roundKeys[round])
            invMixColumns(&state)
            round -= 1
        }
        invShiftRows(&state)
        invSubBytes(&state)
        addRoundKey(&state, roundKeys[0])
        return state
    }

    private static func addRoundKey(_ state: inout [UInt8], _ roundKey: [UInt8]) {
        for index in 0..<blockBytes {
            state[index] ^= roundKey[index]
        }
    }

    private static func subBytes(_ state: inout [UInt8]) {
        for index in 0..<blockBytes {
            state[index] = sbox[Int(state[index])]
        }
    }

    private static func invSubBytes(_ state: inout [UInt8]) {
        for index in 0..<blockBytes {
            state[index] = invSbox[Int(state[index])]
        }
    }

    /// 行移位：state[row + 4*col]。
    private static func shiftRows(_ state: inout [UInt8]) {
        let original = state
        for row in 0..<4 {
            for col in 0..<4 {
                state[row + 4 * col] = original[row + 4 * ((col + row) % 4)]
            }
        }
    }

    private static func invShiftRows(_ state: inout [UInt8]) {
        let original = state
        for row in 0..<4 {
            for col in 0..<4 {
                state[row + 4 * col] = original[row + 4 * ((col - row + 4) % 4)]
            }
        }
    }

    private static func mixColumns(_ state: inout [UInt8]) {
        for col in 0..<4 {
            let base = 4 * col
            let s0 = state[base]
            let s1 = state[base + 1]
            let s2 = state[base + 2]
            let s3 = state[base + 3]
            state[base] = gmul(s0, 2) ^ gmul(s1, 3) ^ s2 ^ s3
            state[base + 1] = s0 ^ gmul(s1, 2) ^ gmul(s2, 3) ^ s3
            state[base + 2] = s0 ^ s1 ^ gmul(s2, 2) ^ gmul(s3, 3)
            state[base + 3] = gmul(s0, 3) ^ s1 ^ s2 ^ gmul(s3, 2)
        }
    }

    private static func invMixColumns(_ state: inout [UInt8]) {
        for col in 0..<4 {
            let base = 4 * col
            let s0 = state[base]
            let s1 = state[base + 1]
            let s2 = state[base + 2]
            let s3 = state[base + 3]
            state[base] = gmul(s0, 0x0E) ^ gmul(s1, 0x0B) ^ gmul(s2, 0x0D) ^ gmul(s3, 0x09)
            state[base + 1] = gmul(s0, 0x09) ^ gmul(s1, 0x0E) ^ gmul(s2, 0x0B) ^ gmul(s3, 0x0D)
            state[base + 2] = gmul(s0, 0x0D) ^ gmul(s1, 0x09) ^ gmul(s2, 0x0E) ^ gmul(s3, 0x0B)
            state[base + 3] = gmul(s0, 0x0B) ^ gmul(s1, 0x0D) ^ gmul(s2, 0x09) ^ gmul(s3, 0x0E)
        }
    }

    // MARK: - 密钥扩展

    private static func expandKey(_ key: [UInt8]) -> [[UInt8]] {
        var words: [[UInt8]] = []
        words.reserveCapacity(44)
        for index in 0..<4 {
            words.append(Array(key[(4 * index)..<(4 * index + 4)]))
        }

        var rcon: UInt8 = 0x01
        for index in 4..<44 {
            var temp = words[index - 1]
            if index % 4 == 0 {
                temp = [
                    sbox[Int(temp[1])],
                    sbox[Int(temp[2])],
                    sbox[Int(temp[3])],
                    sbox[Int(temp[0])]
                ]
                temp[0] ^= rcon
                rcon = xtime(rcon)
            }
            let previous = words[index - 4]
            var word = [UInt8](repeating: 0, count: 4)
            for byte in 0..<4 {
                word[byte] = previous[byte] ^ temp[byte]
            }
            words.append(word)
        }

        var roundKeys: [[UInt8]] = []
        roundKeys.reserveCapacity(11)
        for round in 0..<11 {
            var roundKey: [UInt8] = []
            roundKey.reserveCapacity(16)
            for word in 0..<4 {
                roundKey.append(contentsOf: words[round * 4 + word])
            }
            roundKeys.append(roundKey)
        }
        return roundKeys
    }

    private static func xtime(_ value: UInt8) -> UInt8 {
        return (value & 0x80) != 0 ? ((value << 1) ^ 0x1B) : (value << 1)
    }

    private static func gmul(_ a: UInt8, _ b: UInt8) -> UInt8 {
        var left = a
        var right = b
        var result: UInt8 = 0
        for _ in 0..<8 {
            if (right & 0x01) != 0 {
                result ^= left
            }
            let highBit = (left & 0x80) != 0
            left <<= 1
            if highBit {
                left ^= 0x1B
            }
            right >>= 1
        }
        return result
    }

    // MARK: - 常量表（FIPS-197）

    private static let sbox: [UInt8] = [
        0x63, 0x7C, 0x77, 0x7B, 0xF2, 0x6B, 0x6F, 0xC5, 0x30, 0x01, 0x67, 0x2B, 0xFE, 0xD7, 0xAB, 0x76,
        0xCA, 0x82, 0xC9, 0x7D, 0xFA, 0x59, 0x47, 0xF0, 0xAD, 0xD4, 0xA2, 0xAF, 0x9C, 0xA4, 0x72, 0xC0,
        0xB7, 0xFD, 0x93, 0x26, 0x36, 0x3F, 0xF7, 0xCC, 0x34, 0xA5, 0xE5, 0xF1, 0x71, 0xD8, 0x31, 0x15,
        0x04, 0xC7, 0x23, 0xC3, 0x18, 0x96, 0x05, 0x9A, 0x07, 0x12, 0x80, 0xE2, 0xEB, 0x27, 0xB2, 0x75,
        0x09, 0x83, 0x2C, 0x1A, 0x1B, 0x6E, 0x5A, 0xA0, 0x52, 0x3B, 0xD6, 0xB3, 0x29, 0xE3, 0x2F, 0x84,
        0x53, 0xD1, 0x00, 0xED, 0x20, 0xFC, 0xB1, 0x5B, 0x6A, 0xCB, 0xBE, 0x39, 0x4A, 0x4C, 0x58, 0xCF,
        0xD0, 0xEF, 0xAA, 0xFB, 0x43, 0x4D, 0x33, 0x85, 0x45, 0xF9, 0x02, 0x7F, 0x50, 0x3C, 0x9F, 0xA8,
        0x51, 0xA3, 0x40, 0x8F, 0x92, 0x9D, 0x38, 0xF5, 0xBC, 0xB6, 0xDA, 0x21, 0x10, 0xFF, 0xF3, 0xD2,
        0xCD, 0x0C, 0x13, 0xEC, 0x5F, 0x97, 0x44, 0x17, 0xC4, 0xA7, 0x7E, 0x3D, 0x64, 0x5D, 0x19, 0x73,
        0x60, 0x81, 0x4F, 0xDC, 0x22, 0x2A, 0x90, 0x88, 0x46, 0xEE, 0xB8, 0x14, 0xDE, 0x5E, 0x0B, 0xDB,
        0xE0, 0x32, 0x3A, 0x0A, 0x49, 0x06, 0x24, 0x5C, 0xC2, 0xD3, 0xAC, 0x62, 0x91, 0x95, 0xE4, 0x79,
        0xE7, 0xC8, 0x37, 0x6D, 0x8D, 0xD5, 0x4E, 0xA9, 0x6C, 0x56, 0xF4, 0xEA, 0x65, 0x7A, 0xAE, 0x08,
        0xBA, 0x78, 0x25, 0x2E, 0x1C, 0xA6, 0xB4, 0xC6, 0xE8, 0xDD, 0x74, 0x1F, 0x4B, 0xBD, 0x8B, 0x8A,
        0x70, 0x3E, 0xB5, 0x66, 0x48, 0x03, 0xF6, 0x0E, 0x61, 0x35, 0x57, 0xB9, 0x86, 0xC1, 0x1D, 0x9E,
        0xE1, 0xF8, 0x98, 0x11, 0x69, 0xD9, 0x8E, 0x94, 0x9B, 0x1E, 0x87, 0xE9, 0xCE, 0x55, 0x28, 0xDF,
        0x8C, 0xA1, 0x89, 0x0D, 0xBF, 0xE6, 0x42, 0x68, 0x41, 0x99, 0x2D, 0x0F, 0xB0, 0x54, 0xBB, 0x16
    ]

    private static let invSbox: [UInt8] = [
        0x52, 0x09, 0x6A, 0xD5, 0x30, 0x36, 0xA5, 0x38, 0xBF, 0x40, 0xA3, 0x9E, 0x81, 0xF3, 0xD7, 0xFB,
        0x7C, 0xE3, 0x39, 0x82, 0x9B, 0x2F, 0xFF, 0x87, 0x34, 0x8E, 0x43, 0x44, 0xC4, 0xDE, 0xE9, 0xCB,
        0x54, 0x7B, 0x94, 0x32, 0xA6, 0xC2, 0x23, 0x3D, 0xEE, 0x4C, 0x95, 0x0B, 0x42, 0xFA, 0xC3, 0x4E,
        0x08, 0x2E, 0xA1, 0x66, 0x28, 0xD9, 0x24, 0xB2, 0x76, 0x5B, 0xA2, 0x49, 0x6D, 0x8B, 0xD1, 0x25,
        0x72, 0xF8, 0xF6, 0x64, 0x86, 0x68, 0x98, 0x16, 0xD4, 0xA4, 0x5C, 0xCC, 0x5D, 0x65, 0xB6, 0x92,
        0x6C, 0x70, 0x48, 0x50, 0xFD, 0xED, 0xB9, 0xDA, 0x5E, 0x15, 0x46, 0x57, 0xA7, 0x8D, 0x9D, 0x84,
        0x90, 0xD8, 0xAB, 0x00, 0x8C, 0xBC, 0xD3, 0x0A, 0xF7, 0xE4, 0x58, 0x05, 0xB8, 0xB3, 0x45, 0x06,
        0xD0, 0x2C, 0x1E, 0x8F, 0xCA, 0x3F, 0x0F, 0x02, 0xC1, 0xAF, 0xBD, 0x03, 0x01, 0x13, 0x8A, 0x6B,
        0x3A, 0x91, 0x11, 0x41, 0x4F, 0x67, 0xDC, 0xEA, 0x97, 0xF2, 0xCF, 0xCE, 0xF0, 0xB4, 0xE6, 0x73,
        0x96, 0xAC, 0x74, 0x22, 0xE7, 0xAD, 0x35, 0x85, 0xE2, 0xF9, 0x37, 0xE8, 0x1C, 0x75, 0xDF, 0x6E,
        0x47, 0xF1, 0x1A, 0x71, 0x1D, 0x29, 0xC5, 0x89, 0x6F, 0xB7, 0x62, 0x0E, 0xAA, 0x18, 0xBE, 0x1B,
        0xFC, 0x56, 0x3E, 0x4B, 0xC6, 0xD2, 0x79, 0x20, 0x9A, 0xDB, 0xC0, 0xFE, 0x78, 0xCD, 0x5A, 0xF4,
        0x1F, 0xDD, 0xA8, 0x33, 0x88, 0x07, 0xC7, 0x31, 0xB1, 0x12, 0x10, 0x59, 0x27, 0x80, 0xEC, 0x5F,
        0x60, 0x51, 0x7F, 0xA9, 0x19, 0xB5, 0x4A, 0x0D, 0x2D, 0xE5, 0x7A, 0x9F, 0x93, 0xC9, 0x9C, 0xEF,
        0xA0, 0xE0, 0x3B, 0x4D, 0xAE, 0x2A, 0xF5, 0xB0, 0xC8, 0xEB, 0xBB, 0x3C, 0x83, 0x53, 0x99, 0x61,
        0x17, 0x2B, 0x04, 0x7E, 0xBA, 0x77, 0xD6, 0x26, 0xE1, 0x69, 0x14, 0x63, 0x55, 0x21, 0x0C, 0x7D
    ]
}
