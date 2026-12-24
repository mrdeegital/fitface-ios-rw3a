import Combine
import Foundation
import UIKit

/// Offline local watch face repository stored inside the app's `Documents/WatchFaces/` directory.
///
/// On first launch, automatically seeds the verified **Project 1 — TVA Loki Watch Face** pack
/// (`TVA_Loki_TemPad_RW3A.bin` + 3 official `240×280` Mi Fitness Photo-Dial PNGs) directly
/// from the app bundle so the user immediately has compatible files ready offline.
@MainActor
public final class WatchFaceStore: ObservableObject {
    @Published public private(set) var items: [WatchFaceItem] = []
    @Published public var lastErrorMessage: String?

    private let fileManager = FileManager.default
    private let baseDirectory: URL
    private let indexURL: URL

    public init(customDirectory: URL? = nil) {
        if let customDirectory {
            self.baseDirectory = customDirectory
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            self.baseDirectory = docs.appendingPathComponent("WatchFaces", isDirectory: true)
        }
        self.indexURL = baseDirectory.appendingPathComponent("gallery_index.json")

        ensureDirectoryExists()
        loadIndex()
        seedBundledTVAWatchFacesIfNeeded()
    }

    public func fileURL(for item: WatchFaceItem) -> URL {
        baseDirectory.appendingPathComponent(item.fileName)
    }

    public func previewImage(for item: WatchFaceItem) -> UIImage? {
        if let previewName = item.previewFileName {
            let url = baseDirectory.appendingPathComponent(previewName)
            if let data = try? Data(contentsOf: url), let img = UIImage(data: data) {
                return img
            }
        }
        // For PNG Photo-Dials, the file itself IS the exact 240x280 preview
        if item.format == .miFitnessPhotoDial {
            let url = fileURL(for: item)
            if let data = try? Data(contentsOf: url), let img = UIImage(data: data) {
                return img
            }
        }
        return nil
    }

    public func loadBinaryData(for item: WatchFaceItem) throws -> Data {
        try Data(contentsOf: fileURL(for: item))
    }

    /// Imports a validated file from iOS Files into the offline local gallery.
    @discardableResult
    public func importFile(
        data: Data,
        originalFileName: String,
        customTitle: String? = nil,
        previewPNGData: Data? = nil
    ) throws -> WatchFaceItem {
        let report = WatchFaceValidator.validate(data: data, fileName: originalFileName)
        guard report.isValid else {
            throw NSError(
                domain: "FitFaceStore",
                code: 1001,
                userInfo: [NSLocalizedDescriptionKey: report.summary]
            )
        }

        // Deduplicate by SHA-256
        if let existing = items.first(where: { $0.sha256Hex == report.sha256Hex }) {
            return existing
        }

        let ext = (originalFileName as NSString).pathExtension
        let safeExt = ext.isEmpty ? (report.format == .miFitnessPhotoDial ? "png" : "bin") : ext.lowercased()
        let storedFileName = "\(UUID().uuidString.prefix(8))_\(sanitizeFileName((originalFileName as NSString).deletingPathExtension)).\(safeExt)"
        let targetURL = baseDirectory.appendingPathComponent(storedFileName)
        try data.write(to: targetURL, options: .atomic)

        var storedPreviewName: String?
        if let previewPNGData {
            let pName = "\(UUID().uuidString.prefix(8))_preview.png"
            try previewPNGData.write(to: baseDirectory.appendingPathComponent(pName), options: .atomic)
            storedPreviewName = pName
        }

        let title = (customTitle?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? report.detectedName
            ?? (originalFileName as NSString).deletingPathExtension

        let item = WatchFaceItem(
            title: title,
            subtitle: report.format.displayName,
            fileName: storedFileName,
            previewFileName: storedPreviewName,
            format: report.format,
            source: .importedFiles,
            watchfaceID: report.detectedFaceID ?? WatchFaceValidator.deriveNumericWatchFaceID(sha256Hex: report.sha256Hex),
            fileSizeBytes: data.count,
            sha256Hex: report.sha256Hex,
            dateAdded: Date(),
            tags: ["Imported", report.format.shortBadge],
            validationReport: report
        )

        items.insert(item, at: 0)
        saveIndex()
        return item
    }

    public func delete(_ item: WatchFaceItem) {
        try? fileManager.removeItem(at: fileURL(for: item))
        if let previewName = item.previewFileName {
            try? fileManager.removeItem(at: baseDirectory.appendingPathComponent(previewName))
        }
        items.removeAll { $0.id == item.id }
        saveIndex()
    }

    public func resetBundledTVAPack() {
        seedBundledTVAWatchFacesIfNeeded(forceReseed: true)
    }

    // MARK: - Bundled Project 1 TVA Loki Watch Face Seeding

    private struct BundledSeedSpec {
        let resourceName: String
        let resourceExt: String
        let previewResourceName: String?
        let title: String
        let subtitle: String
        let tags: [String]
    }

    private func seedBundledTVAWatchFacesIfNeeded(forceReseed: Bool = false) {
        let specs: [BundledSeedSpec] = [
            BundledSeedSpec(
                resourceName: "TVA_Loki_TemPad_RW3A",
                resourceExt: "bin",
                previewResourceName: "TVA_Loki_TemPad_RW3A_preview",
                title: "TVA Loki TemPad (RW3A Native)",
                subtitle: "20-widget Sacred Timeline • V3 Native .bin",
                tags: ["TVA Loki", "Project 1", "V3 .bin", "240×280"]
            ),
            BundledSeedSpec(
                resourceName: "TVA_Loki_MiFitness_TopClock_240x280",
                resourceExt: "png",
                previewResourceName: nil,
                title: "TVA TemPad — Top Clock Dial",
                subtitle: "Mi Fitness Photo-Dial • 240×280 Pixel-Perfect",
                tags: ["TVA Loki", "Mi Fitness", "Aman 100%"]
            ),
            BundledSeedSpec(
                resourceName: "TVA_Loki_MiFitness_BottomClock_240x280",
                resourceExt: "png",
                previewResourceName: nil,
                title: "TVA TemPad — Bottom Clock Dial",
                subtitle: "Mi Fitness Photo-Dial • 240×280 Pixel-Perfect",
                tags: ["TVA Loki", "Mi Fitness", "Aman 100%"]
            ),
            BundledSeedSpec(
                resourceName: "TVA_Loki_MiFitness_CenterClock_240x280",
                resourceExt: "png",
                previewResourceName: nil,
                title: "TVA TemPad — Center Sacred Timeline",
                subtitle: "Mi Fitness Photo-Dial • 240×280 Pixel-Perfect",
                tags: ["TVA Loki", "Mi Fitness", "Aman 100%"]
            )
        ]

        var changed = false
        for spec in specs {
            let bundleURL = Bundle.main.url(
                forResource: spec.resourceName,
                withExtension: spec.resourceExt,
                subdirectory: "BundledWatchFaces"
            ) ?? Bundle.main.url(forResource: spec.resourceName, withExtension: spec.resourceExt)

            guard let bundleURL, let data = try? Data(contentsOf: bundleURL) else {
                continue
            }

            let fileName = "\(spec.resourceName).\(spec.resourceExt)"
            let report = WatchFaceValidator.validate(data: data, fileName: fileName)
            guard report.isValid else { continue }

            if !forceReseed && items.contains(where: { $0.sha256Hex == report.sha256Hex }) {
                continue
            }

            let destURL = baseDirectory.appendingPathComponent(fileName)
            try? data.write(to: destURL, options: .atomic)

            var previewName: String?
            if let pRes = spec.previewResourceName {
                let pURL = Bundle.main.url(
                    forResource: pRes,
                    withExtension: "png",
                    subdirectory: "BundledWatchFaces"
                ) ?? Bundle.main.url(forResource: pRes, withExtension: "png")

                if let pURL, let pData = try? Data(contentsOf: pURL) {
                    let storedPreview = "\(pRes).png"
                    try? pData.write(to: baseDirectory.appendingPathComponent(storedPreview), options: .atomic)
                    previewName = storedPreview
                }
            }

            items.removeAll { $0.sha256Hex == report.sha256Hex }
            let item = WatchFaceItem(
                title: spec.title,
                subtitle: spec.subtitle,
                fileName: fileName,
                previewFileName: previewName,
                format: report.format,
                source: .bundledTVA,
                watchfaceID: report.detectedFaceID ?? WatchFaceValidator.deriveNumericWatchFaceID(sha256Hex: report.sha256Hex),
                fileSizeBytes: data.count,
                sha256Hex: report.sha256Hex,
                dateAdded: Date(),
                tags: spec.tags,
                validationReport: report
            )
            items.append(item)
            changed = true
        }

        if changed {
            saveIndex()
        }
    }

    // MARK: - Persistence

    private func ensureDirectoryExists() {
        try? fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
    }

    private func loadIndex() {
        guard let data = try? Data(contentsOf: indexURL) else { return }
        if let decoded = try? JSONDecoder().decode([WatchFaceItem].self, from: data) {
            // Keep only entries whose backing file still exists
            self.items = decoded.filter { fileManager.fileExists(atPath: fileURL(for: $0).path) }
        }
    }

    private func saveIndex() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(items) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }

    private func sanitizeFileName(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
        let cleaned = raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let str = String(cleaned).prefix(48)
        return str.isEmpty ? "watchface" : String(str)
    }
}
