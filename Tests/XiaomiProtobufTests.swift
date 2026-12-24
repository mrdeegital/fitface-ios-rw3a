import XCTest
@testable import FitFaceiOS

final class XiaomiProtobufTests: XCTestCase {
    func testAuthAndWatchFaceCommandsEncodeAndDecode() throws {
        let nonce = Data((0..<16).map { UInt8($0) })
        let step1 = try XiaomiProtobuf.buildAuthNonceCommand(phoneNonce: nonce, deviceID: "dev123")
        let decoded = try XiaomiProtobuf.decodeMessage(step1)
        XCTAssertEqual(decoded[1]?.first?.uint64Value, 1)
        XCTAssertEqual(decoded[2]?.first?.uint64Value, 26)

        let delCmd = try XiaomiProtobuf.buildDeleteWatchFaceCommand(watchfaceID: "812345678")
        let dDec = try XiaomiProtobuf.decodeMessage(delCmd)
        XCTAssertEqual(dDec[1]?.first?.uint64Value, 4)
        XCTAssertEqual(dDec[2]?.first?.uint64Value, 2)
    }

    func testMassDataUploadPartsEnvelopeAndCRC32() {
        let sample = Data((0..<9000).map { UInt8($0 & 0xFF) })
        let parts = XiaomiProtobuf.buildMassDataUploadParts(watchfaceBytes: sample, chunkSize: 4096, resumePosition: 0)
        XCTAssertEqual(parts.count, 3)

        var body = Data()
        for (idx, part) in parts.enumerated() {
            let b = [UInt8](part)
            XCTAssertEqual(UInt16(b[0]) | (UInt16(b[1]) << 8), 3)
            XCTAssertEqual(UInt16(b[2]) | (UInt16(b[3]) << 8), UInt16(idx + 1))
            body.append(part.dropFirst(4))
        }
        XCTAssertEqual(body[0], 0x00)
        XCTAssertEqual(body[1], 16) // TYPE_WATCHFACE
        let withoutCRC = body.dropLast(4)
        let tail = [UInt8](body.suffix(4))
        let storedCRC = UInt32(tail[0]) | (UInt32(tail[1]) << 8) | (UInt32(tail[2]) << 16) | (UInt32(tail[3]) << 24)
        XCTAssertEqual(storedCRC, XiaomiCrypto.crc32(withoutCRC))
    }

    func testSafetyGateBlocksOTAAndResetCommands() {
        XCTAssertThrowsError(try XiaomiProtobuf.buildCommand(type: 17, subtype: 0)) // OTA
        XCTAssertThrowsError(try XiaomiProtobuf.buildCommand(type: 2, subtype: 10)) // Reset
        XCTAssertThrowsError(try XiaomiProtobuf.buildCommand(type: 20, subtype: 0)) // RPK
    }

    func testInstallAckDistinguishesAbsentStatusFrom255() throws {
        func ackEvent(watchfaceBody: Data) throws -> XiaomiProtobuf.IncomingEvent {
            var raw = XiaomiProtobuf.fieldVarint(1, 4)
            raw.append(XiaomiProtobuf.fieldVarint(2, 4))
            raw.append(XiaomiProtobuf.fieldBytes(6, watchfaceBody))
            return try XiaomiProtobuf.parseIncomingCommand(raw)
        }
        guard case let .watchFaceInstallAck(absentStatus, _, absentRaw) = try ackEvent(watchfaceBody: Data()) else {
            return XCTFail("expected install ack")
        }
        XCTAssertNil(absentStatus)
        XCTAssertFalse(absentRaw.isEmpty)
        guard case let .watchFaceInstallAck(status255, _, _) = try ackEvent(watchfaceBody: XiaomiProtobuf.fieldVarint(5, 255)) else {
            return XCTFail("expected install ack")
        }
        XCTAssertEqual(status255, 255)
    }

    func testInstallAckParsesRW3AField9Response() throws {
        // Exact CMD 4:4 response captured from Redmi Watch 3 Active FW 2.7.92.
        let raw = Data([0x08,0x04,0x10,0x04,0x32,0x12,0x4a,0x10,0x0a,0x09,0x38,0x37,0x36,0x37,0x36,0x32,0x37,0x34,0x34,0x10,0x00,0x20,0x80,0x20])
        guard case let .watchFaceInstallAck(status, _, _) = try XiaomiProtobuf.parseIncomingCommand(raw) else {
            return XCTFail("expected install ack")
        }
        XCTAssertEqual(status, 0)
    }
}
