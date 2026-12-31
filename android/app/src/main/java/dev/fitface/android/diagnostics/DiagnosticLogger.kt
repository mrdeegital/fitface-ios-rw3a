package dev.fitface.android.diagnostics

import dev.fitface.android.model.BleConnectionState
import dev.fitface.android.model.ConnectedWatchTelemetry
import dev.fitface.android.model.DiagnosticLogEntry
import dev.fitface.android.model.WatchProfileCatalog
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Structured ring-buffer diagnostic logger. Never records raw Auth Keys or credentials.
 */
class DiagnosticLogger(private val maxEntries: Int = 500) {
    private val _entries = MutableStateFlow<List<DiagnosticLogEntry>>(emptyList())
    val entries: StateFlow<List<DiagnosticLogEntry>> = _entries.asStateFlow()

    @Synchronized
    fun log(level: DiagnosticLogEntry.Level, category: DiagnosticLogEntry.Category, message: String) {
        val next = (_entries.value + DiagnosticLogEntry(level = level, category = category, message = message))
        _entries.value = if (next.size > maxEntries) next.takeLast(maxEntries) else next
    }

    fun info(category: DiagnosticLogEntry.Category, message: String) = log(DiagnosticLogEntry.Level.INFO, category, message)
    fun success(category: DiagnosticLogEntry.Category, message: String) = log(DiagnosticLogEntry.Level.SUCCESS, category, message)
    fun warning(category: DiagnosticLogEntry.Category, message: String) = log(DiagnosticLogEntry.Level.WARNING, category, message)
    fun error(category: DiagnosticLogEntry.Category, message: String) = log(DiagnosticLogEntry.Level.ERROR, category, message)
    fun proto(category: DiagnosticLogEntry.Category, message: String) = log(DiagnosticLogEntry.Level.PROTO, category, message)

    @Synchronized
    fun clear() {
        _entries.value = emptyList()
        info(DiagnosticLogEntry.Category.SYS, "Log diagnostik dibersihkan.")
    }

    fun formatLine(entry: DiagnosticLogEntry): String {
        val ts = SimpleDateFormat("HH:mm:ss.SSS", Locale.US).format(Date(entry.timestampMs))
        return "[$ts] [${entry.level.tag}] [${entry.category.tag}] ${entry.message}"
    }

    fun buildExportReport(
        connectionState: BleConnectionState,
        telemetry: ConnectedWatchTelemetry,
        hasAuthKeyInKeystore: Boolean,
        navListenerEnabled: Boolean
    ): String {
        val profile = WatchProfileCatalog.byId(telemetry.activeProfileId)
        val sb = StringBuilder()
        sb.appendLine("=== FitFace Multi-Watch Android — Diagnostic Report ===")
        sb.appendLine("Timestamp: ${SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ssZ", Locale.US).format(Date())}")
        sb.appendLine("Profile: ${profile.marketingName} (${profile.primaryModelCode}) [${profile.supportStatus.label}]")
        sb.appendLine("Protocol Family: ${profile.protocolFamily.label}")
        sb.appendLine("Connection State: ${connectionState.label}")
        sb.appendLine("Device: ${telemetry.deviceName} (${telemetry.deviceAddress ?: "N/A"})")
        sb.appendLine("Model / FW / SN: ${telemetry.modelNumber ?: "-"} / ${telemetry.firmwareRevision ?: "-"} / ${telemetry.serialNumber ?: "-"}")
        sb.appendLine("Battery: ${telemetry.batteryPercent?.let { "$it%" } ?: "N/A"}")
        sb.appendLine("Xiaomi V1 (0xFE95): ${telemetry.hasXiaomiV1Service} | 51/52/55=${telemetry.hasCommandReadChar}/${telemetry.hasCommandWriteChar}/${telemetry.hasDataUploadChar}")
        sb.appendLine("Negotiated Write MTU: ${telemetry.negotiatedWriteMtu} B")
        sb.appendLine("Keystore Auth Key Present: $hasAuthKeyInKeystore")
        sb.appendLine("Nav NotificationListener Enabled: $navListenerEnabled")
        sb.appendLine("Installed Watch Faces: ${telemetry.installedWatchFaces.size} (custom=${telemetry.customWatchFaces.size}, factory=${telemetry.factoryWatchFaces.size})")
        if (telemetry.installedWatchFaces.isNotEmpty()) {
            sb.appendLine("--- Watch Faces on Device (CMD 4:0) ---")
            telemetry.installedWatchFaces.forEach { f ->
                sb.appendLine("  - id=${f.id} | name=${f.name} | active=${f.isActive} | canDelete=${f.canDelete}")
            }
        }
        telemetry.lastRawInstallAckDiagnostic?.let {
            sb.appendLine("Last Raw CMD 4:4 Diagnostic: $it")
        }
        sb.appendLine("--- Event Log (${_entries.value.size} entries) ---")
        _entries.value.forEach { sb.appendLine(formatLine(it)) }
        return sb.toString()
    }
}
