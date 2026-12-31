package dev.fitface.android

import dev.fitface.android.protocol.XiaomiCrypto
import dev.fitface.android.protocol.XiaomiProtocolSafetyException
import dev.fitface.android.protocol.XiaomiProtobuf
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.io.ByteArrayOutputStream

class XiaomiProtobufTest {

    @Test
    fun installAckParsesRW3AField9Response() {
        // Exact CMD 4:4 response captured from Redmi Watch 3 Active FW 2.7.92:
        // field 9 nested { 1: "876762744", 2: 0, 4: 4096 }.
        val raw = byteArrayOf(
            0x08, 0x04, 0x10, 0x04, 0x32, 0x12, 0x4a, 0x10,
            0x0a, 0x09, 0x38, 0x37, 0x36, 0x37, 0x36, 0x32, 0x37, 0x34, 0x34,
            0x10, 0x00, 0x20, 0x80.toByte(), 0x20
        )
        val event = XiaomiProtobuf.parseIncomingCommand(raw)
        assertTrue(event is XiaomiProtobuf.IncomingEvent.WatchFaceInstallAckEvent)
        val ack = (event as XiaomiProtobuf.IncomingEvent.WatchFaceInstallAckEvent).ack
        assertEquals(0, ack.status)
        assertNull(ack.field5Status)
        assertEquals("876762744", ack.field9WatchfaceId)
        assertEquals(0, ack.field9Status)
        assertEquals(4096, ack.field9ChunkSize)
        assertEquals("0804100432124a100a093837363736323734341000208020", ack.rawHex)
        assertTrue(ack.diagnosticSummary.contains("field5=ABSENT"))
        assertTrue(ack.diagnosticSummary.contains("field9={id=876762744, status=0, chunkSize=4096}"))
    }

    @Test
    fun installAckParsesFlatField5AndField9Error255AndAbsentStatus() {
        fun parseAck(wfBody: ByteArray?, topStatus: Long? = null): dev.fitface.android.model.WatchFaceInstallAck {
            val out = ByteArrayOutputStream()
            out.write(XiaomiProtobuf.fieldVarint(1, 4))
            out.write(XiaomiProtobuf.fieldVarint(2, 4))
            if (wfBody != null) out.write(XiaomiProtobuf.fieldBytes(6, wfBody))
            if (topStatus != null) out.write(XiaomiProtobuf.fieldVarint(100, topStatus))
            val ev = XiaomiProtobuf.parseIncomingCommand(out.toByteArray())
            return (ev as XiaomiProtobuf.IncomingEvent.WatchFaceInstallAckEvent).ack
        }

        // Absent field 5 and field 9 -> status is null (distinct from 255)
        val absent = parseAck(ByteArray(0))
        assertNull(absent.status)
        assertNull(absent.field5Status)
        assertNull(absent.field9Status)
        assertFalse(absent.rawHex.isEmpty())

        // Flat field 5 status = 0 and status = 255
        val flat0 = parseAck(XiaomiProtobuf.fieldVarint(5, 0))
        assertEquals(0, flat0.status)
        assertEquals(0, flat0.field5Status)
        assertNull(flat0.field9Status)

        val flat255 = parseAck(XiaomiProtobuf.fieldVarint(5, 255))
        assertEquals(255, flat255.status)
        assertEquals(255, flat255.field5Status)

        // Nested field 9 error status = 255
        val f9 = ByteArrayOutputStream().apply {
            write(XiaomiProtobuf.fieldString(1, "863586497"))
            write(XiaomiProtobuf.fieldVarint(2, 255))
            write(XiaomiProtobuf.fieldVarint(4, 4096))
        }.toByteArray()
        val nested255 = parseAck(XiaomiProtobuf.fieldBytes(9, f9))
        assertEquals(255, nested255.status)
        assertNull(nested255.field5Status)
        assertEquals("863586497", nested255.field9WatchfaceId)
        assertEquals(255, nested255.field9Status)
        assertEquals(4096, nested255.field9ChunkSize)
        assertTrue(nested255.diagnosticSummary.contains("status=255"))

        // Bodyless CMD 4:4 carrying topStatus
        val bodyless = parseAck(null, topStatus = 7)
        assertNull(bodyless.status)
        assertEquals(7, bodyless.topStatus)
        assertFalse(bodyless.rawHex.isEmpty())
    }

    @Test
    fun bleWhitelistAllowsSafeCommandsAndBlocksOtaResetRpk() {
        val allowed = listOf(
            1 to 26, 1 to 27,
            2 to 1, 2 to 2, 2 to 15,
            4 to 0, 4 to 1, 4 to 2, 4 to 4,
            7 to 0, 7 to 1, 7 to 6, 7 to 7,
            22 to 0
        )
        for ((t, s) in allowed) {
            val bytes = XiaomiProtobuf.buildCommand(t, s)
            assertTrue(bytes.isNotEmpty())
        }

        val blocked = listOf(
            17 to 0, 17 to 1,  // OTA firmware
            2 to 5,            // OTA trigger
            2 to 10,           // Factory reset
            20 to 0, 20 to 1   // RPK
        )
        for ((t, s) in blocked) {
            try {
                XiaomiProtobuf.buildCommand(t, s)
                fail("Expected Safety Gate to block $t:$s")
            } catch (_: XiaomiProtocolSafetyException) {
                // expected
            }
        }
    }

    @Test
    fun massDataUploadPartsContainWatchfaceTypeAndValidCrc32() {
        val sample = ByteArray(9000) { (it and 0xFF).toByte() }
        val parts = XiaomiProtobuf.buildMassDataUploadParts(sample, chunkSize = 4096, resumePosition = 0)
        assertEquals(3, parts.size)

        val bodyOut = ByteArrayOutputStream()
        parts.forEachIndexed { idx, part ->
            val totalParts = (part[0].toInt() and 0xFF) or ((part[1].toInt() and 0xFF) shl 8)
            val currentPart = (part[2].toInt() and 0xFF) or ((part[3].toInt() and 0xFF) shl 8)
            assertEquals(3, totalParts)
            assertEquals(idx + 1, currentPart)
            bodyOut.write(part, 4, part.size - 4)
        }
        val body = bodyOut.toByteArray()
        assertEquals(0x00.toByte(), body[0])
        assertEquals(16.toByte(), body[1]) // TYPE_WATCHFACE
        val withoutCrc = body.copyOfRange(0, body.size - 4)
        val storedCrc = (body[body.size - 4].toLong() and 0xFFL) or
            ((body[body.size - 3].toLong() and 0xFFL) shl 8) or
            ((body[body.size - 2].toLong() and 0xFFL) shl 16) or
            ((body[body.size - 1].toLong() and 0xFFL) shl 24)
        assertEquals(XiaomiCrypto.crc32(withoutCrc), storedCrc)
    }
}
