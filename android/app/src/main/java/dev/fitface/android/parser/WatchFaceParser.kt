package dev.fitface.android.parser

import dev.fitface.android.model.RedmiWatch3ActiveSpec
import dev.fitface.android.model.WatchFaceFormat
import dev.fitface.android.model.WatchFaceValidationCheck
import dev.fitface.android.model.WatchFaceValidationReport
import dev.fitface.android.protocol.XiaomiCrypto

/**
 * Strict binary parser and Safety Gate validator for Xiaomi Watchface V3 (Redmi Watch 3 Active).
 * Permanently blocks Firmware OTA images, ZIP/RPK/APK archives, ELF/PE binaries,
 * Xiaomi V2 (5A A5), and Samsung Galaxy Fit3 containers.
 */
object WatchFaceParser {
    val XIAOMI_V3_MAGIC = byteArrayOf(0x00, 0x00, 0x06, 0x07, 0x00, 0x02, 0x00, 0x01)
    val XIAOMI_V2_MAGIC = byteArrayOf(0x5A, 0xA5.toByte())
    val ZIP_MAGIC = byteArrayOf(0x50, 0x4B, 0x03, 0x04)
    val FIT3_MAGIC = byteArrayOf(0x57, 0x46, 0x43, 0x46)

    fun parse(data: ByteArray, fileName: String): WatchFaceValidationReport {
        val sha256 = XiaomiCrypto.sha256Hex(data)
        val md5 = XiaomiCrypto.md5Hex(data)

        if (data.size >= 4 && startsWith(data, ZIP_MAGIC)) {
            return blocked(
                WatchFaceFormat.ARCHIVE_BLOCKED, data.size, sha256, md5,
                "Safety Gate: Tolak Arsip ZIP/RPK/APK",
                "File ini adalah arsip ZIP/RPK/APK, bukan binary watch face V3. Diblokir demi keamanan."
            )
        }

        if (data.size >= 16 && data[0] == 0x60.toByte() && data[1] == 0x5A.toByte() &&
            data[2] == 0x5A.toByte() && data[4] == 0x7E.toByte()
        ) {
            return blocked(
                WatchFaceFormat.FIRMWARE_OTA_BLOCKED, data.size, sha256, md5,
                "Safety Gate: Anti-Firmware OTA",
                "Header terdeteksi sebagai paket FIRMWARE OTA Xiaomi! FitFace memblokir permanen flashing firmware."
            )
        }

        if (data.size >= 4 && (
                startsWith(data, byteArrayOf(0x7F, 0x45, 0x4C, 0x46)) ||
                    startsWith(data, byteArrayOf(0x4D, 0x5A))
                )
        ) {
            return blocked(
                WatchFaceFormat.UNSUPPORTED, data.size, sha256, md5,
                "Safety Gate: Tolak Executable",
                "File merupakan executable (ELF/PE), bukan watch face smartwatch."
            )
        }

        if (data.size >= 100 && startsWith(data, XIAOMI_V3_MAGIC)) {
            return parseXiaomiV3(data, fileName, sha256, md5)
        }

        if (data.size >= 0x80 && startsWith(data, XIAOMI_V2_MAGIC)) {
            return blocked(
                WatchFaceFormat.XIAOMI_V2_LEGACY, data.size, sha256, md5,
                "Format Xiaomi V2 (5A A5) Tidak Cocok untuk RW3A",
                "Binary ini memakai format V2 (Mi Band 7/8/S1). RW3A membutuhkan format Xiaomi Watchface V3."
            )
        }

        val lower = fileName.lowercase()
        if (data.size >= 16 && (startsWith(data, FIT3_MAGIC) || lower.contains("fit3") || lower.contains("sm-r390"))) {
            return blocked(
                WatchFaceFormat.SAMSUNG_FIT3_UNSUPPORTED, data.size, sha256, md5,
                "Format Samsung Galaxy Fit3 (SM-R390)",
                "Watch face Samsung Galaxy Fit3 tidak kompatibel dengan Redmi Watch 3 Active V3."
            )
        }

        val headHex = data.take(8).joinToString(" ") { "%02X".format(it.toInt() and 0xFF) }
        return blocked(
            WatchFaceFormat.UNSUPPORTED, data.size, sha256, md5,
            "Header Binary Tidak Didukung",
            "Header [$headHex] bukan container Xiaomi Watchface V3 (00 00 06 07 00 02 00 01)."
        )
    }

    private fun parseXiaomiV3(data: ByteArray, fileName: String, sha256: String, md5: String): WatchFaceValidationReport {
        val checks = mutableListOf<WatchFaceValidationCheck>()
        checks.add(
            WatchFaceValidationCheck(
                "v3_magic", "Header Xiaomi Watchface V3", true,
                "Magic 00 00 06 07 00 02 00 01 cocok dengan format native Redmi Watch 3 Active (M2235W1).",
                WatchFaceValidationCheck.Severity.PASS
            )
        )
        checks.add(
            WatchFaceValidationCheck(
                "anti_ota", "Safety Gate Anti-Firmware", true,
                "Bukan firmware OTA atau RPK; hanya diizinkan pada kanal TYPE_WATCHFACE (16).",
                WatchFaceValidationCheck.Severity.PASS
            )
        )

        val sizeOk = data.size in RedmiWatch3ActiveSpec.MIN_VALID_WATCHFACE_BYTES..RedmiWatch3ActiveSpec.MAX_SAFE_WATCHFACE_BYTES
        checks.add(
            WatchFaceValidationCheck(
                "size_bounds", "Batas Ukuran Flash (≤ 2 MiB)", sizeOk,
                if (sizeOk) "Ukuran ${data.size} B aman untuk memori flash ATS3085L." else "Ukuran ${data.size} B di luar batas aman.",
                if (sizeOk) WatchFaceValidationCheck.Severity.PASS else WatchFaceValidationCheck.Severity.BLOCKER
            )
        )

        val nameLen = data[20].toInt() and 0xFF
        val detectedName = if (nameLen > 0 && 21 + nameLen <= data.size) {
            String(data, 21, nameLen, Charsets.UTF_8).trim().takeIf { it.isNotEmpty() }
        } else {
            null
        }
        checks.add(
            WatchFaceValidationCheck(
                "v3_name", "Metadata Nama Watch Face", detectedName != null,
                detectedName?.let { "Terbaca di header: \"$it\"." } ?: "Nama header kosong; menggunakan nama file.",
                if (detectedName != null) WatchFaceValidationCheck.Severity.PASS else WatchFaceValidationCheck.Severity.WARNING
            )
        )

        val sec2Offset = readUInt32LE(data, 89).toInt()
        val sec2Size = readUInt32LE(data, 93).toInt()
        val sectionBoundsOk = sec2Offset >= 100 && sec2Size > 0 && sec2Offset + sec2Size <= data.size
        checks.add(
            WatchFaceValidationCheck(
                "v3_sections", "Integritas Struktur Section V3", sectionBoundsOk,
                if (sectionBoundsOk) "Section resource valid (offset 0x${sec2Offset.toString(16).uppercase()}, $sec2Size B)."
                else "Pointer section V3 di offset 0x59 tidak valid atau file terpotong.",
                if (sectionBoundsOk) WatchFaceValidationCheck.Severity.PASS else WatchFaceValidationCheck.Severity.BLOCKER
            )
        )

        val desc = V3BitmapDecoder.readPreviewDescriptor(data)
        val previewPixels = desc?.let {
            V3BitmapDecoder.decodeRleRgb565LePixels(
                data.copyOfRange(it.absoluteOffset, it.absoluteOffset + it.byteSize),
                it.width,
                it.height
            )
        }

        if (desc != null) {
            val exactThumb = desc.width == RedmiWatch3ActiveSpec.THUMBNAIL_WIDTH &&
                desc.height == RedmiWatch3ActiveSpec.THUMBNAIL_HEIGHT
            checks.add(
                WatchFaceValidationCheck(
                    "v3_thumb_res",
                    "Resolusi Thumbnail RW3A (${desc.width}×${desc.height})",
                    exactThumb,
                    if (exactThumb) "Tepat 156×182 px (skala resmi 240×280 Redmi Watch 3 Active)."
                    else "Dimensi thumbnail ${desc.width}×${desc.height} bukan standar RW3A (156×182).",
                    if (exactThumb) WatchFaceValidationCheck.Severity.PASS else WatchFaceValidationCheck.Severity.BLOCKER
                )
            )
            checks.add(
                WatchFaceValidationCheck(
                    "v3_preview_decode",
                    "Dekode Preview Bitmap RLE-RGB565",
                    previewPixels != null,
                    if (previewPixels != null) "Preview asli berhasil didekode dari binary .bin."
                    else "Descriptor ditemukan tetapi bitmap RLE gagal didekode.",
                    if (previewPixels != null) WatchFaceValidationCheck.Severity.PASS else WatchFaceValidationCheck.Severity.WARNING
                )
            )
        } else {
            checks.add(
                WatchFaceValidationCheck(
                    "v3_thumb_res", "Thumbnail Tertanam V3", false,
                    "Entry thumbnail V3 (type=1) tidak ditemukan.",
                    WatchFaceValidationCheck.Severity.BLOCKER
                )
            )
        }

        val hasBlocker = checks.any { it.severity == WatchFaceValidationCheck.Severity.BLOCKER && !it.passed }
        val slotId = deriveNumericWatchFaceId(sha256)
        val cleanBase = fileName.substringBeforeLast('.')

        return WatchFaceValidationReport(
            isValid = !hasBlocker,
            isSafeToInstallViaBle = !hasBlocker,
            format = WatchFaceFormat.XIAOMI_V3_RW3A,
            detectedName = detectedName ?: cleanBase,
            watchfaceId = slotId,
            fileSizeBytes = data.size,
            sha256Hex = sha256,
            md5Hex = md5,
            screenWidth = RedmiWatch3ActiveSpec.SCREEN_WIDTH,
            screenHeight = RedmiWatch3ActiveSpec.SCREEN_HEIGHT,
            previewWidth = desc?.width,
            previewHeight = desc?.height,
            hasDecodedEmbeddedPreview = previewPixels != null,
            checks = checks,
            summary = if (hasBlocker) "Diblokir Safety Gate — periksa detail ketidakcocokan."
            else "Kompatibel Penuh: Xiaomi Watchface V3 Redmi Watch 3 Active (240×280)."
        )
    }

    fun deriveNumericWatchFaceId(sha256Hex: String): String {
        val prefix = sha256Hex.take(8)
        val value = prefix.toLongOrNull(16) ?: 12345678L
        return "8" + (value % 100_000_000L).toString().padStart(8, '0')
    }

    private fun blocked(
        format: WatchFaceFormat,
        size: Int,
        sha256: String,
        md5: String,
        title: String,
        reason: String
    ): WatchFaceValidationReport = WatchFaceValidationReport(
        isValid = false,
        isSafeToInstallViaBle = false,
        format = format,
        detectedName = null,
        watchfaceId = null,
        fileSizeBytes = size,
        sha256Hex = sha256,
        md5Hex = md5,
        screenWidth = null,
        screenHeight = null,
        previewWidth = null,
        previewHeight = null,
        hasDecodedEmbeddedPreview = false,
        checks = listOf(
            WatchFaceValidationCheck("safety_blocker", title, false, reason, WatchFaceValidationCheck.Severity.BLOCKER)
        ),
        summary = reason
    )

    private fun startsWith(data: ByteArray, prefix: ByteArray): Boolean {
        if (data.size < prefix.size) return false
        for (i in prefix.indices) if (data[i] != prefix[i]) return false
        return true
    }

    private fun readUInt32LE(b: ByteArray, off: Int): Long =
        (b[off].toLong() and 0xFFL) or
            ((b[off + 1].toLong() and 0xFFL) shl 8) or
            ((b[off + 2].toLong() and 0xFFL) shl 16) or
            ((b[off + 3].toLong() and 0xFFL) shl 24)
}
