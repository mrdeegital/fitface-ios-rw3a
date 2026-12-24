import XCTest
@testable import FitFaceiOS

final class XiaomiChannelV1Tests: XCTestCase {
    func testChunkedTransferProgressAndAckCompletion() {
        let channel = XiaomiChannelV1(name: "0x0055", isEncryptedChannel: false, incrementNonce: false)
        channel.maxWriteSize = 20 // Force multiple BLE sub-chunks (18-byte payload/chunk)

        var sentPackets: [Data] = []
        var completedResult: Bool?
        channel.onTransmitPacket = { sentPackets.append($0) }

        let payload = Data((0..<45).map { UInt8($0) }) // ceil(45 / 18) = 3 BLE chunks
        channel.enqueue(label: "test_mass_part", payload: payload, cryptoSession: nil) { ok in
            completedResult = ok
        }

        // First packet must be chunked start: [00, 00, 00, 00, 03, 00]
        XCTAssertEqual(sentPackets.count, 1)
        XCTAssertEqual(sentPackets[0], Data([0x00, 0x00, 0x00, 0x00, 0x03, 0x00]))

        // Watch sends chunk start ACK [00, 00, 01, 01]
        channel.handleIncomingPacket(XiaomiChannelV1.chunkStartAckPacket, cryptoSession: nil)
        XCTAssertEqual(sentPackets.count, 4) // 1 start + 3 sub-chunks
        XCTAssertEqual(sentPackets[1].prefix(2), Data([0x01, 0x00]))
        XCTAssertEqual(sentPackets[2].prefix(2), Data([0x02, 0x00]))
        XCTAssertEqual(sentPackets[3].prefix(2), Data([0x03, 0x00]))

        // Watch sends chunk end ACK [00, 00, 01, 00]
        channel.handleIncomingPacket(XiaomiChannelV1.chunkEndAckPacket, cryptoSession: nil)
        XCTAssertEqual(completedResult, true)
    }

    func testIncomingChunkedReassembly() {
        let channel = XiaomiChannelV1(name: "0x0051", isEncryptedChannel: false, incrementNonce: true)
        var acks: [Data] = []
        var received: Data?
        channel.onTransmitPacket = { acks.append($0) }
        channel.onReceivePayload = { received = $0 }

        // Watch initiates 2-chunk transfer
        channel.handleIncomingPacket(Data([0x00, 0x00, 0x00, 0x00, 0x02, 0x00]), cryptoSession: nil)
        XCTAssertEqual(acks.last, XiaomiChannelV1.chunkStartAckPacket)

        channel.handleIncomingPacket(Data([0x01, 0x00, 0xAA, 0xBB]), cryptoSession: nil)
        channel.handleIncomingPacket(Data([0x02, 0x00, 0xCC, 0xDD]), cryptoSession: nil)

        XCTAssertEqual(acks.last, XiaomiChannelV1.chunkEndAckPacket)
        XCTAssertEqual(received, Data([0xAA, 0xBB, 0xCC, 0xDD]))
    }
}
