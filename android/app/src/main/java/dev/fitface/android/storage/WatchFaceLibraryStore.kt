package dev.fitface.android.storage

import android.content.Context
import android.graphics.Bitmap
import dev.fitface.android.diagnostics.DiagnosticLogger
import dev.fitface.android.model.DiagnosticLogEntry
import dev.fitface.android.model.InstallHistoryRecord
import dev.fitface.android.model.WatchFaceFormat
import dev.fitface.android.model.WatchFaceOrigin
import dev.fitface.android.model.WatchFaceRecord
import dev.fitface.android.parser.V3BitmapDecoder
import dev.fitface.android.parser.WatchFaceParser
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

class WatchFaceLibraryStore(
    private val context: Context,
    private val logger: DiagnosticLogger
) {
    private val baseDir = File(context.filesDir, "watchfaces").apply { mkdirs() }
    private val indexFile = File(baseDir, "library_index.json")
    private val historyFile = File(baseDir, "install_history.json")
    private val previewCache = LinkedHashMap<String, Bitmap?>()

    private val _watchFaces = MutableStateFlow<List<WatchFaceRecord>>(emptyList())
    val watchFaces: StateFlow<List<WatchFaceRecord>> = _watchFaces.asStateFlow()

    private val _installHistory = MutableStateFlow<List<InstallHistoryRecord>>(emptyList())
    val installHistory: StateFlow<List<InstallHistoryRecord>> = _installHistory.asStateFlow()

    init {
        loadFromDisk()
        seedBundledWatchFaces(force = false)
    }

    fun loadBinaryData(record: WatchFaceRecord): ByteArray = File(baseDir, record.fileName).readBytes()

    fun previewBitmap(record: WatchFaceRecord): Bitmap? {
        previewCache[record.id]?.let { return it }
        val bmp = runCatching { V3BitmapDecoder.decodePreviewBitmap(loadBinaryData(record)) }.getOrNull()
        previewCache[record.id] = bmp
        return bmp
    }

    fun importWatchFace(
        data: ByteArray,
        originalFileName: String,
        origin: WatchFaceOrigin,
        customTitle: String? = null,
        isFavorite: Boolean? = null
    ): WatchFaceRecord {
        val report = WatchFaceParser.parse(data, originalFileName)
        if (!report.isValid || !report.isSafeToInstallViaBle) {
            throw IllegalArgumentException(report.summary)
        }
        _watchFaces.value.firstOrNull { it.sha256Hex == report.sha256Hex }?.let { existing ->
            logger.info(DiagnosticLogEntry.Category.STORAGE, "Watch face sudah ada di Library (SHA-256 cocok): ${existing.title}")
            return existing
        }

        val ext = originalFileName.substringAfterLast('.', "bin").lowercase()
        val safeExt = if (ext == "face" || ext == "bin") ext else "bin"
        val cleanBase = originalFileName.substringBeforeLast('.')
            .replace(Regex("[^A-Za-z0-9_-]"), "_")
            .take(48)
            .ifEmpty { "watchface" }
        val storedName = "${UUID.randomUUID().toString().take(8)}_${cleanBase}.$safeExt"
        File(baseDir, storedName).writeBytes(data)

        val chosenTitle = customTitle?.trim()?.takeIf { it.isNotEmpty() }
            ?: report.detectedName
            ?: cleanBase

        val record = WatchFaceRecord(
            title = chosenTitle,
            subtitle = report.format.displayName,
            fileName = storedName,
            format = report.format,
            origin = origin,
            watchfaceId = report.watchfaceId ?: WatchFaceParser.deriveNumericWatchFaceId(report.sha256Hex),
            fileSizeBytes = data.size,
            sha256Hex = report.sha256Hex,
            md5Hex = report.md5Hex,
            isFavorite = isFavorite ?: (origin == WatchFaceOrigin.BUNDLED_TVA),
            validationSummary = report.summary
        )

        val updated = (_watchFaces.value + record).sortedWith(compareByDescending<WatchFaceRecord> { it.isFavorite }.thenByDescending { it.dateAddedMs })
        _watchFaces.value = updated
        saveIndexToDisk(updated)
        logger.success(DiagnosticLogEntry.Category.STORAGE, "Watch face disimpan ke Library: ${record.title} (${record.formattedSize})")
        return record
    }

    fun toggleFavorite(record: WatchFaceRecord) {
        val updated = _watchFaces.value.map {
            if (it.id == record.id) it.copy(isFavorite = !it.isFavorite) else it
        }.sortedWith(compareByDescending<WatchFaceRecord> { it.isFavorite }.thenByDescending { it.dateAddedMs })
        _watchFaces.value = updated
        saveIndexToDisk(updated)
    }

    fun delete(record: WatchFaceRecord) {
        File(baseDir, record.fileName).delete()
        previewCache.remove(record.id)
        val updated = _watchFaces.value.filterNot { it.id == record.id }
        _watchFaces.value = updated
        saveIndexToDisk(updated)
        logger.info(DiagnosticLogEntry.Category.STORAGE, "Watch face dihapus dari Library: ${record.title}")
    }

    fun appendHistory(entry: InstallHistoryRecord) {
        val updatedHistory = (listOf(entry) + _installHistory.value).take(60)
        _installHistory.value = updatedHistory
        saveHistoryToDisk(updatedHistory)
        if (entry.succeeded) {
            val updatedFaces = _watchFaces.value.map {
                if (it.id == entry.watchFaceRecordId) it.copy(lastInstalledAtMs = entry.timestampMs) else it
            }
            _watchFaces.value = updatedFaces
            saveIndexToDisk(updatedFaces)
        }
    }

    fun restoreBundledWatchFaces() {
        seedBundledWatchFaces(force = true)
    }

    private fun seedBundledWatchFaces(force: Boolean) {
        val samples = listOf(
            Triple("TVA_Loki_TemPad_RW3A_v5.bin", "TVA Loki TemPad v5 (Animated)", WatchFaceOrigin.BUNDLED_TVA),
            Triple("HelloKitty_RW3A_v1.bin", "Hello Kitty Tea Party v1", WatchFaceOrigin.BUNDLED_SAMPLE),
            Triple("TVA_Loki_TemPad_RW3A_v4.bin", "TVA Loki TemPad v4 (Numeric Sec)", WatchFaceOrigin.BUNDLED_TVA)
        )
        for ((assetName, title, origin) in samples) {
            val bytes = runCatching {
                context.assets.open("bundled_watchfaces/$assetName").use { it.readBytes() }
            }.getOrNull() ?: continue
            val report = WatchFaceParser.parse(bytes, assetName)
            if (!report.isValid) continue
            if (!force && _watchFaces.value.any { it.sha256Hex == report.sha256Hex }) continue
            runCatching {
                importWatchFace(bytes, assetName, origin, customTitle = title, isFavorite = assetName.contains("v5") || assetName.contains("HelloKitty"))
            }
        }
    }

    private fun loadFromDisk() {
        if (indexFile.isFile) {
            runCatching {
                val arr = JSONArray(indexFile.readText())
                val list = mutableListOf<WatchFaceRecord>()
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    val fileName = o.getString("fileName")
                    if (!File(baseDir, fileName).isFile) continue
                    list.add(
                        WatchFaceRecord(
                            id = o.getString("id"),
                            title = o.getString("title"),
                            subtitle = o.optString("subtitle"),
                            fileName = fileName,
                            format = runCatching { WatchFaceFormat.valueOf(o.getString("format")) }.getOrDefault(WatchFaceFormat.UNSUPPORTED),
                            origin = runCatching { WatchFaceOrigin.valueOf(o.getString("origin")) }.getOrDefault(WatchFaceOrigin.IMPORTED_FILE),
                            watchfaceId = o.getString("watchfaceId"),
                            fileSizeBytes = o.getInt("fileSizeBytes"),
                            sha256Hex = o.getString("sha256Hex"),
                            md5Hex = o.getString("md5Hex"),
                            isFavorite = o.optBoolean("isFavorite", false),
                            dateAddedMs = o.optLong("dateAddedMs", System.currentTimeMillis()),
                            lastInstalledAtMs = if (o.has("lastInstalledAtMs") && !o.isNull("lastInstalledAtMs")) o.getLong("lastInstalledAtMs") else null,
                            validationSummary = o.optString("validationSummary")
                        )
                    )
                }
                _watchFaces.value = list
            }
        }
        if (historyFile.isFile) {
            runCatching {
                val arr = JSONArray(historyFile.readText())
                val list = mutableListOf<InstallHistoryRecord>()
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    list.add(
                        InstallHistoryRecord(
                            id = o.getString("id"),
                            watchFaceRecordId = o.getString("watchFaceRecordId"),
                            watchFaceTitle = o.getString("watchFaceTitle"),
                            watchfaceSlotId = o.getString("watchfaceSlotId"),
                            targetDeviceName = o.getString("targetDeviceName"),
                            timestampMs = o.getLong("timestampMs"),
                            succeeded = o.getBoolean("succeeded"),
                            verifiedOnWatch = o.getBoolean("verifiedOnWatch"),
                            bytesTransferred = o.getInt("bytesTransferred"),
                            durationSeconds = o.getDouble("durationSeconds"),
                            detailMessage = o.optString("detailMessage")
                        )
                    )
                }
                _installHistory.value = list
            }
        }
    }

    private fun saveIndexToDisk(list: List<WatchFaceRecord>) {
        val arr = JSONArray()
        list.forEach { r ->
            arr.put(
                JSONObject().apply {
                    put("id", r.id)
                    put("title", r.title)
                    put("subtitle", r.subtitle)
                    put("fileName", r.fileName)
                    put("format", r.format.name)
                    put("origin", r.origin.name)
                    put("watchfaceId", r.watchfaceId)
                    put("fileSizeBytes", r.fileSizeBytes)
                    put("sha256Hex", r.sha256Hex)
                    put("md5Hex", r.md5Hex)
                    put("isFavorite", r.isFavorite)
                    put("dateAddedMs", r.dateAddedMs)
                    if (r.lastInstalledAtMs != null) put("lastInstalledAtMs", r.lastInstalledAtMs)
                    put("validationSummary", r.validationSummary)
                }
            )
        }
        indexFile.writeText(arr.toString())
    }

    private fun saveHistoryToDisk(list: List<InstallHistoryRecord>) {
        val arr = JSONArray()
        list.forEach { h ->
            arr.put(
                JSONObject().apply {
                    put("id", h.id)
                    put("watchFaceRecordId", h.watchFaceRecordId)
                    put("watchFaceTitle", h.watchFaceTitle)
                    put("watchfaceSlotId", h.watchfaceSlotId)
                    put("targetDeviceName", h.targetDeviceName)
                    put("timestampMs", h.timestampMs)
                    put("succeeded", h.succeeded)
                    put("verifiedOnWatch", h.verifiedOnWatch)
                    put("bytesTransferred", h.bytesTransferred)
                    put("durationSeconds", h.durationSeconds)
                    put("detailMessage", h.detailMessage)
                }
            )
        }
        historyFile.writeText(arr.toString())
    }
}
