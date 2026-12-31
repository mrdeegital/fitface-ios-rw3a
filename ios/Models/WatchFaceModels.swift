import CoreGraphics
import Foundation

// MARK: - Redmi Watch 3 Active Target Hardware Specifications

public enum RedmiWatch3ActiveSpec {
    public static let marketingName = "Redmi Watch 3 Active"
    public static let modelNumber = "M2235W1"
    public static let chipset = "Actions ATS3085L"
    public static let defaultTargetMAC = ""
    public static let miBeaconProductID: UInt16 = 0x31EE
    public static let screenWidth: Int = 240
    public static let screenHeight: Int = 280
    public static let cornerRadiusPx: CGFloat = 55.0
    public static let thumbnailWidth: Int = 156
    public static let thumbnailHeight: Int = 182
    public static let maxSafeWatchFaceBytes: Int = 2 * 1024 * 1024 // 2 MiB conservative flash limit
    public static let minValidWatchFaceBytes: Int = 128
    public static let expectedBLEChunkSize: Int = 4096
    /// Conservative custom/downloaded watch face slot capacity on Redmi Watch 3 Active (M2235W1).
    public static let maxCustomWatchFaceSlots: Int = 2
}

// MARK: - Watch Face Formats & Validation

public enum WatchFaceFormat: String, Codable, CaseIterable, Sendable {
    case xiaomiV3RW3A = "xiaomi_v3_rw3a"
    case xiaomiV2Legacy = "xiaomi_v2_legacy"
    case samsungFit3Unsupported = "samsung_fit3_unsupported"
    case firmwareOTABlocked = "firmware_ota_blocked"
    case archiveBlocked = "archive_blocked"
    case unsupported = "unsupported"

    public var displayName: String {
        switch self {
        case .xiaomiV3RW3A: return "Xiaomi Watch Face V3 (RW3A 240×280)"
        case .xiaomiV2Legacy: return "Xiaomi Watch Face V2 (5A A5 — Tidak Kompatibel RW3A)"
        case .samsungFit3Unsupported: return "Samsung Galaxy Fit3 Container (Tidak Kompatibel)"
        case .firmwareOTABlocked: return "Firmware OTA (Diblokir Safety Gate)"
        case .archiveBlocked: return "Arsip ZIP/RPK/APK (Diblokir Safety Gate)"
        case .unsupported: return "Format Tidak Dikenal"
        }
    }

    public var shortBadge: String {
        switch self {
        case .xiaomiV3RW3A: return "RW3A V3"
        case .xiaomiV2Legacy: return "V2 BLOCKED"
        case .samsungFit3Unsupported: return "FIT3 BLOCKED"
        case .firmwareOTABlocked: return "OTA BLOCKED"
        case .archiveBlocked: return "ZIP BLOCKED"
        case .unsupported: return "INVALID"
        }
    }

    public var isDirectBLECompatible: Bool {
        self == .xiaomiV3RW3A
    }
}

public enum WatchFaceOrigin: String, Codable, Sendable {
    case bundledTVA = "bundled_tva"
    case bundledSample = "bundled_sample"
    case importedFiles = "imported_files"
    case importedShareSheet = "imported_share_sheet"

    public var label: String {
        switch self {
        case .bundledTVA: return "Bawaan TVA Loki"
        case .bundledSample: return "Bawaan Sample"
        case .importedFiles: return "Files iPhone"
        case .importedShareSheet: return "Share Sheet"
        }
    }
}

public struct WatchFaceValidationCheck: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let passed: Bool
    public let detail: String
    public let severity: Severity

    public enum Severity: String, Codable, Sendable {
        case pass
        case warning
        case blocker
    }

    public init(id: String, title: String, passed: Bool, detail: String, severity: Severity) {
        self.id = id
        self.title = title
        self.passed = passed
        self.detail = detail
        self.severity = severity
    }
}

public struct WatchFaceValidationReport: Codable, Equatable, Sendable {
    public let isValid: Bool
    public let isSafeToInstallViaBLE: Bool
    public let format: WatchFaceFormat
    public let detectedName: String?
    public let watchfaceID: String?
    public let fileSizeBytes: Int
    public let sha256Hex: String
    public let md5Hex: String
    public let screenWidth: Int?
    public let screenHeight: Int?
    public let previewWidth: Int?
    public let previewHeight: Int?
    public let hasDecodedEmbeddedPreview: Bool
    public let checks: [WatchFaceValidationCheck]
    public let summary: String

    public var blockingIssues: [WatchFaceValidationCheck] {
        checks.filter { $0.severity == .blocker && !$0.passed }
    }

    public var warnings: [WatchFaceValidationCheck] {
        checks.filter { $0.severity == .warning }
    }
}

// MARK: - Stored Library & Install History Models

public struct WatchFaceRecord: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public var subtitle: String
    public var fileName: String
    public var previewCacheFileName: String?
    public var format: WatchFaceFormat
    public var origin: WatchFaceOrigin
    public var watchfaceID: String
    public var fileSizeBytes: Int
    public var sha256Hex: String
    public var md5Hex: String
    public var isFavorite: Bool
    public var dateAdded: Date
    public var lastInstalledAt: Date?
    public var validationSummary: String

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(fileSizeBytes), countStyle: .file)
    }

    public init(
        id: UUID = UUID(),
        title: String,
        subtitle: String,
        fileName: String,
        previewCacheFileName: String? = nil,
        format: WatchFaceFormat,
        origin: WatchFaceOrigin,
        watchfaceID: String,
        fileSizeBytes: Int,
        sha256Hex: String,
        md5Hex: String,
        isFavorite: Bool = false,
        dateAdded: Date = Date(),
        lastInstalledAt: Date? = nil,
        validationSummary: String = ""
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.fileName = fileName
        self.previewCacheFileName = previewCacheFileName
        self.format = format
        self.origin = origin
        self.watchfaceID = watchfaceID
        self.fileSizeBytes = fileSizeBytes
        self.sha256Hex = sha256Hex
        self.md5Hex = md5Hex
        self.isFavorite = isFavorite
        self.dateAdded = dateAdded
        self.lastInstalledAt = lastInstalledAt
        self.validationSummary = validationSummary
    }
}

public struct InstallHistoryRecord: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let watchFaceRecordID: UUID
    public let watchFaceTitle: String
    public let watchfaceSlotID: String
    public let targetDeviceName: String
    public let timestamp: Date
    public let succeeded: Bool
    public let verifiedOnWatch: Bool
    public let bytesTransferred: Int
    public let durationSeconds: Double
    public let detailMessage: String

    public init(
        id: UUID = UUID(),
        watchFaceRecordID: UUID,
        watchFaceTitle: String,
        watchfaceSlotID: String,
        targetDeviceName: String,
        timestamp: Date = Date(),
        succeeded: Bool,
        verifiedOnWatch: Bool,
        bytesTransferred: Int,
        durationSeconds: Double,
        detailMessage: String
    ) {
        self.id = id
        self.watchFaceRecordID = watchFaceRecordID
        self.watchFaceTitle = watchFaceTitle
        self.watchfaceSlotID = watchfaceSlotID
        self.targetDeviceName = targetDeviceName
        self.timestamp = timestamp
        self.succeeded = succeeded
        self.verifiedOnWatch = verifiedOnWatch
        self.bytesTransferred = bytesTransferred
        self.durationSeconds = durationSeconds
        self.detailMessage = detailMessage
    }
}

// MARK: - Bluetooth & Connected Watch State

public enum BLEConnectionState: String, Equatable, Sendable {
    case bluetoothUnavailable = "Bluetooth Tidak Aktif"
    case idle = "Terputus"
    case scanning = "Memindai BLE..."
    case connecting = "Menghubungkan..."
    case discoveringServices = "Menemukan Layanan GATT..."
    case connectedUnauthenticated = "Terhubung (Belum Autentikasi)"
    case authenticating = "Autentikasi Xiaomi V1..."
    case authenticatedReady = "Siap Install (Xiaomi V1)"
    case transferring = "Mengirim Watch Face..."
    case error = "Error Koneksi"

    public var isConnected: Bool {
        switch self {
        case .discoveringServices, .connectedUnauthenticated, .authenticating, .authenticatedReady, .transferring:
            return true
        default:
            return false
        }
    }
}

public struct MiBeaconMetadata: Equatable, Sendable {
    public let frameControl: UInt16
    public let productID: UInt16
    public let frameCounter: UInt8
    public let advertisedMAC: String?
    public let isRedmiWatch3Active: Bool
    public let rawHex: String
}

public struct DiscoveredWatchDevice: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var rssi: Int
    public var advertisedServiceUUIDs: [String]
    public var miBeacon: MiBeaconMetadata?
    public var isAlreadyConnectedToiOS: Bool
    public var isLikelyRedmiWatch3Active: Bool
    public var matchesTargetMAC: Bool
    public var lastSeen: Date

    public var displayMAC: String {
        miBeacon?.advertisedMAC ?? "Disembunyikan iOS (UUID)"
    }

    public var proximityLabel: String {
        if isAlreadyConnectedToiOS && rssi == 0 {
            return "Terhubung di iOS"
        }
        switch rssi {
        case -55...0: return "Sangat Dekat (\(rssi) dBm)"
        case -70 ..< -55: return "Dekat (\(rssi) dBm)"
        case -85 ..< -70: return "Sedang (\(rssi) dBm)"
        default: return "Jauh (\(rssi) dBm)"
        }
    }
}

public struct InstalledWatchFaceSummary: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let isActive: Bool
    public let canDelete: Bool

    public init(id: String, name: String, isActive: Bool, canDelete: Bool) {
        self.id = id
        self.name = name
        self.isActive = isActive
        self.canDelete = canDelete
    }
}

/// Structured CMD 4:4 (`WatchfaceInstallStart`) response capturing BOTH flat field 5
/// and nested field 9 (`{1: id, 2: status, 4: chunkSize}` used by RW3A FW 2.7.92) plus raw hex.
public struct WatchFaceInstallAck: Equatable, Sendable {
    public let status: Int?
    public let field5Status: Int?
    public let field9WatchfaceID: String?
    public let field9Status: Int?
    public let field9ChunkSize: Int?
    public let topStatus: UInt32?
    public let rawHex: String

    public init(
        status: Int?,
        field5Status: Int? = nil,
        field9WatchfaceID: String? = nil,
        field9Status: Int? = nil,
        field9ChunkSize: Int? = nil,
        topStatus: UInt32? = nil,
        rawHex: String
    ) {
        self.status = status
        self.field5Status = field5Status
        self.field9WatchfaceID = field9WatchfaceID
        self.field9Status = field9Status
        self.field9ChunkSize = field9ChunkSize
        self.topStatus = topStatus
        self.rawHex = rawHex
    }

    public var diagnosticSummary: String {
        let resolved = status.map(String.init) ?? "ABSENT"
        let f5 = field5Status.map(String.init) ?? "ABSENT"
        let f9: String
        if field9WatchfaceID != nil || field9Status != nil || field9ChunkSize != nil {
            let idStr = field9WatchfaceID ?? "-"
            let stStr = field9Status.map(String.init) ?? "ABSENT"
            let csStr = field9ChunkSize.map(String.init) ?? "-"
            f9 = "{id=\(idStr), status=\(stStr), chunkSize=\(csStr)}"
        } else {
            f9 = "ABSENT"
        }
        let top = topStatus.map(String.init) ?? "-"
        return "CMD 4:4 RX raw=\(rawHex) status=\(resolved) field5=\(f5) field9=\(f9) topStatus=\(top)"
    }
}

public enum WatchFaceSlotStatus: Equatable, Sendable {
    case available(customCount: Int, maxCustomSlots: Int, totalCount: Int)
    case alreadyInstalled(existing: InstalledWatchFaceSummary)
    case customSlotsFull(customFaces: [InstalledWatchFaceSummary], maxCustomSlots: Int, totalCount: Int)
    case factoryOnlyConstrained(factoryCount: Int)
}

/// Evaluates smartwatch watch face slots before CMD 4:4.
/// Factory watch faces (`canDelete == false`) are strictly protected and never offered for deletion.
public enum WatchFaceSlotAnalyzer {
    public static func evaluate(
        installedFaces: [InstalledWatchFaceSummary],
        targetWatchfaceID: String,
        maxCustomSlots: Int = RedmiWatch3ActiveSpec.maxCustomWatchFaceSlots
    ) -> WatchFaceSlotStatus {
        let customFaces = installedFaces.filter(\.canDelete)
        let factoryFaces = installedFaces.filter { !$0.canDelete }

        if let existing = installedFaces.first(where: { $0.id == targetWatchfaceID }) {
            return .alreadyInstalled(existing: existing)
        }

        let safeLimit = max(1, maxCustomSlots)
        if customFaces.count >= safeLimit {
            if !customFaces.isEmpty {
                return .customSlotsFull(
                    customFaces: customFaces,
                    maxCustomSlots: safeLimit,
                    totalCount: installedFaces.count
                )
            }
            return .factoryOnlyConstrained(factoryCount: factoryFaces.count)
        }

        return .available(
            customCount: customFaces.count,
            maxCustomSlots: safeLimit,
            totalCount: installedFaces.count
        )
    }
}

public struct ConnectedWatchTelemetry: Equatable, Sendable {
    public var peripheralID: UUID?
    public var peripheralName: String = "Belum Terhubung"
    public var advertisedMAC: String?
    public var miBeaconProductID: UInt16?
    public var modelNumber: String?
    public var firmwareRevision: String?
    public var hardwareRevision: String?
    public var serialNumber: String?
    public var manufacturerName: String?
    public var batteryPercent: Int?
    public var isCharging: Bool?
    public var discoveredServiceUUIDs: [String] = []
    public var discoveredCharacteristicUUIDs: [String] = []
    public var hasXiaomiV1Service: Bool = false
    public var hasCommandReadChar: Bool = false
    public var hasCommandWriteChar: Bool = false
    public var hasDataUploadChar: Bool = false
    public var negotiatedWriteMTU: Int = 20
    public var activeProfileID: String = WatchProfileCatalog.redmiWatch3Active.id
    public var installedWatchFaces: [InstalledWatchFaceSummary] = []
    public var watchFaceListLastUpdated: Date?
    public var lastRawInstallAckDiagnostic: String?

    public var customWatchFaces: [InstalledWatchFaceSummary] {
        installedWatchFaces.filter(\.canDelete)
    }

    public var factoryWatchFaces: [InstalledWatchFaceSummary] {
        installedWatchFaces.filter { !$0.canDelete }
    }
}

// MARK: - Direct BLE Watch Face Transfer State

public enum WatchFaceTransferStep: Int, CaseIterable, Sendable {
    case validate = 0
    case requestSlot = 1
    case negotiateMassData = 2
    case streamChunks = 3
    case activateFace = 4
    case verifyOnWatch = 5

    public var label: String {
        switch self {
        case .validate: return "Validasi Binary & Safety Gate"
        case .requestSlot: return "Permintaan Slot Watch Face (CMD 4:4)"
        case .negotiateMassData: return "Negosiasi Mass Data (CMD 22:0)"
        case .streamChunks: return "Transfer BLE Terenkripsi (0x0055)"
        case .activateFace: return "Aktivasi Watch Face (CMD 4:1)"
        case .verifyOnWatch: return "Verifikasi Daftar Jam (CMD 4:0)"
        }
    }
}

public enum WatchFaceTransferState: Equatable, Sendable {
    case idle
    case slotFullConfirmationRequired(
        targetRecord: WatchFaceRecord,
        customFaces: [InstalledWatchFaceSummary],
        maxCustomSlots: Int,
        reason: String
    )
    case inProgress(
        step: WatchFaceTransferStep,
        progress: Double,
        partsSent: Int,
        totalParts: Int,
        bytesSent: Int,
        totalBytes: Int,
        bytesPerSecond: Double,
        retryCount: Int,
        detail: String
    )
    case completed(
        faceTitle: String,
        watchfaceID: String,
        verifiedInWatchList: Bool,
        durationSeconds: Double
    )
    case failed(step: WatchFaceTransferStep, reason: String, retryable: Bool)
    case cancelled

    public var isActive: Bool {
        if case .inProgress = self { return true }
        return false
    }

    public var progressFraction: Double {
        switch self {
        case .idle, .slotFullConfirmationRequired, .failed, .cancelled: return 0
        case let .inProgress(_, progress, _, _, _, _, _, _, _): return progress
        case .completed: return 1.0
        }
    }

    public var currentStep: WatchFaceTransferStep? {
        switch self {
        case .slotFullConfirmationRequired: return .requestSlot
        case let .inProgress(step, _, _, _, _, _, _, _, _): return step
        case let .failed(step, _, _): return step
        case .completed: return .verifyOnWatch
        case .idle, .cancelled: return nil
        }
    }
}

// MARK: - Diagnostic Log Model

public struct DiagnosticLogEntry: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let level: Level
    public let category: Category
    public let message: String

    public enum Level: String, Codable, CaseIterable, Sendable {
        case info = "INFO"
        case success = "OK"
        case warning = "WARN"
        case error = "ERR"
        case proto = "PROTO"
    }

    public enum Category: String, Codable, CaseIterable, Sendable {
        case ble = "BLE"
        case scan = "SCAN"
        case auth = "AUTH"
        case proto = "PROTO"
        case parser = "PARSER"
        case transfer = "TRANSFER"
        case storage = "STORAGE"
        case safety = "SAFETY"
        case system = "SYS"
    }

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        level: Level,
        category: Category,
        message: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.level = level
        self.category = category
        self.message = message
    }

    public var formattedLine: String {
        "[\(Self.formatter.string(from: timestamp))] [\(level.rawValue)] [\(category.rawValue)] \(message)"
    }

    private static let formatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss.SSS"
        return df
    }()
}
