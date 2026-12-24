import SwiftUI

struct WatchFacesView: View {
    @EnvironmentObject private var bleManager: BLEWatchManager
    @EnvironmentObject private var store: WatchFaceStore

    let onRequestOpenDeviceTab: () -> Void

    @State private var filter: GalleryFilter = .all
    @State private var selectedItem: WatchFaceItem?
    @State private var searchText = ""

    enum GalleryFilter: String, CaseIterable, Identifiable {
        case all = "Semua"
        case tva = "TVA Loki"
        case bin = "V3 .bin"
        case photo = "Photo-Dial"

        var id: String { rawValue }
    }

    private var filteredItems: [WatchFaceItem] {
        store.items.filter { item in
            let matchesFilter: Bool
            switch filter {
            case .all: matchesFilter = true
            case .tva: matchesFilter = item.source == .bundledTVA || item.tags.contains("TVA Loki")
            case .bin: matchesFilter = item.format == .xiaomiV3Bin || item.format == .xiaomiV2Bin
            case .photo: matchesFilter = item.format == .miFitnessPhotoDial
            }

            let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchesSearch = trimmed.isEmpty
                || item.title.localizedCaseInsensitiveContains(trimmed)
                || item.subtitle.localizedCaseInsensitiveContains(trimmed)

            return matchesFilter && matchesSearch
        }
    }

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("Filter", selection: $filter) {
                        ForEach(GalleryFilter.allCases) { f in
                            Text(f.rawValue).tag(f)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)

                    if filteredItems.isEmpty {
                        TVACard {
                            VStack(spacing: 10) {
                                Image(systemName: "applewatch.slash")
                                    .font(.largeTitle)
                                    .foregroundStyle(TVATheme.mutedText)
                                Text("Belum ada watch face di kategori ini.")
                                    .font(.headline)
                                    .foregroundStyle(TVATheme.cream)
                                Text("Impor file `.bin`, `.face`, atau gambar PNG `240×280` melalui tab Import.")
                                    .font(.caption)
                                    .foregroundStyle(TVATheme.mutedText)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                        }
                        .padding(.horizontal, 16)
                    } else {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(filteredItems) { item in
                                Button {
                                    selectedItem = item
                                } label: {
                                    watchFaceCard(item)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.vertical, 12)
            }
            .background(TVATheme.background.ignoresSafeArea())
            .navigationTitle("Watch Faces")
            .searchable(text: $searchText, prompt: "Cari watch face...")
            .sheet(item: $selectedItem) { item in
                WatchFaceDetailSheet(
                    item: item,
                    onRequestOpenDeviceTab: {
                        selectedItem = nil
                        onRequestOpenDeviceTab()
                    }
                )
                .environmentObject(bleManager)
                .environmentObject(store)
            }
        }
    }

    private func watchFaceCard(_ item: WatchFaceItem) -> some View {
        VStack(spacing: 10) {
            WatchBezelPreview(
                image: store.previewImage(for: item),
                fallbackTitle: item.title,
                width: 112
            )
            .padding(.top, 4)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(TVATheme.cream)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack {
                    StatusPill(
                        item.format.shortBadge,
                        color: item.format == .xiaomiV3Bin ? TVATheme.amber : TVATheme.success
                    )
                    Spacer()
                    Text(item.formattedSize)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(TVATheme.mutedText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(TVATheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(item.source == .bundledTVA ? TVATheme.amber.opacity(0.45) : TVATheme.border, lineWidth: 0.9)
        )
    }
}

// MARK: - Watch Face Detail & Install Sheet

private struct WatchFaceDetailSheet: View {
    @EnvironmentObject private var bleManager: BLEWatchManager
    @EnvironmentObject private var store: WatchFaceStore
    @Environment(\.dismiss) private var dismiss

    let item: WatchFaceItem
    let onRequestOpenDeviceTab: () -> Void

    @State private var showInstallConfirmation = false
    @State private var showDeleteConfirmation = false
    @State private var photoSaveMessage: String?
    @State private var photoSaveIsError = false
    @State private var isSavingPhoto = false

    private var liveReport: WatchFaceValidationReport? {
        if let cached = item.validationReport { return cached }
        if let data = try? store.loadBinaryData(for: item) {
            return WatchFaceValidator.validate(data: data, fileName: item.fileName)
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    WatchBezelPreview(
                        image: store.previewImage(for: item),
                        fallbackTitle: item.title,
                        width: 186,
                        showHardwareSpecs: true
                    )
                    .padding(.top, 8)

                    VStack(spacing: 6) {
                        Text(item.title)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(TVATheme.cream)
                            .multilineTextAlignment(.center)
                        Text(item.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(TVATheme.mutedText)
                            .multilineTextAlignment(.center)
                        HStack(spacing: 8) {
                            StatusPill(item.format.shortBadge, color: TVATheme.amber)
                            StatusPill(item.source.label, color: TVATheme.cream.opacity(0.85))
                            StatusPill(item.formattedSize, color: TVATheme.mutedText)
                        }
                        .padding(.top, 4)
                    }

                    if bleManager.transferStage != .idle && item.format == .xiaomiV3Bin {
                        transferStatusBox
                    }

                    installActionCard

                    if let report = liveReport {
                        validationChecklistCard(report)
                    }

                    if item.source == .importedFiles {
                        Button(role: .destructive) {
                            showDeleteConfirmation = true
                        } label: {
                            Label("Hapus dari Galeri Lokal", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(16)
            }
            .background(TVATheme.background.ignoresSafeArea())
            .navigationTitle("Detail Watch Face")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Selesai") { dismiss() }
                }
            }
            .confirmationDialog(
                "Kirim Watch Face via Direct BLE?",
                isPresented: $showInstallConfirmation,
                titleVisibility: .visible
            ) {
                Button("Kirim ke Redmi Watch 3 Active") {
                    if let data = try? store.loadBinaryData(for: item) {
                        bleManager.installWatchFace(item: item, binaryData: data)
                    }
                }
                Button("Batal", role: .cancel) {}
            } message: {
                Text("File \(item.fileName) (\(item.formattedSize), SHA-256: \(item.sha256Hex.prefix(12))) akan dikirim sebagai Watch Face (TYPE_WATCHFACE=16). Pastikan baterai jam > 20% dan jangan matikan Bluetooth selama proses.")
            }
            .confirmationDialog(
                "Hapus watch face ini dari penyimpanan lokal?",
                isPresented: $showDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Hapus", role: .destructive) {
                    store.delete(item)
                    dismiss()
                }
                Button("Batal", role: .cancel) {}
            }
        }
    }

    private var transferStatusBox: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Status Transfer BLE")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(TVATheme.amber)
                    Spacer()
                    if bleManager.transferStage.isActive {
                        Button("Batal", role: .destructive) {
                            bleManager.cancelTransfer()
                        }
                        .font(.caption.weight(.semibold))
                    }
                }
                ProgressView(value: bleManager.transferStage.progressFraction)
                    .tint(TVATheme.amber)
                Text(bleManager.transferStage.statusText)
                    .font(.caption)
                    .foregroundStyle(TVATheme.cream)
            }
        }
    }

    private var installActionCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 12) {
                if item.format == .xiaomiV3Bin {
                    Text("Instalasi Langsung BLE (Xiaomi V1)")
                        .font(.headline)
                        .foregroundStyle(TVATheme.cream)

                    if bleManager.connectionState == .authenticated {
                        Button {
                            showInstallConfirmation = true
                        } label: {
                            Label("Pasang ke Redmi Watch 3 Active", systemImage: "arrow.down.to.line.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(TVATheme.amber)
                        .foregroundStyle(.black)
                        .disabled(bleManager.transferStage.isActive || (liveReport?.isSafeToTransferOverBLE != true))
                    } else {
                        Text("Status jam saat ini: \(bleManager.connectionState.rawValue). Hubungkan dan lakukan Autentikasi Xiaomi V1 di tab Device untuk mengirim file `.bin` langsung via BLE.")
                            .font(.caption)
                            .foregroundStyle(TVATheme.mutedText)

                        Button {
                            onRequestOpenDeviceTab()
                        } label: {
                            Label("Buka Tab Device untuk Hubungkan", systemImage: "applewatch.radiowaves.left.and.right")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(TVATheme.burntOrange)
                    }

                    ShareLink(item: store.fileURL(for: item)) {
                        Label("Ekspor / Bagikan File .bin", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Text("Catatan Transparansi: Transfer langsung `.bin` menggunakan protokol Xiaomi BLE V1 (CMD 4:4 + 22:0 + 0x0055) sesuai audit Gadgetbridge dan memerlukan pengujian langsung pada perangkat fisik iPhone 12 + Redmi Watch 3 Active Anda.")
                        .font(.caption2)
                        .foregroundStyle(TVATheme.mutedText)
                } else if item.format == .miFitnessPhotoDial {
                    Text("Pasang Resmi via Mi Fitness (0% Risiko)")
                        .font(.headline)
                        .foregroundStyle(TVATheme.cream)

                    Text("Simpan gambar 240×280 pixel-perfect ini ke iPhone Photos, lalu buka Mi Fitness → Perangkat → Tampilan Jam → Khusus / Foto. Tidak memerlukan Auth Key dan tidak mengganggu pairing Mi Fitness.")
                        .font(.caption)
                        .foregroundStyle(TVATheme.mutedText)

                    Button {
                        Task { await saveToPhotos() }
                    } label: {
                        Label(
                            isSavingPhoto ? "Menyimpan..." : "Simpan ke iPhone Photos (Untuk Mi Fitness)",
                            systemImage: "photo.badge.arrow.down.fill"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(TVATheme.amber)
                    .foregroundStyle(.black)
                    .disabled(isSavingPhoto)

                    ShareLink(item: store.fileURL(for: item)) {
                        Label("Bagikan Gambar PNG", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    if let msg = photoSaveMessage {
                        Label(msg, systemImage: photoSaveIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(photoSaveIsError ? TVATheme.danger : TVATheme.success)
                    }
                }
            }
        }
    }

    private func validationChecklistCard(_ report: WatchFaceValidationReport) -> some View {
        TVACard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Validasi Kompatibilitas & Safety Gate")
                    .font(.headline)
                    .foregroundStyle(TVATheme.cream)

                ForEach(report.checks) { check in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: check.passed ? "checkmark.circle.fill" : (check.severity == .warning ? "exclamationmark.triangle.fill" : "xmark.octagon.fill"))
                            .foregroundStyle(check.passed ? TVATheme.success : (check.severity == .warning ? TVATheme.warning : TVATheme.danger))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(check.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(TVATheme.cream)
                            Text(check.detail)
                                .font(.caption2)
                                .foregroundStyle(TVATheme.mutedText)
                        }
                    }
                }

                Divider().overlay(TVATheme.border)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Watch Face ID: \(item.watchfaceID)")
                    Text("SHA-256: \(report.sha256Hex.prefix(32))...")
                    Text("MD5: \(report.md5Hex)")
                }
                .font(.system(.caption2, design: .monospaced))
                .foregroundStyle(TVATheme.mutedText)
            }
        }
    }

    private func saveToPhotos() async {
        isSavingPhoto = true
        photoSaveMessage = nil
        photoSaveIsError = false
        defer { isSavingPhoto = false }

        do {
            let data = try store.loadBinaryData(for: item)
            try await PhotoLibraryExporter.savePNGToPhotos(data)
            photoSaveMessage = "Tersimpan di iPhone Photos! Buka aplikasi Mi Fitness → Tampilan Jam → Khusus/Foto untuk memasangnya."
        } catch {
            photoSaveIsError = true
            photoSaveMessage = error.localizedDescription
        }
    }
}
