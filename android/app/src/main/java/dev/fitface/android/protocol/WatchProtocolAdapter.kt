package dev.fitface.android.protocol

import dev.fitface.android.model.WatchDeviceProfile
import dev.fitface.android.model.WatchProfileCatalog
import dev.fitface.android.model.WatchProtocolFamily

class WatchProtocolAdapterException(message: String) : Exception(message)

interface WatchProtocolAdapter {
    val profile: WatchDeviceProfile
    val isExperimentalStub: Boolean
    val supportsDirectWatchFaceInstall: Boolean
    val supportsScreenWakeToggle: Boolean
    val supportsBleNavNotification: Boolean

    fun buildInstallStartCommand(watchfaceId: String, byteSize: Int): ByteArray
    fun buildDataUploadRequest(watchfaceBytes: ByteArray): ByteArray
    fun buildMassDataParts(watchfaceBytes: ByteArray, chunkSize: Int, resumePosition: Int = 0): List<ByteArray>
    fun buildSetWatchFaceCommand(watchfaceId: String): ByteArray
    fun buildDeleteWatchFaceCommand(watchfaceId: String): ByteArray
    fun buildListWatchFacesCommand(): ByteArray
    fun buildScreenWakeCommands(enabled: Boolean): List<ByteArray>
    fun buildSendNavNotificationCommand(id: Int, title: String, body: String, appName: String): ByteArray
    fun buildDismissNavNotificationCommand(id: Int): ByteArray
}

/**
 * Verified Xiaomi BLE V1 adapter (proven on Redmi Watch 3 Active M2235W1 FW 2.7.92;
 * protocol-shared with Redmi Watch 3 Lite).
 */
class XiaomiBleV1WatchAdapter(override val profile: WatchDeviceProfile) : WatchProtocolAdapter {
    override val isExperimentalStub: Boolean = false
    override val supportsDirectWatchFaceInstall: Boolean =
        profile.id == WatchProfileCatalog.redmiWatch3Active.id || profile.id == WatchProfileCatalog.redmiWatch3Lite.id
    override val supportsScreenWakeToggle: Boolean = true
    override val supportsBleNavNotification: Boolean = true

    override fun buildInstallStartCommand(watchfaceId: String, byteSize: Int): ByteArray =
        XiaomiProtobuf.buildWatchFaceInstallStartCommand(watchfaceId, byteSize)

    override fun buildDataUploadRequest(watchfaceBytes: ByteArray): ByteArray =
        XiaomiProtobuf.buildWatchFaceDataUploadRequest(watchfaceBytes)

    override fun buildMassDataParts(watchfaceBytes: ByteArray, chunkSize: Int, resumePosition: Int): List<ByteArray> =
        XiaomiProtobuf.buildMassDataUploadParts(watchfaceBytes, chunkSize, resumePosition)

    override fun buildSetWatchFaceCommand(watchfaceId: String): ByteArray =
        XiaomiProtobuf.buildSetWatchFaceCommand(watchfaceId)

    override fun buildDeleteWatchFaceCommand(watchfaceId: String): ByteArray =
        XiaomiProtobuf.buildDeleteWatchFaceCommand(watchfaceId)

    override fun buildListWatchFacesCommand(): ByteArray =
        XiaomiProtobuf.buildRequestWatchFaceListCommand()

    override fun buildScreenWakeCommands(enabled: Boolean): List<ByteArray> = listOf(
        XiaomiProtobuf.buildSetScreenOnNotificationsCommand(enabled),
        XiaomiProtobuf.buildSetMiscNotificationWakeCommand(wakeScreen = enabled, onlyWhenPhoneLocked = false)
    )

    override fun buildSendNavNotificationCommand(id: Int, title: String, body: String, appName: String): ByteArray =
        XiaomiProtobuf.buildSendNotificationCommand(id = id, title = title, body = body, appName = appName)

    override fun buildDismissNavNotificationCommand(id: Int): ByteArray =
        XiaomiProtobuf.buildDismissNotificationCommand(id = id)
}

/**
 * Experimental Xiaomi BLE V1 adapter for Redmi Watch 3 (M2216W1, 390x450 AMOLED).
 * Blocks unverified watchface upload while keeping read/notification protobuf available.
 */
class ExperimentalXiaomiV1WatchAdapter(override val profile: WatchDeviceProfile) : WatchProtocolAdapter {
    override val isExperimentalStub: Boolean = true
    override val supportsDirectWatchFaceInstall: Boolean = false
    override val supportsScreenWakeToggle: Boolean = true
    override val supportsBleNavNotification: Boolean = true

    private fun rejectUpload(op: String): Nothing = throw WatchProtocolAdapterException(
        "${profile.marketingName} (${profile.primaryModelCode}) memakai adapter eksperimental — '$op' diblokir hingga teruji fisik."
    )

    override fun buildInstallStartCommand(watchfaceId: String, byteSize: Int): ByteArray = rejectUpload("CMD 4:4")
    override fun buildDataUploadRequest(watchfaceBytes: ByteArray): ByteArray = rejectUpload("CMD 22:0")
    override fun buildMassDataParts(watchfaceBytes: ByteArray, chunkSize: Int, resumePosition: Int): List<ByteArray> =
        rejectUpload("0x0055 MassUpload")

    override fun buildSetWatchFaceCommand(watchfaceId: String): ByteArray =
        XiaomiProtobuf.buildSetWatchFaceCommand(watchfaceId)

    override fun buildDeleteWatchFaceCommand(watchfaceId: String): ByteArray =
        XiaomiProtobuf.buildDeleteWatchFaceCommand(watchfaceId)

    override fun buildListWatchFacesCommand(): ByteArray =
        XiaomiProtobuf.buildRequestWatchFaceListCommand()

    override fun buildScreenWakeCommands(enabled: Boolean): List<ByteArray> = listOf(
        XiaomiProtobuf.buildSetScreenOnNotificationsCommand(enabled),
        XiaomiProtobuf.buildSetMiscNotificationWakeCommand(wakeScreen = enabled, onlyWhenPhoneLocked = false)
    )

    override fun buildSendNavNotificationCommand(id: Int, title: String, body: String, appName: String): ByteArray =
        XiaomiProtobuf.buildSendNotificationCommand(id = id, title = title, body = body, appName = appName)

    override fun buildDismissNavNotificationCommand(id: Int): ByteArray =
        XiaomiProtobuf.buildDismissNotificationCommand(id = id)
}

/**
 * Honest experimental stub for HyperOS-era Redmi Watch 4 / 5 / 5 Active / 5 Lite.
 * Refuses unverified binary upload and command emission instead of faking support.
 */
class ExperimentalHyperOSStubAdapter(override val profile: WatchDeviceProfile) : WatchProtocolAdapter {
    override val isExperimentalStub: Boolean = true
    override val supportsDirectWatchFaceInstall: Boolean = false
    override val supportsScreenWakeToggle: Boolean = false
    override val supportsBleNavNotification: Boolean = false

    private fun rejectStub(op: String): Nothing = throw WatchProtocolAdapterException(
        "${profile.marketingName} (${profile.primaryModelCode}) masih adapter stub eksperimental — operasi '$op' dinonaktifkan sampai protokol fisiknya terverifikasi."
    )

    override fun buildInstallStartCommand(watchfaceId: String, byteSize: Int): ByteArray = rejectStub("WatchFaceInstallStart")
    override fun buildDataUploadRequest(watchfaceBytes: ByteArray): ByteArray = rejectStub("DataUploadRequest")
    override fun buildMassDataParts(watchfaceBytes: ByteArray, chunkSize: Int, resumePosition: Int): List<ByteArray> =
        rejectStub("MassDataUpload")
    override fun buildSetWatchFaceCommand(watchfaceId: String): ByteArray = rejectStub("WatchFaceSet")
    override fun buildDeleteWatchFaceCommand(watchfaceId: String): ByteArray = rejectStub("WatchFaceDelete")
    override fun buildListWatchFacesCommand(): ByteArray = rejectStub("WatchFaceList")
    override fun buildScreenWakeCommands(enabled: Boolean): List<ByteArray> = rejectStub("AutoScreenWake")
    override fun buildSendNavNotificationCommand(id: Int, title: String, body: String, appName: String): ByteArray =
        rejectStub("NavNotificationSend")
    override fun buildDismissNavNotificationCommand(id: Int): ByteArray = rejectStub("NavNotificationDismiss")
}

object WatchProtocolAdapterRegistry {
    fun adapterFor(profile: WatchDeviceProfile): WatchProtocolAdapter = when (profile.protocolFamily) {
        WatchProtocolFamily.XIAOMI_BLE_V1 -> XiaomiBleV1WatchAdapter(profile)
        WatchProtocolFamily.XIAOMI_BLE_V1_EXPERIMENTAL -> ExperimentalXiaomiV1WatchAdapter(profile)
        WatchProtocolFamily.HYPEROS_PROTOBUF_STUB -> ExperimentalHyperOSStubAdapter(profile)
    }
}
