import Combine
import Foundation
import UIKit

/// Centralized structured diagnostic logger for Bluetooth, Auth, Protocol, Parser, and Transfer events.
@MainActor
public final class DiagnosticLogger: ObservableObject {
    @Published public private(set) var entries: [DiagnosticLogEntry] = []

    private let maxEntries: Int

    public init(maxEntries: Int = 500) {
        self.maxEntries = maxEntries
    }

    public func log(
        _ level: DiagnosticLogEntry.Level,
        category: DiagnosticLogEntry.Category,
        _ message: String
    ) {
        entries.append(DiagnosticLogEntry(level: level, category: category, message: message))
        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
    }

    public func info(_ category: DiagnosticLogEntry.Category, _ message: String) {
        log(.info, category: category, message)
    }

    public func success(_ category: DiagnosticLogEntry.Category, _ message: String) {
        log(.success, category: category, message)
    }

    public func warning(_ category: DiagnosticLogEntry.Category, _ message: String) {
        log(.warning, category: category, message)
    }

    public func error(_ category: DiagnosticLogEntry.Category, _ message: String) {
        log(.error, category: category, message)
    }

    public func proto(_ category: DiagnosticLogEntry.Category, _ message: String) {
        log(.proto, category: category, message)
    }

    public func clear() {
        entries.removeAll()
        info(.system, "Log diagnostik dibersihkan.")
    }

    public static func hexSnippet(_ data: Data, maxBytes: Int = 24) -> String {
        let prefix = data.prefix(maxBytes).map { String(format: "%02X", $0) }.joined(separator: " ")
        return data.count > maxBytes ? "\(prefix) ... (\(data.count) B)" : "\(prefix) (\(data.count) B)"
    }

    public func buildExportReport(
        targetMAC: String,
        bluetoothStateText: String,
        connectionState: BLEConnectionState,
        telemetry: ConnectedWatchTelemetry,
        hasAuthKeyInKeychain: Bool
    ) -> String {
        let activeProfile = WatchProfileCatalog.profile(byID: telemetry.activeProfileID)
        var lines: [String] = [
            "=== FitFace Multi-Watch iOS — Diagnostic Report ===",
            "Timestamp: \(ISO8601DateFormatter().string(from: Date()))",
            "Host: \(UIDevice.current.model) (iOS \(UIDevice.current.systemVersion))",
            "Selected Watch Profile: \(activeProfile.marketingName) (\(activeProfile.primaryModelCode)) [\(activeProfile.supportStatus.rawValue)]",
            "Protocol Family: \(activeProfile.protocolFamily.rawValue)",
            "Configured MAC: \(targetMAC.isEmpty ? "(otomatis dari scan)" : targetMAC)",
            "Bluetooth Adapter: \(bluetoothStateText)",
            "Connection State: \(connectionState.rawValue)",
            "Connected Peripheral: \(telemetry.peripheralName)",
            "MiBeacon MAC (0xFE95): \(telemetry.advertisedMAC ?? "N/A")",
            "MiBeacon PID: \(telemetry.miBeaconProductID.map { String(format: "0x%04X", $0) } ?? "N/A")",
            "Model / FW / SN: \(telemetry.modelNumber ?? "-") / \(telemetry.firmwareRevision ?? "-") / \(telemetry.serialNumber ?? "-")",
            "Battery: \(telemetry.batteryPercent.map { "\($0)%" } ?? "N/A")",
            "Services: \(telemetry.discoveredServiceUUIDs.joined(separator: ", "))",
            "Characteristics: \(telemetry.discoveredCharacteristicUUIDs.joined(separator: ", "))",
            "Xiaomi V1 Service (0xFE95): \(telemetry.hasXiaomiV1Service)",
            "Chars 0x0051/0x0052/0x0055: \(telemetry.hasCommandReadChar)/\(telemetry.hasCommandWriteChar)/\(telemetry.hasDataUploadChar)",
            "Negotiated Write MTU: \(telemetry.negotiatedWriteMTU) bytes",
            "Keychain Auth Key Present: \(hasAuthKeyInKeychain)",
            "Installed Watch Faces Cached: \(telemetry.installedWatchFaces.count) (custom=\(telemetry.customWatchFaces.count), factory=\(telemetry.factoryWatchFaces.count))"
        ]
        if !telemetry.installedWatchFaces.isEmpty {
            lines.append("--- Watch Faces on Device (CMD 4:0) ---")
            for face in telemetry.installedWatchFaces {
                lines.append("  - id=\(face.id) | name=\(face.name) | active=\(face.isActive) | canDelete=\(face.canDelete)")
            }
        }
        if let rawAck = telemetry.lastRawInstallAckDiagnostic {
            lines.append("Last Raw CMD 4:4 Diagnostic: \(rawAck)")
        }
        lines.append("--- Event Log (\(entries.count) entries) ---")
        lines.append(contentsOf: entries.map(\.formattedLine))
        return lines.joined(separator: "\n")
    }
}
