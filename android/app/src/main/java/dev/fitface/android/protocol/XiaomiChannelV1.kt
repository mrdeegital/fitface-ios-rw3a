package dev.fitface.android.protocol

import java.io.ByteArrayOutputStream
import kotlin.math.ceil

/**
 * Xiaomi BLE V1 packet framing, multi-chunk sequencing, ACK/NACK flow control,
 * and AES-128-CCM encryption channel matching XiaomiChannelV1.swift & Gadgetbridge.
 */
class XiaomiChannelV1(
    val name: String,
    var isEncryptedChannel: Boolean = true,
    val incrementNonce: Boolean = true
) {
    companion object {
        val SINGLE_ACK_PACKET = byteArrayOf(0x00, 0x00, 0x03, 0x00)
        val CHUNK_START_ACK_PACKET = byteArrayOf(0x00, 0x00, 0x01, 0x01)
        val CHUNK_END_ACK_PACKET = byteArrayOf(0x00, 0x00, 0x01, 0x00)
    }

    data class QueuedFrame(
        val label: String,
        val plainPayload: ByteArray,
        val onComplete: ((Boolean) -> Unit)? = null
    )

    var maxWriteSize: Int = 244

    private var encryptedIndex: Int = 1 // 0 reserved for Auth Step 2 device info
    private val queue = ArrayDeque<QueuedFrame>()
    private var activeFrame: QueuedFrame? = null
    private var activeWirePayload: ByteArray? = null
    private var activeMaxWriteSize: Int = 244
    private var waitingSingleAck = false
    private var sendingChunked = false

    private var expectedIncomingChunks = 0
    private val incomingChunks = LinkedHashMap<Int, ByteArray>()

    var onTransmitPacket: ((ByteArray) -> Unit)? = null
    var onReceivePayload: ((ByteArray) -> Unit)? = null
    var onLog: ((String) -> Unit)? = null

    @Synchronized
    fun reset() {
        encryptedIndex = 1
        queue.clear()
        activeFrame = null
        activeWirePayload = null
        waitingSingleAck = false
        sendingChunked = false
        expectedIncomingChunks = 0
        incomingChunks.clear()
    }

    @Synchronized
    fun cancelPending() {
        val pending = queue.toList()
        queue.clear()
        val current = activeFrame
        activeFrame = null
        activeWirePayload = null
        waitingSingleAck = false
        sendingChunked = false
        current?.onComplete?.invoke(false)
        pending.forEach { it.onComplete?.invoke(false) }
    }

    @Synchronized
    fun enqueue(
        label: String,
        payload: ByteArray,
        cryptoSession: XiaomiBleCryptoSession?,
        onComplete: ((Boolean) -> Unit)? = null
    ) {
        queue.addLast(QueuedFrame(label, payload, onComplete))
        pumpNext(cryptoSession)
    }

    @Synchronized
    fun handleIncomingPacket(packet: ByteArray, cryptoSession: XiaomiBleCryptoSession?) {
        if (packet.size < 4) return
        val chunkId = (packet[0].toInt() and 0xFF) or ((packet[1].toInt() and 0xFF) shl 8)
        if (chunkId != 0) {
            handleIncomingChunk(chunkId, packet.copyOfRange(2, packet.size), cryptoSession)
            return
        }

        val frameType = packet[2].toInt() and 0xFF
        val subFlag = packet[3].toInt() and 0xFF
        when (frameType) {
            0 -> {
                if (packet.size < 6) return
                expectedIncomingChunks = (packet[4].toInt() and 0xFF) or ((packet[5].toInt() and 0xFF) shl 8)
                incomingChunks.clear()
                onLog?.invoke("[$name] RX chunk start ($expectedIncomingChunks pkts, enc=$subFlag)")
                onTransmitPacket?.invoke(CHUNK_START_ACK_PACKET)
            }
            1 -> handleOutgoingChunkAck(subFlag, packet.copyOfRange(4, packet.size), cryptoSession)
            2 -> {
                onTransmitPacket?.invoke(SINGLE_ACK_PACKET)
                deliverPayload(packet.copyOfRange(4, packet.size), subFlag == 1, cryptoSession)
            }
            3 -> {
                val ok = (subFlag == 0)
                val finished = activeFrame
                if (!ok) onLog?.invoke("[$name] Single NACK ($subFlag) for ${finished?.label ?: "-"}")
                activeFrame = null
                activeWirePayload = null
                waitingSingleAck = false
                finished?.onComplete?.invoke(ok)
                pumpNext(cryptoSession)
            }
            else -> onLog?.invoke("[$name] Unhandled V1 frame type $frameType")
        }
    }

    private fun pumpNext(cryptoSession: XiaomiBleCryptoSession?) {
        if (waitingSingleAck || sendingChunked || queue.isEmpty()) return
        val next = queue.removeFirst()
        activeFrame = next

        val shouldEncrypt = isEncryptedChannel && (cryptoSession?.isAuthenticated == true)
        var wireBytes = next.plainPayload
        val usedIndex = if (shouldEncrypt && incrementNonce) (encryptedIndex and 0xFFFF) else 0

        if (shouldEncrypt && cryptoSession != null) {
            try {
                wireBytes = cryptoSession.encrypt(next.plainPayload, usedIndex)
            } catch (e: Exception) {
                onLog?.invoke("[$name] AES-CCM encrypt error: ${e.message}")
                activeFrame = null
                next.onComplete?.invoke(false)
                pumpNext(cryptoSession)
                return
            }
        }

        activeMaxWriteSize = maxOf(20, maxWriteSize)
        val mustChunk = (!isEncryptedChannel) || (wireBytes.size + 6 > activeMaxWriteSize)

        if (mustChunk) {
            if (shouldEncrypt && incrementNonce) {
                val prefixed = ByteArray(2 + wireBytes.size)
                prefixed[0] = (usedIndex and 0xFF).toByte()
                prefixed[1] = ((usedIndex ushr 8) and 0xFF).toByte()
                System.arraycopy(wireBytes, 0, prefixed, 2, wireBytes.size)
                wireBytes = prefixed
                encryptedIndex = (encryptedIndex + 1) and 0xFFFF
            }
            activeWirePayload = wireBytes
            sendingChunked = true

            val chunkPayloadSize = maxOf(18, activeMaxWriteSize - 2)
            val totalChunks = maxOf(1, ceil(wireBytes.size.toDouble() / chunkPayloadSize.toDouble()).toInt())
            val startFrame = byteArrayOf(
                0x00, 0x00, 0x00, if (shouldEncrypt) 0x01 else 0x00,
                (totalChunks and 0xFF).toByte(),
                ((totalChunks ushr 8) and 0xFF).toByte()
            )
            onTransmitPacket?.invoke(startFrame)
        } else {
            val out = ByteArrayOutputStream(6 + wireBytes.size)
            out.write(0x00)
            out.write(0x00)
            out.write(0x02)
            out.write(if (shouldEncrypt) 0x01 else 0x02)
            if (shouldEncrypt) {
                out.write(usedIndex and 0xFF)
                out.write((usedIndex ushr 8) and 0xFF)
                if (incrementNonce) encryptedIndex = (encryptedIndex + 1) and 0xFFFF
            }
            out.write(wireBytes)
            activeWirePayload = wireBytes
            waitingSingleAck = true
            onTransmitPacket?.invoke(out.toByteArray())
        }
    }

    private fun handleOutgoingChunkAck(subtype: Int, trailing: ByteArray, cryptoSession: XiaomiBleCryptoSession?) {
        when (subtype) {
            0 -> {
                val finished = activeFrame
                activeFrame = null
                activeWirePayload = null
                sendingChunked = false
                finished?.onComplete?.invoke(true)
                pumpNext(cryptoSession)
            }
            1 -> {
                val payload = activeWirePayload ?: return
                val chunkPayloadSize = maxOf(18, activeMaxWriteSize - 2)
                var idx = 0
                while (idx * chunkPayloadSize < payload.size) {
                    sendSubChunk(idx, payload, chunkPayloadSize)
                    idx++
                }
            }
            2 -> {
                val failed = activeFrame
                onLog?.invoke("[$name] Chunked NACK for ${failed?.label ?: "-"}")
                activeFrame = null
                activeWirePayload = null
                sendingChunked = false
                failed?.onComplete?.invoke(false)
                pumpNext(cryptoSession)
            }
            5 -> {
                val payload = activeWirePayload ?: return
                if (trailing.size < 2) return
                val chunkPayloadSize = maxOf(18, activeMaxWriteSize - 2)
                var i = 0
                while (i + 1 < trailing.size) {
                    val missing1Based = (trailing[i].toInt() and 0xFF) or ((trailing[i + 1].toInt() and 0xFF) shl 8)
                    if (missing1Based >= 1) {
                        sendSubChunk(missing1Based - 1, payload, chunkPayloadSize)
                    }
                    i += 2
                }
            }
            else -> onLog?.invoke("[$name] Unknown chunk ACK subtype $subtype")
        }
    }

    private fun sendSubChunk(zeroBasedIndex: Int, payload: ByteArray, chunkPayloadSize: Int) {
        val start = zeroBasedIndex * chunkPayloadSize
        if (start >= payload.size) return
        val end = minOf((zeroBasedIndex + 1) * chunkPayloadSize, payload.size)
        val pkt = ByteArray(2 + (end - start))
        val oneBased = zeroBasedIndex + 1
        pkt[0] = (oneBased and 0xFF).toByte()
        pkt[1] = ((oneBased ushr 8) and 0xFF).toByte()
        System.arraycopy(payload, start, pkt, 2, end - start)
        onTransmitPacket?.invoke(pkt)
    }

    private fun handleIncomingChunk(chunkId: Int, slice: ByteArray, cryptoSession: XiaomiBleCryptoSession?) {
        if (expectedIncomingChunks <= 0 || chunkId > expectedIncomingChunks) return
        incomingChunks[chunkId] = slice
        if (incomingChunks.size == expectedIncomingChunks) {
            onTransmitPacket?.invoke(CHUNK_END_ACK_PACKET)
            val out = ByteArrayOutputStream()
            for (idx in 1..expectedIncomingChunks) {
                incomingChunks[idx]?.let { out.write(it) }
            }
            expectedIncomingChunks = 0
            incomingChunks.clear()
            deliverPayload(
                out.toByteArray(),
                isEncryptedChannel && (cryptoSession?.isAuthenticated == true),
                cryptoSession
            )
        }
    }

    private fun deliverPayload(raw: ByteArray, encryptedFlag: Boolean, cryptoSession: XiaomiBleCryptoSession?) {
        if (raw.isEmpty()) return
        if (encryptedFlag && cryptoSession != null && cryptoSession.isAuthenticated) {
            try {
                onReceivePayload?.invoke(cryptoSession.decrypt(raw, counter = 0))
            } catch (e: Exception) {
                onLog?.invoke("[$name] AES-CCM decrypt failed: ${e.message}")
            }
        } else {
            onReceivePayload?.invoke(raw)
        }
    }
}
