import XCTest
@testable import FitFaceiOS

final class XiaomiCryptoTests: XCTestCase {
    private func dataFromHex(_ hex: String) -> Data {
        var out: [UInt8] = []
        var idx = hex.startIndex
        while idx < hex.endIndex {
            let next = hex.index(idx, offsetBy: 2)
            out.append(UInt8(hex[idx..<next], radix: 16)!)
            idx = next
        }
        return Data(out)
    }

    private func hexFromData(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    func testXiaomiKeyDerivationAndRFC3610AESCCMVectors() throws {
        let secret = try XiaomiCrypto.parseAuthKey(hexString: "0x00112233445566778899AABBCCDDEEFF")
        let phoneNonce = dataFromHex("0102030405060708090a0b0c0d0e0f10")
        let watchNonce = dataFromHex("100f0e0d0c0b0a090807060504030201")

        let material = try XiaomiCrypto.deriveKeyMaterial(secretKey: secret, phoneNonce: phoneNonce, watchNonce: watchNonce)
        XCTAssertEqual(hexFromData(Data(material[0..<16])), "287f5879d2a72765d7997c42df0524d0")
        XCTAssertEqual(hexFromData(Data(material[16..<32])), "20139cdd97d71c323de5d28430666394")
        XCTAssertEqual(hexFromData(Data(material[32..<36])), "cea58301")
        XCTAssertEqual(hexFromData(Data(material[36..<40])), "adee2d15")

        let watchHMAC = dataFromHex("c416c1e01ee9264a49b19cebce251c241929371197c7f489d87311608027d8eb")
        let expectedPhoneHMAC = dataFromHex("5d1e90e02573cc9c508805e310ec358a52a2b90da771f1525be2e4ef2aadadbc")

        let session = try XiaomiBLECryptoSession(secretKey: secret, phoneNonce: phoneNonce)
        let phoneHMAC = try session.deriveAndVerifyWatch(watchNonce: watchNonce, watchHMAC: watchHMAC)
        XCTAssertEqual(phoneHMAC, expectedPhoneHMAC)

        let plaintext = Data("TVA-TemPad-Test-Payload-RW3A!".utf8)
        let ciphertext = try session.encrypt(plaintext: plaintext, counter: 0)
        XCTAssertEqual(hexFromData(ciphertext), "e07428e910f5744e648da494da0aa1ff03cddae1d744506f03a8852cef4f9c06fa")

        let encKey = Data(material[16..<32])
        let nonce12 = dataFromHex("adee2d150000000000000000")
        let roundtrip = try XiaomiCrypto.aes128CCMDecrypt(key: encKey, nonce12: nonce12, ciphertextWithTag: ciphertext)
        XCTAssertEqual(roundtrip, plaintext)

        var tampered = ciphertext
        tampered[tampered.count - 1] ^= 0xFF
        XCTAssertThrowsError(try XiaomiCrypto.aes128CCMDecrypt(key: encKey, nonce12: nonce12, ciphertextWithTag: tampered)) { err in
            XCTAssertEqual(err as? XiaomiCryptoError, .authenticationTagMismatch)
        }
    }

    func testCRC32AndAuthKeyValidation() {
        XCTAssertEqual(XiaomiCrypto.crc32(Data("TVA_Loki_TemPad".utf8)), 0x4FBE2AB9)
        XCTAssertThrowsError(try XiaomiCrypto.parseAuthKey(hexString: "1234"))
        XCTAssertThrowsError(try XiaomiCrypto.parseAuthKey(hexString: "GGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGG"))
    }
}
