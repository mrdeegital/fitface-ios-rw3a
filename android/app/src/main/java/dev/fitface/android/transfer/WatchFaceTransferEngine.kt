package dev.fitface.android.transfer

import dev.fitface.android.diagnostics.DiagnosticLogger
import dev.fitface.android.model.DiagnosticLogEntry
import dev.fitface.android.model.InstallHistoryRecord
import dev.fitface.android.model.InstalledWatchFaceSummary
import dev.fitface.android.model.RedmiWatch3ActiveSpec
import dev.fitface.android.model.WatchDeviceProfile
import dev.fitface.android.model.WatchFaceFormat
import dev.fitface.android.model.WatchFaceInstallAck
import dev.fitface.android.model.WatchFaceRecord
import dev.fitface.android.model.WatchFaceSlotAnalyzer
import dev.fitface.android.model.WatchFaceSlotStatus
import dev.fitface.android.model.WatchFaceTransferState
import dev.fitface.android.model.WatchFaceTransferStep
import dev.fitface.android.model.WatchProfileCatalog
import dev.fitface.android.parser.WatchFaceParser
import dev.fitface.android.protocol.WatchProtocolAdapterRegistry
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/**
 * Direct BLE Watch Face installation state machine matching proven iOS v2.1.0 + v2.2.1 behavior:
 * 1. Adapter capability + Safety Gate re-validation (WatchFaceParser)
 * 2. Pre-flight slot check (CMD 4:0 face list) protecting factory faces (canDelete=false)
 * 3. CMD 4:4 (WatchfaceInstallStart) with dual field 5 + field 9 parser, raw hex logging,
 *    and runtime installStatus=255 slot-full confirmation handler
 * 4. CMD 22:0 (DataUploadRequest, TYPE_WATCHFACE=16)
 * 5. Sequential chunk streaming over 0x0055 with bounded NACK retry & watchdog
 * 6. CMD 4:1 (WatchfaceSet) + CMD 4:0 (WatchfaceList) verification.
 */
class WatchFaceTransferEngine(
    private val logger: DiagnosticLogger,
    private val scope: CoroutineScope
) {
    private val _state = MutableStateFlow<WatchFaceTransferState>(WatchFaceTransferState.Idle)
    val state: StateFlow<WatchFaceTransferState> = _state.asStateFlow()

    var stageTimeoutMs: Long = 15_000L
    var maxPartRetries: Int = 3

    var onSendCommand: ((String, ByteArray) -> Unit)? = null
    var onSendDataPart: ((String, ByteArray, (Boolean) -> Unit) -> Unit)? = null
    var onCancelPendingData: (() -> Unit)? = null
    var onTransferFinished: ((InstallHistoryRecord) -> Unit)? = null

    private data class ActiveJob(
        val record: WatchFaceRecord,
        val binaryData: ByteArray,
        val watchfaceSlotId: String,
        val deviceName: String,
        val profile: WatchDeviceProfile,
        val maxCustomSlots: Int,
        val cachedInstalledFaces: List<InstalledWatchFaceSummary>,
        val startedAtMs: Long,
        var chunkSize: Int = RedmiWatch3ActiveSpec.EXPECTED_BLE_CHUNK_SIZE,
        var parts: List<ByteArray> = emptyList(),
        var nextPartIndex: Int = 0,
        var currentPartRetries: Int = 0,
        var totalRetries: Int = 0,
        var bytesSent: Int = 0
    )

    private var job: ActiveJob? = null
    private var watchdogJob: Job? = null
    private var verificationPending = false

    fun startInstall(
        record: WatchFaceRecord,
        binaryData: ByteArray,
        deviceName: String,
        isAuthenticated: Boolean,
        hasMassUploadCharacteristic: Boolean,
        installedFaces: List<InstalledWatchFaceSummary>? = null,
        maxCustomSlots: Int = RedmiWatch3ActiveSpec.MAX_CUSTOM_WATCHFACE_SLOTS,
        allowProceedWhenSlotsFull: Boolean = false,
        profile: WatchDeviceProfile = WatchProfileCatalog.redmiWatch3Active
    ) {
        if (_state.value.isActive) {
            logger.warning(DiagnosticLogEntry.Category.TRANSFER, "Transfer lain masih berjalan.")
            return
        }

        val adapter = WatchProtocolAdapterRegistry.adapterFor(profile)
        if (!adapter.supportsDirectWatchFaceInstall) {
            val reason = "${profile.marketingName} (${profile.primaryModelCode}) masih memakai adapter stub eksperimental — install watch face sengaja diblokir."
            logger.warning(DiagnosticLogEntry.Category.SAFETY, reason)
            fail(WatchFaceTransferStep.VALIDATE, reason, retryable = false)
            return
        }

        if (!isAuthenticated) {
            fail(WatchFaceTransferStep.VALIDATE, "Smartwatch belum terautentikasi Xiaomi BLE V1.", retryable = true)
            return
        }

        if (!hasMassUploadCharacteristic) {
            fail(WatchFaceTransferStep.VALIDATE, "Karakteristik upload watch face (0x0055) tidak ditemukan.", retryable = false)
            return
        }

        updateProgress(
            WatchFaceTransferStep.VALIDATE, 0.03f, 0, 0, 0, binaryData.size, 0.0, 0,
            "Memvalidasi header V3, dimensi 156×182, dan Safety Gate Anti-OTA..."
        )

        val report = WatchFaceParser.parse(binaryData, record.fileName)
        if (!report.isValid || !report.isSafeToInstallViaBle || report.format != WatchFaceFormat.XIAOMI_V3_RW3A) {
            val reason = report.blockingIssues.firstOrNull()?.detail ?: report.summary
            logger.error(DiagnosticLogEntry.Category.SAFETY, "Safety Gate memblokir transfer: $reason")
            fail(WatchFaceTransferStep.VALIDATE, "Diblokir Safety Gate: $reason", retryable = false)
            return
        }

        val slotId = if (record.watchfaceId.isNotEmpty() && record.watchfaceId.all { it.isDigit() }) {
            record.watchfaceId
        } else {
            report.watchfaceId ?: WatchFaceParser.deriveNumericWatchFaceId(report.sha256Hex)
        }

        if (installedFaces != null) {
            val customCount = installedFaces.count { it.canDelete }
            val factoryCount = installedFaces.size - customCount
            val summary = installedFaces.joinToString("; ") { "${it.id}|${it.name}|active=${it.isActive}|canDelete=${it.canDelete}" }
            logger.proto(
                DiagnosticLogEntry.Category.TRANSFER,
                "Pre-flight daftar face jam (${installedFaces.size}; custom=$customCount, bawaan=$factoryCount): $summary"
            )

            if (!allowProceedWhenSlotsFull) {
                when (val slotStatus = WatchFaceSlotAnalyzer.evaluate(installedFaces, slotId, maxCustomSlots)) {
                    is WatchFaceSlotStatus.CustomSlotsFull -> {
                        val reason = "Slot watch face custom penuh (${slotStatus.customFaces.size}/${slotStatus.maxCustomSlots} custom dari ${slotStatus.totalCount} total face). Pilih 1 watch face custom untuk dihapus dengan konfirmasi sebelum CMD 4:4. Face bawaan pabrik (canDelete=false) dilindungi."
                        logger.warning(DiagnosticLogEntry.Category.TRANSFER, reason)
                        _state.value = WatchFaceTransferState.SlotFullConfirmationRequired(
                            targetRecord = record,
                            customFaces = slotStatus.customFaces,
                            allFacesOnWatch = installedFaces,
                            maxCustomSlots = slotStatus.maxCustomSlots,
                            reason = reason
                        )
                        return
                    }
                    is WatchFaceSlotStatus.AlreadyInstalled -> {
                        if (slotStatus.existing.canDelete) {
                            val reason = "Watch face ID $slotId (\"${slotStatus.existing.name}\") sudah terpasang di jam. Aktifkan langsung atau hapus versi lama (konfirmasi) lalu pasang ulang."
                            logger.warning(DiagnosticLogEntry.Category.TRANSFER, reason)
                            _state.value = WatchFaceTransferState.SlotFullConfirmationRequired(
                                targetRecord = record,
                                customFaces = listOf(slotStatus.existing),
                                allFacesOnWatch = installedFaces,
                                maxCustomSlots = maxCustomSlots,
                                reason = reason
                            )
                            return
                        } else {
                            fail(
                                WatchFaceTransferStep.REQUEST_SLOT,
                                "ID $slotId bentrok dengan face bawaan pabrik (\"${slotStatus.existing.name}\", canDelete=false). Face bawaan pabrik tidak boleh dihapus.",
                                retryable = false
                            )
                            return
                        }
                    }
                    is WatchFaceSlotStatus.Available,
                    is WatchFaceSlotStatus.FactoryOnlyConstrained -> Unit
                }
            }
        }

        val activeJob = ActiveJob(
            record = record,
            binaryData = binaryData,
            watchfaceSlotId = slotId,
            deviceName = deviceName,
            profile = profile,
            maxCustomSlots = maxCustomSlots,
            cachedInstalledFaces = installedFaces.orEmpty(),
            startedAtMs = System.currentTimeMillis()
        )
        job = activeJob
        verificationPending = false

        updateProgress(
            WatchFaceTransferStep.REQUEST_SLOT, 0.06f, 0, 0, 0, binaryData.size, 0.0, 0,
            "Mengirim WatchfaceInstallStart (ID=$slotId, ${binaryData.size} B)..."
        )

        try {
            val cmd = adapter.buildInstallStartCommand(slotId, binaryData.size)
            logger.proto(DiagnosticLogEntry.Category.TRANSFER, "CMD 4:4 WatchfaceInstallStart: id=$slotId, size=${binaryData.size}, sha256=${report.sha256Hex.take(12)}")
            onSendCommand?.invoke("wf_install_start", cmd)
            armWatchdog(WatchFaceTransferStep.REQUEST_SLOT, "Timeout menunggu respons CMD 4:4 dari jam.")
        } catch (e: Exception) {
            fail(WatchFaceTransferStep.REQUEST_SLOT, e.message ?: "Gagal membangun CMD 4:4", retryable = false)
        }
    }

    fun handleWatchFaceInstallAck(ack: WatchFaceInstallAck) {
        val active = job ?: return
        watchdogJob?.cancel()

        if (ack.status != 0) {
            logger.error(DiagnosticLogEntry.Category.TRANSFER, "CMD 4:4 GAGAL — ${ack.diagnosticSummary} | targetID=${active.watchfaceSlotId}")
            if (ack.status == 255) {
                val customFaces = active.cachedInstalledFaces.filter { it.canDelete }
                val factoryCount = active.cachedInstalledFaces.size - customFaces.size
                if (customFaces.isNotEmpty()) {
                    val reason = "Jam menolak CMD 4:4 dengan installStatus=255 (slot/flash penuh). Ditemukan ${customFaces.size} face custom (canDelete=true) dan $factoryCount bawaan pabrik (canDelete=false, dilindungi). Pilih 1 face custom untuk dihapus dengan konfirmasi. [${ack.diagnosticSummary}]"
                    logger.warning(DiagnosticLogEntry.Category.TRANSFER, reason)
                    recordHistory(active, succeeded = false, verified = false, detail = reason)
                    job = null
                    _state.value = WatchFaceTransferState.SlotFullConfirmationRequired(
                        targetRecord = active.record,
                        customFaces = customFaces,
                        allFacesOnWatch = active.cachedInstalledFaces,
                        maxCustomSlots = maxOf(1, minOf(active.maxCustomSlots, customFaces.size)),
                        reason = reason,
                        rawAckDiagnostic = ack.diagnosticSummary
                    )
                    return
                }
            }

            val reason = when (ack.status) {
                null -> "Respons CMD 4:4 tidak memuat status di field 5 maupun field 9 (${ack.diagnosticSummary})."
                2 -> "Watch face ID ${active.watchfaceSlotId} bentrok / sudah terpasang di jam (status=2). [${ack.diagnosticSummary}]"
                255 -> "Jam menolak CMD 4:4 (installStatus=255) dan tidak ada watch face custom (canDelete=true) yang dapat dihapus. Face bawaan pabrik (canDelete=false) tidak dipaksa hapus. [${ack.diagnosticSummary}]"
                else -> "Jam menolak permintaan instalasi di CMD 4:4 (installStatus=${ack.status}). [${ack.diagnosticSummary}]"
            }
            fail(WatchFaceTransferStep.REQUEST_SLOT, reason, retryable = ack.status != 2, rawAckDiag = ack.diagnosticSummary)
            return
        }

        updateProgress(
            WatchFaceTransferStep.NEGOTIATE_MASS_DATA, 0.10f, 0, 0, 0, active.binaryData.size, 0.0, active.totalRetries,
            "Slot disetujui (status=0). Menegosiasikan Mass Data upload (CMD 22:0, type=16)..."
        )
        try {
            val adapter = WatchProtocolAdapterRegistry.adapterFor(active.profile)
            val req = adapter.buildDataUploadRequest(active.binaryData)
            logger.success(DiagnosticLogEntry.Category.TRANSFER, "CMD 4:4 OK (${ack.diagnosticSummary}). Mengirim CMD 22:0 (TYPE_WATCHFACE=16)...")
            onSendCommand?.invoke("data_upload_req", req)
            armWatchdog(WatchFaceTransferStep.NEGOTIATE_MASS_DATA, "Timeout menunggu DataUploadAck (CMD 22:0).")
        } catch (e: Exception) {
            fail(WatchFaceTransferStep.NEGOTIATE_MASS_DATA, e.message ?: "Gagal membangun CMD 22:0", retryable = false)
        }
    }

    fun handleDataUploadAck(errno: Int, resumePosition: Int, chunkSize: Int) {
        val active = job ?: return
        watchdogJob?.cancel()
        if (errno != 0) {
            fail(WatchFaceTransferStep.NEGOTIATE_MASS_DATA, "DataUploadAck errno=$errno. Pastikan memori jam cukup dan baterai > 20%.", retryable = true)
            return
        }
        val negotiatedChunk = maxOf(256, chunkSize)
        val adapter = WatchProtocolAdapterRegistry.adapterFor(active.profile)
        active.chunkSize = negotiatedChunk
        active.parts = adapter.buildMassDataParts(active.binaryData, negotiatedChunk, resumePosition)
        active.nextPartIndex = 0
        active.currentPartRetries = 0
        active.bytesSent = resumePosition

        logger.success(
            DiagnosticLogEntry.Category.TRANSFER,
            "CMD 22:0 OK: chunkSize=$negotiatedChunk B, resume=$resumePosition, totalParts=${active.parts.size}. Mulai transfer ke 0x0055..."
        )
        sendNextPart()
    }

    fun handleWatchFaceSetAck(ack: Int) {
        val active = job ?: return
        if (!verificationPending) return
        logger.proto(DiagnosticLogEntry.Category.TRANSFER, "CMD 4:1 WatchfaceSet ack=$ack. Meminta CMD 4:0 untuk verifikasi...")
        requestVerificationList(active)
    }

    fun handleWatchFaceListReceived(faces: List<InstalledWatchFaceSummary>) {
        val active = job ?: return
        if (!verificationPending) return
        watchdogJob?.cancel()
        watchdogJob = null
        verificationPending = false

        val found = faces.any { it.id == active.watchfaceSlotId }
        val duration = (System.currentTimeMillis() - active.startedAtMs) / 1000.0
        val detail = if (found) "Terverifikasi pada daftar watch face jam (${faces.size} face)."
        else "Seluruh paket & perintah aktivasi selesai terkirim; konfirmasi tampilan di layar jam."

        logger.success(DiagnosticLogEntry.Category.TRANSFER, "Instalasi selesai dalam %.1fs — verifiedInList=%s".format(duration, found))
        recordHistory(active, succeeded = true, verified = found, detail = detail)
        job = null
        _state.value = WatchFaceTransferState.Completed(active.record.title, active.watchfaceSlotId, found, duration)
    }

    fun cancel() {
        val active = job
        if (active == null && !_state.value.isActive) return
        watchdogJob?.cancel()
        watchdogJob = null
        onCancelPendingData?.invoke()
        if (active != null) recordHistory(active, succeeded = false, verified = false, detail = "Dibatalkan pengguna.")
        job = null
        verificationPending = false
        _state.value = WatchFaceTransferState.Cancelled
        logger.warning(DiagnosticLogEntry.Category.TRANSFER, "Instalasi watch face dibatalkan.")
    }

    fun handleDisconnect(reason: String?) {
        val active = job ?: return
        watchdogJob?.cancel()
        watchdogJob = null
        val msg = "Koneksi Bluetooth terputus saat transfer (${reason ?: "disconnected"})."
        recordHistory(active, succeeded = false, verified = false, detail = msg)
        job = null
        verificationPending = false
        _state.value = WatchFaceTransferState.Failed(WatchFaceTransferStep.STREAM_CHUNKS, msg, retryable = true)
        logger.error(DiagnosticLogEntry.Category.TRANSFER, msg)
    }

    fun resetState() {
        if (!_state.value.isActive) _state.value = WatchFaceTransferState.Idle
    }

    private fun sendNextPart() {
        val active = job ?: return
        if (active.nextPartIndex >= active.parts.size) {
            activateInstalledWatchFace(active)
            return
        }
        val partIdx = active.nextPartIndex
        val totalParts = active.parts.size
        val partData = active.parts[partIdx]
        val elapsedSec = maxOf(0.2, (System.currentTimeMillis() - active.startedAtMs) / 1000.0)
        val bps = active.bytesSent / elapsedSec
        val fraction = 0.10f + 0.80f * (partIdx.toFloat() / totalParts.toFloat())

        updateProgress(
            WatchFaceTransferStep.STREAM_CHUNKS, fraction, partIdx, totalParts,
            active.bytesSent, active.binaryData.size, bps, active.totalRetries,
            "Mengirim bagian ${partIdx + 1}/$totalParts (%.1f KB/s)...".format(bps / 1024.0)
        )
        armWatchdog(WatchFaceTransferStep.STREAM_CHUNKS, "Timeout menunggu ACK paket ${partIdx + 1}/$totalParts pada 0x0055.")

        onSendDataPart?.invoke("wf_part_${partIdx + 1}_of_$totalParts", partData) { ok ->
            handlePartDeliveryResult(partIdx, maxOf(0, partData.size - 4), ok)
        }
    }

    private fun handlePartDeliveryResult(partIndex: Int, payloadByteCount: Int, ok: Boolean) {
        val active = job ?: return
        if (active.nextPartIndex != partIndex) return
        watchdogJob?.cancel()

        if (ok) {
            active.nextPartIndex++
            active.currentPartRetries = 0
            active.bytesSent = minOf(active.binaryData.size, active.bytesSent + payloadByteCount)
            sendNextPart()
        } else if (active.currentPartRetries < maxPartRetries) {
            active.currentPartRetries++
            active.totalRetries++
            logger.warning(
                DiagnosticLogEntry.Category.TRANSFER,
                "NACK paket ${partIndex + 1}/${active.parts.size} — retry ${active.currentPartRetries}/$maxPartRetries..."
            )
            sendNextPart()
        } else {
            fail(
                WatchFaceTransferStep.STREAM_CHUNKS,
                "Paket ${partIndex + 1}/${active.parts.size} gagal setelah $maxPartRetries retry (NACK).",
                retryable = true
            )
        }
    }

    private fun activateInstalledWatchFace(active: ActiveJob) {
        verificationPending = true
        val elapsedSec = maxOf(0.2, (System.currentTimeMillis() - active.startedAtMs) / 1000.0)
        updateProgress(
            WatchFaceTransferStep.ACTIVATE_FACE, 0.94f, active.parts.size, active.parts.size,
            active.binaryData.size, active.binaryData.size, active.binaryData.size / elapsedSec, active.totalRetries,
            "Seluruh data terkirim! Mengaktifkan watch face (CMD 4:1)..."
        )
        try {
            val adapter = WatchProtocolAdapterRegistry.adapterFor(active.profile)
            onSendCommand?.invoke("wf_set_active", adapter.buildSetWatchFaceCommand(active.watchfaceSlotId))
            requestVerificationList(active)
        } catch (e: Exception) {
            fail(WatchFaceTransferStep.ACTIVATE_FACE, e.message ?: "Gagal mengirim CMD 4:1", retryable = true)
        }
    }

    private fun requestVerificationList(active: ActiveJob) {
        val elapsedSec = maxOf(0.2, (System.currentTimeMillis() - active.startedAtMs) / 1000.0)
        updateProgress(
            WatchFaceTransferStep.VERIFY_ON_WATCH, 0.97f, active.parts.size, active.parts.size,
            active.binaryData.size, active.binaryData.size, active.binaryData.size / elapsedSec, active.totalRetries,
            "Memverifikasi watch face pada daftar jam (CMD 4:0)..."
        )
        try {
            val adapter = WatchProtocolAdapterRegistry.adapterFor(active.profile)
            onSendCommand?.invoke("wf_verify_list", adapter.buildListWatchFacesCommand())
            watchdogJob?.cancel()
            watchdogJob = scope.launch {
                delay(6_000L)
                val finished = job ?: return@launch
                if (!verificationPending) return@launch
                verificationPending = false
                val duration = (System.currentTimeMillis() - finished.startedAtMs) / 1000.0
                val note = "Transfer & aktivasi selesai; jam tidak mengirim daftar verifikasi dalam 6 detik. Periksa layar jam."
                logger.warning(DiagnosticLogEntry.Category.TRANSFER, note)
                recordHistory(finished, succeeded = true, verified = false, detail = note)
                job = null
                _state.value = WatchFaceTransferState.Completed(finished.record.title, finished.watchfaceSlotId, false, duration)
            }
        } catch (e: Exception) {
            fail(WatchFaceTransferStep.VERIFY_ON_WATCH, e.message ?: "Gagal mengirim CMD 4:0", retryable = true)
        }
    }

    private fun armWatchdog(step: WatchFaceTransferStep, message: String) {
        watchdogJob?.cancel()
        watchdogJob = scope.launch {
            delay(stageTimeoutMs)
            if (job == null) return@launch
            onCancelPendingData?.invoke()
            fail(step, message, retryable = true)
        }
    }

    private fun updateProgress(
        step: WatchFaceTransferStep,
        progress: Float,
        partsSent: Int,
        totalParts: Int,
        bytesSent: Int,
        totalBytes: Int,
        bps: Double,
        retries: Int,
        detail: String
    ) {
        _state.value = WatchFaceTransferState.InProgress(step, progress, partsSent, totalParts, bytesSent, totalBytes, bps, retries, detail)
    }

    private fun fail(step: WatchFaceTransferStep, reason: String, retryable: Boolean, rawAckDiag: String? = null) {
        watchdogJob?.cancel()
        watchdogJob = null
        verificationPending = false
        job?.let { recordHistory(it, succeeded = false, verified = false, detail = reason) }
        job = null
        _state.value = WatchFaceTransferState.Failed(step, reason, retryable, rawAckDiag)
        logger.error(DiagnosticLogEntry.Category.TRANSFER, "Gagal pada ${step.label}: $reason")
    }

    private fun recordHistory(job: ActiveJob, succeeded: Boolean, verified: Boolean, detail: String) {
        onTransferFinished?.invoke(
            InstallHistoryRecord(
                watchFaceRecordId = job.record.id,
                watchFaceTitle = job.record.title,
                watchfaceSlotId = job.watchfaceSlotId,
                targetDeviceName = job.deviceName,
                succeeded = succeeded,
                verifiedOnWatch = verified,
                bytesTransferred = job.bytesSent,
                durationSeconds = (System.currentTimeMillis() - job.startedAtMs) / 1000.0,
                detailMessage = detail
            )
        )
    }
}
