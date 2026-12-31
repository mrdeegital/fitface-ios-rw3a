package dev.fitface.android.model

import java.util.UUID

object RedmiWatch3ActiveSpec {
    const val MARKETING_NAME = "Redmi Watch 3 Active"
    const val MODEL_NUMBER = "M2235W1"
    const val CHIPSET = "Actions ATS3085L"
    const val MIBEACON_PRODUCT_ID = 0x31EE
    const val SCREEN_WIDTH = 240
    const val SCREEN_HEIGHT = 280
    const val THUMBNAIL_WIDTH = 156
    const val THUMBNAIL_HEIGHT = 182
    const val MAX_SAFE_WATCHFACE_BYTES = 2 * 1024 * 1024
    const val MIN_VALID_WATCHFACE_BYTES = 128
    const val EXPECTED_BLE_CHUNK_SIZE = 4096
    const val MAX_CUSTOM_WATCHFACE_SLOTS = 2
}

enum class WatchSupportStatus(val label: String) {
    PHYSICALLY_VERIFIED("Teruji fisik"),
    PROTOCOL_VERIFIED("Teruji protokol"),
    EXPERIMENTAL("Eksperimental"),
    UNSUPPORTED("Belum didukung");

    val allowsDirectWatchFaceInstall: Boolean
        get() = this == PHYSICALLY_VERIFIED
}

enum class WatchProtocolFamily(val label: String) {
    XIAOMI_BLE_V1("Xiaomi BLE V1 (0xFE95)"),
    XIAOMI_BLE_V1_EXPERIMENTAL("Xiaomi BLE V1 (Eksperimental)"),
    HYPEROS_PROTOBUF_STUB("Xiaomi HyperOS BLE (Stub Eksperimental)")
}

enum class WatchFaceContainerKind(val label: String) {
    XIAOMI_V3_240X280("Xiaomi V3 (240×280, thumb 156×182)"),
    XIAOMI_V3_390X450("Xiaomi V3/V2 (390×450, thumb 234×270 — belum teruji fisik)"),
    HYPEROS_BIN_UNVERIFIED("Xiaomi HyperOS .bin (belum teruji fisik)")
}

data class WatchDeviceProfile(
    val id: String,
    val marketingName: String,
    val modelCodes: List<String>,
    val screenWidth: Int,
    val screenHeight: Int,
    val thumbnailWidth: Int?,
    val thumbnailHeight: Int?,
    val miBeaconProductId: Int?,
    val protocolFamily: WatchProtocolFamily,
    val watchFaceContainer: WatchFaceContainerKind,
    val maxCustomSlots: Int?,
    val expectedChunkSize: Int,
    val supportStatus: WatchSupportStatus,
    val notes: String
) {
    val primaryModelCode: String get() = modelCodes.firstOrNull() ?: "Unknown"
    val screenSummary: String get() = "${screenWidth}×${screenHeight}"
}

object WatchProfileCatalog {
    val redmiWatch3Active = WatchDeviceProfile(
        id = "rw3_active",
        marketingName = "Redmi Watch 3 Active",
        modelCodes = listOf("M2235W1"),
        screenWidth = 240,
        screenHeight = 280,
        thumbnailWidth = 156,
        thumbnailHeight = 182,
        miBeaconProductId = 0x31EE,
        protocolFamily = WatchProtocolFamily.XIAOMI_BLE_V1,
        watchFaceContainer = WatchFaceContainerKind.XIAOMI_V3_240X280,
        maxCustomSlots = 2,
        expectedChunkSize = 4096,
        supportStatus = WatchSupportStatus.PHYSICALLY_VERIFIED,
        notes = "Teruji fisik di FW 2.7.92 (Actions ATS3085L). CMD 4:4 (field 5 & field 9) -> 22:0 -> 0x0055 -> 4:1 -> 4:0."
    )

    val redmiWatch3Lite = WatchDeviceProfile(
        id = "rw3_lite",
        marketingName = "Redmi Watch 3 Lite",
        modelCodes = listOf("M2235W1-CN", "M2247W1"),
        screenWidth = 240,
        screenHeight = 280,
        thumbnailWidth = 156,
        thumbnailHeight = 182,
        miBeaconProductId = 0x31EE,
        protocolFamily = WatchProtocolFamily.XIAOMI_BLE_V1,
        watchFaceContainer = WatchFaceContainerKind.XIAOMI_V3_240X280,
        maxCustomSlots = 2,
        expectedChunkSize = 4096,
        supportStatus = WatchSupportStatus.PROTOCOL_VERIFIED,
        notes = "Varian regional RW3 Active; protokol BLE V1 & kontainer V3 sama secara arsitektur, tetapi unit fisik Lite belum diuji langsung."
    )

    val redmiWatch3 = WatchDeviceProfile(
        id = "rw3",
        marketingName = "Redmi Watch 3",
        modelCodes = listOf("M2216W1"),
        screenWidth = 390,
        screenHeight = 450,
        thumbnailWidth = 234,
        thumbnailHeight = 270,
        miBeaconProductId = null,
        protocolFamily = WatchProtocolFamily.XIAOMI_BLE_V1_EXPERIMENTAL,
        watchFaceContainer = WatchFaceContainerKind.XIAOMI_V3_390X450,
        maxCustomSlots = null,
        expectedChunkSize = 4096,
        supportStatus = WatchSupportStatus.EXPERIMENTAL,
        notes = "AMOLED 390×450 (bukan 240×280). File RW3A diblokir Safety Gate; install watchface belum teruji di perangkat fisik."
    )

    val redmiWatch4 = WatchDeviceProfile(
        id = "rw4",
        marketingName = "Redmi Watch 4",
        modelCodes = listOf("M2315W1"),
        screenWidth = 390,
        screenHeight = 450,
        thumbnailWidth = null,
        thumbnailHeight = null,
        miBeaconProductId = null,
        protocolFamily = WatchProtocolFamily.HYPEROS_PROTOBUF_STUB,
        watchFaceContainer = WatchFaceContainerKind.HYPEROS_BIN_UNVERIFIED,
        maxCustomSlots = null,
        expectedChunkSize = 4096,
        supportStatus = WatchSupportStatus.EXPERIMENTAL,
        notes = "HyperOS / Vela RTOS. Adapter stub eksperimental: upload watchface belum teruji dan sengaja diblokir."
    )

    val redmiWatch5 = WatchDeviceProfile(
        id = "rw5",
        marketingName = "Redmi Watch 5",
        modelCodes = listOf("M2427W1"),
        screenWidth = 432,
        screenHeight = 514,
        thumbnailWidth = null,
        thumbnailHeight = null,
        miBeaconProductId = null,
        protocolFamily = WatchProtocolFamily.HYPEROS_PROTOBUF_STUB,
        watchFaceContainer = WatchFaceContainerKind.HYPEROS_BIN_UNVERIFIED,
        maxCustomSlots = null,
        expectedChunkSize = 4096,
        supportStatus = WatchSupportStatus.UNSUPPORTED,
        notes = "HyperOS (432×514 AMOLED). Stub eksperimental saja — protokol install watchface & slot belum terverifikasi."
    )

    val redmiWatch5Active = WatchDeviceProfile(
        id = "rw5_active",
        marketingName = "Redmi Watch 5 Active",
        modelCodes = listOf("M2351W1"),
        screenWidth = 320,
        screenHeight = 385,
        thumbnailWidth = null,
        thumbnailHeight = null,
        miBeaconProductId = null,
        protocolFamily = WatchProtocolFamily.HYPEROS_PROTOBUF_STUB,
        watchFaceContainer = WatchFaceContainerKind.HYPEROS_BIN_UNVERIFIED,
        maxCustomSlots = null,
        expectedChunkSize = 4096,
        supportStatus = WatchSupportStatus.EXPERIMENTAL,
        notes = "HyperOS (320×385 LCD). Stub eksperimental — protokol upload watchface belum terverifikasi di fisik."
    )

    val redmiWatch5Lite = WatchDeviceProfile(
        id = "rw5_lite",
        marketingName = "Redmi Watch 5 Lite",
        modelCodes = listOf("M2352W1"),
        screenWidth = 410,
        screenHeight = 502,
        thumbnailWidth = null,
        thumbnailHeight = null,
        miBeaconProductId = null,
        protocolFamily = WatchProtocolFamily.HYPEROS_PROTOBUF_STUB,
        watchFaceContainer = WatchFaceContainerKind.HYPEROS_BIN_UNVERIFIED,
        maxCustomSlots = null,
        expectedChunkSize = 4096,
        supportStatus = WatchSupportStatus.EXPERIMENTAL,
        notes = "HyperOS (410×502 AMOLED). Stub eksperimental — protokol upload watchface belum terverifikasi di fisik."
    )

    val all: List<WatchDeviceProfile> = listOf(
        redmiWatch3Active,
        redmiWatch3Lite,
        redmiWatch3,
        redmiWatch4,
        redmiWatch5,
        redmiWatch5Active,
        redmiWatch5Lite
    )

    fun byId(id: String): WatchDeviceProfile = all.firstOrNull { it.id == id } ?: redmiWatch3Active

    fun match(modelCode: String?, productId: Int?, advertisedName: String?): WatchDeviceProfile? {
        val code = modelCode?.trim()?.uppercase()
        if (!code.isNullOrEmpty()) {
            when (code) {
                "M2235W1" -> return redmiWatch3Active
                "M2247W1" -> return redmiWatch3Lite
                "M2216W1" -> return redmiWatch3
                "M2315W1" -> return redmiWatch4
                "M2427W1" -> return redmiWatch5
                "M2351W1" -> return redmiWatch5Active
                "M2352W1" -> return redmiWatch5Lite
            }
        }
        if (productId == RedmiWatch3ActiveSpec.MIBEACON_PRODUCT_ID) {
            return redmiWatch3Active
        }
        val name = advertisedName?.lowercase() ?: return null
        return when {
            name.contains("watch 3 active") || name.contains("m2235w1") -> redmiWatch3Active
            name.contains("watch 3 lite") || name.contains("m2247w1") -> redmiWatch3Lite
            name.contains("watch 5 active") || name.contains("m2351w1") -> redmiWatch5Active
            name.contains("watch 5 lite") || name.contains("m2352w1") -> redmiWatch5Lite
            name.contains("watch 5") || name.contains("m2427w1") -> redmiWatch5
            name.contains("watch 4") || name.contains("m2315w1") -> redmiWatch4
            name.contains("watch 3") || name.contains("m2216w1") -> redmiWatch3
            else -> null
        }
    }
}

enum class WatchFaceFormat(val displayName: String, val shortBadge: String) {
    XIAOMI_V3_RW3A("Xiaomi Watch Face V3 (RW3A 240×280)", "RW3A V3"),
    XIAOMI_V2_LEGACY("Xiaomi Watch Face V2 (5A A5 — Tidak Kompatibel RW3A)", "V2 BLOCKED"),
    SAMSUNG_FIT3_UNSUPPORTED("Samsung Galaxy Fit3 Container (Tidak Kompatibel)", "FIT3 BLOCKED"),
    FIRMWARE_OTA_BLOCKED("Firmware OTA (Diblokir Safety Gate)", "OTA BLOCKED"),
    ARCHIVE_BLOCKED("Arsip ZIP/RPK/APK (Diblokir Safety Gate)", "ZIP BLOCKED"),
    UNSUPPORTED("Format Tidak Dikenal", "INVALID");

    val isDirectBleCompatible: Boolean
        get() = this == XIAOMI_V3_RW3A
}

enum class WatchFaceOrigin(val label: String) {
    BUNDLED_TVA("Bawaan TVA Loki"),
    BUNDLED_SAMPLE("Bawaan Sample"),
    IMPORTED_FILE("Impor Penyimpanan")
}

data class WatchFaceValidationCheck(
    val id: String,
    val title: String,
    val passed: Boolean,
    val detail: String,
    val severity: Severity
) {
    enum class Severity { PASS, WARNING, BLOCKER }
}

data class WatchFaceValidationReport(
    val isValid: Boolean,
    val isSafeToInstallViaBle: Boolean,
    val format: WatchFaceFormat,
    val detectedName: String?,
    val watchfaceId: String?,
    val fileSizeBytes: Int,
    val sha256Hex: String,
    val md5Hex: String,
    val screenWidth: Int?,
    val screenHeight: Int?,
    val previewWidth: Int?,
    val previewHeight: Int?,
    val hasDecodedEmbeddedPreview: Boolean,
    val checks: List<WatchFaceValidationCheck>,
    val summary: String
) {
    val blockingIssues: List<WatchFaceValidationCheck>
        get() = checks.filter { it.severity == WatchFaceValidationCheck.Severity.BLOCKER && !it.passed }
}

data class WatchFaceRecord(
    val id: String = UUID.randomUUID().toString(),
    val title: String,
    val subtitle: String,
    val fileName: String,
    val format: WatchFaceFormat,
    val origin: WatchFaceOrigin,
    val watchfaceId: String,
    val fileSizeBytes: Int,
    val sha256Hex: String,
    val md5Hex: String,
    val isFavorite: Boolean = false,
    val dateAddedMs: Long = System.currentTimeMillis(),
    val lastInstalledAtMs: Long? = null,
    val validationSummary: String = ""
) {
    val formattedSize: String
        get() = if (fileSizeBytes >= 1024) {
            String.format("%.1f KB", fileSizeBytes / 1024.0)
        } else {
            "$fileSizeBytes B"
        }
}

data class InstallHistoryRecord(
    val id: String = UUID.randomUUID().toString(),
    val watchFaceRecordId: String,
    val watchFaceTitle: String,
    val watchfaceSlotId: String,
    val targetDeviceName: String,
    val timestampMs: Long = System.currentTimeMillis(),
    val succeeded: Boolean,
    val verifiedOnWatch: Boolean,
    val bytesTransferred: Int,
    val durationSeconds: Double,
    val detailMessage: String
)

enum class BleConnectionState(val label: String) {
    BLUETOOTH_UNAVAILABLE("Bluetooth Tidak Aktif"),
    IDLE("Terputus"),
    SCANNING("Memindai BLE..."),
    CONNECTING("Menghubungkan..."),
    DISCOVERING_SERVICES("Menemukan Layanan GATT..."),
    CONNECTED_UNAUTHENTICATED("Terhubung (Belum Autentikasi)"),
    AUTHENTICATING("Autentikasi Xiaomi V1..."),
    AUTHENTICATED_READY("Siap Install (Xiaomi V1)"),
    TRANSFERRING("Mengirim Watch Face..."),
    ERROR("Error Koneksi");

    val isConnected: Boolean
        get() = this == DISCOVERING_SERVICES ||
            this == CONNECTED_UNAUTHENTICATED ||
            this == AUTHENTICATING ||
            this == AUTHENTICATED_READY ||
            this == TRANSFERRING
}

data class MiBeaconMetadata(
    val frameControl: Int,
    val productId: Int,
    val frameCounter: Int,
    val advertisedMac: String?,
    val isRedmiWatch3Active: Boolean,
    val rawHex: String
)

data class DiscoveredWatchDevice(
    val address: String,
    val name: String,
    val rssi: Int,
    val miBeacon: MiBeaconMetadata? = null,
    val matchedProfile: WatchDeviceProfile? = null,
    val lastSeenMs: Long = System.currentTimeMillis()
)

data class InstalledWatchFaceSummary(
    val id: String,
    val name: String,
    val isActive: Boolean,
    val canDelete: Boolean
)

/**
 * Structured CMD 4:4 (WatchfaceInstallStart) response capturing BOTH flat field 5
 * and nested field 9 ({1: id, 2: status, 4: chunkSize}) plus raw hex for diagnostics.
 */
data class WatchFaceInstallAck(
    val status: Int?,
    val field5Status: Int? = null,
    val field9WatchfaceId: String? = null,
    val field9Status: Int? = null,
    val field9ChunkSize: Int? = null,
    val topStatus: Int? = null,
    val rawHex: String
) {
    val diagnosticSummary: String
        get() {
            val resolved = status?.toString() ?: "ABSENT"
            val f5 = field5Status?.toString() ?: "ABSENT"
            val f9 = if (field9WatchfaceId != null || field9Status != null || field9ChunkSize != null) {
                "{id=${field9WatchfaceId ?: "-"}, status=${field9Status?.toString() ?: "ABSENT"}, chunkSize=${field9ChunkSize?.toString() ?: "-"}}"
            } else {
                "ABSENT"
            }
            val top = topStatus?.toString() ?: "-"
            return "CMD 4:4 RX raw=$rawHex status=$resolved field5=$f5 field9=$f9 topStatus=$top"
        }
}

sealed class WatchFaceSlotStatus {
    data class Available(val customCount: Int, val maxCustomSlots: Int, val totalCount: Int) : WatchFaceSlotStatus()
    data class AlreadyInstalled(val existing: InstalledWatchFaceSummary) : WatchFaceSlotStatus()
    data class CustomSlotsFull(
        val customFaces: List<InstalledWatchFaceSummary>,
        val maxCustomSlots: Int,
        val totalCount: Int
    ) : WatchFaceSlotStatus()
    data class FactoryOnlyConstrained(val factoryCount: Int) : WatchFaceSlotStatus()
}

object WatchFaceSlotAnalyzer {
    fun evaluate(
        installedFaces: List<InstalledWatchFaceSummary>,
        targetWatchfaceId: String,
        maxCustomSlots: Int = RedmiWatch3ActiveSpec.MAX_CUSTOM_WATCHFACE_SLOTS
    ): WatchFaceSlotStatus {
        val customFaces = installedFaces.filter { it.canDelete }
        val factoryFaces = installedFaces.filter { !it.canDelete }

        installedFaces.firstOrNull { it.id == targetWatchfaceId }?.let {
            return WatchFaceSlotStatus.AlreadyInstalled(it)
        }

        val safeLimit = maxOf(1, maxCustomSlots)
        if (customFaces.size >= safeLimit) {
            return if (customFaces.isNotEmpty()) {
                WatchFaceSlotStatus.CustomSlotsFull(customFaces, safeLimit, installedFaces.size)
            } else {
                WatchFaceSlotStatus.FactoryOnlyConstrained(factoryFaces.size)
            }
        }
        return WatchFaceSlotStatus.Available(customFaces.size, safeLimit, installedFaces.size)
    }
}

data class ConnectedWatchTelemetry(
    val deviceAddress: String? = null,
    val deviceName: String = "Belum Terhubung",
    val advertisedMac: String? = null,
    val miBeaconProductId: Int? = null,
    val activeProfileId: String = WatchProfileCatalog.redmiWatch3Active.id,
    val modelNumber: String? = null,
    val firmwareRevision: String? = null,
    val serialNumber: String? = null,
    val batteryPercent: Int? = null,
    val isCharging: Boolean? = null,
    val hasXiaomiV1Service: Boolean = false,
    val hasCommandReadChar: Boolean = false,
    val hasCommandWriteChar: Boolean = false,
    val hasDataUploadChar: Boolean = false,
    val negotiatedWriteMtu: Int = 20,
    val installedWatchFaces: List<InstalledWatchFaceSummary> = emptyList(),
    val lastRawInstallAckDiagnostic: String? = null
) {
    val customWatchFaces: List<InstalledWatchFaceSummary> get() = installedWatchFaces.filter { it.canDelete }
    val factoryWatchFaces: List<InstalledWatchFaceSummary> get() = installedWatchFaces.filter { !it.canDelete }
}

enum class WatchFaceTransferStep(val label: String) {
    VALIDATE("Validasi Binary & Safety Gate"),
    REQUEST_SLOT("Permintaan Slot Watch Face (CMD 4:4)"),
    NEGOTIATE_MASS_DATA("Negosiasi Mass Data (CMD 22:0)"),
    STREAM_CHUNKS("Transfer BLE Terenkripsi (0x0055)"),
    ACTIVATE_FACE("Aktivasi Watch Face (CMD 4:1)"),
    VERIFY_ON_WATCH("Verifikasi Daftar Jam (CMD 4:0)")
}

sealed class WatchFaceTransferState {
    data object Idle : WatchFaceTransferState()

    data class SlotFullConfirmationRequired(
        val targetRecord: WatchFaceRecord,
        val customFaces: List<InstalledWatchFaceSummary>,
        val allFacesOnWatch: List<InstalledWatchFaceSummary>,
        val maxCustomSlots: Int,
        val reason: String,
        val rawAckDiagnostic: String? = null
    ) : WatchFaceTransferState()

    data class InProgress(
        val step: WatchFaceTransferStep,
        val progress: Float,
        val partsSent: Int,
        val totalParts: Int,
        val bytesSent: Int,
        val totalBytes: Int,
        val bytesPerSecond: Double,
        val retryCount: Int,
        val detail: String
    ) : WatchFaceTransferState()

    data class Completed(
        val faceTitle: String,
        val watchfaceId: String,
        val verifiedInWatchList: Boolean,
        val durationSeconds: Double
    ) : WatchFaceTransferState()

    data class Failed(
        val step: WatchFaceTransferStep,
        val reason: String,
        val retryable: Boolean,
        val rawAckDiagnostic: String? = null
    ) : WatchFaceTransferState()

    data object Cancelled : WatchFaceTransferState()

    val isActive: Boolean get() = this is InProgress
}

data class DiagnosticLogEntry(
    val id: String = UUID.randomUUID().toString(),
    val timestampMs: Long = System.currentTimeMillis(),
    val level: Level,
    val category: Category,
    val message: String
) {
    enum class Level(val tag: String) { INFO("INFO"), SUCCESS("OK"), WARNING("WARN"), ERROR("ERR"), PROTO("PROTO") }
    enum class Category(val tag: String) { BLE("BLE"), SCAN("SCAN"), AUTH("AUTH"), PROTO("PROTO"), PARSER("PARSER"), TRANSFER("TRANSFER"), NAV("NAV"), STORAGE("STORAGE"), SAFETY("SAFETY"), SYS("SYS") }
}
