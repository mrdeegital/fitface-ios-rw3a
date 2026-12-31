import Combine
import CoreData
import Foundation
import UIKit

/// Local offline repository managing imported & bundled custom watch faces, favorites,
/// decoded binary previews, and installation history via Core Data + `Documents/WatchFaces/`.
@MainActor
public final class WatchFaceLibraryStore: ObservableObject {
    @Published public private(set) var watchFaces: [WatchFaceRecord] = []
    @Published public private(set) var installHistory: [InstallHistoryRecord] = []

    private let stack: CoreDataStack
    private let fileManager = FileManager.default
    private let baseDirectory: URL
    private let logger: DiagnosticLogger?

    public init(stack: CoreDataStack = CoreDataStack(), customDirectory: URL? = nil, logger: DiagnosticLogger? = nil) {
        self.stack = stack
        self.logger = logger
        if let customDirectory {
            self.baseDirectory = customDirectory
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            self.baseDirectory = docs.appendingPathComponent("WatchFaces", isDirectory: true)
        }
        try? fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        reloadAll()
        seedBundledWatchFacesIfNeeded()
    }

    public func fileURL(for record: WatchFaceRecord) -> URL {
        baseDirectory.appendingPathComponent(record.fileName)
    }

    public func loadBinaryData(for record: WatchFaceRecord) throws -> Data {
        try Data(contentsOf: fileURL(for: record))
    }

    /// Returns the real watch face preview image (cached PNG extracted from `.bin`, or decoded live via `V3BitmapDecoder`).
    public func previewImage(for record: WatchFaceRecord) -> UIImage? {
        if let cacheName = record.previewCacheFileName {
            let cacheURL = baseDirectory.appendingPathComponent(cacheName)
            if let data = try? Data(contentsOf: cacheURL), let img = UIImage(data: data) {
                return img
            }
        }
        if let data = try? loadBinaryData(for: record) {
            return V3BitmapDecoder.decodePreviewUIImage(from: data)
        }
        return nil
    }

    /// Imports a validated Xiaomi V3 `.bin` / `.face` file into Core Data + local app storage.
    @discardableResult
    public func importWatchFace(
        data: Data,
        originalFileName: String,
        origin: WatchFaceOrigin,
        customTitle: String? = nil,
        isFavorite: Bool? = nil
    ) throws -> WatchFaceRecord {
        let parsed = WatchFaceParser.parse(data: data, fileName: originalFileName)
        guard parsed.report.isValid, parsed.report.isSafeToInstallViaBLE else {
            throw NSError(
                domain: "FitFaceLibrary",
                code: 2001,
                userInfo: [NSLocalizedDescriptionKey: parsed.report.summary]
            )
        }

        if let existing = watchFaces.first(where: { $0.sha256Hex == parsed.report.sha256Hex }) {
            logger?.info(.storage, "Watch face sudah ada di Library (SHA-256 cocok): \(existing.title)")
            return existing
        }

        let ext = (originalFileName as NSString).pathExtension.lowercased()
        let safeExt = (ext == "face" || ext == "bin") ? ext : "bin"
        let cleanBase = sanitizeName((originalFileName as NSString).deletingPathExtension)
        let storedFileName = "\(UUID().uuidString.prefix(8))_\(cleanBase).\(safeExt)"
        try data.write(to: baseDirectory.appendingPathComponent(storedFileName), options: .atomic)

        var previewCacheName: String?
        if let img = parsed.embeddedPreviewImage, let pngData = img.pngData() {
            let pName = "\(UUID().uuidString.prefix(8))_thumb.png"
            try? pngData.write(to: baseDirectory.appendingPathComponent(pName), options: .atomic)
            previewCacheName = pName
        }

        let chosenTitle = (customTitle?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? parsed.report.detectedName
            ?? cleanBase

        let record = WatchFaceRecord(
            title: chosenTitle,
            subtitle: parsed.report.format.displayName,
            fileName: storedFileName,
            previewCacheFileName: previewCacheName,
            format: parsed.report.format,
            origin: origin,
            watchfaceID: parsed.report.watchfaceID ?? WatchFaceParser.deriveNumericWatchFaceID(sha256Hex: parsed.report.sha256Hex),
            fileSizeBytes: data.count,
            sha256Hex: parsed.report.sha256Hex,
            md5Hex: parsed.report.md5Hex,
            isFavorite: isFavorite ?? (origin == .bundledTVA),
            dateAdded: Date(),
            lastInstalledAt: nil,
            validationSummary: parsed.report.summary
        )

        insertManagedWatchFace(record)
        reloadAll()
        logger?.success(.storage, "Watch face disimpan ke Library: \(record.title) (\(record.formattedSize))")
        return record
    }

    public func toggleFavorite(_ record: WatchFaceRecord) {
        let req = NSFetchRequest<NSManagedObject>(entityName: "CDWatchFace")
        req.predicate = NSPredicate(format: "id == %@", record.id as CVarArg)
        if let obj = (try? stack.viewContext.fetch(req))?.first {
            let current = obj.value(forKey: "isFavorite") as? Bool ?? false
            obj.setValue(!current, forKey: "isFavorite")
            stack.saveContext()
            reloadAll()
        }
    }

    public func delete(_ record: WatchFaceRecord) {
        try? fileManager.removeItem(at: fileURL(for: record))
        if let cacheName = record.previewCacheFileName {
            try? fileManager.removeItem(at: baseDirectory.appendingPathComponent(cacheName))
        }
        let req = NSFetchRequest<NSManagedObject>(entityName: "CDWatchFace")
        req.predicate = NSPredicate(format: "id == %@", record.id as CVarArg)
        if let objs = try? stack.viewContext.fetch(req) {
            for obj in objs { stack.viewContext.delete(obj) }
            stack.saveContext()
        }
        reloadAll()
        logger?.info(.storage, "Watch face dihapus dari Library: \(record.title)")
    }

    public func appendHistory(_ entry: InstallHistoryRecord) {
        let obj = NSEntityDescription.insertNewObject(forEntityName: "CDInstallHistory", into: stack.viewContext)
        obj.setValue(entry.id, forKey: "id")
        obj.setValue(entry.watchFaceRecordID, forKey: "watchFaceRecordID")
        obj.setValue(entry.watchFaceTitle, forKey: "watchFaceTitle")
        obj.setValue(entry.watchfaceSlotID, forKey: "watchfaceSlotID")
        obj.setValue(entry.targetDeviceName, forKey: "targetDeviceName")
        obj.setValue(entry.timestamp, forKey: "timestamp")
        obj.setValue(entry.succeeded, forKey: "succeeded")
        obj.setValue(entry.verifiedOnWatch, forKey: "verifiedOnWatch")
        obj.setValue(Int64(entry.bytesTransferred), forKey: "bytesTransferred")
        obj.setValue(entry.durationSeconds, forKey: "durationSeconds")
        obj.setValue(entry.detailMessage, forKey: "detailMessage")

        if entry.succeeded {
            let req = NSFetchRequest<NSManagedObject>(entityName: "CDWatchFace")
            req.predicate = NSPredicate(format: "id == %@", entry.watchFaceRecordID as CVarArg)
            if let wfObj = (try? stack.viewContext.fetch(req))?.first {
                wfObj.setValue(entry.timestamp, forKey: "lastInstalledAt")
            }
        }

        stack.saveContext()
        reloadAll()
    }

    public func clearHistory() {
        let req = NSFetchRequest<NSManagedObject>(entityName: "CDInstallHistory")
        if let objs = try? stack.viewContext.fetch(req) {
            for obj in objs { stack.viewContext.delete(obj) }
            stack.saveContext()
            reloadAll()
        }
    }

    public func restoreBundledTVAWatchFace() {
        restoreBundledWatchFaces()
    }

    public func restoreBundledWatchFaces() {
        seedBundledWatchFacesIfNeeded(force: true)
    }

    // MARK: - Bundled Hardware-Verified RW3A Sample Watch Faces

    private struct BundledSampleSpec {
        let resourceName: String
        let fileName: String
        let title: String
        let origin: WatchFaceOrigin
        let isFavorite: Bool
    }

    private static let bundledSamples: [BundledSampleSpec] = [
        BundledSampleSpec(
            resourceName: "TVA_Loki_TemPad_RW3A_v4",
            fileName: "TVA_Loki_TemPad_RW3A_v4.bin",
            title: "TVA Loki TemPad v4 (Numeric Sec)",
            origin: .bundledTVA,
            isFavorite: false
        ),
        BundledSampleSpec(
            resourceName: "HelloKitty_RW3A_v1",
            fileName: "HelloKitty_RW3A_v1.bin",
            title: "Hello Kitty Tea Party v1",
            origin: .bundledSample,
            isFavorite: true
        ),
        BundledSampleSpec(
            resourceName: "TVA_Loki_TemPad_RW3A_v5",
            fileName: "TVA_Loki_TemPad_RW3A_v5.bin",
            title: "TVA Loki TemPad v5 (Animated)",
            origin: .bundledTVA,
            isFavorite: true
        )
    ]

    private func seedBundledWatchFacesIfNeeded(force: Bool = false) {
        let bundle = Bundle(for: WatchFaceLibraryStore.self)
        for sample in Self.bundledSamples {
            let url = Bundle.main.url(
                forResource: sample.resourceName,
                withExtension: "bin",
                subdirectory: "BundledWatchFaces"
            )
                ?? Bundle.main.url(forResource: sample.resourceName, withExtension: "bin")
                ?? bundle.url(forResource: sample.resourceName, withExtension: "bin", subdirectory: "BundledWatchFaces")
                ?? bundle.url(forResource: sample.resourceName, withExtension: "bin")

            guard let url, let data = try? Data(contentsOf: url) else { continue }
            let parsed = WatchFaceParser.parse(data: data, fileName: sample.fileName)
            guard parsed.report.isValid else { continue }

            if !force && watchFaces.contains(where: { $0.sha256Hex == parsed.report.sha256Hex }) {
                continue
            }

            _ = try? importWatchFace(
                data: data,
                originalFileName: sample.fileName,
                origin: sample.origin,
                customTitle: sample.title,
                isFavorite: sample.isFavorite
            )
        }
    }

    // MARK: - Core Data Fetch Helpers

    private func insertManagedWatchFace(_ record: WatchFaceRecord) {
        let obj = NSEntityDescription.insertNewObject(forEntityName: "CDWatchFace", into: stack.viewContext)
        obj.setValue(record.id, forKey: "id")
        obj.setValue(record.title, forKey: "title")
        obj.setValue(record.subtitle, forKey: "subtitle")
        obj.setValue(record.fileName, forKey: "fileName")
        obj.setValue(record.previewCacheFileName, forKey: "previewCacheFileName")
        obj.setValue(record.format.rawValue, forKey: "formatRaw")
        obj.setValue(record.origin.rawValue, forKey: "originRaw")
        obj.setValue(record.watchfaceID, forKey: "watchfaceID")
        obj.setValue(Int64(record.fileSizeBytes), forKey: "fileSizeBytes")
        obj.setValue(record.sha256Hex, forKey: "sha256Hex")
        obj.setValue(record.md5Hex, forKey: "md5Hex")
        obj.setValue(record.isFavorite, forKey: "isFavorite")
        obj.setValue(record.dateAdded, forKey: "dateAdded")
        obj.setValue(record.lastInstalledAt, forKey: "lastInstalledAt")
        obj.setValue(record.validationSummary, forKey: "validationSummary")
        stack.saveContext()
    }

    public func reloadAll() {
        let wfReq = NSFetchRequest<NSManagedObject>(entityName: "CDWatchFace")
        wfReq.sortDescriptors = [
            NSSortDescriptor(key: "isFavorite", ascending: false),
            NSSortDescriptor(key: "dateAdded", ascending: false)
        ]
        if let objs = try? stack.viewContext.fetch(wfReq) {
            watchFaces = objs.compactMap { obj -> WatchFaceRecord? in
                guard let id = obj.value(forKey: "id") as? UUID,
                      let title = obj.value(forKey: "title") as? String,
                      let fileName = obj.value(forKey: "fileName") as? String,
                      fileManager.fileExists(atPath: baseDirectory.appendingPathComponent(fileName).path) else {
                    return nil
                }
                return WatchFaceRecord(
                    id: id,
                    title: title,
                    subtitle: obj.value(forKey: "subtitle") as? String ?? "",
                    fileName: fileName,
                    previewCacheFileName: obj.value(forKey: "previewCacheFileName") as? String,
                    format: WatchFaceFormat(rawValue: obj.value(forKey: "formatRaw") as? String ?? "") ?? .unsupported,
                    origin: WatchFaceOrigin(rawValue: obj.value(forKey: "originRaw") as? String ?? "") ?? .importedFiles,
                    watchfaceID: obj.value(forKey: "watchfaceID") as? String ?? "",
                    fileSizeBytes: Int(obj.value(forKey: "fileSizeBytes") as? Int64 ?? 0),
                    sha256Hex: obj.value(forKey: "sha256Hex") as? String ?? "",
                    md5Hex: obj.value(forKey: "md5Hex") as? String ?? "",
                    isFavorite: obj.value(forKey: "isFavorite") as? Bool ?? false,
                    dateAdded: obj.value(forKey: "dateAdded") as? Date ?? Date(),
                    lastInstalledAt: obj.value(forKey: "lastInstalledAt") as? Date,
                    validationSummary: obj.value(forKey: "validationSummary") as? String ?? ""
                )
            }
        }

        let histReq = NSFetchRequest<NSManagedObject>(entityName: "CDInstallHistory")
        histReq.sortDescriptors = [NSSortDescriptor(key: "timestamp", ascending: false)]
        histReq.fetchLimit = 60
        if let objs = try? stack.viewContext.fetch(histReq) {
            installHistory = objs.compactMap { obj -> InstallHistoryRecord? in
                guard let id = obj.value(forKey: "id") as? UUID,
                      let wfID = obj.value(forKey: "watchFaceRecordID") as? UUID else {
                    return nil
                }
                return InstallHistoryRecord(
                    id: id,
                    watchFaceRecordID: wfID,
                    watchFaceTitle: obj.value(forKey: "watchFaceTitle") as? String ?? "Watch Face",
                    watchfaceSlotID: obj.value(forKey: "watchfaceSlotID") as? String ?? "",
                    targetDeviceName: obj.value(forKey: "targetDeviceName") as? String ?? RedmiWatch3ActiveSpec.marketingName,
                    timestamp: obj.value(forKey: "timestamp") as? Date ?? Date(),
                    succeeded: obj.value(forKey: "succeeded") as? Bool ?? false,
                    verifiedOnWatch: obj.value(forKey: "verifiedOnWatch") as? Bool ?? false,
                    bytesTransferred: Int(obj.value(forKey: "bytesTransferred") as? Int64 ?? 0),
                    durationSeconds: obj.value(forKey: "durationSeconds") as? Double ?? 0,
                    detailMessage: obj.value(forKey: "detailMessage") as? String ?? ""
                )
            }
        }
    }

    private func sanitizeName(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
        let cleaned = String(raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }.prefix(48))
        return cleaned.isEmpty ? "watchface" : cleaned
    }
}
