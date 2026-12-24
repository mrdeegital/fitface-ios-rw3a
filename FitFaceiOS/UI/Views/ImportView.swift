import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ImportView: View {
    @EnvironmentObject private var store: WatchFaceStore
    let onImported: () -> Void

    @State private var showFileImporter = false
    @State private var pickedFileName: String?
    @State private var pickedData: Data?
    @State private var validationReport: WatchFaceValidationReport?
    @State private var customTitle: String = ""
    @State private var errorMessage: String?
    @State private var successMessage: String?

    private var allowedTypes: [UTType] {
        var types: [UTType] = [.png, .data]
        if let bin = UTType(filenameExtension: "bin") { types.append(bin) }
        if let face = UTType(filenameExtension: "face") { types.append(face) }
        return types
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    pickerHeroCard

                    if let errorMessage {
                        statusBanner(errorMessage, isError: true)
                    }
                    if let successMessage {
                        statusBanner(successMessage, isError: false)
                    }

                    if let report = validationReport, let fileName = pickedFileName {
                        validationResultCard(report: report, fileName: fileName)
                    }

                    formatGuidanceCard
                }
                .padding(16)
            }
            .background(TVATheme.background.ignoresSafeArea())
            .navigationTitle("Import")
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: allowedTypes,
                allowsMultipleSelection: false
            ) { result in
                handleFileSelection(result)
            }
        }
    }

    private var pickerHeroCard: some View {
        TVACard {
            VStack(spacing: 14) {
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 42))
                    .foregroundStyle(TVATheme.amber)

                Text("Impor dari Aplikasi Files iOS")
                    .font(.headline)
                    .foregroundStyle(TVATheme.cream)

                Text("Pilih file watch face `.bin` / `.face` khusus Redmi Watch 3 Active (V3) atau gambar `.png` `240×280` untuk Mi Fitness Photo-Dial. Setiap file divalidasi header & Safety Gate sebelum disimpan.")
                    .font(.caption)
                    .foregroundStyle(TVATheme.mutedText)
                    .multilineTextAlignment(.center)

                Button {
                    errorMessage = nil
                    successMessage = nil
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

    private func validationResultCard(report: WatchFaceValidationReport, fileName: String) -> some View {
        TVACard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Hasil Validasi File")
                        .font(.headline)
                        .foregroundStyle(TVATheme.cream)
                    Spacer()
                    StatusPill(
                        report.isValid ? "VALID" : "DIBLOKIR",
                        color: report.isValid ? TVATheme.success : TVATheme.danger,
                        systemImage: report.isValid ? "checkmark.shield.fill" : "xmark.octagon.fill"
                    )
                }

                if report.format == .miFitnessPhotoDial, let data = pickedData, let img = UIImage(data: data) {
                    HStack {
                        Spacer()
                        WatchBezelPreview(image: img, fallbackTitle: fileName, width: 144, showHardwareSpecs: true)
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
                        .foregroundStyle(TVATheme.mutedText)
                }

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
                                .foregroundStyle(TVATheme.mutedText)
                        }
                    }
                }

                if report.isValid {
                    Divider().overlay(TVATheme.border)
                    TextField("Nama tampilan di galeri...", text: $customTitle)
                        .textFieldStyle(.roundedBorder)

                    Button {
                        savePickedFile()
                    } label: {
                        Label("Simpan ke Galeri Watch Faces", systemImage: "checkmark.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(TVATheme.success)
                    .foregroundStyle(.black)
                }
            }
        }
    }

    private var formatGuidanceCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Format Kompatibel (Project 1 & 2)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(TVATheme.amber)

                bullet("Xiaomi Watchface V3 (.bin / .face): Magic `00 00 06 07 00 02 00 01`, dikompilasi untuk Redmi Watch 3 Active (`DeviceType=12`, thumbnail `156×182`), ukuran ≤ 2 MiB.")
                bullet("Mi Fitness Photo-Dial (.png): Resolusi tepat `240×280` piksel — 100% aman dipasang lewat Mi Fitness tanpa Auth Key.")
                bullet("Diblokir Otomatis: Firmware OTA Xiaomi, arsip ZIP/RPK/APK, binary Samsung Galaxy Fit3 (SM-R390), dan format V2 (`5A A5`).")
            }
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•").foregroundStyle(TVATheme.amber)
            Text(text).font(.caption).foregroundStyle(TVATheme.mutedText)
        }
    }

    private func statusBanner(_ message: String, isError: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? TVATheme.danger : TVATheme.success)
            Text(message)
                .font(.caption)
                .foregroundStyle(TVATheme.cream)
            Spacer()
        }
        .padding(12)
        .background((isError ? TVATheme.danger : TVATheme.success).opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
    }

    private func handleFileSelection(_ result: Result<[URL], Error>) {
        switch result {
        case let .failure(error):
            errorMessage = "Gagal membuka pemilih file: \(error.localizedDescription)"
        case let .success(urls):
            guard let url = urls.first else { return }
            let didStart = url.startAccessingSecurityScopedResource()
            defer {
                if didStart { url.stopAccessingSecurityScopedResource() }
            }

            do {
                let data = try Data(contentsOf: url)
                let fileName = url.lastPathComponent
                let report = WatchFaceValidator.validate(data: data, fileName: fileName)
                pickedFileName = fileName
                pickedData = data
                validationReport = report
                customTitle = report.detectedName ?? (fileName as NSString).deletingPathExtension
                errorMessage = nil
                successMessage = nil
            } catch {
                errorMessage = "Tidak dapat membaca file: \(error.localizedDescription)"
            }
        }
    }

    private func savePickedFile() {
        guard let data = pickedData, let fileName = pickedFileName else { return }
        do {
            let item = try store.importFile(data: data, originalFileName: fileName, customTitle: customTitle)
            successMessage = "Berhasil menyimpan \"\(item.title)\" ke galeri lokal!"
            errorMessage = nil
            pickedData = nil
            pickedFileName = nil
            validationReport = nil
            onImported()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
