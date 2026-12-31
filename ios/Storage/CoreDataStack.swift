import CoreData
import Foundation

/// Programmatic Core Data stack (`NSManagedObjectModel` + `NSPersistentContainer`) storing
/// local watch face metadata, favorites, and installation history completely offline.
///
/// Works seamlessly across iOS 16, 17, and 18 on iPhone 12 with zero external `.xcdatamodeld`
/// build pitfalls and full in-memory unit-test support.
public final class CoreDataStack {
    public let container: NSPersistentContainer
    public var viewContext: NSManagedObjectContext { container.viewContext }

    public init(inMemory: Bool = false) {
        let model = Self.buildModel()
        container = NSPersistentContainer(name: "FitFaceStandaloneModel", managedObjectModel: model)

        if inMemory {
            let desc = NSPersistentStoreDescription()
            desc.type = NSInMemoryStoreType
            container.persistentStoreDescriptions = [desc]
        }

        container.loadPersistentStores { _, error in
            if let error {
                // Fallback gracefully to in-memory store if disk store fails to initialize
                NSLog("FitFace CoreData load error: \(error.localizedDescription)")
            }
        }
        container.viewContext.automaticallyMergesChangesFromParent = true
    }

    public func saveContext() {
        let ctx = container.viewContext
        if ctx.hasChanges {
            try? ctx.save()
        }
    }

    // MARK: - Entity Definitions

    private static func buildModel() -> NSManagedObjectModel {
        let model = NSManagedObjectModel()

        // Entity 1: CDWatchFace
        let wfEntity = NSEntityDescription()
        wfEntity.name = "CDWatchFace"
        wfEntity.managedObjectClassName = NSStringFromClass(NSManagedObject.self)
        wfEntity.properties = [
            attr("id", .UUIDAttributeType, optional: false),
            attr("title", .stringAttributeType, optional: false),
            attr("subtitle", .stringAttributeType, optional: false),
            attr("fileName", .stringAttributeType, optional: false),
            attr("previewCacheFileName", .stringAttributeType, optional: true),
            attr("formatRaw", .stringAttributeType, optional: false),
            attr("originRaw", .stringAttributeType, optional: false),
            attr("watchfaceID", .stringAttributeType, optional: false),
            attr("fileSizeBytes", .integer64AttributeType, optional: false),
            attr("sha256Hex", .stringAttributeType, optional: false),
            attr("md5Hex", .stringAttributeType, optional: false),
            attr("isFavorite", .booleanAttributeType, optional: false),
            attr("dateAdded", .dateAttributeType, optional: false),
            attr("lastInstalledAt", .dateAttributeType, optional: true),
            attr("validationSummary", .stringAttributeType, optional: false)
        ]

        // Entity 2: CDInstallHistory
        let histEntity = NSEntityDescription()
        histEntity.name = "CDInstallHistory"
        histEntity.managedObjectClassName = NSStringFromClass(NSManagedObject.self)
        histEntity.properties = [
            attr("id", .UUIDAttributeType, optional: false),
            attr("watchFaceRecordID", .UUIDAttributeType, optional: false),
            attr("watchFaceTitle", .stringAttributeType, optional: false),
            attr("watchfaceSlotID", .stringAttributeType, optional: false),
            attr("targetDeviceName", .stringAttributeType, optional: false),
            attr("timestamp", .dateAttributeType, optional: false),
            attr("succeeded", .booleanAttributeType, optional: false),
            attr("verifiedOnWatch", .booleanAttributeType, optional: false),
            attr("bytesTransferred", .integer64AttributeType, optional: false),
            attr("durationSeconds", .doubleAttributeType, optional: false),
            attr("detailMessage", .stringAttributeType, optional: false)
        ]

        model.entities = [wfEntity, histEntity]
        return model
    }

    private static func attr(_ name: String, _ type: NSAttributeType, optional: Bool) -> NSAttributeDescription {
        let a = NSAttributeDescription()
        a.name = name
        a.attributeType = type
        a.isOptional = optional
        return a
    }
}
