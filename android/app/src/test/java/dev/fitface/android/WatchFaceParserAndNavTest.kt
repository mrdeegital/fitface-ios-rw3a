package dev.fitface.android

import dev.fitface.android.model.WatchFaceFormat
import dev.fitface.android.nav.NavNotificationParser
import dev.fitface.android.parser.WatchFaceParser
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class WatchFaceParserAndNavTest {

    @Test
    fun safetyGateBlocksOtaZipV2Fit3AndAcceptsBundledRW3AV3() {
        val ota = ByteArray(64).apply {
            this[0] = 0x60; this[1] = 0x5A; this[2] = 0x5A; this[4] = 0x7E
        }
        val otaRep = WatchFaceParser.parse(ota, "fw.bin")
        assertFalse(otaRep.isSafeToInstallViaBle)
        assertEquals(WatchFaceFormat.FIRMWARE_OTA_BLOCKED, otaRep.format)

        val zip = byteArrayOf(0x50, 0x4B, 0x03, 0x04, 0x14, 0x00, 0x00, 0x00)
        val zipRep = WatchFaceParser.parse(zip, "archive.rpk")
        assertFalse(zipRep.isSafeToInstallViaBle)
        assertEquals(WatchFaceFormat.ARCHIVE_BLOCKED, zipRep.format)

        val v2 = ByteArray(0x90).apply { this[0] = 0x5A; this[1] = 0xA5.toByte() }
        assertEquals(WatchFaceFormat.XIAOMI_V2_LEGACY, WatchFaceParser.parse(v2, "miband8.bin").format)

        val fit3 = ByteArray(32).apply { "WFCF".toByteArray().copyInto(this) }
        assertEquals(WatchFaceFormat.SAMSUNG_FIT3_UNSUPPORTED, WatchFaceParser.parse(fit3, "fit3.bin").format)

        val realFile = listOf(
            File("src/main/assets/bundled_watchfaces/HelloKitty_RW3A_v1.bin"),
            File("app/src/main/assets/bundled_watchfaces/HelloKitty_RW3A_v1.bin")
        ).first { it.isFile }
        val realRep = WatchFaceParser.parse(realFile.readBytes(), realFile.name)
        assertTrue(realRep.isValid)
        assertTrue(realRep.isSafeToInstallViaBle)
        assertEquals(156, realRep.previewWidth)
        assertEquals(182, realRep.previewHeight)
        assertTrue(realRep.hasDecodedEmbeddedPreview)
    }

    @Test
    fun navNotificationParserFiltersMapsWazeAndDeduplicates() {
        val parser = NavNotificationParser(minIntervalMs = 2_500L)

        // Ignore unrelated package
        assertNull(parser.parseAndFilter("com.example.chat", "Hi", "Hello", null, null, isOngoing = true, nowMs = 1000))

        // Ignore non-ongoing Google Maps promotional notification
        assertNull(parser.parseAndFilter(NavNotificationParser.PKG_GOOGLE_MAPS, "Rate this place", "How was it?", null, null, isOngoing = false, nowMs = 1000))

        // Ongoing Google Maps turn-by-turn alert -> formatted with right arrow
        val turn1 = parser.parseAndFilter(
            NavNotificationParser.PKG_GOOGLE_MAPS,
            "200 m - Turn right",
            "Jl. Jenderal Sudirman",
            "12 min remaining",
            null,
            isOngoing = true,
            nowMs = 1_000L
        )
        assertNotNull(turn1)
        assertEquals("Google Maps", turn1!!.appLabel)
        assertTrue(turn1.title.startsWith("→ "))
        assertTrue(turn1.body.contains("Jl. Jenderal Sudirman"))

        // Duplicate within 2.5s suppressed
        assertNull(
            parser.parseAndFilter(
                NavNotificationParser.PKG_GOOGLE_MAPS,
                "200 m - Turn right",
                "Jl. Jenderal Sudirman",
                "12 min remaining",
                null,
                isOngoing = true,
                nowMs = 2_000L
            )
        )

        // Waze turn alert passes
        val waze = parser.parseAndFilter(
            NavNotificationParser.PKG_WAZE,
            "Belok kiri 150 m",
            "Jl. Asia Afrika",
            null,
            null,
            isOngoing = true,
            nowMs = 3_000L
        )
        assertNotNull(waze)
        assertEquals("Waze", waze!!.appLabel)
        assertTrue(waze.title.startsWith("← "))
    }
}
