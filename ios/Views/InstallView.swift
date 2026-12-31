import SwiftUI

/// Dedicated Direct-BLE Watch Face Installation Studio (Primary Feature — Independent of Mi Fitness).
struct InstallView: View {
    @EnvironmentObject private var deviceManager: WatchDeviceManager
    @EnvironmentObject private var library: WatchFaceLibraryStore

    @Binding var selectedFaceID: UUID?
    let onOpenHome: () -> Void
    let onOpenImport: () -> Void
    let onOpenDiagnostics: () -> Void

    @State private var showConfirmDialog = false
    @State private var pendingDeleteAndInstall: (face: InstalledWatchFaceSummary, target: WatchFaceRecord)?
    @State private var pendingStandaloneDelete: InstalledWatchFaceSummary?

    private var selectedRecord: WatchFaceRecord? {
        if let id = selectedFaceID, let found = library.watchFaces.first(where: { $0.id == id }) {
            return found
        }
        return library.watchFaces.first
    }

    private var isReadyToStartInstall: Bool {
        selectedRecord != nil
            && selectedRecord?.format.isDirectBLECompatible == true
            && deviceManager.activeProtocolAdapter.supportsDirectWatchFaceInstall
            && deviceManager.connectionState == .authenticatedReady
            && deviceManager.telemetry.hasDataUploadChar
            && !deviceManager.transferState.isActive
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    facePickerCard

                    if let record = selectedRecord {
                        previewAndSpecsCard(record)
                        preflightChecklistCard(record)
                        if deviceManager.connectionState.isConnected {
                            onWatchSlotsCard(record)
                        }
                        transferProgressAndActionCard(record)
                    } else {
                        emptyLibraryCard
                    }
                }
                .padding(16)
            }
            .background(TVATheme.oledBlack.ignoresSafeArea())
            .navigationTitle("Install")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        onOpenDiagnostics()
                    } label: {
                        Image(systemName: "terminal")
                    }
                    .accessibilityLabel("Lihat Log Transfer")
                }
            }
            .confirmationDialog(
                "Mulai Direct BLE Transfer?",
                isPresented: $showConfirmDialog,
                titleVisibility: .visible
            ) {
                if let record = selectedRecord {
                    Button("Install \"\(record.title)\" ke Jam") {
                        Haptics.impact(.medium)
                        deviceManager.installWatchFace(record)
                    }
                }
                Button("Batal", role: .cancel) {}
            } message: {
                if let record = selectedRecord {
                    Text("File \(record.fileName) (\(record.formattedSize), ID \(record.watchfaceID)) akan dikirim langsung ke \(deviceManager.telemetry.peripheralName) melalui kanal TYPE_WATCHFACE (16) pada 0x0055. FitFace akan membaca daftar face jam (CMD 4:0) terlebih dahulu sebelum CMD 4:4.")
                }
            }
            .confirmationDialog(
                "Hapus 1 Watch Face Custom & Lanjut Install?",
                isPresented: Binding(
                    get: { pendingDeleteAndInstall != nil },
                    set: { if !$0 { pendingDeleteAndInstall = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let action = pendingDeleteAndInstall {
                    Button("Hapus \"\(action.face.name)\" lalu Install \"\(action.target.title)\"", role: .destructive) {
                        Haptics.impact(.medium)
                        deviceManager.deleteCustomWatchFaceAndInstall(
                            faceToDelete: action.face,
                            targetRecord: action.target
                        )
                        pendingDeleteAndInstall = nil
                    }
                }
                Button("Batal", role: .cancel) { pendingDeleteAndInstall = nil }
            } message: {
                if let action = pendingDeleteAndInstall {
                    Text("Hanya watch face custom \"\(action.face.name)\" (ID \(action.face.id), canDelete=true) yang akan dihapus\(action.face.isActive ? " (jam akan dialihkan dulu ke face bawaan pabrik)" : ""). Watch face bawaan pabrik (canDelete=false) tetap aman.")
                }
            }
            .confirmationDialog(
                "Hapus watch face custom dari jam?",
                isPresented: Binding(
                    get: { pendingStandaloneDelete != nil },
                    set: { if !$0 { pendingStandaloneDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let face = pendingStandaloneDelete {
                    Button("Hapus \"\(face.name)\"", role: .destructive) {
                        deviceManager.deleteUserWatchFaceOnWatch(face)
                        pendingStandaloneDelete = nil
                    }
                }
                Button("Batal", role: .cancel) { pendingStandaloneDelete = nil }
            } message: {
                if let face = pendingStandaloneDelete {
                    Text("Watch face custom \"\(face.name)\" (ID \(face.id)) akan dihapus dari smartwatch\(face.isActive ? " setelah dialihkan sementara ke face bawaan pabrik" : ""). Face bawaan pabrik tidak akan tersentuh.")
                }
            }
        }
    }

    // MARK: - Watch Face Selector

    private var facePickerCard: some View {
        TVACard {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("WATCH FACE TERPILIH")
                        .font(.system(.caption2, design: .monospaced).weight(.bold))
                        .foregroundStyle(TVATheme.amber)
                    Text(selectedRecord?.title ?? "Belum ada file di Library")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(TVATheme.cream)
                }
                Spacer()
                if !library.watchFaces.isEmpty {
                    Menu {
                        ForEach(library.watchFaces) { item in
                            Button {
                                Haptics.selection()
                                selectedFaceID = item.id
                                deviceManager.transferEngine.resetState()
                            } label: {
                                Label(item.title, systemImage: item.id == selectedRecord?.id ? "checkmark" : "applewatch.watchface")
                            }
                        }
                    } label: {
                        Label("Ganti", systemImage: "chevron.up.chevron.down")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .disabled(deviceManager.transferState.isActive)
                }
            }
        }
    }

    // MARK: - Preview & File Details

    private func previewAndSpecsCard(_ record: WatchFaceRecord) -> some View {
        TVACard {
            VStack(spacing: 14) {
                WatchBezelPreview(
                    image: library.previewImage(for: record),
                    fallbackTitle: record.title,
                    width: 184,
                    showSpecCaption: true
                )

                HStack(spacing: 8) {
                    StatusPill(record.format.shortBadge, color: TVATheme.amber)
                    StatusPill(record.formattedSize, color: TVATheme.cream.opacity(0.9))
                    StatusPill("ID \(record.watchfaceID)", color: TVATheme.muted)
                }

                Text("SHA-256: \(record.sha256Hex.prefix(24))...")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(TVATheme.muted)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Pre-Flight Checklist

    private func preflightChecklistCard(_ record: WatchFaceRecord) -> some View {
        TVACard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Pre-Flight Checklist (Direct BLE)")
                    .font(.headline)
                    .foregroundStyle(TVATheme.cream)

                checklistRow(
                    ok: record.format.isDirectBLECompatible,
                    title: "Format Xiaomi V3 RW3A & Safety Gate",
                    detail: record.validationSummary.isEmpty ? "Tervalidasi V3 240×280, bukan OTA firmware." : record.validationSummary
                )
                checklistRow(
                    ok: deviceManager.connectionState.isConnected,
                    title: "Koneksi Bluetooth CoreBluetooth",
                    detail: deviceManager.connectionState.isConnected
                        ? "Terhubung ke \(deviceManager.telemetry.peripheralName) (MTU \(deviceManager.telemetry.negotiatedWriteMTU) B)."
                        : "Belum terhubung — hubungkan Redmi Watch 3 Active di tab Home."
                )
                checklistRow(
                    ok: deviceManager.connectionState == .authenticatedReady || deviceManager.connectionState == .transferring,
                    title: "Autentikasi Xiaomi BLE V1 (AES-128-CCM)",
                    detail: (deviceManager.connectionState == .authenticatedReady || deviceManager.connectionState == .transferring)
                        ? "Sesi terenkripsi aktif."
                        : "Membutuhkan Xiaomi Auth Key 32-hex di Keychain & autentikasi aktif."
                )
                checklistRow(
                    ok: deviceManager.telemetry.hasDataUploadChar,
                    title: "Kanal Mass Data Upload (0x0055)",
                    detail: deviceManager.telemetry.hasDataUploadChar
                        ? "Karakteristik 0x0055 terdeteksi siap menerima paket watch face."
                        : "Menunggu penemuan karakteristik 0x0055 dari jam."
                )

                if !deviceManager.connectionState.isConnected || deviceManager.connectionState == .connectedUnauthenticated {
                    Button {
                        onOpenHome()
                    } label: {
                        Label("Buka Home untuk Hubungkan & Autentikasi", systemImage: "applewatch.radiowaves.left.and.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .padding(.top, 4)
                }
            }
        }
    }

    // MARK: - On-Watch Face Slot Inventory (Pre-Flight CMD 4:0)

    private func onWatchSlotsCard(_ record: WatchFaceRecord) -> some View {
        let faces = deviceManager.telemetry.installedWatchFaces
        let customFaces = deviceManager.telemetry.customWatchFaces
        let maxSlots = RedmiWatch3ActiveSpec.maxCustomWatchFaceSlots
        let isCustomFull = customFaces.count >= maxSlots

        return TVACard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Watch Face di Jam (\(faces.count) item)")
                            .font(.headline)
                            .foregroundStyle(TVATheme.cream)
                        Text("Slot Custom: \(customFaces.count)/\(maxSlots) • Bawaan Pabrik: \(deviceManager.telemetry.factoryWatchFaces.count) (dilindungi)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(isCustomFull ? TVATheme.warning : TVATheme.muted)
                    }
                    Spacer()
                    if isCustomFull {
                        StatusPill("Slot Penuh", color: TVATheme.warning)
                    }
                    if deviceManager.connectionState == .authenticatedReady {
                        Button {
                            deviceManager.refreshWatchStatus()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(TVATheme.amber)
                        .accessibilityLabel("Segarkan daftar watch face jam")
                    }
                }

                if faces.isEmpty {
                    Text("Daftar face di jam akan dibaca otomatis via CMD 4:0 sebelum instalasi CMD 4:4 dikirim.")
                        .font(.caption)
                        .foregroundStyle(TVATheme.muted)
                } else {
                    ForEach(faces) { face in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(face.name)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(TVATheme.cream)
                                    if face.isActive {
                                        StatusPill("Aktif", color: TVATheme.amber)
                                    }
                                    if face.id == record.watchfaceID {
                                        StatusPill("ID Sama", color: TVATheme.warning)
                                    }
                                    StatusPill(
                                        face.canDelete ? "Custom" : "Bawaan",
                                        color: face.canDelete ? TVATheme.success : TVATheme.muted
                                    )
                                }
                                Text("ID: \(face.id) • canDelete=\(face.canDelete ? "true" : "false")")
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundStyle(TVATheme.muted)
                            }
                            Spacer()
                            if face.canDelete {
                                Button(role: .destructive) {
                                    pendingStandaloneDelete = face
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(deviceManager.transferState.isActive)
                            } else {
                                Image(systemName: "lock.fill")
                                    .font(.caption)
                                    .foregroundStyle(TVATheme.muted)
                                    .accessibilityLabel("Bawaan pabrik dilindungi")
                            }
                        }
                        .padding(9)
                        .background(TVATheme.charcoalElevated, in: RoundedRectangle(cornerRadius: 10))
                    }
                }

                if isCustomFull && !customFaces.isEmpty {
                    Text("Slot custom penuh (\(customFaces.count)/\(maxSlots)). Hapus 1 face custom sebelum install agar CMD 4:4 tidak ditolak jam. Face bawaan pabrik (canDelete=false) tidak dapat dihapus.")
                        .font(.caption2)
                        .foregroundStyle(TVATheme.warning)
                }
            }
        }
    }

    // MARK: - Transfer Progress, Stepper, and Primary Install CTA

    private func transferProgressAndActionCard(_ record: WatchFaceRecord) -> some View {
        TVACard {
            VStack(alignment: .leading, spacing: 14) {
                Text("Direct BLE Transfer Engine")
                    .font(.headline)
                    .foregroundStyle(TVATheme.cream)

                // Live Transfer State Box
                switch deviceManager.transferState {
                case .idle:
                    Text("Siap mengirim langsung dari penyimpanan lokal iPhone ke Redmi Watch 3 Active tanpa membuka Mi Fitness.")
                        .font(.caption)
                        .foregroundStyle(TVATheme.muted)

                case let .slotFullConfirmationRequired(targetRecord, customFaces, maxSlots, reason):
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Slot Custom Penuh (\(customFaces.count)/\(maxSlots)) — Konfirmasi Diperlukan", systemImage: "externaldrive.badge.exclamationmark")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(TVATheme.warning)

                        Text(reason)
                            .font(.caption)
                            .foregroundStyle(TVATheme.cream)

                        ForEach(customFaces) { face in
                            Button(role: .destructive) {
                                pendingDeleteAndInstall = (face: face, target: targetRecord)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Hapus \"\(face.name)\" & Lanjut Install")
                                            .font(.caption.weight(.semibold))
                                        Text("ID \(face.id)\(face.isActive ? " • Aktif (akan dialihkan ke bawaan dulu)" : " • Custom")")
                                            .font(.system(.caption2, design: .monospaced))
                                    }
                                    Spacer()
                                    Image(systemName: "trash.circle.fill")
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(TVATheme.burntOrange)
                        }

                        Button {
                            Haptics.impact(.light)
                            deviceManager.installWatchFace(targetRecord, allowProceedWhenSlotsFull: true)
                        } label: {
                            Label("Tetap Coba Kirim CMD 4:4 Tanpa Hapus", systemImage: "arrow.right.circle")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(12)
                    .background(TVATheme.warning.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))

                case let .inProgress(step, progress, partsSent, totalParts, bytesSent, totalBytes, bps, retries, detail):
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(step.label)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(TVATheme.amber)
                            Spacer()
                            Text("\(Int((progress * 100).rounded()))%")
                                .font(.system(.subheadline, design: .monospaced).weight(.bold))
                                .foregroundStyle(TVATheme.cream)
                        }

                        ProgressView(value: progress)
                            .tint(TVATheme.amber)

                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(TVATheme.cream)

                        HStack(spacing: 12) {
                            if totalParts > 0 {
                                Text("Paket: \(partsSent)/\(totalParts)")
                            }
                            Text("Data: \(ByteCountFormatter.string(fromByteCount: Int64(bytesSent), countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: Int64(totalBytes), countStyle: .file))")
                            if bps > 0 {
                                Text(String(format: "%.1f KB/s", bps / 1024.0))
                            }
                            if retries > 0 {
                                Text("Retry: \(retries)")
                                    .foregroundStyle(TVATheme.warning)
                            }
                        }
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(TVATheme.muted)

                        stepPipelineView(activeStep: step, failed: false)
                    }

                case let .completed(title, wfID, verified, duration):
                    VStack(alignment: .leading, spacing: 8) {
                        Label(
                            verified ? "Watch Face Terpasang & Terverifikasi di Jam!" : "Transfer & Perintah Aktivasi Selesai",
                            systemImage: "checkmark.seal.fill"
                        )
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(TVATheme.success)

                        Text("\"\(title)\" (ID \(wfID)) selesai dikirim dalam \(String(format: "%.1f", duration)) detik. \(verified ? "ID terkonfirmasi pada daftar watch face jam." : "Periksa layar Redmi Watch 3 Active untuk memastikan tampilan sudah berubah.")")
                            .font(.caption)
                            .foregroundStyle(TVATheme.cream)
                    }
                    .padding(12)
                    .background(TVATheme.success.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))

                case let .failed(step, reason, retryable):
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Transfer Gagal pada \(step.label)", systemImage: "xmark.octagon.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(TVATheme.danger)
                        Text(reason)
                            .font(.caption)
                            .foregroundStyle(TVATheme.cream)

                        if step == .requestSlot, let rawDiag = deviceManager.telemetry.lastRawInstallAckDiagnostic {
                            Text(rawDiag)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(TVATheme.amber)
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                        }

                        if step == .requestSlot, !deviceManager.telemetry.customWatchFaces.isEmpty {
                            Text("Jika ruang/slot custom jam penuh, hapus 1 watch face custom (canDelete=true) lalu coba install ulang:")
                                .font(.caption2)
                                .foregroundStyle(TVATheme.warning)
                            ForEach(deviceManager.telemetry.customWatchFaces) { face in
                                Button(role: .destructive) {
                                    pendingDeleteAndInstall = (face: face, target: record)
                                } label: {
                                    Label("Hapus \"\(face.name)\" (ID \(face.id)) & Coba Lagi", systemImage: "trash")
                                        .font(.caption.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                            }
                        }

                        if retryable {
                            Text("Anda dapat memeriksa tab Diagnostics (raw hex & field 5/9) lalu menekan tombol Coba Lagi di bawah.")
                                .font(.caption2)
                                .foregroundStyle(TVATheme.muted)
                        }
                    }
                    .padding(12)
                    .background(TVATheme.danger.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))

                case .cancelled:
                    Label("Transfer dibatalkan. Smartwatch tetap aman pada watch face sebelumnya.", systemImage: "hand.raised.fill")
                        .font(.caption)
                        .foregroundStyle(TVATheme.warning)
                }

                // Primary Action Buttons
                if deviceManager.transferState.isActive {
                    Button(role: .destructive) {
                        Haptics.impact(.rigid)
                        deviceManager.cancelTransfer()
                    } label: {
                        Label("Batalkan Transfer", systemImage: "xmark.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(TVATheme.danger)
                } else {
                    Button {
                        showConfirmDialog = true
                    } label: {
                        Label(
                            buttonTitleForCurrentState,
                            systemImage: "arrow.down.to.line.circle.fill"
                        )
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(TVATheme.amber)
                    .foregroundStyle(.black)
                    .disabled(!isReadyToStartInstall)
                }
            }
        }
    }

    private var buttonTitleForCurrentState: String {
        if !deviceManager.activeProtocolAdapter.supportsDirectWatchFaceInstall {
            return "Adapter \(deviceManager.selectedWatchProfile.marketingName) Masih Stub Eksperimental"
        }
        if case .failed = deviceManager.transferState { return "Coba Lagi Install via BLE" }
        if case .completed = deviceManager.transferState { return "Install Ulang via BLE" }
        return "Install ke \(deviceManager.selectedWatchProfile.marketingName)"
    }

    private func stepPipelineView(activeStep: WatchFaceTransferStep, failed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(WatchFaceTransferStep.allCases, id: \.rawValue) { step in
                let isDone = step.rawValue < activeStep.rawValue
                let isCurrent = step == activeStep
                HStack(spacing: 8) {
                    Image(systemName: isDone ? "checkmark.circle.fill" : (isCurrent ? (failed ? "xmark.circle.fill" : "circle.inset.filled") : "circle"))
                        .font(.caption)
                        .foregroundStyle(isDone ? TVATheme.success : (isCurrent ? (failed ? TVATheme.danger : TVATheme.amber) : TVATheme.muted.opacity(0.5)))
                    Text(step.label)
                        .font(.caption2)
                        .foregroundStyle(isCurrent ? TVATheme.cream : TVATheme.muted)
                }
            }
        }
        .padding(.top, 4)
    }

    private var emptyLibraryCard: some View {
        TVACard {
            VStack(spacing: 10) {
                Image(systemName: "applewatch.slash")
                    .font(.largeTitle)
                    .foregroundStyle(TVATheme.muted)
                Text("Belum ada watch face di Library")
                    .font(.headline)
                    .foregroundStyle(TVATheme.cream)
                Button {
                    onOpenImport()
                } label: {
                    Label("Impor dari Files", systemImage: "folder.badge.plus")
                }
                .buttonStyle(.borderedProminent)
                .tint(TVATheme.amber)
                .foregroundStyle(.black)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
        }
    }

    private func checklistRow(ok: Bool, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: ok ? "checkmark.circle.fill" : "clock.badge.exclamationmark")
                .foregroundStyle(ok ? TVATheme.success : TVATheme.warning)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(TVATheme.cream)
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(TVATheme.muted)
            }
        }
    }
}
