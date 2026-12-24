import CoreGraphics
import Foundation

// MARK: - Watch Face Formats & Metadata

public enum WatchFaceFormat: String, Codable, CaseIterable, Sendable {
    case xiaomiV3Bin = "xiaomi_v3_bin"
    case xiaomiV2Bin = "xiaomi_v2_bin"
    case miFitnessPhotoDial = "mifitness_photo_png"
    case unsupported = "unsupported"

    public var displayName: String {
        switch self {
        case .xiaomiV3Bin:
            return "Redmi Watch 3 Active (.bin V3)"
        case .xiaomiV2Bin:
            return "Xiaomi Watch Face (.bin V2)"
        case .miFitnessPhotoDial:
            return "Mi Fitness Photo-Dial (PNG 240×280)"
        case .unsupported:
            return "Tidak Didukung"
        }
    }

    public var shortBadge: String {
        switch self {
        case .xiaomiV3Bin: return "RW3A V3 BIN"
        case .xiaomiV2Bin: return "XIAOMI V2 BIN"
        case .miFitnessPhotoDial: return "PHOTO DIAL"
        case .unsupported: return "UNSUPPORTED"
        }
    }
}

public enum WatchFaceSource: String, Codable, Sendable {
    case bundledTVA = "bundled_tva"
    case importedFiles = "imported_files"

    public var label: String {
        switch self {
        case .bundledTVA: return "Project 1 — TVA Loki"
        case .importedFiles: return "Impor Files iOS"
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
    public let isSafeToTransferOverBLE: Bool
    public let isSafeForMiFitnessPhotoDial: Bool
    public let format: WatchFaceFormat
    public let detectedName: String?
    public let detectedFaceID: String?
    public let fileSizeBytes: Int
    public let sha256Hex: String
    public let md5Hex: String
    public let imageWidth: Int?
    public let imageHeight: Int?
    public let previewWidth: Int?
    public let previewHeight: Int?
    public let checks: [WatchFaceValidationCheck]
    public let summary: String

    public var blockingIssues: [WatchFaceValidationCheck] {
        checks.filter { $0.severity == .blocker && !$0.passed }
    }

    public var warnings: [WatchFaceValidationCheck] {
        checks.filter { $0.severity == .warning }
    }
}

public struct WatchFaceItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var subtitle: String
    public var fileName: String
    public var previewFileName: String?
    public var format: WatchFaceFormat
    public var source: WatchFaceSource
    public var watchfaceID: String
    public var fileSizeBytes: Int
    public var sha256Hex: String
    public var dateAdded: Date
    public var tags: [String]
    public var validationReport: WatchFaceValidationReport?

    public init(
        id: UUID = UUID(),
        title: String,
        subtitle: String,
        fileName: String,
        previewFileName: String? = nil,
        format: WatchFaceFormat,
        source: WatchFaceSource,
        watchfaceID: String,
        fileSizeBytes: Int,
        sha256Hex: String,
        dateAdded: Date = Date(),
        tags: [String] = [],
        validationReport: WatchFaceValidationReport? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.fileName = fileName
        self.previewFileName = previewFileName
        self.format = format
        self.source = source
        self.watchfaceID = watchfaceID
        self.fileSizeBytes = fileSizeBytes
        self.sha256Hex = sha256Hex
        self.dateAdded = dateAdded
        self.tags = tags
        self.validationReport = validationReport
    }

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(fileSizeBytes), countStyle: .file)
    }
}

// MARK: - Redmi Watch 3 Active Target Hardware Constants

public enum RedmiWatch3ActiveSpec {
    public static let marketingName = "Redmi Watch 3 Active"
    public static let modelNumber = "M2235W1"
    public static let defaultTargetMAC = "8C:CE:FD:E5:11:7E"
    public static let miBeaconProductID: UInt16 = 0x31EE
    public static let screenWidth: Int = 240
    public static let screenHeight: Int = 280
    public static let cornerRadiusPx: CGFloat = 55.0
    public static let thumbnailWidth: Int = 156
    public static let thumbnailHeight: Int = 182
    /// Safe conservative ceiling for custom `.bin` watch faces on Actions ATS3085L flash
    public static let maxSafeWatchFaceBytes: Int = 2 * 1024 * 1024 // 2 MiB
    public static let minValidWatchFaceBytes: Int = 128
    public static let expectedBLEChunkSize: Int = 4096
}

// MARK: - BLE Device & Connection Models

public enum BLEConnectionState: String, Equatable, Sendable {
    case bluetoothUnavailable = "Bluetooth Tidak Tersedia"
    case idle = "Siap Memindai"
    case scanning = "Memindai BLE..."
    case connecting = "Menghubungkan..."
    case discoveringServices = "Menemukan Layanan GATT..."
    case connectedReadOnly = "Terhubung (Read-Only)"
    case authenticating = "Autentikasi Xiaomi V1..."
    case authenticated = "Terautentikasi (Xiaomi V1)"
    case transferring = "Mengirim Watch Face..."
    case error = "Gagal / Terputus"

    public var isConnected: Bool {
        switch self {
        case .discoveringServices, .connectedReadOnly, .authenticating, .authenticated, .transferring:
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
    public let id: UUID // CoreBluetooth peripheral identifier
    public var name: String
    public var rssi: Int
    public var advertisedServiceUUIDs: [String]
    public var miBeacon: MiBeaconMetadata?
    public var isAlreadyConnectedToiOS: Bool
    public var isLikelyRedmiWatch3Active: Bool
    public var matchesConfiguredTargetMAC: Bool
    public var lastSeen: Date

    public var displayMAC: String {
        miBeacon?.advertisedMAC ?? "Tersembunyi oleh iOS (UUID Lokal)"
    }

    public var signalDescription: String {
        if isAlreadyConnectedToiOS && rssi == 0 {
            return "Terhubung via iOS"
        }
        switch rssi {
        case -55...0: return "Sangat Dekat (\(rssi) dBm)"
        case -70 ..< -55: return "Dekat (\(rssi) dBm)"
        case -85 ..< -70: return "Sedang (\(rssi) dBm)"
        default: return "Lemah (\(rssi) dBm)"
        }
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
    public var batteryStateLabel: String?
    public var discoveredServiceUUIDs: [String] = []
    public var hasXiaomiV1Service: Bool = false
    public var hasXiaomiMassUploadChar: Bool = false
    public var negotiatedWriteLength: Int = 20
    public var installedWatchFaces: [InstalledWatchFaceSummary] = []
}

public struct InstalledWatchFaceSummary: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let isActive: Bool
    public let canDelete: Bool
}

public enum WatchFaceTransferStage: Equatable, Sendable {
    case idle
    case validating
    case awaitingInstallStartAck
    case awaitingUploadAck
    case uploading(partsSent: Int, totalParts: Int, progress: Double)
    case activating
    case completedWaitingWatchConfirm(faceName: String)
    case failed(reason: String)
    case cancelled

    public var isActive: Bool {
        switch self {
        case .validating, .awaitingInstallStartAck, .awaitingUploadAck, .uploading, .activating:
            return true
        default:
            return false
        }
    }

    public var progressFraction: Double {
        switch self {
        case .idle, .failed, .cancelled: return 0
        case .validating: return 0.03
        case .awaitingInstallStartAck: return 0.06
        case .awaitingUploadAck: return 0.10
        case let .uploading(_, _, progress): return 0.10 + (progress * 0.85)
        case .activating: return 0.97
        case .completedWaitingWatchConfirm: return 1.0
        }
    }

    public var statusText: String {
        switch self {
        case .idle:
            return "Siap mengirim watch face"
        case .validating:
            return "Memvalidasi struktur binary..."
        case .awaitingInstallStartAck:
            return "Meminta izin slot watch face (CMD 4:4)..."
        case .awaitingUploadAck:
            return "Menyiapkan transfer Mass Data (CMD 22:0)..."
        case let .uploading(sent, total, progress):
            return "Mengirim paket \(sent)/\(total) (\(Int((progress * 100).rounded()))%)..."
        case .activating:
            return "Mengirim perintah aktivasi watch face (CMD 4:1)..."
        case let .completedWaitingWatchConfirm(name):
            return "Paket \(name) terkirim ke jam. Periksa layar Redmi Watch 3 Active untuk konfirmasi."
        case let .failed(reason):
            return "Gagal: \(reason)"
        case .cancelled:
            return "Transfer dibatalkan oleh pengguna."
        }
    }
}

// MARK: - Diagnostic Logging

public struct DiagnosticLogEntry: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let level: Level
    public let category: String
    public let message: String

    public enum Level: String, Codable, Sendable {
        case info = "INFO"
        case success = "OK"
        case warning = "WARN"
        case error = "ERR"
        case proto = "PROTO"
    }

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        level: Level,
        category: String,
        message: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.level = level
        self.category = category
        self.message = message
    }

    public var formattedLine: String {
        let formatter = Self.timeFormatter
        return "[\(formatter.string(from: timestamp))] [\(level.rawValue)] [\(category)] \(message)"
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()
}
