package dev.fitface.android.protocol

import dev.fitface.android.model.InstalledWatchFaceSummary
import dev.fitface.android.model.RedmiWatch3ActiveSpec
import dev.fitface.android.model.WatchFaceInstallAck
import java.io.ByteArrayOutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.ceil

class XiaomiProtocolSafetyException(message: String) : Exception(message)

/**
 * Zero-dependency Protobuf2 wire encoder/decoder with strict BLE command whitelist
 * and dual CMD 4:4 ack parsing (flat field 5 AND nested field 9 {1:id, 2:status, 4:chunkSize}).
 */
object XiaomiProtobuf {
    const val WIRE_VARINT = 0
    const val WIRE_FIXED64 = 1
    const val WIRE_LENGTH_DELIMITED = 2
    const val WIRE_FIXED32 = 5

    const val CMD_TYPE_AUTH = 1
    const val CMD_AUTH_NONCE = 26
    const val CMD_AUTH_CONFIRM = 27

    const val CMD_TYPE_SYSTEM = 2
    const val CMD_SYSTEM_BATTERY = 1
    const val CMD_SYSTEM_DEVICE_INFO = 2
    const val CMD_SYSTEM_MISC_SETTING_SET = 15

    const val CMD_TYPE_WATCHFACE = 4
    const val CMD_WATCHFACE_LIST = 0
    const val CMD_WATCHFACE_SET = 1
    const val CMD_WATCHFACE_DELETE = 2
    const val CMD_WATCHFACE_INSTALL = 4

    const val CMD_TYPE_NOTIFICATION = 7
    const val CMD_NOTIFICATION_SEND = 0
    const val CMD_NOTIFICATION_DISMISS = 1
    const val CMD_NOTIFICATION_SCREEN_WAKE_GET = 6
    const val CMD_NOTIFICATION_SCREEN_WAKE_SET = 7

    const val CMD_TYPE_DATA_UPLOAD = 22
    const val CMD_DATA_UPLOAD_START = 0

    /** Hardcoded Safety Invariant: ONLY TYPE_WATCHFACE = 16. Firmware (32) and RPK (64) are unreachable. */
    const val UPLOAD_TYPE_WATCHFACE: Byte = 16

    private val ALLOWED_COMMANDS: Set<String> = setOf(
        "1:26", "1:27",              // Mutual Auth
        "2:1", "2:2", "2:15",        // Read-Only Battery/DeviceInfo + Non-Destructive Wake Screen Setting
        "4:0", "4:1", "4:2", "4:4",  // Watchface List, Set Active, Delete Custom, Install Start
        "7:0", "7:1", "7:6", "7:7",  // Safe Notifications Send/Dismiss + Screen Wake Get/Set
        "22:0"                       // Watchface Data Upload Start (type == 16 only)
    )

    sealed class FieldValue {
        data class Varint(val value: Long) : FieldValue()
        data class Fixed64(val value: Long) : FieldValue()
        data class Bytes(val value: ByteArray) : FieldValue()
        data class Fixed32(val value: Int) : FieldValue()

        val longValue: Long? get() = (this as? Varint)?.value
        val bytesValue: ByteArray? get() = (this as? Bytes)?.value
        val stringValue: String? get() = (this as? Bytes)?.value?.toString(Charsets.UTF_8)
    }

    fun encodeVarint(value: Long): ByteArray {
        val out = ByteArrayOutputStream()
        var v = value
        while (true) {
            val b = (v and 0x7FL).toInt()
            v = v ushr 7
            if (v != 0L) {
                out.write(b or 0x80)
            } else {
                out.write(b)
                break
            }
        }
        return out.toByteArray()
    }

    private fun decodeVarint(data: ByteArray, posRef: IntArray): Long {
        var result = 0L
        var shift = 0
        while (posRef[0] < data.size) {
            val b = data[posRef[0]++].toInt() and 0xFF
            result = result or ((b and 0x7F).toLong() shl shift)
            if ((b and 0x80) == 0) return result
            shift += 7
            if (shift > 64) throw XiaomiProtocolSafetyException("Varint overflow")
        }
        throw XiaomiProtocolSafetyException("Truncated varint")
    }

    fun fieldVarint(fieldNumber: Int, value: Long): ByteArray {
        val out = ByteArrayOutputStream()
        out.write(encodeVarint((fieldNumber.toLong() shl 3) or WIRE_VARINT.toLong()))
        out.write(encodeVarint(value))
        return out.toByteArray()
    }

    fun fieldFloat32(fieldNumber: Int, value: Float): ByteArray {
        val out = ByteArrayOutputStream()
        out.write(encodeVarint((fieldNumber.toLong() shl 3) or WIRE_FIXED32.toLong()))
        val bits = java.lang.Float.floatToRawIntBits(value)
        out.write(bits and 0xFF)
        out.write((bits ushr 8) and 0xFF)
        out.write((bits ushr 16) and 0xFF)
        out.write((bits ushr 24) and 0xFF)
        return out.toByteArray()
    }

    fun fieldBytes(fieldNumber: Int, payload: ByteArray): ByteArray {
        val out = ByteArrayOutputStream()
        out.write(encodeVarint((fieldNumber.toLong() shl 3) or WIRE_LENGTH_DELIMITED.toLong()))
        out.write(encodeVarint(payload.size.toLong()))
        out.write(payload)
        return out.toByteArray()
    }

    fun fieldString(fieldNumber: Int, text: String): ByteArray =
        fieldBytes(fieldNumber, text.toByteArray(Charsets.UTF_8))

    fun decodeMessage(data: ByteArray): Map<Int, List<FieldValue>> {
        val map = LinkedHashMap<Int, MutableList<FieldValue>>()
        val posRef = intArrayOf(0)
        while (posRef[0] < data.size) {
            val tag = decodeVarint(data, posRef)
            val fieldNumber = (tag ushr 3).toInt()
            val wireType = (tag and 0x07L).toInt()
            val value = when (wireType) {
                WIRE_VARINT -> FieldValue.Varint(decodeVarint(data, posRef))
                WIRE_FIXED64 -> {
                    if (posRef[0] + 8 > data.size) throw XiaomiProtocolSafetyException("Truncated fixed64")
                    var v = 0L
                    for (i in 0 until 8) {
                        v = v or ((data[posRef[0] + i].toLong() and 0xFFL) shl (i * 8))
                    }
                    posRef[0] += 8
                    FieldValue.Fixed64(v)
                }
                WIRE_LENGTH_DELIMITED -> {
                    val len = decodeVarint(data, posRef).toInt()
                    if (len < 0 || posRef[0] + len > data.size) {
                        throw XiaomiProtocolSafetyException("Truncated length-delimited field")
                    }
                    val slice = data.copyOfRange(posRef[0], posRef[0] + len)
                    posRef[0] += len
                    FieldValue.Bytes(slice)
                }
                WIRE_FIXED32 -> {
                    if (posRef[0] + 4 > data.size) throw XiaomiProtocolSafetyException("Truncated fixed32")
                    val v = (data[posRef[0]].toInt() and 0xFF) or
                        ((data[posRef[0] + 1].toInt() and 0xFF) shl 8) or
                        ((data[posRef[0] + 2].toInt() and 0xFF) shl 16) or
                        ((data[posRef[0] + 3].toInt() and 0xFF) shl 24)
                    posRef[0] += 4
                    FieldValue.Fixed32(v)
                }
                else -> throw XiaomiProtocolSafetyException("Unsupported wire type $wireType")
            }
            map.getOrPut(fieldNumber) { mutableListOf() }.add(value)
        }
        return map
    }

    fun enforceWhitelist(type: Int, subtype: Int) {
        if ("$type:$subtype" !in ALLOWED_COMMANDS) {
            throw XiaomiProtocolSafetyException(
                "Safety Gate memblokir perintah BLE ($type:$subtype): berada di luar whitelist aman (OTA/Reset/RPK diblokir permanen)."
            )
        }
    }

    fun buildCommand(
        type: Int,
        subtype: Int,
        bodyFieldNumber: Int? = null,
        bodyBytes: ByteArray? = null
    ): ByteArray {
        enforceWhitelist(type, subtype)
        val out = ByteArrayOutputStream()
        out.write(fieldVarint(1, type.toLong()))
        out.write(fieldVarint(2, subtype.toLong()))
        if (bodyFieldNumber != null && bodyBytes != null) {
            out.write(fieldBytes(bodyFieldNumber, bodyBytes))
        }
        return out.toByteArray()
    }

    // Auth
    fun buildAuthNonceCommand(phoneNonce: ByteArray, deviceId: String = ""): ByteArray {
        val appVerify = ByteArrayOutputStream()
        appVerify.write(fieldBytes(1, phoneNonce))
        if (deviceId.isNotEmpty()) {
            appVerify.write(fieldString(2, deviceId))
        }
        return buildCommand(CMD_TYPE_AUTH, CMD_AUTH_NONCE, 3, fieldBytes(30, appVerify.toByteArray()))
    }

    fun buildCompanionDeviceInfo(phoneName: String = "Android", osVersion: Float = 14f, region: String = "ID"): ByteArray {
        val out = ByteArrayOutputStream()
        out.write(fieldVarint(1, 1)) // Android companion
        out.write(fieldFloat32(2, osVersion))
        out.write(fieldString(3, phoneName))
        out.write(fieldVarint(4, 224))
        out.write(fieldString(5, region.take(2).uppercase(Locale.US)))
        return out.toByteArray()
    }

    fun buildAuthConfirmCommand(encryptedNonces: ByteArray, encryptedDeviceInfo: ByteArray): ByteArray {
        val appConfirm = ByteArrayOutputStream()
        appConfirm.write(fieldBytes(1, encryptedNonces))
        appConfirm.write(fieldBytes(2, encryptedDeviceInfo))
        return buildCommand(CMD_TYPE_AUTH, CMD_AUTH_CONFIRM, 3, fieldBytes(32, appConfirm.toByteArray()))
    }

    // System
    fun buildGetBatteryCommand(): ByteArray = buildCommand(CMD_TYPE_SYSTEM, CMD_SYSTEM_BATTERY)
    fun buildGetDeviceInfoCommand(): ByteArray = buildCommand(CMD_TYPE_SYSTEM, CMD_SYSTEM_DEVICE_INFO)

    fun buildSetMiscNotificationWakeCommand(wakeScreen: Boolean, onlyWhenPhoneLocked: Boolean = false): ByteArray {
        val miscNotif = ByteArrayOutputStream()
        miscNotif.write(fieldVarint(1, if (wakeScreen) 1L else 2L))
        miscNotif.write(fieldVarint(2, if (onlyWhenPhoneLocked) 1L else 2L))
        val miscSet = fieldBytes(1, miscNotif.toByteArray())
        val sys = fieldBytes(35, miscSet)
        return buildCommand(CMD_TYPE_SYSTEM, CMD_SYSTEM_MISC_SETTING_SET, 4, sys)
    }

    // Notifications & Auto Wake
    fun buildSendNotificationCommand(
        id: Int,
        title: String,
        body: String,
        appName: String = "FitFace Nav",
        packageName: String = "dev.fitface.android"
    ): ByteArray {
        val timestamp = SimpleDateFormat("yyyyMMdd'T'HHmmss", Locale.US).format(Date())
        val notif3 = ByteArrayOutputStream()
        notif3.write(fieldString(1, packageName))
        notif3.write(fieldString(2, appName))
        notif3.write(fieldString(3, title))
        notif3.write(fieldString(4, ""))
        notif3.write(fieldString(5, body))
        notif3.write(fieldString(6, timestamp))
        notif3.write(fieldVarint(7, id.toLong() and 0xFFFFFFFFL))

        val notif2 = fieldBytes(1, notif3.toByteArray())
        val notif = fieldBytes(3, notif2)
        return buildCommand(CMD_TYPE_NOTIFICATION, CMD_NOTIFICATION_SEND, 9, notif)
    }

    fun buildDismissNotificationCommand(id: Int, packageName: String = "dev.fitface.android"): ByteArray {
        val notifId = ByteArrayOutputStream()
        notifId.write(fieldVarint(1, id.toLong() and 0xFFFFFFFFL))
        notifId.write(fieldString(2, packageName))
        val dismiss = fieldBytes(1, notifId.toByteArray())
        val notif = fieldBytes(4, dismiss)
        return buildCommand(CMD_TYPE_NOTIFICATION, CMD_NOTIFICATION_DISMISS, 9, notif)
    }

    fun buildGetScreenOnNotificationsCommand(): ByteArray =
        buildCommand(CMD_TYPE_NOTIFICATION, CMD_NOTIFICATION_SCREEN_WAKE_GET)

    fun buildSetScreenOnNotificationsCommand(enabled: Boolean): ByteArray =
        buildCommand(CMD_TYPE_NOTIFICATION, CMD_NOTIFICATION_SCREEN_WAKE_SET, 9, fieldVarint(7, if (enabled) 1L else 0L))

    // Watchfaces & Mass Upload
    fun buildRequestWatchFaceListCommand(): ByteArray =
        buildCommand(CMD_TYPE_WATCHFACE, CMD_WATCHFACE_LIST)

    fun buildSetWatchFaceCommand(watchfaceId: String): ByteArray =
        buildCommand(CMD_TYPE_WATCHFACE, CMD_WATCHFACE_SET, 6, fieldString(2, watchfaceId))

    fun buildDeleteWatchFaceCommand(watchfaceId: String): ByteArray =
        buildCommand(CMD_TYPE_WATCHFACE, CMD_WATCHFACE_DELETE, 6, fieldString(2, watchfaceId))

    fun buildWatchFaceInstallStartCommand(watchfaceId: String, byteSize: Int): ByteArray {
        val start = ByteArrayOutputStream()
        start.write(fieldString(1, watchfaceId))
        start.write(fieldVarint(2, maxOf(0, byteSize).toLong()))
        return buildCommand(CMD_TYPE_WATCHFACE, CMD_WATCHFACE_INSTALL, 6, fieldBytes(6, start.toByteArray()))
    }

    fun buildWatchFaceDataUploadRequest(watchfaceBytes: ByteArray): ByteArray {
        val req = ByteArrayOutputStream()
        req.write(fieldVarint(1, UPLOAD_TYPE_WATCHFACE.toLong()))
        req.write(fieldBytes(2, XiaomiCrypto.md5(watchfaceBytes)))
        req.write(fieldVarint(3, watchfaceBytes.size.toLong()))
        return buildCommand(CMD_TYPE_DATA_UPLOAD, CMD_DATA_UPLOAD_START, 24, fieldBytes(1, req.toByteArray()))
    }

    fun buildMassDataUploadParts(
        watchfaceBytes: ByteArray,
        chunkSize: Int = RedmiWatch3ActiveSpec.EXPECTED_BLE_CHUNK_SIZE,
        resumePosition: Int = 0
    ): List<ByteArray> {
        val safeResume = resumePosition.coerceIn(0, watchfaceBytes.size)
        val md5 = XiaomiCrypto.md5(watchfaceBytes)
        val bodyOut = ByteArrayOutputStream(2 + 16 + 4 + (watchfaceBytes.size - safeResume) + 4)
        bodyOut.write(0x00)
        bodyOut.write(UPLOAD_TYPE_WATCHFACE.toInt())
        bodyOut.write(md5)
        val sz = watchfaceBytes.size
        bodyOut.write(sz and 0xFF)
        bodyOut.write((sz ushr 8) and 0xFF)
        bodyOut.write((sz ushr 16) and 0xFF)
        bodyOut.write((sz ushr 24) and 0xFF)
        bodyOut.write(watchfaceBytes, safeResume, watchfaceBytes.size - safeResume)

        val preCrc = bodyOut.toByteArray()
        val crc = XiaomiCrypto.crc32(preCrc)
        bodyOut.write((crc and 0xFFL).toInt())
        bodyOut.write(((crc ushr 8) and 0xFFL).toInt())
        bodyOut.write(((crc ushr 16) and 0xFFL).toInt())
        bodyOut.write(((crc ushr 24) and 0xFFL).toInt())

        val body = bodyOut.toByteArray()
        val safeChunkSize = maxOf(64, chunkSize)
        val partPayloadSize = safeChunkSize - 4
        val totalParts = maxOf(1, ceil(body.size.toDouble() / partPayloadSize.toDouble()).toInt())

        return List(totalParts) { idx ->
            val start = idx * partPayloadSize
            val end = minOf((idx + 1) * partPayloadSize, body.size)
            val part = ByteArray(4 + (end - start))
            part[0] = (totalParts and 0xFF).toByte()
            part[1] = ((totalParts ushr 8) and 0xFF).toByte()
            val oneBased = idx + 1
            part[2] = (oneBased and 0xFF).toByte()
            part[3] = ((oneBased ushr 8) and 0xFF).toByte()
            System.arraycopy(body, start, part, 4, end - start)
            part
        }
    }

    sealed class IncomingEvent {
        data class AuthWatchNonce(val nonce: ByteArray, val hmac: ByteArray) : IncomingEvent()
        data class AuthConfirmed(val ok: Boolean) : IncomingEvent()
        data class SystemBattery(val level: Int, val state: Int) : IncomingEvent()
        data class SystemDeviceInfo(val serial: String, val firmware: String, val model: String) : IncomingEvent()
        data class WatchFaceList(val faces: List<InstalledWatchFaceSummary>) : IncomingEvent()
        data class WatchFaceInstallAckEvent(val ack: WatchFaceInstallAck) : IncomingEvent()
        data class WatchFaceSetAck(val ack: Int) : IncomingEvent()
        data class WatchFaceDeleteAck(val ack: Int) : IncomingEvent()
        data class DataUploadAck(val errno: Int, val resumePosition: Int, val chunkSize: Int) : IncomingEvent()
        data class NotificationScreenWake(val enabled: Boolean) : IncomingEvent()
        data class Unknown(val type: Int, val subtype: Int, val status: Int?) : IncomingEvent()
    }

    fun parseIncomingCommand(raw: ByteArray): IncomingEvent {
        val top = decodeMessage(raw)
        val cmdType = top[1]?.firstOrNull()?.longValue?.toInt() ?: 0
        val subtype = top[2]?.firstOrNull()?.longValue?.toInt() ?: 0
        val status = top[100]?.firstOrNull()?.longValue?.toInt()

        if (cmdType == CMD_TYPE_AUTH) {
            val acctBytes = top[3]?.firstOrNull()?.bytesValue
            if (acctBytes != null) {
                val acct = decodeMessage(acctBytes)
                if (subtype == CMD_AUTH_NONCE) {
                    val dvBytes = acct[31]?.firstOrNull()?.bytesValue
                    if (dvBytes != null) {
                        val dv = decodeMessage(dvBytes)
                        return IncomingEvent.AuthWatchNonce(
                            nonce = dv[1]?.firstOrNull()?.bytesValue ?: ByteArray(0),
                            hmac = dv[2]?.firstOrNull()?.bytesValue ?: ByteArray(0)
                        )
                    }
                }
                if (subtype == CMD_AUTH_CONFIRM) {
                    val dcBytes = acct[33]?.firstOrNull()?.bytesValue
                    if (dcBytes != null) {
                        val dc = decodeMessage(dcBytes)
                        return IncomingEvent.AuthConfirmed((dc[1]?.firstOrNull()?.longValue ?: 1L) != 0L)
                    }
                    return IncomingEvent.AuthConfirmed(true)
                }
            } else if (subtype == CMD_AUTH_CONFIRM) {
                return IncomingEvent.AuthConfirmed((status ?: 0) == 0)
            }
        }

        if (cmdType == CMD_TYPE_SYSTEM) {
            val sysBytes = top[4]?.firstOrNull()?.bytesValue
            if (sysBytes != null) {
                val sys = decodeMessage(sysBytes)
                val pwrBytes = sys[2]?.firstOrNull()?.bytesValue
                if (pwrBytes != null) {
                    val pwr = decodeMessage(pwrBytes)
                    val batBytes = pwr[1]?.firstOrNull()?.bytesValue
                    if (batBytes != null) {
                        val bat = decodeMessage(batBytes)
                        return IncomingEvent.SystemBattery(
                            level = bat[1]?.firstOrNull()?.longValue?.toInt() ?: 0,
                            state = bat[2]?.firstOrNull()?.longValue?.toInt() ?: 0
                        )
                    }
                }
                val diBytes = sys[3]?.firstOrNull()?.bytesValue
                if (diBytes != null) {
                    val di = decodeMessage(diBytes)
                    return IncomingEvent.SystemDeviceInfo(
                        serial = di[1]?.firstOrNull()?.stringValue ?: "",
                        firmware = di[2]?.firstOrNull()?.stringValue ?: "",
                        model = di[4]?.firstOrNull()?.stringValue ?: ""
                    )
                }
            }
        }

        if (cmdType == CMD_TYPE_WATCHFACE) {
            if (subtype == CMD_WATCHFACE_INSTALL) {
                val wf = top[6]?.firstOrNull()?.bytesValue?.let { decodeMessage(it) } ?: emptyMap()
                // Support BOTH flat field 5 AND nested field 9 {1:id, 2:status, 4:chunkSize} (RW3A FW 2.7.92)
                val field5Status = wf[5]?.firstOrNull()?.longValue?.toInt()
                var field9Id: String? = null
                var field9Status: Int? = null
                var field9ChunkSize: Int? = null
                val ackBytes = wf[9]?.firstOrNull()?.bytesValue
                if (ackBytes != null) {
                    val ack = decodeMessage(ackBytes)
                    field9Id = ack[1]?.firstOrNull()?.stringValue
                    field9Status = ack[2]?.firstOrNull()?.longValue?.toInt()
                    field9ChunkSize = ack[4]?.firstOrNull()?.longValue?.toInt()
                }
                val resolvedStatus = field5Status ?: field9Status
                val rawHex = raw.joinToString("") { "%02x".format(it) }
                return IncomingEvent.WatchFaceInstallAckEvent(
                    WatchFaceInstallAck(
                        status = resolvedStatus,
                        field5Status = field5Status,
                        field9WatchfaceId = field9Id,
                        field9Status = field9Status,
                        field9ChunkSize = field9ChunkSize,
                        topStatus = status,
                        rawHex = rawHex
                    )
                )
            }

            val wfBytes = top[6]?.firstOrNull()?.bytesValue
            if (wfBytes != null) {
                val wf = decodeMessage(wfBytes)
                when (subtype) {
                    CMD_WATCHFACE_LIST -> {
                        val faces = mutableListOf<InstalledWatchFaceSummary>()
                        val listBytes = wf[1]?.firstOrNull()?.bytesValue
                        if (listBytes != null) {
                            val listMsg = decodeMessage(listBytes)
                            for (entry in listMsg[1].orEmpty()) {
                                val eb = entry.bytesValue ?: continue
                                val info = decodeMessage(eb)
                                faces.add(
                                    InstalledWatchFaceSummary(
                                        id = info[1]?.firstOrNull()?.stringValue ?: "unknown",
                                        name = info[2]?.firstOrNull()?.stringValue ?: "Watch Face",
                                        isActive = (info[3]?.firstOrNull()?.longValue ?: 0L) != 0L,
                                        canDelete = (info[4]?.firstOrNull()?.longValue ?: 0L) != 0L
                                    )
                                )
                            }
                        }
                        return IncomingEvent.WatchFaceList(faces)
                    }
                    CMD_WATCHFACE_SET -> return IncomingEvent.WatchFaceSetAck(wf[4]?.firstOrNull()?.longValue?.toInt() ?: 0)
                    CMD_WATCHFACE_DELETE -> return IncomingEvent.WatchFaceDeleteAck(wf[4]?.firstOrNull()?.longValue?.toInt() ?: 0)
                }
            }
        }

        if (cmdType == CMD_TYPE_DATA_UPLOAD && subtype == CMD_DATA_UPLOAD_START) {
            val duBytes = top[24]?.firstOrNull()?.bytesValue
            if (duBytes != null) {
                val du = decodeMessage(duBytes)
                val ackBytes = du[2]?.firstOrNull()?.bytesValue
                if (ackBytes != null) {
                    val ack = decodeMessage(ackBytes)
                    return IncomingEvent.DataUploadAck(
                        errno = ack[2]?.firstOrNull()?.longValue?.toInt() ?: 0,
                        resumePosition = ack[4]?.firstOrNull()?.longValue?.toInt() ?: 0,
                        chunkSize = ack[5]?.firstOrNull()?.longValue?.toInt() ?: 2048
                    )
                }
            }
        }

        if (cmdType == CMD_TYPE_NOTIFICATION && subtype == CMD_NOTIFICATION_SCREEN_WAKE_GET) {
            val notifBytes = top[9]?.firstOrNull()?.bytesValue
            if (notifBytes != null) {
                val notif = decodeMessage(notifBytes)
                val enabled = notif[7]?.firstOrNull()?.longValue
                if (enabled != null) {
                    return IncomingEvent.NotificationScreenWake(enabled != 0L)
                }
            }
        }

        return IncomingEvent.Unknown(cmdType, subtype, status)
    }
}
