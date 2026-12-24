import Foundation

/// Implements Xiaomi BLE V1 characteristic framing, chunking, ACK/NACK flow control,
/// and optional AES-128-CCM encryption matching Gadgetbridge `XiaomiCharacteristicV1.java`.
///
/// Characteristics on Service `0xFE95`:
/// - `0x0051` (Command Read / Notify)  -> `incrementNonce = true`
/// - `0x0052` (Command Write / Notify) -> `incrementNonce = true`
/// - `0x0055` (Data Upload / Notify)   -> `incrementNonce = false` (always uses counter 0!)
public final class XiaomiChannelV1 {
    public static let singleAckPacket = Data([0x00, 0x00, 0x03, 0x00])
    public static let chunkStartAckPacket = Data([0x00, 0x00, 0x01, 0x01])
    public static let chunkEndAckPacket = Data([0x00, 0x00, 0x01, 0x00])

    public struct QueuedFrame {
        public let label: String
        public let plainPayload: Data
        public let onComplete: ((Bool) -> Void)?
    }

    public let name: String
    public let incrementNonce: Bool
    public var isEncryptedChannel: Bool
    public var maxWriteSize: Int = 244 // Conservative default; updated from CoreBluetooth `maximumWriteValueLength`

    private var encryptedIndex: UInt16 = 1 // Index 0 is reserved for Auth Step 2 device info
    private var queue: [QueuedFrame] = []
    private var activeFrame: QueuedFrame?
    private var activeWirePayload: Data?
    private var activeMaxWriteSize: Int = 244
    private var waitingSingleAck = false
    private var sendingChunked = false

    // Incoming chunk reassembly state
    private var expectedIncomingChunks: Int = 0
    private var incomingChunks: [Int: Data] = [:]

    public var onTransmitPacket: ((Data) -> Void)?
    public var onReceivePayload: ((Data) -> Void)?
    public var onLog: ((String) -> Void)?

    public init(name: String, isEncryptedChannel: Bool = true, incrementNonce: Bool = true) {
        self.name = name
        self.isEncryptedChannel = isEncryptedChannel
        self.incrementNonce = incrementNonce
    }

    public func reset() {
        encryptedIndex = 1
        queue.removeAll()
        activeFrame = nil
        activeWirePayload = nil
        waitingSingleAck = false
        sendingChunked = false
        expectedIncomingChunks = 0
        incomingChunks.removeAll()
    }

    public func cancelPending() {
        let pending = queue
        queue.removeAll()
        if let active = activeFrame {
            active.onComplete?(false)
        }
        for item in pending {
            item.onComplete?(false)
        }
        activeFrame = nil
        activeWirePayload = nil
        waitingSingleAck = false
        sendingChunked = false
    }

    public func enqueue(label: String, payload: Data, cryptoSession: XiaomiBLECryptoSession?, onComplete: ((Bool) -> Void)? = nil) {
        queue.append(QueuedFrame(label: label, plainPayload: payload, onComplete: onComplete))
        pumpNext(cryptoSession: cryptoSession)
    }

    public func handleIncomingPacket(_ packet: Data, cryptoSession: XiaomiBLECryptoSession?) {
        guard packet.count >= 4 else { return }
        let bytes = [UInt8](packet)
        let chunkID = Int(UInt16(bytes[0]) | (UInt16(bytes[1]) << 8))

        if chunkID != 0 {
            handleIncomingDataChunk(chunkID: chunkID, slice: Data(bytes.dropFirst(2)), cryptoSession: cryptoSession)
            return
        }

        let frameType = bytes[2]
        let subFlag = bytes[3]

        switch frameType {
        case 0:
            // Chunked start request from watch
            guard bytes.count >= 6 else { return }
            expectedIncomingChunks = Int(UInt16(bytes[4]) | (UInt16(bytes[5]) << 8))
            incomingChunks.removeAll()
            onLog?("[\(name)] RX chunk start (\(expectedIncomingChunks) chunks, enc=\(subFlag))")
            onTransmitPacket?(Self.chunkStartAckPacket)

        case 1:
            // Chunked ACK/NACK from watch
            handleOutgoingChunkAck(subtype: subFlag, trailing: Data(bytes.dropFirst(4)), cryptoSession: cryptoSession)

        case 2:
            // Single packet command from watch
            onTransmitPacket?(Self.singleAckPacket)
            let rawPayload = Data(bytes.dropFirst(4))
            deliverReassembledPayload(rawPayload, encryptedFlag: subFlag == 1, cryptoSession: cryptoSession)

        case 3:
            // Single packet ACK/NACK from watch
            let success = (subFlag == 0)
            if let finished = activeFrame {
                if !success {
                    onLog?("[\(name)] Single NACK (\(subFlag)) for \(finished.label)")
                }
                activeFrame = nil
                activeWirePayload = nil
                waitingSingleAck = false
                finished.onComplete?(success)
            } else {
                waitingSingleAck = false
            }
            pumpNext(cryptoSession: cryptoSession)

        default:
            onLog?("[\(name)] Unhandled V1 frame type \(frameType)")
        }
    }

    // MARK: - Private Outgoing State Machine

    private func pumpNext(cryptoSession: XiaomiBLECryptoSession?) {
        guard !waitingSingleAck, !sendingChunked else { return }
        guard !queue.isEmpty else { return }

        let next = queue.removeFirst()
        activeFrame = next

        let shouldEncrypt = isEncryptedChannel && (cryptoSession?.isAuthenticated == true)
        var wireBytes = next.plainPayload
        let usedIndex: UInt16 = (shouldEncrypt && incrementNonce) ? encryptedIndex : 0

        if shouldEncrypt, let session = cryptoSession {
            do {
                wireBytes = try session.encrypt(plaintext: next.plainPayload, counter: UInt32(usedIndex))
            } catch {
                onLog?("[\(name)] Encryption failed for \(next.label): \(error.localizedDescription)")
                activeFrame = nil
                next.onComplete?(false)
                pumpNext(cryptoSession: cryptoSession)
                return
            }
        }

        activeMaxWriteSize = max(20, maxWriteSize)
        let mustChunk = (!isEncryptedChannel) || (wireBytes.count + 6 > activeMaxWriteSize)

        if mustChunk {
            if shouldEncrypt && incrementNonce {
                var prefixed = Data(capacity: 2 + wireBytes.count)
                var idxLE = usedIndex.littleEndian
                withUnsafeBytes(of: &idxLE) { prefixed.append(contentsOf: $0) }
                prefixed.append(wireBytes)
                wireBytes = prefixed
                encryptedIndex &+= 1
            }

            activeWirePayload = wireBytes
            sendingChunked = true

            let chunkPayloadSize = max(18, activeMaxWriteSize - 2)
            let totalChunks = UInt16(max(1, Int(ceil(Double(wireBytes.count) / Double(chunkPayloadSize)))))

            var startFrame = Data(capacity: 6)
            startFrame.append(contentsOf: [0x00, 0x00, 0x00, shouldEncrypt ? 0x01 : 0x00])
            var tcLE = totalChunks.littleEndian
            withUnsafeBytes(of: &tcLE) { startFrame.append(contentsOf: $0) }

            onLog?("[\(name)] TX chunk start (\(totalChunks) BLE pkts) for \(next.label)")
            onTransmitPacket?(startFrame)
        } else {
            var singleFrame = Data(capacity: (shouldEncrypt ? 6 : 4) + wireBytes.count)
            singleFrame.append(contentsOf: [0x00, 0x00, 0x02, shouldEncrypt ? 0x01 : 0x02])
            if shouldEncrypt {
                var idxLE = usedIndex.littleEndian
                withUnsafeBytes(of: &idxLE) { singleFrame.append(contentsOf: $0) }
                if incrementNonce {
                    encryptedIndex &+= 1
                }
            }
            singleFrame.append(wireBytes)

            activeWirePayload = wireBytes
            waitingSingleAck = true
            onTransmitPacket?(singleFrame)
        }
    }

    private func handleOutgoingChunkAck(subtype: UInt8, trailing: Data, cryptoSession: XiaomiBLECryptoSession?) {
        switch subtype {
        case 0:
            // Chunked ACK END
            let finished = activeFrame
            activeFrame = nil
            activeWirePayload = nil
            sendingChunked = false
            finished?.onComplete?(true)
            pumpNext(cryptoSession: cryptoSession)

        case 1:
            // Chunked ACK START -> send all BLE chunks 1..N
            guard let payload = activeWirePayload else { return }
            let chunkPayloadSize = max(18, activeMaxWriteSize - 2)
            var idx = 0
            while idx * chunkPayloadSize < payload.count {
                transmitSubChunk(zeroBasedIndex: idx, payload: payload, chunkPayloadSize: chunkPayloadSize)
                idx += 1
            }

        case 2:
            // Chunked NACK
            let failed = activeFrame
            onLog?("[\(name)] Chunked NACK for \(failed?.label ?? "unknown")")
            activeFrame = nil
            activeWirePayload = nil
            sendingChunked = false
            failed?.onComplete?(false)
            pumpNext(cryptoSession: cryptoSession)

        case 5:
            // Watch requests resend of specific 1-based missing sub-chunks
            guard let payload = activeWirePayload, trailing.count >= 2 else { return }
            let chunkPayloadSize = max(18, activeMaxWriteSize - 2)
            let bytes = [UInt8](trailing)
            var i = 0
            while i + 1 < bytes.count {
                let missing1Based = Int(UInt16(bytes[i]) | (UInt16(bytes[i + 1]) << 8))
                if missing1Based >= 1 {
                    transmitSubChunk(zeroBasedIndex: missing1Based - 1, payload: payload, chunkPayloadSize: chunkPayloadSize)
                }
                i += 2
            }

        default:
            onLog?("[\(name)] Unknown chunk ACK subtype \(subtype)")
        }
    }

    private func transmitSubChunk(zeroBasedIndex: Int, payload: Data, chunkPayloadSize: Int) {
        let start = zeroBasedIndex * chunkPayloadSize
        guard start < payload.count else { return }
        let end = min((zeroBasedIndex + 1) * chunkPayloadSize, payload.count)
        var pkt = Data(capacity: 2 + (end - start))
        var oneBasedLE = UInt16(zeroBasedIndex + 1).littleEndian
        withUnsafeBytes(of: &oneBasedLE) { pkt.append(contentsOf: $0) }
        pkt.append(payload.subdata(in: start..<end))
        onTransmitPacket?(pkt)
    }

    // MARK: - Private Incoming Chunk Reassembly

    private func handleIncomingDataChunk(chunkID: Int, slice: Data, cryptoSession: XiaomiBLECryptoSession?) {
        guard expectedIncomingChunks > 0, chunkID <= expectedIncomingChunks else { return }
        incomingChunks[chunkID] = slice

        if incomingChunks.count == expectedIncomingChunks {
            onTransmitPacket?(Self.chunkEndAckPacket)
            var reassembled = Data()
            for idx in 1...expectedIncomingChunks {
                if let part = incomingChunks[idx] {
                    reassembled.append(part)
                }
            }
            expectedIncomingChunks = 0
            incomingChunks.removeAll()
            deliverReassembledPayload(
                reassembled,
                encryptedFlag: isEncryptedChannel && (cryptoSession?.isAuthenticated == true),
                cryptoSession: cryptoSession
            )
        }
    }

    private func deliverReassembledPayload(_ raw: Data, encryptedFlag: Bool, cryptoSession: XiaomiBLECryptoSession?) {
        guard !raw.isEmpty else { return }
        if encryptedFlag, let session = cryptoSession, session.isAuthenticated {
            do {
                let decrypted = try session.decrypt(ciphertext: raw, counter: 0)
                onReceivePayload?(decrypted)
            } catch {
                onLog?("[\(name)] AES-CCM decrypt failed: \(error.localizedDescription)")
            }
        } else {
            onReceivePayload?(raw)
        }
    }
}
