import Combine
import Foundation

/// Dedicated standalone BLE Watch Face Installation Engine for Redmi Watch 3 Active (`M2235W1`).
///
/// Orchestrates the complete verified Xiaomi BLE V1 direct watch face install pipeline:
/// 1. Safety Gate re-validation (`WatchFaceParser` — blocks non-V3 / OTA / corrupt files)
/// 2. `CMD 4:4` (`WatchfaceInstallStart(id, size)`) with watchdog timeout & retry
/// 3. `CMD 22:0` (`DataUploadRequest(type=16, md5, size)`) with `resumePosition` & negotiated `chunkSize`
/// 4. Sequential chunked Mass Data streaming over `0x0055` (`incrementNonce = false`) with
///    real-time throughput (KB/s), NACK retry recovery, timeout watchdog, and cancellation
/// 5. `CMD 4:1` (`WatchfaceSet(id)`) activation
/// 6. `CMD 4:0` (`WatchfaceList`) post-install verification on the smartwatch
@MainActor
public final class WatchFaceTransferEngine: ObservableObject {
    @Published public private(set) var state: WatchFaceTransferState = .idle

    public var stageTimeoutSeconds: TimeInterval = 15.0
    public var maxPartRetries: Int = 3

    // Transport hooks provided by WatchDeviceManager (or test harness in XCTest)
    public var onSendCommand: ((String, Data) -> Void)?
    public var onSendDataPart: ((String, Data, @escaping (Bool) -> Void) -> Void)?
    public var onCancelPendingData: (() -> Void)?
    public var onTransferFinished: ((InstallHistoryRecord) -> Void)?

    private struct ActiveJob {
        let record: WatchFaceRecord
        let binaryData: Data
        let watchfaceSlotID: String
        let deviceName: String
        let profile: WatchDeviceProfile
        let maxCustomSlots: Int
        var cachedInstalledFaces: [InstalledWatchFaceSummary]
        let startedAt: Date
        var chunkSize: Int = RedmiWatch3ActiveSpec.expectedBLEChunkSize
        var parts: [Data] = []
        var nextPartIndex: Int = 0
        var currentPartRetries: Int = 0
        var totalRetries: Int = 0
        var bytesSent: Int = 0
    }

    private let logger: DiagnosticLogger
    private var job: ActiveJob?
    private var watchdogTask: Task<Void, Never>?
    private var verificationPending = false

    public init(logger: DiagnosticLogger) {
        self.logger = logger
    }

    public func startInstall(
        record: WatchFaceRecord,
        binaryData: Data,
        deviceName: String,
        isAuthenticated: Bool,
        hasMassUploadCharacteristic: Bool,
        installedFaces: [InstalledWatchFaceSummary]? = nil,
        maxCustomSlots: Int = RedmiWatch3ActiveSpec.maxCustomWatchFaceSlots,
        allowProceedWhenSlotsFull: Bool = false,
        profile: WatchDeviceProfile = WatchProfileCatalog.redmiWatch3Active
    ) {
        guard !state.isActive else {
            logger.warning(.transfer, "Transfer lain masih berjalan.")
            return
        }

        let adapter = WatchProtocolAdapterRegistry.adapter(for: profile)
        guard adapter.supportsDirectWatchFaceInstall else {
            let reason = WatchProtocolAdapterError.experimentalStubUnsupported(
                model: "\(profile.marketingName) (\(profile.primaryModelCode))",
                operation: "Direct Watch Face Install"
            ).localizedDescription
            logger.warning(.safety, reason)
            fail(step: .validate, reason: reason, retryable: false)
            return
        }

        guard isAuthenticated else {
            fail(step: .validate, reason: "Smartwatch belum terautentikasi Xiaomi BLE V1. Hubungkan & autentikasi di tab Home terlebih dahulu.", retryable: true)
            return
        }

        guard hasMassUploadCharacteristic else {
            fail(step: .validate, reason: "Karakteristik upload watch face (0x0055) tidak ditemukan pada perangkat terhubung.", retryable: false)
            return
        }

        // Step 1: Mandatory Pre-Flight Safety Gate Re-Validation
        updateProgress(
            step: .validate,
            progress: 0.03,
            partsSent: 0,
            totalParts: 0,
            bytesSent: 0,
            totalBytes: binaryData.count,
            bps: 0,
            retries: 0,
            detail: "Memvalidasi header V3, dimensi 156×182, dan Safety Gate Anti-OTA..."
        )

        let parsed = WatchFaceParser.parse(data: binaryData, fileName: record.fileName)
        guard parsed.report.isValid, parsed.report.isSafeToInstallViaBLE, parsed.report.format == .xiaomiV3RW3A else {
            let reason = parsed.report.blockingIssues.first?.detail ?? parsed.report.summary
            logger.error(.safety, "Safety Gate memblokir transfer: \(reason)")
            fail(step: .validate, reason: "Diblokir Safety Gate: \(reason)", retryable: false)
            return
        }

        let slotID = (record.watchfaceID.allSatisfy(\.isNumber) && !record.watchfaceID.isEmpty)
            ? record.watchfaceID
            : (parsed.report.watchfaceID ?? WatchFaceParser.deriveNumericWatchFaceID(sha256Hex: parsed.report.sha256Hex))

        // Step 1b: Explicit Pre-CMD 4:4 Slot & Collision Check (factory faces canDelete=false are strictly protected)
        if let faces = installedFaces {
            let faceSummary = faces.map { "\($0.id)|\($0.name)|active=\($0.isActive)|canDelete=\($0.canDelete)" }.joined(separator: "; ")
            let customCount = faces.filter(\.canDelete).count
            let factoryCount = faces.count - customCount
            logger.proto(.transfer, "Pre-flight daftar face jam sebelum CMD 4:4 (\(faces.count) item; custom=\(customCount), bawaan=\(factoryCount)): \(faceSummary)")

            if !allowProceedWhenSlotsFull {
                switch WatchFaceSlotAnalyzer.evaluate(
                    installedFaces: faces,
                    targetWatchfaceID: slotID,
                    maxCustomSlots: maxCustomSlots
                ) {
                case let .customSlotsFull(customFaces, limit, total):
                    let reason = "Slot watch face custom di jam penuh (\(customFaces.count)/\(limit) custom dari \(total) total face). Pilih 1 watch face custom untuk dihapus (dengan konfirmasi) sebelum mengirim CMD 4:4 agar jam tidak menolak dengan status 255. Face bawaan pabrik (canDelete=false) dilindungi dan tidak akan dihapus."
                    logger.warning(.transfer, reason)
                    state = .slotFullConfirmationRequired(
                        targetRecord: record,
                        customFaces: customFaces,
                        maxCustomSlots: limit,
                        reason: reason
                    )
                    return

                case let .alreadyInstalled(existing):
                    if existing.canDelete {
                        let reason = "Watch face ID \(slotID) (\"\(existing.name)\") sudah terpasang di jam. Anda bisa langsung mengaktifkannya di tab Home, atau hapus versi lama (konfirmasi) lalu pasang ulang."
                        logger.warning(.transfer, reason)
                        state = .slotFullConfirmationRequired(
                            targetRecord: record,
                            customFaces: [existing],
                            maxCustomSlots: maxCustomSlots,
                            reason: reason
                        )
                        return
                    } else {
                        fail(
                            step: .requestSlot,
                            reason: "ID watch face \(slotID) bentrok dengan watch face bawaan pabrik (\"\(existing.name)\", canDelete=false). Face bawaan pabrik tidak boleh dihapus.",
                            retryable: false
                        )
                        return
                    }

                case .available, .factoryOnlyConstrained:
                    break
                }
            }
        }

        let activeJob = ActiveJob(
            record: record,
            binaryData: binaryData,
            watchfaceSlotID: slotID,
            deviceName: deviceName,
            profile: profile,
            maxCustomSlots: maxCustomSlots,
            cachedInstalledFaces: installedFaces ?? [],
            startedAt: Date()
        )
        self.job = activeJob
        self.verificationPending = false

        // Step 2: Request Watch Face Install Slot (CMD 4:4)
        updateProgress(
            step: .requestSlot,
            progress: 0.06,
            partsSent: 0,
            totalParts: 0,
            bytesSent: 0,
            totalBytes: binaryData.count,
            bps: 0,
            retries: 0,
            detail: "Mengirim WatchfaceInstallStart (ID=\(slotID), \(binaryData.count) B)..."
        )

        do {
            let cmd = try adapter.buildInstallStartCommand(
                watchfaceID: slotID,
                byteSize: binaryData.count
            )
            logger.proto(.transfer, "CMD 4:4 WatchfaceInstallStart: id=\(slotID), size=\(binaryData.count), sha256=\(parsed.report.sha256Hex.prefix(12))")
            onSendCommand?("wf_install_start", cmd)
            armWatchdog(step: .requestSlot, message: "Timeout menunggu respons CMD 4:4 dari jam.")
        } catch {
            fail(step: .requestSlot, reason: error.localizedDescription, retryable: false)
        }
    }

    public func cancel() {
        guard job != nil || state.isActive else { return }
        watchdogTask?.cancel()
        watchdogTask = nil
        onCancelPendingData?()
        if let active = job {
            recordHistory(job: active, succeeded: false, verified: false, detail: "Dibatalkan pengguna.")
        }
        job = nil
        verificationPending = false
        state = .cancelled
        logger.warning(.transfer, "Instalasi watch face dibatalkan.")
    }

    public func handleDisconnect(reason: String?) {
        guard let active = job else { return }
        watchdogTask?.cancel()
        watchdogTask = nil
        let step = state.currentStep ?? .streamChunks
        let msg = "Koneksi Bluetooth terputus saat transfer (\(reason ?? "disconnected"))."
        recordHistory(job: active, succeeded: false, verified: false, detail: msg)
        job = nil
        verificationPending = false
        state = .failed(step: step, reason: msg, retryable: true)
        logger.error(.transfer, msg)
    }

    public func resetState() {
        if !state.isActive { state = .idle }
    }

    // MARK: - Protocol Event Handlers

    public func handleWatchFaceInstallAck(status: Int) {
        handleWatchFaceInstallAck(WatchFaceInstallAck(status: status, field5Status: status, rawHex: ""))
    }

    public func handleWatchFaceInstallAck(_ ack: WatchFaceInstallAck) {
        guard let active = job else { return }
        watchdogTask?.cancel()

        guard ack.status == 0 else {
            logger.error(.transfer, "CMD 4:4 GAGAL — \(ack.diagnosticSummary) | targetID=\(active.watchfaceSlotID)")
            if ack.status == 255 {
                let customFaces = active.cachedInstalledFaces.filter(\.canDelete)
                let factoryCount = active.cachedInstalledFaces.count - customFaces.count
                if !customFaces.isEmpty {
                    let reason = "Jam menolak CMD 4:4 dengan installStatus=255 (slot/flash penuh). Ditemukan \(customFaces.count) watch face custom (canDelete=true) dan \(factoryCount) bawaan pabrik (canDelete=false, dilindungi). Pilih 1 face custom untuk dihapus dengan konfirmasi sebelum mengulang install. [\(ack.diagnosticSummary)]"
                    logger.warning(.transfer, reason)
                    recordHistory(job: active, succeeded: false, verified: false, detail: reason)
                    self.job = nil
                    state = .slotFullConfirmationRequired(
                        targetRecord: active.record,
                        customFaces: customFaces,
                        maxCustomSlots: max(1, min(active.maxCustomSlots, customFaces.count)),
                        reason: reason
                    )
                    return
                }
            }
            let reason: String
            switch ack.status {
            case nil:
                reason = "Respons CMD 4:4 tidak memuat field status di field 5 maupun field 9 (\(ack.diagnosticSummary)). Periksa tab Diagnostics untuk raw bytes respons jam."
            case 2:
                reason = "Watch face ID \(active.watchfaceSlotID) bentrok / sudah terpasang di jam (status=2). Aktifkan langsung dari daftar jam atau hapus face custom lama terlebih dahulu. [\(ack.diagnosticSummary)]"
            case 255:
                reason = "Jam menolak CMD 4:4 (installStatus=255) dan tidak ada watch face custom (canDelete=true) yang dapat dihapus. Face bawaan pabrik (canDelete=false) tidak dipaksa hapus. [\(ack.diagnosticSummary)]"
            case let st?:
                reason = "Jam menolak permintaan instalasi di CMD 4:4 (installStatus=\(st)). Periksa apakah slot watch face custom penuh, ruang flash kurang, atau file ditolak firmware (hapus 1 face custom canDelete=true jika penuh; jangan hapus face bawaan). [\(ack.diagnosticSummary)]"
            }
            fail(step: .requestSlot, reason: reason, retryable: ack.status != 2)
            return
        }

        // Step 3: Request Mass Data Upload (CMD 22:0, TYPE_WATCHFACE = 16)
        updateProgress(
            step: .negotiateMassData,
            progress: 0.10,
            partsSent: 0,
            totalParts: 0,
            bytesSent: 0,
            totalBytes: active.binaryData.count,
            bps: 0,
            retries: active.totalRetries,
            detail: "Slot disetujui (status=0). Menegosiasikan Mass Data upload (CMD 22:0, type=16)..."
        )

        do {
            let req = try XiaomiProtobuf.buildWatchFaceDataUploadRequest(watchfaceBytes: active.binaryData)
            logger.success(.transfer, "CMD 4:4 OK (\(ack.diagnosticSummary)). Mengirim CMD 22:0 DataUploadRequest (TYPE_WATCHFACE=16)...")
            onSendCommand?("data_upload_req", req)
            armWatchdog(step: .negotiateMassData, message: "Timeout menunggu DataUploadAck (CMD 22:0) dari jam.")
        } catch {
            fail(step: .negotiateMassData, reason: error.localizedDescription, retryable: false)
        }
    }

    public func handleDataUploadAck(errno: Int, resumePosition: Int, chunkSize: Int) {
        guard var active = job else { return }
        watchdogTask?.cancel()

        guard errno == 0 else {
            fail(step: .negotiateMassData, reason: "Jam mengembalikan DataUploadAck errno=\(errno). Pastikan memori watch face tidak penuh dan baterai > 20%.", retryable: true)
            return
        }

        let negotiatedChunk = max(256, chunkSize)
        let parts = XiaomiProtobuf.buildMassDataUploadParts(
            watchfaceBytes: active.binaryData,
            chunkSize: negotiatedChunk,
            resumePosition: resumePosition
        )
        active.chunkSize = negotiatedChunk
        active.parts = parts
        active.nextPartIndex = 0
        active.currentPartRetries = 0
        active.bytesSent = resumePosition
        self.job = active

        logger.success(.transfer, "CMD 22:0 OK: chunkSize=\(negotiatedChunk) B, resume=\(resumePosition), totalParts=\(parts.count). Memulai transfer ke 0x0055...")
        sendNextPart()
    }

    public func handleWatchFaceSetAck(ack: Int) {
        guard let active = job, verificationPending else { return }
        logger.proto(.transfer, "CMD 4:1 WatchfaceSet respons: ack=\(ack). Meminta daftar watch face untuk verifikasi...")
        requestVerificationList(for: active)
    }

    public func handleWatchFaceListReceived(_ faces: [InstalledWatchFaceSummary]) {
        guard let active = job, verificationPending else { return }
        watchdogTask?.cancel()
        watchdogTask = nil
        verificationPending = false

        let foundInList = faces.contains { $0.id == active.watchfaceSlotID }
        let duration = Date().timeIntervalSince(active.startedAt)
        let detail = foundInList
            ? "Terverifikasi di daftar watch face smartwatch (\(faces.count) face terpasang)."
            : "Seluruh paket selesai dikirim & perintah aktivasi terkirim; konfirmasi visual pada layar jam."

        logger.success(.transfer, "Instalasi selesai dalam \(String(format: "%.1f", duration))s — verifiedInList=\(foundInList).")
        recordHistory(job: active, succeeded: true, verified: foundInList, detail: detail)
        self.job = nil
        state = .completed(
            faceTitle: active.record.title,
            watchfaceID: active.watchfaceSlotID,
            verifiedInWatchList: foundInList,
            durationSeconds: duration
        )
    }

    // MARK: - Sequential Chunk Pump with Bounded Retry & Watchdog

    private func sendNextPart() {
        guard let active = job else { return }
        guard active.nextPartIndex < active.parts.count else {
            activateInstalledWatchFace(active)
            return
        }

        let partIdx = active.nextPartIndex
        let totalParts = active.parts.count
        let partData = active.parts[partIdx]
        let elapsed = max(0.2, Date().timeIntervalSince(active.startedAt))
        let bps = Double(active.bytesSent) / elapsed
        let fraction = 0.10 + (0.80 * (Double(partIdx) / Double(totalParts)))

        updateProgress(
            step: .streamChunks,
            progress: fraction,
            partsSent: partIdx,
            totalParts: totalParts,
            bytesSent: active.bytesSent,
            totalBytes: active.binaryData.count,
            bps: bps,
            retries: active.totalRetries,
            detail: "Mengirim bagian \(partIdx + 1)/\(totalParts) (\(formatThroughput(bps)))..."
        )

        armWatchdog(step: .streamChunks, message: "Timeout menunggu ACK paket \(partIdx + 1)/\(totalParts) pada 0x0055.")

        onSendDataPart?("wf_part_\(partIdx + 1)_of_\(totalParts)", partData) { [weak self] ackOK in
            guard let self else { return }
            Task { @MainActor in
                self.handlePartDeliveryResult(partIndex: partIdx, payloadByteCount: max(0, partData.count - 4), ok: ackOK)
            }
        }
    }

    private func handlePartDeliveryResult(partIndex: Int, payloadByteCount: Int, ok: Bool) {
        guard var active = job, active.nextPartIndex == partIndex else { return }
        watchdogTask?.cancel()

        if ok {
            active.nextPartIndex += 1
            active.currentPartRetries = 0
            active.bytesSent = min(active.binaryData.count, active.bytesSent + payloadByteCount)
            self.job = active
            sendNextPart()
        } else {
            if active.currentPartRetries < maxPartRetries {
                active.currentPartRetries += 1
                active.totalRetries += 1
                self.job = active
                logger.warning(.transfer, "NACK pada paket \(partIndex + 1)/\(active.parts.count) — mencoba ulang (\(active.currentPartRetries)/\(maxPartRetries))...")
                sendNextPart()
            } else {
                fail(
                    step: .streamChunks,
                    reason: "Paket \(partIndex + 1)/\(active.parts.count) gagal setelah \(maxPartRetries) percobaan ulang (NACK).",
                    retryable: true
                )
            }
        }
    }

    private func activateInstalledWatchFace(_ active: ActiveJob) {
        verificationPending = true
        let elapsed = max(0.2, Date().timeIntervalSince(active.startedAt))
        let bps = Double(active.binaryData.count) / elapsed

        updateProgress(
            step: .activateFace,
            progress: 0.94,
            partsSent: active.parts.count,
            totalParts: active.parts.count,
            bytesSent: active.binaryData.count,
            totalBytes: active.binaryData.count,
            bps: bps,
            retries: active.totalRetries,
            detail: "Seluruh data terkirim! Mengaktifkan watch face (CMD 4:1)..."
        )

        do {
            let setCmd = try XiaomiProtobuf.buildSetWatchFaceCommand(watchfaceID: active.watchfaceSlotID)
            logger.success(.transfer, "100% paket terkirim. Mengirim CMD 4:1 WatchfaceSet (id=\(active.watchfaceSlotID))...")
            onSendCommand?("wf_set_active", setCmd)
            // Also immediately request watch face list as verification fallback if device does not emit set-ack
            requestVerificationList(for: active)
        } catch {
            fail(step: .activateFace, reason: error.localizedDescription, retryable: true)
        }
    }

    private func requestVerificationList(for active: ActiveJob) {
        updateProgress(
            step: .verifyOnWatch,
            progress: 0.97,
            partsSent: active.parts.count,
            totalParts: active.parts.count,
            bytesSent: active.binaryData.count,
            totalBytes: active.binaryData.count,
            bps: Double(active.binaryData.count) / max(0.2, Date().timeIntervalSince(active.startedAt)),
            retries: active.totalRetries,
            detail: "Memverifikasi watch face pada daftar jam (CMD 4:0)..."
        )

        do {
            let listCmd = try XiaomiProtobuf.buildRequestWatchFaceListCommand()
            onSendCommand?("wf_verify_list", listCmd)
            // Soft verification watchdog: if upload & set succeeded but watch omits list reply, complete honestly
            watchdogTask?.cancel()
            watchdogTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                guard !Task.isCancelled, let self, let finishedJob = self.job, self.verificationPending else { return }
                self.verificationPending = false
                let duration = Date().timeIntervalSince(finishedJob.startedAt)
                let note = "Transfer & perintah aktivasi selesai; jam tidak mengirim daftar verifikasi dalam 6 detik. Periksa layar jam secara visual."
                self.logger.warning(.transfer, note)
                self.recordHistory(job: finishedJob, succeeded: true, verified: false, detail: note)
                self.job = nil
                self.state = .completed(
                    faceTitle: finishedJob.record.title,
                    watchfaceID: finishedJob.watchfaceSlotID,
                    verifiedInWatchList: false,
                    durationSeconds: duration
                )
            }
        } catch {
            fail(step: .verifyOnWatch, reason: error.localizedDescription, retryable: true)
        }
    }

    // MARK: - Watchdog & Helpers

    private func armWatchdog(step: WatchFaceTransferStep, message: String) {
        watchdogTask?.cancel()
        let timeout = stageTimeoutSeconds
        watchdogTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
            guard !Task.isCancelled, let self, self.job != nil else { return }
            self.onCancelPendingData?()
            self.fail(step: step, reason: message, retryable: true)
        }
    }

    private func updateProgress(
        step: WatchFaceTransferStep,
        progress: Double,
        partsSent: Int,
        totalParts: Int,
        bytesSent: Int,
        totalBytes: Int,
        bps: Double,
        retries: Int,
        detail: String
    ) {
        state = .inProgress(
            step: step,
            progress: progress,
            partsSent: partsSent,
            totalParts: totalParts,
            bytesSent: bytesSent,
            totalBytes: totalBytes,
            bytesPerSecond: bps,
            retryCount: retries,
            detail: detail
        )
    }

    private func fail(step: WatchFaceTransferStep, reason: String, retryable: Bool) {
        watchdogTask?.cancel()
        watchdogTask = nil
        verificationPending = false
        if let active = job {
            recordHistory(job: active, succeeded: false, verified: false, detail: reason)
        }
        job = nil
        state = .failed(step: step, reason: reason, retryable: retryable)
        logger.error(.transfer, "Gagal pada tahap \(step.label): \(reason)")
    }

    private func recordHistory(job: ActiveJob, succeeded: Bool, verified: Bool, detail: String) {
        let entry = InstallHistoryRecord(
            watchFaceRecordID: job.record.id,
            watchFaceTitle: job.record.title,
            watchfaceSlotID: job.watchfaceSlotID,
            targetDeviceName: job.deviceName,
            timestamp: Date(),
            succeeded: succeeded,
            verifiedOnWatch: verified,
            bytesTransferred: job.bytesSent,
            durationSeconds: Date().timeIntervalSince(job.startedAt),
            detailMessage: detail
        )
        onTransferFinished?(entry)
    }

    private func formatThroughput(_ bps: Double) -> String {
        guard bps > 0 else { return "menghitung..." }
        return String(format: "%.1f KB/s", bps / 1024.0)
    }
}
