import XCTest
@testable import FitFaceiOS

final class XiaomiProtobufTests: XCTestCase {
    func testAuthStep1EncodeAndDecode() throws {
        let nonce = Data((0..<16).map { UInt8($0) })
        let wire = try XiaomiProtobuf.buildAuthNonceCommand(phoneNonce: nonce)
        let fields = try XiaomiProtobuf.decodeMessage(wire)

        XCTAssertEqual(fields[1]?.first?.uint64Value, 1)
        XCTAssertEqual(fields[2]?.first?.uint64Value, 26)
        let account = try XiaomiProtobuf.decodeMessage(try XCTUnwrap(fields[3]?.first?.dataValue))
        let appVerify = try XiaomiProtobuf.decodeMessage(try XCTUnwrap(account[30]?.first?.dataValue))
        XCTAssertEqual(appVerify[1]?.first?.dataValue, nonce)
    }

    func testWatchFaceInstallStartAndDataUploadRequest() throws {
        let samplePayload = Data(repeating: 0xAB, count: 5000)

        let installStart = try XiaomiProtobuf.buildWatchFaceInstallStartCommand(
            watchfaceID: "812345678",
            byteSize: samplePayload.count
        )
        let top = try XiaomiProtobuf.decodeMessage(installStart)
        XCTAssertEqual(top[1]?.first?.uint64Value, 4)
        XCTAssertEqual(top[2]?.first?.uint64Value, 4)

        let uploadReq = try XiaomiProtobuf.buildWatchFaceDataUploadRequest(watchfaceBytes: samplePayload)
        let uTop = try XiaomiProtobuf.decodeMessage(uploadReq)
        XCTAssertEqual(uTop[1]?.first?.uint64Value, 22)
        XCTAssertEqual(uTop[2]?.first?.uint64Value, 0)
        let du = try XiaomiProtobuf.decodeMessage(try XCTUnwrap(uTop[24]?.first?.dataValue))
        let req = try XiaomiProtobuf.decodeMessage(try XCTUnwrap(du[1]?.first?.dataValue))
        XCTAssertEqual(req[1]?.first?.uint64Value, 16) // MUST be TYPE_WATCHFACE (16)
        XCTAssertEqual(req[2]?.first?.dataValue, XiaomiCrypto.md5(samplePayload))
        XCTAssertEqual(req[3]?.first?.uint64Value, 5000)
    }

    func testMassDataUploadPartsStructureAndCRC32() {
        let sample = Data((0..<9000).map { UInt8($0 & 0xFF) })
        let parts = XiaomiProtobuf.buildMassDataUploadParts(watchfaceBytes: sample, chunkSize: 4096, resumePosition: 0)
        // Total envelope = 2 + 16 + 4 + 9000 + 4 = 9026 bytes -> partPayload = 4092 -> 3 parts
        XCTAssertEqual(parts.count, 3)

        var reassembled = Data()
        for (idx, part) in parts.enumerated() {
            let bytes = [UInt8](part)
            let totalParts = UInt16(bytes[0]) | (UInt16(bytes[1]) << 8)
            let currentPart = UInt16(bytes[2]) | (UInt16(bytes[3]) << 8)
            XCTAssertEqual(totalParts, 3)
            XCTAssertEqual(currentPart, UInt16(idx + 1))
            reassembled.append(part.dropFirst(4))
        }

        XCTAssertEqual(reassembled[0], 0x00)
        XCTAssertEqual(reassembled[1], 16) // TYPE_WATCHFACE
        let bodyWithoutCRC = reassembled.dropLast(4)
        let tailCRCBytes = [UInt8](reassembled.suffix(4))
        let encodedCRC = UInt32(tailCRCBytes[0])
            | (UInt32(tailCRCBytes[1]) << 8)
            | (UInt32(tailCRCBytes[2]) << 16)
            | (UInt32(tailCRCBytes[3]) << 24)
        XCTAssertEqual(encodedCRC, XiaomiCrypto.crc32(bodyWithoutCRC))
    }

    func testSafetyGateBlocksForbiddenFirmwareAndResetCommands() {
        // Firmware OTA (type 17) MUST be blocked
        XCTAssertThrowsError(try XiaomiProtobuf.buildCommand(type: 17, subtype: 0))
        // Factory reset / system write (type 2, subtype 10) MUST be blocked
        XCTAssertThrowsError(try XiaomiProtobuf.buildCommand(type: 2, subtype: 10))
        // RPK app install (type 20) MUST be blocked
        XCTAssertThrowsError(try XiaomiProtobuf.buildCommand(type: 20, subtype: 0))
    }

    func testParseIncomingDataUploadAck() throws {
        var ack = Data()
        ack.append(XiaomiProtobuf.fieldVarint(2, 0))    // errno = 0
        ack.append(XiaomiProtobuf.fieldVarint(4, 0))    // resumePosition = 0
        ack.append(XiaomiProtobuf.fieldVarint(5, 4096)) // chunkSize = 4096 (RW3A)
        let du = XiaomiProtobuf.fieldBytes(2, ack)
        var cmd = Data()
        cmd.append(XiaomiProtobuf.fieldVarint(1, 22))
        cmd.append(XiaomiProtobuf.fieldVarint(2, 0))
        cmd.append(XiaomiProtobuf.fieldBytes(24, du))

        let event = try XiaomiProtobuf.parseIncomingCommand(cmd)
        XCTAssertEqual(event, .dataUploadAck(errno: 0, resumePosition: 0, chunkSize: 4096))
    }
}
