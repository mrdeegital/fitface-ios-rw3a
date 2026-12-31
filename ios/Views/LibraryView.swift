import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var library: WatchFaceLibraryStore

    let onSelectForInstall: (WatchFaceRecord) -> Void
    let onOpenImport: () -> Void

    @State private var segment: LibrarySegment = .all
    @State private var searchText = ""
    @State private var pendingDelete: WatchFaceRecord?

    enum LibrarySegment: String, CaseIterable, Identifiable {
        case all = "Semua"
        case favorites = "Favorit"
        case history = "Riwayat"

        var id: String { rawValue }
    }

    private var filteredFaces: [WatchFaceRecord] {
        library.watchFaces.filter { face in
            if segment == .favorites && !face.isFavorite { return false }
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if q.isEmpty { return true }
            return face.title.localizedCaseInsensitiveContains(q)
                || face.fileName.localizedCaseInsensitiveContains(q)
                || face.watchfaceID.localizedCaseInsensitiveContains(q)
        }
    }

    private let gridColumns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("Kategori", selection: $segment) {
                        ForEach(LibrarySegment.allCases) { s in
                            Text(s.rawValue).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)

                    if segment == .history {
                        historySection
                    } else {
                        facesGridSection
                    }
                }
                .padding(.vertical, 12)
            }
            .background(TVATheme.oledBlack.ignoresSafeArea())
            .navigationTitle("Library")
            .searchable(text: $searchText, prompt: "Cari watch face atau ID...")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        onOpenImport()
                    } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                    .accessibilityLabel("Impor Watch Face")
                }
            }
            .confirmationDialog(
                "Hapus watch face dari Library lokal?",
                isPresented: Binding(
                    get: { pendingDelete != nil },
                    set: { if !$0 { pendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let item = pendingDelete {
                    Button("Hapus \"\(item.title)\"", role: .destructive) {
                        library.delete(item)
                        pendingDelete = nil
                    }
                }
                Button("Batal", role: .cancel) { pendingDelete = nil }
            }
        }
    }

    // MARK: - Watch Face Collection Grid

    private var facesGridSection: some View {
        Group {
            if filteredFaces.isEmpty {
                TVACard {
                    VStack(spacing: 10) {
                        Image(systemName: segment == .favorites ? "star.slash" : "applewatch.watchface")
                            .font(.largeTitle)
                            .foregroundStyle(TVATheme.muted)
                        Text(segment == .favorites ? "Belum ada watch face favorit." : "Library watch face kosong.")
                            .font(.headline)
                            .foregroundStyle(TVATheme.cream)
                        Text("Impor file `.bin` atau `.face` Redmi Watch 3 Active dari aplikasi Files iPhone.")
                            .font(.caption)
                            .foregroundStyle(TVATheme.muted)
                            .multilineTextAlignment(.center)
                        Button {
                            onOpenImport()
                        } label: {
                            Label("Impor dari Files", systemImage: "folder.badge.plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(TVATheme.amber)
                        .foregroundStyle(.black)
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                }
                .padding(.horizontal, 16)
            } else {
                LazyVGrid(columns: gridColumns, spacing: 14) {
                    ForEach(filteredFaces) { record in
                        watchFaceCard(record)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func watchFaceCard(_ record: WatchFaceRecord) -> some View {
        VStack(spacing: 10) {
            ZStack(alignment: .topTrailing) {
                WatchBezelPreview(
                    image: library.previewImage(for: record),
                    fallbackTitle: record.title,
                    width: 110
                )
                .padding(.top, 4)
                .frame(maxWidth: .infinity)

                Button {
                    Haptics.selection()
                    library.toggleFavorite(record)
                } label: {
                    Image(systemName: record.isFavorite ? "star.fill" : "star")
                        .font(.subheadline)
                        .foregroundStyle(record.isFavorite ? TVATheme.amber : TVATheme.muted)
                        .padding(6)
                        .background(TVATheme.oledBlack.opacity(0.72), in: Circle())
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(record.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(TVATheme.cream)
                    .lineLimit(2)

                HStack {
                    StatusPill(record.format.shortBadge, color: record.format.isDirectBLECompatible ? TVATheme.amber : TVATheme.danger)
                    Spacer()
                    Text(record.formattedSize)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(TVATheme.muted)
                }

                if let installedAt = record.lastInstalledAt {
                    Text("Dipasang \(installedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(TVATheme.success)
                } else {
                    Text("ID \(record.watchfaceID)")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(TVATheme.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                Button {
                    Haptics.impact(.light)
                    onSelectForInstall(record)
                } label: {
                    Text(record.lastInstalledAt == nil ? "Install" : "Reinstall")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(TVATheme.amber)
                .foregroundStyle(.black)

                Menu {
                    ShareLink(item: library.fileURL(for: record)) {
                        Label("Bagikan File .bin", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        library.toggleFavorite(record)
                    } label: {
                        Label(record.isFavorite ? "Hapus dari Favorit" : "Tandai Favorit", systemImage: record.isFavorite ? "star.slash" : "star")
                    }
                    Button(role: .destructive) {
                        pendingDelete = record
                    } label: {
                        Label("Hapus File Lokal", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(TVATheme.cream)
                        .padding(6)
                }
            }
        }
        .padding(12)
        .background(TVATheme.charcoal, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(record.isFavorite ? TVATheme.amber.opacity(0.45) : TVATheme.hairline, lineWidth: 0.9)
        )
    }

    // MARK: - Installation History Section

    private var historySection: some View {
        VStack(spacing: 12) {
            if library.installHistory.isEmpty {
                TVACard {
                    VStack(spacing: 8) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.largeTitle)
                            .foregroundStyle(TVATheme.muted)
                        Text("Belum ada riwayat instalasi BLE.")
                            .font(.headline)
                            .foregroundStyle(TVATheme.cream)
                        Text("Setiap percobaan transfer watch face langsung ke Redmi Watch 3 Active dicatat otomatis di Core Data.")
                            .font(.caption)
                            .foregroundStyle(TVATheme.muted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                }
            } else {
                HStack {
                    Text("\(library.installHistory.count) catatan instalasi")
                        .font(.caption)
                        .foregroundStyle(TVATheme.muted)
                    Spacer()
                    Button("Bersihkan Riwayat", role: .destructive) {
                        library.clearHistory()
                    }
                    .font(.caption)
                }

                ForEach(library.installHistory) { entry in
                    TVACard {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(entry.watchFaceTitle)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(TVATheme.cream)
                                Spacer()
                                StatusPill(
                                    entry.succeeded ? (entry.verifiedOnWatch ? "Verified" : "Terkirim") : "Gagal",
                                    color: entry.succeeded ? TVATheme.success : TVATheme.danger,
                                    icon: entry.succeeded ? "checkmark.circle.fill" : "xmark.circle.fill"
                                )
                            }

                            Text("\(entry.targetDeviceName) • ID \(entry.watchfaceSlotID) • \(String(format: "%.1f", entry.durationSeconds))s")
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(TVATheme.amber)

                            Text(entry.detailMessage)
                                .font(.caption)
                                .foregroundStyle(TVATheme.muted)

                            Text(entry.timestamp.formatted(date: .abbreviated, time: .standard))
                                .font(.caption2)
                                .foregroundStyle(TVATheme.muted.opacity(0.8))
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
    }
}
