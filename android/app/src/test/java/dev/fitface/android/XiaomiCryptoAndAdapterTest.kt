package dev.fitface.android

import dev.fitface.android.auth.KeystoreAuthStore
import dev.fitface.android.model.WatchProfileCatalog
import dev.fitface.android.model.WatchSupportStatus
import dev.fitface.android.protocol.MiBeaconParser
import dev.fitface.android.protocol.WatchProtocolAdapterException
import dev.fitface.android.protocol.WatchProtocolAdapterRegistry
import dev.fitface.android.protocol.XiaomiBleCryptoSession
import dev.fitface.android.protocol.XiaomiChannelV1
import dev.fitface.android.protocol.XiaomiCrypto
import dev.fitface.android.protocol.XiaomiCryptoException
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class XiaomiCryptoAndAdapterTest {

    @Test
    fun aes128CcmRoundTripAndTamperDetection() {
        val key = XiaomiCrypto.parseAuthKey("0x00112233445566778899AABBCCDDEEFF")
        val phoneNonce = ByteArray(16) { (it + 1).toByte() }
        val watchNonce = ByteArray(16) { (it + 17).toByte() }
        val material = XiaomiCrypto.deriveKeyMaterial(key, phoneNonce, watchNonce)
        val watchDecKey = material.copyOfRange(0, 16)
        val watchMsg = watchNonce + phoneNonce
        val watchHmac = XiaomiCrypto.hmacSha256(watchDecKey, watchMsg)

        val session = XiaomiBleCryptoSession(key, phoneNonce)
        val appHmac = session.deriveAndVerifyWatch(watchNonce, watchHmac)
        assertEquals(32, appHmac.size)
        session.markAuthenticated()

        val plain = "FitFace-MultiWatch-v3".toByteArray()
        val enc = session.encrypt(plain, counter = 1)
        assertEquals(plain.size + XiaomiCrypto.CCM_TAG_LENGTH, enc.size)

        val dec = XiaomiCrypto.aes128CcmDecrypt(
            session.keys!!.encryptionKey,
            session.keys!!.encryptionNonce + byteArrayOf(0, 0, 0, 0, 1, 0, 0, 0),
            enc
        )
        assertArrayEquals(plain, dec)

        // Flip 1 bit in MAC tag -> must reject
        val tampered = enc.copyOf()
        tampered[tampered.size - 1] = (tampered[tampered.size - 1].toInt() xor 0x01).toByte()
        try {
            XiaomiCrypto.aes128CcmDecrypt(
                session.keys!!.encryptionKey,
                session.keys!!.encryptionNonce + byteArrayOf(0, 0, 0, 0, 1, 0, 0, 0),
                tampered
            )
            fail("Tampered AES-CCM tag must throw")
        } catch (_: XiaomiCryptoException) {
            // expected
        }
    }

    @Test
    fun channelV1ChunkReassemblyAndSingleFrameAck() {
        val ch = XiaomiChannelV1("0x0052", isEncryptedChannel = false, incrementNonce = false)
        ch.maxWriteSize = 20
        val tx = mutableListOf<ByteArray>()
        var rxPayload: ByteArray? = null
        ch.onTransmitPacket = { tx.add(it) }
        ch.onReceivePayload = { rxPayload = it }

        // Incoming single unencrypted frame
        ch.handleIncomingPacket(byteArrayOf(0x00, 0x00, 0x02, 0x02, 0x08, 0x04), null)
        assertArrayEquals(XiaomiChannelV1.SINGLE_ACK_PACKET, tx.last())
        assertArrayEquals(byteArrayOf(0x08, 0x04), rxPayload)

        // Outgoing multi-chunk start + chunk ACK
        var completed = false
        ch.enqueue("test_chunked", ByteArray(45) { it.toByte() }, null) { completed = it }
        assertEquals(0x00.toByte(), tx.last()[2]) // chunk start
        ch.handleIncomingPacket(XiaomiChannelV1.CHUNK_START_ACK_PACKET, null)
        ch.handleIncomingPacket(XiaomiChannelV1.CHUNK_END_ACK_PACKET, null)
        assertTrue(completed)
    }

    @Test
    fun miBeaconParserDecodesSyntheticRW3APacket() {
        val data = byteArrayOf(
            0x12, 0x5B, 0xEE.toByte(), 0x31, 0x00,
            0xFF.toByte(), 0xEE.toByte(), 0xDD.toByte(), 0xCC.toByte(), 0xBB.toByte(), 0xAA.toByte()
        )
        val meta = MiBeaconParser.parse(data)
        assertNotNull(meta)
        assertEquals(0x5B12, meta!!.frameControl)
        assertEquals(0x31EE, meta.productId)
        assertEquals("AA:BB:CC:DD:EE:FF", meta.advertisedMac)
        assertTrue(meta.isRedmiWatch3Active)
        assertTrue(MiBeaconParser.macMatches(meta.advertisedMac, "aa-bb-cc-dd-ee-ff"))
    }

    @Test
    fun multiWatchAdapterRegistryHonestyAndKeystoreScoping() {
        assertEquals(7, WatchProfileCatalog.all.size)
        assertEquals(WatchSupportStatus.PHYSICALLY_VERIFIED, WatchProfileCatalog.redmiWatch3Active.supportStatus)
        assertFalse(WatchProtocolAdapterRegistry.adapterFor(WatchProfileCatalog.redmiWatch3Active).isExperimentalStub)
        assertTrue(WatchProtocolAdapterRegistry.adapterFor(WatchProfileCatalog.redmiWatch3Active).supportsDirectWatchFaceInstall)

        val stubProfiles = listOf(
            WatchProfileCatalog.redmiWatch3,
            WatchProfileCatalog.redmiWatch4,
            WatchProfileCatalog.redmiWatch5,
            WatchProfileCatalog.redmiWatch5Active,
            WatchProfileCatalog.redmiWatch5Lite
        )
        for (p in stubProfiles) {
            val adapter = WatchProtocolAdapterRegistry.adapterFor(p)
            assertTrue(adapter.isExperimentalStub)
            assertFalse(adapter.supportsDirectWatchFaceInstall)
            try {
                adapter.buildInstallStartCommand("812345678", 200_000)
                fail("Stub adapter ${p.marketingName} must throw on install")
            } catch (_: WatchProtocolAdapterException) {
                // expected
            }
        }

        assertEquals("auth_key_hex::AABBCCDDEEFF", KeystoreAuthStore.scopedKey("auth_key_hex", "aa:bb:cc:dd:ee:ff"))
        assertEquals("auth_key_hex", KeystoreAuthStore.scopedKey("auth_key_hex", "  "))
    }
}
