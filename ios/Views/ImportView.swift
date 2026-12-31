import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ImportView: View {
    @EnvironmentObject private var library: WatchFaceLibraryStore
    @EnvironmentObject private var logger: DiagnosticLogger

    @Binding var incomingFileURL: URL?
    let onImportedAndInstall: (WatchFaceRecord) -> Void
    let onImportedToLibrary: () -> Void

    @State private var showFileImporter = false
    @State private var pickedFileName: String?
    @State private var pickedData: Data?
    @State private var pickedOrigin: WatchFaceOrigin = .importedFiles
    @State private var parsedResult: WatchFaceParser.ParsedWatchFace?
    @State private var customTitle = ""
    @State private var errorMessage: String?

    private var allowedContentTypes: [UTType] {
        var types: [UTType] = [.data, .item]
        if let bin = UTType(filenameExtension: "bin") { types.append(bin) }
        if let face = UTType(filenameExtension: "face") { types.append(face) }
        return types
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    importPickerCard

                    if let errorMessage {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(TVATheme.danger)
                            Text(errorMessage).font(.footnote).foregroundStyle(TVATheme.cream)
                            Spacer()
                        }
                        .padding(12)
                        .background(TVATheme.danger.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
                    }

                    if let parsed = parsedResult, let fileName = pickedFileName {
                        validationPreviewCard(parsed: parsed, fileName: fileName)
                    }

                    compatibilityReferenceCard
                }
                .padding(16)
            }
            .background(TVATheme.oledBlack.ignoresSafeArea())
            .navigationTitle("Import")
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: allowedContentTypes,
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case let .success(urls):
                    if let first = urls.first {
                        loadPickedURL(first, origin: .importedFiles)
                    }
                case let .failure(err):
                    errorMessage = "Gagal membuka aplikasi Files: \(err.localizedDescription)"
                }
            }
            .onAppear {
                consumeIncomingURLIfPresent()
            }
            .onChange(of: incomingFileURL) { _ in
                consumeIncomingURLIfPresent()
            }
        }
    }

    private var importPickerCard: some View {
        TVACard {
            VStack(spacing: 14) {
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 42))
                    .foregroundStyle(TVATheme.amber)

                Text("Impor dari Files iPhone / iCloud Drive")
                    .font(.headline)
                    .foregroundStyle(TVATheme.cream)

                Text("Pilih file watch face `.bin` atau `.face` untuk Redmi Watch 3 Active (`240×280`, format Xiaomi V3). FitFace iOS langsung mendekode preview asli dari binary dan memvalidasi Safety Gate sebelum disimpan.")
                    .font(.caption)
                    .foregroundStyle(TVATheme.muted)
                    .multilineTextAlignment(.center)

                Button {
                    errorMessage = nil
                    showFileImporter = true
                } label: {
                    Label("Pilih File dari Files", systemImage: "doc.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(TVATheme.amber)
                .foregroundStyle(.black)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func validationPreviewCard(parsed: WatchFaceParser.ParsedWatchFace, fileName: String) -> some View {
        let report = parsed.report
        return TVACard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Hasil Parser & Safety Gate")
                        .font(.headline)
                        .foregroundStyle(TVATheme.cream)
                    Spacer()
                    StatusPill(
                        report.isSafeToInstallViaBLE ? "SIAP INSTALL" : "DIBLOKIR",
                        color: report.isSafeToInstallViaBLE ? TVATheme.success : TVATheme.danger,
                        icon: report.isSafeToInstallViaBLE ? "checkmark.shield.fill" : "xmark.octagon.fill"
                    )
                }

                if parsed.embeddedPreviewImage != nil || report.isValid {
                    HStack {
                        Spacer()
                        WatchBezelPreview(
                            image: parsed.embeddedPreviewImage,
                            fallbackTitle: report.detectedName ?? fileName,
                            width: 152,
                            showSpecCaption: true
                        )
                        Spacer()
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("File: \(fileName)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(TVATheme.cream)
                    Text("Format: \(report.format.displayName)")
                        .font(.caption)
                        .foregroundStyle(TVATheme.amber)
                    Text("Ukuran: \(ByteCountFormatter.string(fromByteCount: Int64(report.fileSizeBytes), countStyle: .file)) • SHA-256: \(report.sha256Hex.prefix(16))...")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(TVATheme.muted)
                }

                Divider().overlay(TVATheme.hairline)

                ForEach(report.checks) { check in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: check.passed ? "checkmark.circle.fill" : (check.severity == .warning ? "exclamationmark.triangle.fill" : "xmark.octagon.fill"))
                            .foregroundStyle(check.passed ? TVATheme.success : (check.severity == .warning ? TVATheme.warning : TVATheme.danger))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(check.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(TVATheme.cream)
                            Text(check.detail)
                                .font(.caption2)
                                .foregroundStyle(TVATheme.muted)
                        }
                    }
                }

                if report.isSafeToInstallViaBLE {
                    Divider().overlay(TVATheme.hairline)

                    TextField("Nama di Library...", text: $customTitle)
                        .textFieldStyle(.roundedBorder)

                    Button {
                        saveImported(goDirectlyToInstall: true)
                    } label: {
                        Label("Simpan & Lanjut ke Install BLE", systemImage: "arrow.down.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(TVATheme.amber)
                    .foregroundStyle(.black)

                    Button {
                        saveImported(goDirectlyToInstall: false)
                    } label: {
                        Label("Simpan ke Library Saja", systemImage: "square.grid.2x2")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private var compatibilityReferenceCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Kompatibilitas Format File")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(TVATheme.amber)

                bullet("Didukung: Xiaomi Watchface V3 (`.bin` / `.face`, header `00 00 06 07 00 02 00 01`) dengan thumbnail tertanam `156×182` untuk layar `240×280` Redmi Watch 3 Active (termasuk sample bawaan TVA Loki v5/v4 dan Hello Kitty Tea Party v1).")
                bullet("Share Sheet iOS: Anda juga bisa mengetuk file `.bin` di aplikasi Files → Bagikan → Buka di FitFace iOS.")
                bullet("Diblokir Permanen: Firmware OTA Xiaomi, arsip ZIP/RPK/APK, container Samsung Galaxy Fit3 (FitFace Studio `SM-R390`), Xiaomi V2 (`5A A5`), dan watch face Redmi Watch 3 non-Active (`234×270`).")
            }
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•").foregroundStyle(TVATheme.amber)
            Text(text).font(.caption).foregroundStyle(TVATheme.muted)
        }
    }

    private func consumeIncomingURLIfPresent() {
        guard let url = incomingFileURL else { return }
        incomingFileURL = nil
        loadPickedURL(url, origin: .importedShareSheet)
    }

    private func loadPickedURL(_ url: URL, origin: WatchFaceOrigin) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        do {
            let data = try Data(contentsOf: url)
            let name = url.lastPathComponent
            let parsed = WatchFaceParser.parse(data: data, fileName: name)
            pickedFileName = name
            pickedData = data
            pickedOrigin = origin
            parsedResult = parsed
            customTitle = parsed.report.detectedName ?? (name as NSString).deletingPathExtension
            errorMessage = nil
            logger.info(.parser, "Impor diperiksa (\(name)): format=\(parsed.report.format.shortBadge), valid=\(parsed.report.isValid)")
            Haptics.impact(.light)
        } catch {
            errorMessage = "Tidak dapat membaca file: \(error.localizedDescription)"
            logger.error(.parser, errorMessage ?? "")
        }
    }

    private func saveImported(goDirectlyToInstall: Bool) {
        guard let data = pickedData, let fileName = pickedFileName else { return }
        do {
            let saved = try library.importWatchFace(
                data: data,
                originalFileName: fileName,
                origin: pickedOrigin,
                customTitle: customTitle
            )
            Haptics.notify(.success)
            pickedData = nil
            pickedFileName = nil
            parsedResult = nil
            if goDirectlyToInstall {
                onImportedAndInstall(saved)
            } else {
                onImportedToLibrary()
            }
        } catch {
            errorMessage = error.localizedDescription
            Haptics.notify(.error)
        }
    }
}
