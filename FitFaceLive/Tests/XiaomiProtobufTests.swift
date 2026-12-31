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
        XCTAssertThrowsError(try XiaomiProtobuf.buildCommand(type: 2, subtype: 5))  // OTA trigger
        XCTAssertThrowsError(try XiaomiProtobuf.buildCommand(type: 2, subtype: 10)) // Factory Reset
        XCTAssertThrowsError(try XiaomiProtobuf.buildCommand(type: 20, subtype: 0)) // RPK
    }

    func testInstallAckParsesRW3AField9Response() throws {
        // Exact CMD 4:4 response captured from Redmi Watch 3 Active FW 2.7.92:
        // field 9 nested { 1: "876762744", 2: 0, 4: 4096 }.
        let raw = Data([
            0x08, 0x04, 0x10, 0x04, 0x32, 0x12, 0x4a, 0x10,
            0x0a, 0x09, 0x38, 0x37, 0x36, 0x37, 0x36, 0x32, 0x37, 0x34, 0x34,
            0x10, 0x00, 0x20, 0x80, 0x20
        ])
        guard case let .watchFaceInstallAck(ack) = try XiaomiProtobuf.parseIncomingCommand(raw) else {
            return XCTFail("expected watchFaceInstallAck")
        }
        XCTAssertEqual(ack.status, 0)
        XCTAssertNil(ack.field5Status)
        XCTAssertEqual(ack.field9WatchfaceID, "876762744")
        XCTAssertEqual(ack.field9Status, 0)
        XCTAssertEqual(ack.field9ChunkSize, 4096)
        XCTAssertEqual(ack.rawHex, "0804100432124a100a093837363736323734341000208020")
        XCTAssertTrue(ack.diagnosticSummary.contains("field5=ABSENT"))
        XCTAssertTrue(ack.diagnosticSummary.contains("field9={id=876762744, status=0, chunkSize=4096}"))
    }

    func testInstallAckParsesFlatField5Field9ErrorAndAbsentStatus() throws {
        func ackEvent(watchfaceBody: Data?, topStatus: UInt64? = nil) throws -> WatchFaceInstallAck {
            var raw = XiaomiProtobuf.fieldVarint(1, 4)
            raw.append(XiaomiProtobuf.fieldVarint(2, 4))
            if let watchfaceBody {
                raw.append(XiaomiProtobuf.fieldBytes(6, watchfaceBody))
            }
            if let topStatus {
                raw.append(XiaomiProtobuf.fieldVarint(100, topStatus))
            }
            guard case let .watchFaceInstallAck(ack) = try XiaomiProtobuf.parseIncomingCommand(raw) else {
                XCTFail("expected watchFaceInstallAck")
                return WatchFaceInstallAck(status: nil, rawHex: "")
            }
            return ack
        }

        // Absent field 5 and field 9 must stay nil (distinct from real status 255)
        let absentAck = try ackEvent(watchfaceBody: Data())
        XCTAssertNil(absentAck.status)
        XCTAssertNil(absentAck.field5Status)
        XCTAssertNil(absentAck.field9Status)
        XCTAssertFalse(absentAck.rawHex.isEmpty)

        // Flat field 5 status = 0 and status = 255
        let flatZero = try ackEvent(watchfaceBody: XiaomiProtobuf.fieldVarint(5, 0))
        XCTAssertEqual(flatZero.status, 0)
        XCTAssertEqual(flatZero.field5Status, 0)
        XCTAssertNil(flatZero.field9Status)

        let flat255 = try ackEvent(watchfaceBody: XiaomiProtobuf.fieldVarint(5, 255))
        XCTAssertEqual(flat255.status, 255)
        XCTAssertEqual(flat255.field5Status, 255)

        // Nested field 9 error status = 255 with ID 863586497
        var f9 = XiaomiProtobuf.fieldString(1, "863586497")
        f9.append(XiaomiProtobuf.fieldVarint(2, 255))
        f9.append(XiaomiProtobuf.fieldVarint(4, 4096))
        let f9Err = try ackEvent(watchfaceBody: XiaomiProtobuf.fieldBytes(9, f9))
        XCTAssertEqual(f9Err.status, 255)
        XCTAssertNil(f9Err.field5Status)
        XCTAssertEqual(f9Err.field9WatchfaceID, "863586497")
        XCTAssertEqual(f9Err.field9Status, 255)
        XCTAssertEqual(f9Err.field9ChunkSize, 4096)
        XCTAssertTrue(f9Err.diagnosticSummary.contains("status=255"))

        // Bodyless CMD 4:4 carrying only top-level status (field 100) still yields raw diagnostic
        let bodyless = try ackEvent(watchfaceBody: nil, topStatus: 7)
        XCTAssertNil(bodyless.status)
        XCTAssertEqual(bodyless.topStatus, 7)
        XCTAssertFalse(bodyless.rawHex.isEmpty)
    }
}
