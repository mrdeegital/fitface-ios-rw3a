package dev.fitface.android.protocol

import dev.fitface.android.model.MiBeaconMetadata
import dev.fitface.android.model.RedmiWatch3ActiveSpec

object MiBeaconParser {
    private const val FRAME_CONTROL_HAS_MAC_BIT = 0x0010

    fun parse(serviceData: ByteArray): MiBeaconMetadata? {
        if (serviceData.size < 5) return null
        val frameControl = (serviceData[0].toInt() and 0xFF) or ((serviceData[1].toInt() and 0xFF) shl 8)
        val productId = (serviceData[2].toInt() and 0xFF) or ((serviceData[3].toInt() and 0xFF) shl 8)
        val frameCounter = serviceData[4].toInt() and 0xFF

        val macString = if ((frameControl and FRAME_CONTROL_HAS_MAC_BIT) != 0 && serviceData.size >= 11) {
            (0 until 6).joinToString(":") { i ->
                "%02X".format(serviceData[10 - i].toInt() and 0xFF)
            }
        } else {
            null
        }

        return MiBeaconMetadata(
            frameControl = frameControl,
            productId = productId,
            frameCounter = frameCounter,
            advertisedMac = macString,
            isRedmiWatch3Active = productId == RedmiWatch3ActiveSpec.MIBEACON_PRODUCT_ID,
            rawHex = serviceData.joinToString(" ") { "%02X".format(it.toInt() and 0xFF) }
        )
    }

    fun normalizeMac(raw: String): String {
        val hexOnly = raw.uppercase().filter { it in "0123456789ABCDEF" }
        if (hexOnly.length != 12) return raw.trim().uppercase()
        return hexOnly.chunked(2).joinToString(":")
    }

    fun macMatches(lhs: String?, rhs: String?): Boolean {
        if (lhs.isNullOrBlank() || rhs.isNullOrBlank()) return false
        return normalizeMac(lhs) == normalizeMac(rhs)
    }
}
