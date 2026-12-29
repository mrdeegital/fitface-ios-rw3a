import CommonCrypto
import CryptoKit
import Foundation
import Security

public enum XiaomiCryptoError: Error, LocalizedError, Equatable {
    case invalidAuthKeyLength
    case invalidAuthKeyHex
    case invalidNonceLength
    case aesBlockEncryptionFailed(Int32)
    case ciphertextTooShort
    case authenticationTagMismatch
    case watchHMACMismatch
    case sessionNotDerived

    public var errorDescription: String? {
        switch self {
        case .invalidAuthKeyLength:
            return "Xiaomi Auth Key harus tepat 32 karakter hex (16 byte)."
        case .invalidAuthKeyHex:
            return "Xiaomi Auth Key mengandung karakter non-hexadecimal."
        case .invalidNonceLength:
            return "Panjang nonce tidak valid (16 byte untuk handshake / 12 byte untuk AES-CCM)."
        case let .aesBlockEncryptionFailed(status):
            return "CommonCrypto AES-128-ECB gagal (status \(status))."
        case .ciphertextTooShort:
            return "Ciphertext AES-CCM terlalu pendek untuk MAC tag 4-byte."
        case .authenticationTagMismatch:
            return "Verifikasi MAC tag AES-128-CCM gagal."
        case .watchHMACMismatch:
            return "Verifikasi HMAC jam gagal — pastikan Xiaomi Auth Key 32-hex Anda benar dan belum berubah akibat pairing ulang."
        case .sessionNotDerived:
            return "Kunci sesi belum diturunkan dari handshake autentikasi."
        }
    }
}

public struct XiaomiSessionKeys: Equatable, Sendable {
    public let decryptionKey: Data
    public let encryptionKey: Data
    public let decryptionNonce: Data
    public let encryptionNonce: Data
}

/// Pure Apple-framework implementation (`CryptoKit` + `CommonCrypto`) of Xiaomi BLE V1 cryptography,
/// verified against Gadgetbridge `XiaomiAuthService.java` and Python `cryptography.AESCCM`.
public enum XiaomiCrypto {
    private static let miwearAuthLabel = Data("miwear-auth".utf8)
    public static let ccmTagLength = 4 // 32-bit MAC tag

    public static func parseAuthKey(hexString: String) throws -> Data {
        var cleaned = hexString
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "-", with: "")

        if cleaned.lowercased().hasPrefix("0x") {
            cleaned = String(cleaned.dropFirst(2))
        }

        guard cleaned.count == 32 else { throw XiaomiCryptoError.invalidAuthKeyLength }

        var result = Data(capacity: 16)
        var idx = cleaned.startIndex
        for _ in 0..<16 {
            let next = cleaned.index(idx, offsetBy: 2)
            guard let byte = UInt8(cleaned[idx..<next], radix: 16) else {
                throw XiaomiCryptoError.invalidAuthKeyHex
            }
            result.append(byte)
            idx = next
        }
        return result
    }

    public static func randomBytes(count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        if status != errSecSuccess {
            for i in 0..<count { bytes[i] = UInt8.random(in: 0...255) }
        }
        return Data(bytes)
    }

    public static func hmacSHA256(key: Data, message: Data) -> Data {
        let symKey = SymmetricKey(data: key)
        return Data(HMAC<SHA256>.authenticationCode(for: message, using: symKey))
    }

    public static func deriveKeyMaterial(secretKey: Data, phoneNonce: Data, watchNonce: Data) throws -> Data {
        guard secretKey.count == 16 else { throw XiaomiCryptoError.invalidAuthKeyLength }
        guard phoneNonce.count == 16, watchNonce.count == 16 else { throw XiaomiCryptoError.invalidNonceLength }

        var combinedNonces = Data(capacity: 32)
        combinedNonces.append(phoneNonce)
        combinedNonces.append(watchNonce)

        let prk = hmacSHA256(key: combinedNonces, message: secretKey)
        var output = Data(capacity: 64)
        var previous = Data()
        var counter: UInt8 = 1

        while output.count < 64 {
            var blockInput = Data()
            blockInput.append(previous)
            blockInput.append(miwearAuthLabel)
            blockInput.append(counter)
            previous = hmacSHA256(key: prk, message: blockInput)
            output.append(previous)
            counter &+= 1
        }
        return output.prefix(64)
    }

    // MARK: - RFC 3610 AES-128-CCM (12-byte Nonce, 4-byte Tag, Empty AAD)

    private static func aes128ECBBlock(key: [UInt8], block: [UInt8]) throws -> [UInt8] {
        var out = [UInt8](repeating: 0, count: kCCBlockSizeAES128)
        var outLen: size_t = 0
        let status = CCCrypt(
            CCOperation(kCCEncrypt),
            CCAlgorithm(kCCAlgorithmAES),
            CCOptions(kCCOptionECBMode),
            key,
            kCCKeySizeAES128,
            nil,
            block,
            kCCBlockSizeAES128,
            &out,
            kCCBlockSizeAES128,
            &outLen
        )
        guard status == kCCSuccess, outLen == kCCBlockSizeAES128 else {
            throw XiaomiCryptoError.aesBlockEncryptionFailed(status)
        }
        return out
    }

    private static func makeCounterBlock(nonce: [UInt8], counter: UInt32) -> [UInt8] {
        var a = [UInt8](repeating: 0, count: 16)
        a[0] = 0x02
        for i in 0..<12 { a[1 + i] = nonce[i] }
        a[13] = UInt8((counter >> 16) & 0xFF)
        a[14] = UInt8((counter >> 8) & 0xFF)
        a[15] = UInt8(counter & 0xFF)
        return a
    }

    private static func computeCBCMAC(key: [UInt8], nonce: [UInt8], plaintext: [UInt8]) throws -> [UInt8] {
        var b0 = [UInt8](repeating: 0, count: 16)
        b0[0] = 0x0A
        for i in 0..<12 { b0[1 + i] = nonce[i] }
        let msgLen = UInt32(plaintext.count)
        b0[13] = UInt8((msgLen >> 16) & 0xFF)
        b0[14] = UInt8((msgLen >> 8) & 0xFF)
        b0[15] = UInt8(msgLen & 0xFF)

        var x = try aes128ECBBlock(key: key, block: b0)
        var offset = 0
        while offset < plaintext.count {
            var block = [UInt8](repeating: 0, count: 16)
            let chunkLen = min(16, plaintext.count - offset)
            for i in 0..<chunkLen { block[i] = plaintext[offset + i] ^ x[i] }
            for i in chunkLen..<16 { block[i] = x[i] }
            x = try aes128ECBBlock(key: key, block: block)
            offset += 16
        }
        return Array(x.prefix(ccmTagLength))
    }

    public static func aes128CCMEncrypt(key: Data, nonce12: Data, plaintext: Data) throws -> Data {
        guard key.count == 16 else { throw XiaomiCryptoError.invalidAuthKeyLength }
        guard nonce12.count == 12 else { throw XiaomiCryptoError.invalidNonceLength }

        let keyBytes = [UInt8](key)
        let nonceBytes = [UInt8](nonce12)
        let ptBytes = [UInt8](plaintext)

        let rawTag = try computeCBCMAC(key: keyBytes, nonce: nonceBytes, plaintext: ptBytes)
        let s0 = try aes128ECBBlock(key: keyBytes, block: makeCounterBlock(nonce: nonceBytes, counter: 0))

        var out = [UInt8](repeating: 0, count: ptBytes.count + ccmTagLength)
        var offset = 0
        var blockIndex: UInt32 = 1

        while offset < ptBytes.count {
            let s = try aes128ECBBlock(key: keyBytes, block: makeCounterBlock(nonce: nonceBytes, counter: blockIndex))
            let chunkLen = min(16, ptBytes.count - offset)
            for i in 0..<chunkLen { out[offset + i] = ptBytes[offset + i] ^ s[i] }
            offset += 16
            blockIndex &+= 1
        }
        for i in 0..<ccmTagLength { out[ptBytes.count + i] = rawTag[i] ^ s0[i] }
        return Data(out)
    }

    public static func aes128CCMDecrypt(
        key: Data,
        nonce12: Data,
        ciphertextWithTag: Data,
        verifyTag: Bool = true
    ) throws -> Data {
        guard key.count == 16 else { throw XiaomiCryptoError.invalidAuthKeyLength }
        guard nonce12.count == 12 else { throw XiaomiCryptoError.invalidNonceLength }
        guard ciphertextWithTag.count >= ccmTagLength else { throw XiaomiCryptoError.ciphertextTooShort }

        let keyBytes = [UInt8](key)
        let nonceBytes = [UInt8](nonce12)
        let total = [UInt8](ciphertextWithTag)
        let ctLen = total.count - ccmTagLength
        let receivedTag = Array(total[ctLen..<total.count])

        var ptBytes = [UInt8](repeating: 0, count: ctLen)
        var offset = 0
        var blockIndex: UInt32 = 1

        while offset < ctLen {
            let s = try aes128ECBBlock(key: keyBytes, block: makeCounterBlock(nonce: nonceBytes, counter: blockIndex))
            let chunkLen = min(16, ctLen - offset)
            for i in 0..<chunkLen { ptBytes[offset + i] = total[offset + i] ^ s[i] }
            offset += 16
            blockIndex &+= 1
        }

        if verifyTag {
            let computedRawTag = try computeCBCMAC(key: keyBytes, nonce: nonceBytes, plaintext: ptBytes)
            let s0 = try aes128ECBBlock(key: keyBytes, block: makeCounterBlock(nonce: nonceBytes, counter: 0))
            var diff: UInt8 = 0
            for i in 0..<ccmTagLength { diff |= (computedRawTag[i] ^ s0[i]) ^ receivedTag[i] }
            guard diff == 0 else { throw XiaomiCryptoError.authenticationTagMismatch }
        }
        return Data(ptBytes)
    }

    // MARK: - Protocol Checksums

    private static let crc32Table: [UInt32] = {
        (0..<256).map { i -> UInt32 in
            var c = UInt32(i)
            for _ in 0..<8 { c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1) }
            return c
        }
    }()

    public static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            let idx = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = crc32Table[idx] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }

    public static func md5(_ data: Data) -> Data {
        Data(Insecure.MD5.hash(data: data))
    }

    public static func constantTimeEquals(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for (x, y) in zip(a, b) { diff |= x ^ y }
        return diff == 0
    }
}

public final class XiaomiBLECryptoSession {
    public let secretKey: Data
    public let phoneNonce: Data
    public private(set) var watchNonce: Data?
    public private(set) var keys: XiaomiSessionKeys?
    public private(set) var isAuthenticated: Bool = false

    public init(secretKey: Data, phoneNonce: Data? = nil) throws {
        guard secretKey.count == 16 else { throw XiaomiCryptoError.invalidAuthKeyLength }
        let chosen = phoneNonce ?? XiaomiCrypto.randomBytes(count: 16)
        guard chosen.count == 16 else { throw XiaomiCryptoError.invalidNonceLength }
        self.secretKey = secretKey
        self.phoneNonce = chosen
    }

    public func deriveAndVerifyWatch(watchNonce: Data, watchHMAC: Data) throws -> Data {
        let material = try XiaomiCrypto.deriveKeyMaterial(
            secretKey: secretKey,
            phoneNonce: phoneNonce,
            watchNonce: watchNonce
        )
        let derived = XiaomiSessionKeys(
            decryptionKey: Data(material[0..<16]),
            encryptionKey: Data(material[16..<32]),
            decryptionNonce: Data(material[32..<36]),
            encryptionNonce: Data(material[36..<40])
        )

        var watchMsg = Data(capacity: 32)
        watchMsg.append(watchNonce)
        watchMsg.append(phoneNonce)
        let expectedWatchHMAC = XiaomiCrypto.hmacSHA256(key: derived.decryptionKey, message: watchMsg)
        guard XiaomiCrypto.constantTimeEquals(expectedWatchHMAC, watchHMAC) else {
            throw XiaomiCryptoError.watchHMACMismatch
        }

        self.watchNonce = watchNonce
        self.keys = derived

        var phoneMsg = Data(capacity: 32)
        phoneMsg.append(phoneNonce)
        phoneMsg.append(watchNonce)
        return XiaomiCrypto.hmacSHA256(key: derived.encryptionKey, message: phoneMsg)
    }

    public func markAuthenticated() throws {
        guard keys != nil else { throw XiaomiCryptoError.sessionNotDerived }
        isAuthenticated = true
    }

    public func encrypt(plaintext: Data, counter: UInt32) throws -> Data {
        guard let keys else { throw XiaomiCryptoError.sessionNotDerived }
        let nonce12 = buildNonce12(baseNonce4: keys.encryptionNonce, counter: counter)
        return try XiaomiCrypto.aes128CCMEncrypt(key: keys.encryptionKey, nonce12: nonce12, plaintext: plaintext)
    }

    public func decrypt(ciphertext: Data, counter: UInt32 = 0, verifyMAC: Bool = true) throws -> Data {
        guard let keys else { throw XiaomiCryptoError.sessionNotDerived }
        let nonce12 = buildNonce12(baseNonce4: keys.decryptionNonce, counter: counter)
        return try XiaomiCrypto.aes128CCMDecrypt(
            key: keys.decryptionKey,
            nonce12: nonce12,
            ciphertextWithTag: ciphertext,
            verifyTag: verifyMAC
        )
    }

    private func buildNonce12(baseNonce4: Data, counter: UInt32) -> Data {
        var nonce = Data(capacity: 12)
        nonce.append(baseNonce4.prefix(4))
        var zero: UInt32 = 0
        var cLE = counter.littleEndian
        withUnsafeBytes(of: &zero) { nonce.append(contentsOf: $0) }
        withUnsafeBytes(of: &cLE) { nonce.append(contentsOf: $0) }
        return nonce
    }
}
