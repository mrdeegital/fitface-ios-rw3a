import XCTest
@testable import FitFaceiOS

final class XiaomiCryptoTests: XCTestCase {
    private func dataFromHex(_ hex: String) -> Data {
        var bytes: [UInt8] = []
        var idx = hex.startIndex
        while idx < hex.endIndex {
            let next = hex.index(idx, offsetBy: 2)
            bytes.append(UInt8(hex[idx..<next], radix: 16)!)
            idx = next
        }
        return Data(bytes)
    }

    private func hexFromData(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    /// Cross-verified byte-for-byte against Python `cryptography.hazmat.primitives.ciphers.aead.AESCCM`
    /// and Gadgetbridge `XiaomiAuthService.java`.
    func testXiaomiKeyDerivationAndAESCCMVectors() throws {
        let secret = try XiaomiCrypto.parseAuthKey(hexString: "0x00112233445566778899AABBCCDDEEFF")
        let phoneNonce = dataFromHex("0102030405060708090a0b0c0d0e0f10")
        let watchNonce = dataFromHex("100f0e0d0c0b0a090807060504030201")

        let material = try XiaomiCrypto.deriveKeyMaterial(
            secretKey: secret,
            phoneNonce: phoneNonce,
            watchNonce: watchNonce
        )
        XCTAssertEqual(material.count, 64)

        let decKey = Data(material[0..<16])
        let encKey = Data(material[16..<32])
        let decNonce = Data(material[32..<36])
        let encNonce = Data(material[36..<40])

        XCTAssertEqual(hexFromData(decKey), "287f5879d2a72765d7997c42df0524d0")
        XCTAssertEqual(hexFromData(encKey), "20139cdd97d71c323de5d28430666394")
        XCTAssertEqual(hexFromData(decNonce), "cea58301")
        XCTAssertEqual(hexFromData(encNonce), "adee2d15")

        let expectedWatchHMAC = dataFromHex("c416c1e01ee9264a49b19cebce251c241929371197c7f489d87311608027d8eb")
        let expectedPhoneHMAC = dataFromHex("5d1e90e02573cc9c508805e310ec358a52a2b90da771f1525be2e4ef2aadadbc")

        let session = try XiaomiBLECryptoSession(secretKey: secret, phoneNonce: phoneNonce)
        let computedPhoneHMAC = try session.deriveAndVerifyWatch(watchNonce: watchNonce, watchHMAC: expectedWatchHMAC)
        XCTAssertEqual(computedPhoneHMAC, expectedPhoneHMAC)

        let plaintext = Data("TVA-TemPad-Test-Payload-RW3A!".utf8)
        let ciphertext = try session.encrypt(plaintext: plaintext, counter: 0)
        XCTAssertEqual(
            hexFromData(ciphertext),
            "e07428e910f5744e648da494da0aa1ff03cddae1d744506f03a8852cef4f9c06fa"
        )

        // Direct AES-128-CCM decrypt verification
        let nonce12 = dataFromHex("adee2d150000000000000000")
        let decrypted = try XiaomiCrypto.aes128CCMDecrypt(key: encKey, nonce12: nonce12, ciphertextWithTag: ciphertext)
        XCTAssertEqual(decrypted, plaintext)

        // Tampered tag MUST fail verification
        var tampered = ciphertext
        tampered[tampered.count - 1] ^= 0xFF
        XCTAssertThrowsError(
            try XiaomiCrypto.aes128CCMDecrypt(key: encKey, nonce12: nonce12, ciphertextWithTag: tampered)
        ) { err in
            XCTAssertEqual(err as? XiaomiCryptoError, .authenticationTagMismatch)
        }
    }

    func testEmptyPlaintextAESCCM() throws {
        let key = dataFromHex("20139cdd97d71c323de5d28430666394")
        let nonce = dataFromHex("adee2d150000000000000000")
        let ct = try XiaomiCrypto.aes128CCMEncrypt(key: key, nonce12: nonce, plaintext: Data())
        XCTAssertEqual(ct.count, 4)
        let pt = try XiaomiCrypto.aes128CCMDecrypt(key: key, nonce12: nonce, ciphertextWithTag: ct)
        XCTAssertTrue(pt.isEmpty)
    }

    func testCRC32MatchesIEEEStandard() {
        let crc = XiaomiCrypto.crc32(Data("TVA_Loki_TemPad".utf8))
        XCTAssertEqual(crc, 0x4FBE2AB9)
    }

    func testAuthKeyValidation() {
        XCTAssertThrowsError(try XiaomiCrypto.parseAuthKey(hexString: "1234")) { err in
            XCTAssertEqual(err as? XiaomiCryptoError, .invalidAuthKeyLength)
        }
        XCTAssertThrowsError(try XiaomiCrypto.parseAuthKey(hexString: "ZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZ")) { err in
            XCTAssertEqual(err as? XiaomiCryptoError, .invalidAuthKeyHex)
        }
    }
}
