package dev.fitface.android.parser

import android.graphics.Bitmap

/**
 * Native decoder for Redmi Watch 3 Active (M2235W1, Actions ATS3085L) Xiaomi Watchface V3
 * embedded RLE-RGB565_LE preview bitmaps.
 */
object V3BitmapDecoder {
    data class EmbeddedBitmapDescriptor(
        val itemType: Int,
        val x: Int,
        val y: Int,
        val width: Int,
        val height: Int,
        val frameCount: Int,
        val absoluteOffset: Int,
        val byteSize: Int
    )

    fun readPreviewDescriptor(data: ByteArray): EmbeddedBitmapDescriptor? {
        if (data.size < 97) return null
        val sec2 = readUInt32LE(data, 89).toInt()
        if (sec2 < 100 || sec2 + 19 > data.size) return null

        val itemType = data[sec2].toInt() and 0xFF
        if (itemType != 1) return null

        val x = readUInt16LE(data, sec2 + 1)
        val y = readUInt16LE(data, sec2 + 3)
        val width = readUInt16LE(data, sec2 + 5)
        val height = readUInt16LE(data, sec2 + 7)
        val frameCount = readUInt16LE(data, sec2 + 9)
        val relOffset = readUInt32LE(data, sec2 + 11).toInt()
        val byteSize = readUInt32LE(data, sec2 + 15).toInt()
        val absOffset = sec2 + relOffset

        if (width <= 0 || width > 480 || height <= 0 || height > 640) return null
        if (relOffset < 19 || byteSize <= 2 * height || absOffset + byteSize > data.size) return null

        return EmbeddedBitmapDescriptor(itemType, x, y, width, height, frameCount, absOffset, byteSize)
    }

    /** Pure JVM ARGB8888 pixel decoder (testable in unit tests without Robolectric). */
    fun decodeRleRgb565LePixels(blob: ByteArray, width: Int, height: Int): IntArray? {
        if (width <= 0 || height <= 0) return null
        val tableBytes = height * 2
        if (blob.size < tableBytes + 3) return null

        val totalTriplets = readUInt16BE(blob, (height - 1) * 2)
        val expectedSize = tableBytes + totalTriplets * 3
        if (totalTriplets <= 0 || expectedSize > blob.size) return null

        val totalPixels = width * height
        val pixels = IntArray(totalPixels)
        var pixelIndex = 0
        var pos = tableBytes

        for (t in 0 until totalTriplets) {
            val b0 = blob[pos].toInt() and 0xFF
            val b1 = blob[pos + 1].toInt() and 0xFF
            val run = blob[pos + 2].toInt() and 0xFF
            pos += 3

            val rgb565 = b0 or (b1 shl 8)
            val r = (((rgb565 ushr 11) and 0x1F) * 255) / 31
            val g = (((rgb565 ushr 5) and 0x3F) * 255) / 63
            val b = ((rgb565 and 0x1F) * 255) / 31
            val argb = (0xFF shl 24) or (r shl 16) or (g shl 8) or b

            val endPixel = minOf(totalPixels, pixelIndex + run)
            while (pixelIndex < endPixel) {
                pixels[pixelIndex++] = argb
            }
            if (pixelIndex >= totalPixels) break
        }
        return if (pixelIndex == totalPixels) pixels else null
    }

    fun decodePreviewBitmap(data: ByteArray): Bitmap? {
        val desc = readPreviewDescriptor(data) ?: return null
        val blob = data.copyOfRange(desc.absoluteOffset, desc.absoluteOffset + desc.byteSize)
        val pixels = decodeRleRgb565LePixels(blob, desc.width, desc.height) ?: return null
        return try {
            Bitmap.createBitmap(pixels, desc.width, desc.height, Bitmap.Config.ARGB_8888)
        } catch (_: Throwable) {
            null
        }
    }

    private fun readUInt16LE(b: ByteArray, off: Int): Int =
        (b[off].toInt() and 0xFF) or ((b[off + 1].toInt() and 0xFF) shl 8)

    private fun readUInt16BE(b: ByteArray, off: Int): Int =
        ((b[off].toInt() and 0xFF) shl 8) or (b[off + 1].toInt() and 0xFF)

    private fun readUInt32LE(b: ByteArray, off: Int): Long =
        (b[off].toLong() and 0xFFL) or
            ((b[off + 1].toLong() and 0xFFL) shl 8) or
            ((b[off + 2].toLong() and 0xFFL) shl 16) or
            ((b[off + 3].toLong() and 0xFFL) shl 24)
}
