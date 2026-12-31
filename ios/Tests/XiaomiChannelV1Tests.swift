import XCTest
@testable import FitFaceiOS

final class XiaomiChannelV1Tests: XCTestCase {
    func testChunkedTransferWithMissingSubChunkRetransmit() {
        let ch = XiaomiChannelV1(name: "0x0055", isEncryptedChannel: false, incrementNonce: false)
        ch.maxWriteSize = 20 // 18 bytes payload per BLE sub-chunk

        var txPackets: [Data] = []
        var doneResult: Bool?
        ch.onTransmitPacket = { txPackets.append($0) }

        let payload = Data((0..<45).map { UInt8($0) }) // 3 sub-chunks
        ch.enqueue(label: "part1", payload: payload, cryptoSession: nil) { ok in
            doneResult = ok
        }
        XCTAssertEqual(txPackets.count, 1)
        XCTAssertEqual(txPackets[0], Data([0x00, 0x00, 0x00, 0x00, 0x03, 0x00]))

        // Watch sends chunk start ACK -> host sends sub-chunks 1, 2, 3
        ch.handleIncomingPacket(XiaomiChannelV1.chunkStartAckPacket, cryptoSession: nil)
        XCTAssertEqual(txPackets.count, 4)

        // Watch requests missing sub-chunk #2 via subtype 5
        ch.handleIncomingPacket(Data([0x00, 0x00, 0x01, 0x05, 0x02, 0x00]), cryptoSession: nil)
        XCTAssertEqual(txPackets.count, 5)
        XCTAssertEqual(txPackets[4].prefix(2), Data([0x02, 0x00]))

        // Watch sends chunk end ACK
        ch.handleIncomingPacket(XiaomiChannelV1.chunkEndAckPacket, cryptoSession: nil)
        XCTAssertEqual(doneResult, true)
    }
}
