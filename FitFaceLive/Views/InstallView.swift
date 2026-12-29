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

    private var selectedRecord: WatchFaceRecord? {
        if let id = selectedFaceID, let found = library.watchFaces.first(where: { $0.id == id }) {
            return found
        }
        return library.watchFaces.first
    }

    private var isReadyToStartInstall: Bool {
        selectedRecord != nil
            && selectedRecord?.format.isDirectBLECompatible == true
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
                    Text("File \(record.fileName) (\(record.formattedSize), ID \(record.watchfaceID)) akan dikirim langsung ke \(deviceManager.telemetry.peripheralName) melalui kanal TYPE_WATCHFACE (16) pada 0x0055. Pastikan baterai jam > 20% dan layar tetap dekat iPhone.")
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
                        if retryable {
                            Text("Anda dapat memeriksa tab Diagnostics lalu menekan tombol Coba Lagi di bawah.")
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
        if case .failed = deviceManager.transferState { return "Coba Lagi Install via BLE" }
        if case .completed = deviceManager.transferState { return "Install Ulang via BLE" }
        return "Install ke Redmi Watch 3 Active"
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
