import Foundation

// MARK: - Multi-Watch Support Classification

public enum WatchSupportStatus: String, Codable, CaseIterable, Sendable {
    case physicallyVerified = "Teruji fisik"
    case protocolVerified = "Teruji protokol"
    case experimental = "Eksperimental"
    case unsupported = "Belum didukung"

    public var allowsDirectWatchFaceInstall: Bool {
        self == .physicallyVerified
    }
}

public enum WatchProtocolFamily: String, Codable, CaseIterable, Sendable {
    case xiaomiBleV1 = "Xiaomi BLE V1 (0xFE95)"
    case xiaomiBleV1Experimental = "Xiaomi BLE V1 (Eksperimental)"
    case hyperOSProtobufStub = "Xiaomi HyperOS BLE (Stub Eksperimental)"
}

public enum WatchFaceContainerKind: String, Codable, Sendable {
    case xiaomiV3_240x280 = "Xiaomi V3 (240×280, thumb 156×182)"
    case xiaomiV3_390x450 = "Xiaomi V3/V2 (390×450, thumb 234×270 — belum teruji fisik)"
    case hyperOSBinUnverified = "Xiaomi HyperOS .bin (belum teruji fisik)"
}

public struct WatchDeviceProfile: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let marketingName: String
    public let modelCodes: [String]
    public let screenWidth: Int
    public let screenHeight: Int
    public let thumbnailWidth: Int?
    public let thumbnailHeight: Int?
    public let miBeaconProductID: UInt16?
    public let protocolFamily: WatchProtocolFamily
    public let watchFaceContainer: WatchFaceContainerKind
    public let maxCustomSlots: Int?
    public let expectedChunkSize: Int
    public let supportStatus: WatchSupportStatus
    public let notes: String

    public var primaryModelCode: String { modelCodes.first ?? "Unknown" }
    public var screenSummary: String { "\(screenWidth)×\(screenHeight)" }
}

// MARK: - Verified & Experimental Redmi Watch Catalog

public enum WatchProfileCatalog {
    public static let redmiWatch3Active = WatchDeviceProfile(
        id: "rw3_active",
        marketingName: "Redmi Watch 3 Active",
        modelCodes: ["M2235W1"],
        screenWidth: 240,
        screenHeight: 280,
        thumbnailWidth: 156,
        thumbnailHeight: 182,
        miBeaconProductID: 0x31EE,
        protocolFamily: .xiaomiBleV1,
        watchFaceContainer: .xiaomiV3_240x280,
        maxCustomSlots: 2,
        expectedChunkSize: 4096,
        supportStatus: .physicallyVerified,
        notes: "Teruji fisik di FW 2.7.92 (Actions ATS3085L). CMD 4:4 (field 5 & field 9) -> 22:0 -> 0x0055 -> 4:1 -> 4:0."
    )

    public static let redmiWatch3Lite = WatchDeviceProfile(
        id: "rw3_lite",
        marketingName: "Redmi Watch 3 Lite",
        modelCodes: ["M2235W1-CN", "M2247W1"],
        screenWidth: 240,
        screenHeight: 280,
        thumbnailWidth: 156,
        thumbnailHeight: 182,
        miBeaconProductID: 0x31EE,
        protocolFamily: .xiaomiBleV1,
        watchFaceContainer: .xiaomiV3_240x280,
        maxCustomSlots: 2,
        expectedChunkSize: 4096,
        supportStatus: .protocolVerified,
        notes: "Varian regional RW3 Active; protokol BLE V1 & kontainer V3 sama secara arsitektur, tetapi unit fisik Lite belum diuji langsung."
    )

    public static let redmiWatch3 = WatchDeviceProfile(
        id: "rw3",
        marketingName: "Redmi Watch 3",
        modelCodes: ["M2216W1"],
        screenWidth: 390,
        screenHeight: 450,
        thumbnailWidth: 234,
        thumbnailHeight: 270,
        miBeaconProductID: nil,
        protocolFamily: .xiaomiBleV1Experimental,
        watchFaceContainer: .xiaomiV3_390x450,
        maxCustomSlots: nil,
        expectedChunkSize: 4096,
        supportStatus: .experimental,
        notes: "AMOLED 390×450 (bukan 240×280). File RW3A diblokir Safety Gate; install watchface belum teruji di perangkat fisik."
    )

    public static let redmiWatch4 = WatchDeviceProfile(
        id: "rw4",
        marketingName: "Redmi Watch 4",
        modelCodes: ["M2315W1"],
        screenWidth: 390,
        screenHeight: 450,
        thumbnailWidth: nil,
        thumbnailHeight: nil,
        miBeaconProductID: nil,
        protocolFamily: .hyperOSProtobufStub,
        watchFaceContainer: .hyperOSBinUnverified,
        maxCustomSlots: nil,
        expectedChunkSize: 4096,
        supportStatus: .experimental,
        notes: "HyperOS / Vela RTOS. Adapter masih stub eksperimental: upload watchface belum teruji dan sengaja diblokir."
    )

    public static let redmiWatch5 = WatchDeviceProfile(
        id: "rw5",
        marketingName: "Redmi Watch 5",
        modelCodes: ["M2427W1"],
        screenWidth: 432,
        screenHeight: 514,
        thumbnailWidth: nil,
        thumbnailHeight: nil,
        miBeaconProductID: nil,
        protocolFamily: .hyperOSProtobufStub,
        watchFaceContainer: .hyperOSBinUnverified,
        maxCustomSlots: nil,
        expectedChunkSize: 4096,
        supportStatus: .unsupported,
        notes: "HyperOS (432×514 AMOLED). Stub eksperimental saja — protokol install watchface & slot belum terverifikasi."
    )

    public static let redmiWatch5Active = WatchDeviceProfile(
        id: "rw5_active",
        marketingName: "Redmi Watch 5 Active",
        modelCodes: ["M2351W1"],
        screenWidth: 320,
        screenHeight: 385,
        thumbnailWidth: nil,
        thumbnailHeight: nil,
        miBeaconProductID: nil,
        protocolFamily: .hyperOSProtobufStub,
        watchFaceContainer: .hyperOSBinUnverified,
        maxCustomSlots: nil,
        expectedChunkSize: 4096,
        supportStatus: .experimental,
        notes: "HyperOS (320×385 LCD). Stub eksperimental — protokol upload watchface belum terverifikasi di fisik."
    )

    public static let redmiWatch5Lite = WatchDeviceProfile(
        id: "rw5_lite",
        marketingName: "Redmi Watch 5 Lite",
        modelCodes: ["M2352W1"],
        screenWidth: 410,
        screenHeight: 502,
        thumbnailWidth: nil,
        thumbnailHeight: nil,
        miBeaconProductID: nil,
        protocolFamily: .hyperOSProtobufStub,
        watchFaceContainer: .hyperOSBinUnverified,
        maxCustomSlots: nil,
        expectedChunkSize: 4096,
        supportStatus: .experimental,
        notes: "HyperOS (410×502 AMOLED). Stub eksperimental — protokol upload watchface belum terverifikasi di fisik."
    )

    public static let all: [WatchDeviceProfile] = [
        redmiWatch3Active,
        redmiWatch3Lite,
        redmiWatch3,
        redmiWatch4,
        redmiWatch5,
        redmiWatch5Active,
        redmiWatch5Lite
    ]

    public static func profile(byID id: String) -> WatchDeviceProfile {
        all.first { $0.id == id } ?? redmiWatch3Active
    }

    /// Best-effort profile identification from GATT/Protobuf model code, MiBeacon PID, or BLE advertised name.
    public static func match(modelCode: String?, productID: UInt16?, advertisedName: String?) -> WatchDeviceProfile? {
        if let code = modelCode?.uppercased().trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
            if code == "M2235W1" { return redmiWatch3Active }
            if code == "M2247W1" { return redmiWatch3Lite }
            if code == "M2216W1" { return redmiWatch3 }
            if code == "M2315W1" { return redmiWatch4 }
            if code == "M2427W1" { return redmiWatch5 }
            if code == "M2351W1" { return redmiWatch5Active }
            if code == "M2352W1" { return redmiWatch5Lite }
        }
        if productID == 0x31EE {
            return redmiWatch3Active
        }
        if let name = advertisedName?.lowercased() {
            if name.contains("watch 3 active") || name.contains("m2235w1") { return redmiWatch3Active }
            if name.contains("watch 3 lite") || name.contains("m2247w1") { return redmiWatch3Lite }
            if name.contains("watch 5 active") || name.contains("m2351w1") { return redmiWatch5Active }
            if name.contains("watch 5 lite") || name.contains("m2352w1") { return redmiWatch5Lite }
            if name.contains("watch 5") || name.contains("m2427w1") { return redmiWatch5 }
            if name.contains("watch 4") || name.contains("m2315w1") { return redmiWatch4 }
            if name.contains("watch 3") || name.contains("m2216w1") { return redmiWatch3 }
        }
        return nil
    }
}

// MARK: - Protocol Adapter Contract & Implementations

public enum WatchProtocolAdapterError: Error, LocalizedError, Equatable {
    case experimentalStubUnsupported(model: String, operation: String)
    case incompatibleWatchFaceForProfile(model: String, detail: String)

    public var errorDescription: String? {
        switch self {
        case let .experimentalStubUnsupported(model, operation):
            return "\(model) masih memakai adapter stub eksperimental — operasi '\(operation)' sengaja dinonaktifkan sampai protokol fisiknya terverifikasi."
        case let .incompatibleWatchFaceForProfile(model, detail):
            return "File watch face tidak cocok untuk \(model): \(detail)"
        }
    }
}

public protocol WatchProtocolAdapter {
    var profile: WatchDeviceProfile { get }
    var isExperimentalStub: Bool { get }
    var supportsDirectWatchFaceInstall: Bool { get }
    var supportsScreenWakeToggle: Bool { get }

    func buildInstallStartCommand(watchfaceID: String, byteSize: Int) throws -> Data
    func buildDataUploadRequest(watchfaceBytes: Data) throws -> Data
    func buildMassDataParts(watchfaceBytes: Data, chunkSize: Int, resumePosition: Int) throws -> [Data]
    func buildSetWatchFaceCommand(watchfaceID: String) throws -> Data
    func buildDeleteWatchFaceCommand(watchfaceID: String) throws -> Data
    func buildListWatchFacesCommand() throws -> Data
    func buildScreenWakeCommands(enabled: Bool) throws -> [Data]
}

/// Verified Xiaomi BLE V1 adapter (proven on Redmi Watch 3 Active M2235W1 FW 2.7.92; shared by RW3 Lite).
public struct XiaomiBleV1WatchAdapter: WatchProtocolAdapter {
    public let profile: WatchDeviceProfile
    public var isExperimentalStub: Bool { false }
    public var supportsDirectWatchFaceInstall: Bool {
        profile.id == WatchProfileCatalog.redmiWatch3Active.id || profile.id == WatchProfileCatalog.redmiWatch3Lite.id
    }
    public var supportsScreenWakeToggle: Bool { true }

    public init(profile: WatchDeviceProfile) {
        self.profile = profile
    }

    public func buildInstallStartCommand(watchfaceID: String, byteSize: Int) throws -> Data {
        try XiaomiProtobuf.buildWatchFaceInstallStartCommand(watchfaceID: watchfaceID, byteSize: byteSize)
    }

    public func buildDataUploadRequest(watchfaceBytes: Data) throws -> Data {
        try XiaomiProtobuf.buildWatchFaceDataUploadRequest(watchfaceBytes: watchfaceBytes)
    }

    public func buildMassDataParts(watchfaceBytes: Data, chunkSize: Int, resumePosition: Int) throws -> [Data] {
        XiaomiProtobuf.buildMassDataUploadParts(
            watchfaceBytes: watchfaceBytes,
            chunkSize: chunkSize,
            resumePosition: resumePosition
        )
    }

    public func buildSetWatchFaceCommand(watchfaceID: String) throws -> Data {
        try XiaomiProtobuf.buildSetWatchFaceCommand(watchfaceID: watchfaceID)
    }

    public func buildDeleteWatchFaceCommand(watchfaceID: String) throws -> Data {
        try XiaomiProtobuf.buildDeleteWatchFaceCommand(watchfaceID: watchfaceID)
    }

    public func buildListWatchFacesCommand() throws -> Data {
        try XiaomiProtobuf.buildRequestWatchFaceListCommand()
    }

    public func buildScreenWakeCommands(enabled: Bool) throws -> [Data] {
        [
            try XiaomiProtobuf.buildSetScreenOnNotificationsCommand(enabled: enabled),
            try XiaomiProtobuf.buildSetMiscNotificationWakeCommand(wakeScreen: enabled, onlyWhenPhoneLocked: false)
        ]
    }
}

/// Experimental Xiaomi BLE V1 adapter for Redmi Watch 3 (`M2216W1`, 390×450 AMOLED).
/// Read-only list / wake commands reuse Xiaomi V1 protobuf, while watchface upload stays gated until physically verified.
public struct ExperimentalXiaomiV1WatchAdapter: WatchProtocolAdapter {
    public let profile: WatchDeviceProfile
    public var isExperimentalStub: Bool { true }
    public var supportsDirectWatchFaceInstall: Bool { false }
    public var supportsScreenWakeToggle: Bool { true }

    public init(profile: WatchDeviceProfile) {
        self.profile = profile
    }

    public func buildInstallStartCommand(watchfaceID: String, byteSize: Int) throws -> Data {
        throw WatchProtocolAdapterError.experimentalStubUnsupported(
            model: "\(profile.marketingName) (\(profile.primaryModelCode))",
            operation: "CMD 4:4 WatchFaceInstallStart"
        )
    }

    public func buildDataUploadRequest(watchfaceBytes: Data) throws -> Data {
        throw WatchProtocolAdapterError.experimentalStubUnsupported(
            model: "\(profile.marketingName) (\(profile.primaryModelCode))",
            operation: "CMD 22:0 DataUploadRequest"
        )
    }

    public func buildMassDataParts(watchfaceBytes: Data, chunkSize: Int, resumePosition: Int) throws -> [Data] {
        throw WatchProtocolAdapterError.experimentalStubUnsupported(
            model: "\(profile.marketingName) (\(profile.primaryModelCode))",
            operation: "0x0055 MassDataUpload"
        )
    }

    public func buildSetWatchFaceCommand(watchfaceID: String) throws -> Data {
        try XiaomiProtobuf.buildSetWatchFaceCommand(watchfaceID: watchfaceID)
    }

    public func buildDeleteWatchFaceCommand(watchfaceID: String) throws -> Data {
        try XiaomiProtobuf.buildDeleteWatchFaceCommand(watchfaceID: watchfaceID)
    }

    public func buildListWatchFacesCommand() throws -> Data {
        try XiaomiProtobuf.buildRequestWatchFaceListCommand()
    }

    public func buildScreenWakeCommands(enabled: Bool) throws -> [Data] {
        [
            try XiaomiProtobuf.buildSetScreenOnNotificationsCommand(enabled: enabled),
            try XiaomiProtobuf.buildSetMiscNotificationWakeCommand(wakeScreen: enabled, onlyWhenPhoneLocked: false)
        ]
    }
}

/// Honest experimental stub for HyperOS-era Redmi Watch 4 / 5 / 5 Active / 5 Lite.
/// Never pretends to install unverified watchface binaries or emit unverified upload frames.
public struct ExperimentalHyperOSWatchAdapter: WatchProtocolAdapter {
    public let profile: WatchDeviceProfile
    public var isExperimentalStub: Bool { true }
    public var supportsDirectWatchFaceInstall: Bool { false }
    public var supportsScreenWakeToggle: Bool { false }

    public init(profile: WatchDeviceProfile) {
        self.profile = profile
    }

    public func buildInstallStartCommand(watchfaceID: String, byteSize: Int) throws -> Data {
        throw WatchProtocolAdapterError.experimentalStubUnsupported(
            model: "\(profile.marketingName) (\(profile.primaryModelCode))",
            operation: "WatchFaceInstallStart (HyperOS belum teruji)"
        )
    }

    public func buildDataUploadRequest(watchfaceBytes: Data) throws -> Data {
        throw WatchProtocolAdapterError.experimentalStubUnsupported(
            model: "\(profile.marketingName) (\(profile.primaryModelCode))",
            operation: "DataUploadRequest (HyperOS belum teruji)"
        )
    }

    public func buildMassDataParts(watchfaceBytes: Data, chunkSize: Int, resumePosition: Int) throws -> [Data] {
        throw WatchProtocolAdapterError.experimentalStubUnsupported(
            model: "\(profile.marketingName) (\(profile.primaryModelCode))",
            operation: "MassDataUpload (HyperOS belum teruji)"
        )
    }

    public func buildSetWatchFaceCommand(watchfaceID: String) throws -> Data {
        throw WatchProtocolAdapterError.experimentalStubUnsupported(
            model: "\(profile.marketingName) (\(profile.primaryModelCode))",
            operation: "WatchFaceSet (HyperOS belum teruji)"
        )
    }

    public func buildDeleteWatchFaceCommand(watchfaceID: String) throws -> Data {
        throw WatchProtocolAdapterError.experimentalStubUnsupported(
            model: "\(profile.marketingName) (\(profile.primaryModelCode))",
            operation: "WatchFaceDelete (HyperOS belum teruji)"
        )
    }

    public func buildListWatchFacesCommand() throws -> Data {
        throw WatchProtocolAdapterError.experimentalStubUnsupported(
            model: "\(profile.marketingName) (\(profile.primaryModelCode))",
            operation: "WatchFaceList (HyperOS belum teruji)"
        )
    }

    public func buildScreenWakeCommands(enabled: Bool) throws -> [Data] {
        throw WatchProtocolAdapterError.experimentalStubUnsupported(
            model: "\(profile.marketingName) (\(profile.primaryModelCode))",
            operation: "AutoScreenWake (HyperOS belum teruji)"
        )
    }
}

public enum WatchProtocolAdapterRegistry {
    public static func adapter(for profile: WatchDeviceProfile) -> WatchProtocolAdapter {
        switch profile.protocolFamily {
        case .xiaomiBleV1:
            return XiaomiBleV1WatchAdapter(profile: profile)
        case .xiaomiBleV1Experimental:
            return ExperimentalXiaomiV1WatchAdapter(profile: profile)
        case .hyperOSProtobufStub:
            return ExperimentalHyperOSWatchAdapter(profile: profile)
        }
    }
}
