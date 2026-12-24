import CoreBluetooth
import SwiftUI

struct DeviceView: View {
    @EnvironmentObject private var bleManager: BLEWatchManager
    @State private var showDiagnostics = false
    @State private var searchQuery = ""

    private var filteredDevices: [DiscoveredWatchDevice] {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return bleManager.discoveredDevices }
        let q = trimmed.lowercased()
        return bleManager.discoveredDevices.filter { dev in
            dev.name.lowercased().contains(q)
                || (dev.miBeacon?.advertisedMAC?.lowercased().contains(q) == true)
                || dev.id.uuidString.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    statusHeroCard

                    if bleManager.transferStage != .idle {
                        activeTransferCard
                    }

                    if let error = bleManager.lastError {
                        errorBanner(error)
                    }

                    if bleManager.connectionState.isConnected {
                        connectedTelemetryCard
                    }

                    scannerSection
                    diagnosticsSection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(TVATheme.background.ignoresSafeArea())
            .navigationTitle("Device")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    ShareLink(item: bleManager.exportDiagnosticsText()) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Ekspor Log Diagnostik")
                }
            }
        }
    }

    // MARK: - Status Hero Card

    private var statusHeroCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("TIME VARIANCE COMPANION")
                            .font(.system(.caption2, design: .monospaced).weight(.bold))
                            .foregroundStyle(TVATheme.amber)
                        Text(bleManager.connectionState.isConnected ? bleManager.telemetry.peripheralName : RedmiWatch3ActiveSpec.marketingName)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(TVATheme.cream)
                        Text("Model \(bleManager.telemetry.modelNumber ?? RedmiWatch3ActiveSpec.modelNumber) • Target \(bleManager.targetMAC)")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(TVATheme.mutedText)
                    }
                    Spacer()
                    StatusPill(
                        bleManager.connectionState.rawValue,
                        color: statusColor(for: bleManager.connectionState),
                        systemImage: statusIcon(for: bleManager.connectionState)
                    )
                }

                Divider().overlay(TVATheme.border)

                HStack(spacing: 10) {
                    Image(systemName: bleManager.bluetoothState == .poweredOn ? "dot.radiowaves.left.and.right" : "exclamationmark.triangle.fill")
                        .foregroundStyle(bleManager.bluetoothState == .poweredOn ? TVATheme.amber : TVATheme.danger)
                    Text(bleManager.bluetoothStateDescription)
                        .font(.footnote)
                        .foregroundStyle(TVATheme.cream.opacity(0.9))
                }

                // Action Buttons (Real CoreBluetooth Actions Only)
                HStack(spacing: 10) {
                    if bleManager.connectionState == .scanning {
                        Button {
                            bleManager.stopScan()
                        } label: {
                            Label("Hentikan", systemImage: "stop.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(TVATheme.burntOrange)
                    } else {
                        Button {
                            bleManager.startScan()
                        } label: {
                            Label("Pindai BLE", systemImage: "antenna.radiowaves.left.and.right")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(TVATheme.amber)
                        .foregroundStyle(.black)
                        .disabled(bleManager.bluetoothState != .poweredOn)
                    }

                    if bleManager.connectionState.isConnected {
                        Button(role: .destructive) {
                            bleManager.disconnect()
                        } label: {
                            Label("Putuskan", systemImage: "xmark.circle")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    } else if bleManager.savedPeripheralID != nil {
                        Button {
                            bleManager.reconnectSavedDevice()
                        } label: {
                            Label("Reconnect", systemImage: "arrow.clockwise")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(bleManager.bluetoothState != .poweredOn)
                    }
                }
            }
        }
    }

    // MARK: - Active Transfer Progress Card

    private var activeTransferCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Transfer Watch Face BLE", systemImage: "arrow.up.circle.fill")
                        .font(.headline)
                        .foregroundStyle(TVATheme.amber)
                    Spacer()
                    if bleManager.transferStage.isActive {
                        Button("Batal", role: .destructive) {
                            bleManager.cancelTransfer()
                        }
                        .font(.caption.weight(.semibold))
                    } else {
                        Button("Tutup") {
                            bleManager.resetTransferBanner()
                        }
                        .font(.caption.weight(.semibold))
                    }
                }

                ProgressView(value: bleManager.transferStage.progressFraction)
                    .tint(TVATheme.amber)

                Text(bleManager.transferStage.statusText)
                    .font(.footnote)
                    .foregroundStyle(TVATheme.cream)
            }
        }
    }

    // MARK: - Connected Watch Telemetry & Xiaomi V1 Auth

    private var connectedTelemetryCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Informasi Perangkat Terhubung")
                        .font(.headline)
                        .foregroundStyle(TVATheme.cream)
                    Spacer()
                    if let battery = bleManager.telemetry.batteryPercent {
                        StatusPill("\(battery)%", color: battery > 20 ? TVATheme.success : TVATheme.danger, systemImage: "battery.75")
                    }
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    telemetryCell("Model", bleManager.telemetry.modelNumber ?? "Menunggu GATT/Auth")
                    telemetryCell("Firmware", bleManager.telemetry.firmwareRevision ?? "Menunggu GATT/Auth")
                    telemetryCell("MAC (0xFE95)", bleManager.telemetry.advertisedMAC ?? "Tidak diiklankan")
                    telemetryCell("Write MTU", "\(bleManager.telemetry.negotiatedWriteLength) B/paket")
                    telemetryCell("Layanan 0xFE95", bleManager.telemetry.hasXiaomiV1Service ? "Tersedia" : "Tidak Ditemukan")
                    telemetryCell("Upload 0x0055", bleManager.telemetry.hasXiaomiMassUploadChar ? "Siap" : "Tidak Tersedia")
                }

                Divider().overlay(TVATheme.border)

                if bleManager.connectionState == .authenticated {
                    HStack {
                        StatusPill("Saluran AES-128-CCM Aktif", color: TVATheme.success, systemImage: "lock.shield.fill")
                        Spacer()
                        Button {
                            bleManager.refreshAuthenticatedWatchInfo()
                        } label: {
                            Label("Segarkan", systemImage: "arrow.triangle.2.circlepath")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                    }

                    if !bleManager.telemetry.installedWatchFaces.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Watch Face Terpasang di Jam (\(bleManager.telemetry.installedWatchFaces.count))")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(TVATheme.mutedText)
                            ForEach(bleManager.telemetry.installedWatchFaces) { face in
                                HStack {
                                    Text(face.name)
                                        .font(.caption)
                                        .foregroundStyle(TVATheme.cream)
                                    Spacer()
                                    if face.isActive {
                                        StatusPill("Aktif", color: TVATheme.amber)
                                    }
                                    Text(face.id)
                                        .font(.system(.caption2, design: .monospaced))
                                        .foregroundStyle(TVATheme.mutedText)
                                }
                            }
                        }
                        .padding(.top, 4)
                    }
                } else if bleManager.telemetry.hasXiaomiV1Service {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Autentikasi Xiaomi BLE V1 diperlukan hanya untuk transfer langsung file `.bin`. Tidak perlu jika Anda memakai Mi Fitness Photo-Dial PNG.")
                            .font(.caption)
                            .foregroundStyle(TVATheme.mutedText)

                        Button {
                            bleManager.authenticateXiaomiV1()
                        } label: {
                            Label(
                                bleManager.connectionState == .authenticating ? "Mengautentikasi..." : "Autentikasi Xiaomi V1 (Keychain Key)",
                                systemImage: "key.fill"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(TVATheme.burntOrange)
                        .disabled(bleManager.connectionState == .authenticating)
                    }
                }
            }
        }
    }

    // MARK: - Discovered Devices List

    private var scannerSection: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Perangkat BLE Terdeteksi (\(filteredDevices.count))")
                        .font(.headline)
                        .foregroundStyle(TVATheme.cream)
                    Spacer()
                    if bleManager.connectionState == .scanning {
                        ProgressView()
                            .tint(TVATheme.amber)
                    }
                }

                TextField("Filter nama, MAC 0xFE95, atau UUID...", text: $searchQuery)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)

                if filteredDevices.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "sensor.tag.radiowaves.forward")
                            .font(.largeTitle)
                            .foregroundStyle(TVATheme.mutedText)
                        Text(bleManager.connectionState == .scanning
                             ? "Mencari perangkat BLE di sekitar iPhone 12..."
                             : "Ketuk 'Pindai BLE' untuk mendeteksi Redmi Watch 3 Active.")
                            .font(.subheadline)
                            .foregroundStyle(TVATheme.cream)
                            .multilineTextAlignment(.center)
                        Text("Tip iOS: Jika jam sedang aktif dengan Mi Fitness, FitFace iOS juga memeriksa perangkat yang sudah terhubung ke iOS via layanan 0xFE95 / 0x180F.")
                            .font(.caption)
                            .foregroundStyle(TVATheme.mutedText)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredDevices) { device in
                            discoveredDeviceRow(device)
                        }
                    }
                }
            }
        }
    }

    private func discoveredDeviceRow(_ device: DiscoveredWatchDevice) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(device.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(TVATheme.cream)
                        if device.matchesConfiguredTargetMAC {
                            StatusPill("TARGET MAC", color: TVATheme.success)
                        } else if device.isLikelyRedmiWatch3Active {
                            StatusPill("RW3A", color: TVATheme.amber)
                        }
                    }

                    Text("MAC: \(device.displayMAC)")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(device.miBeacon?.advertisedMAC != nil ? TVATheme.amber : TVATheme.mutedText)

                    HStack(spacing: 10) {
                        Text(device.signalDescription)
                        if let pid = device.miBeacon?.productID {
                            Text(String(format: "PID 0x%04X", pid))
                        }
                    }
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(TVATheme.mutedText)
                }

                Spacer()

                Button("Hubungkan") {
                    bleManager.connect(to: device)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(device.isLikelyRedmiWatch3Active ? TVATheme.amber : TVATheme.surfaceElevated)
                .foregroundStyle(device.isLikelyRedmiWatch3Active ? .black : TVATheme.cream)
            }

            if device.isAlreadyConnectedToiOS {
                Label("Sudah terhubung di sistem iOS (kemungkinan Mi Fitness aktif)", systemImage: "iphone.radiowaves.left.and.right")
                    .font(.caption2)
                    .foregroundStyle(TVATheme.warning)
            }
        }
        .padding(12)
        .background(TVATheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(device.isLikelyRedmiWatch3Active ? TVATheme.amber.opacity(0.6) : TVATheme.border, lineWidth: 0.9)
        )
    }

    // MARK: - Diagnostic Log Console

    private var diagnosticsSection: some View {
        TVACard {
            DisclosureGroup(isExpanded: $showDiagnostics) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        ShareLink(item: bleManager.exportDiagnosticsText()) {
                            Label("Bagikan Log", systemImage: "square.and.arrow.up")
                                .font(.caption)
                        }
                        Spacer()
                        Button("Bersihkan", role: .destructive) {
                            bleManager.clearLogs()
                        }
                        .font(.caption)
                    }
                    .padding(.top, 6)

                    if bleManager.logs.isEmpty {
                        Text("Belum ada entri log.")
                            .font(.caption)
                            .foregroundStyle(TVATheme.mutedText)
                    } else {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 4) {
                                ForEach(bleManager.logs.suffix(80).reversed()) { entry in
                                    Text(entry.formattedLine)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(logColor(for: entry.level))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                        .frame(maxHeight: 220)
                        .padding(8)
                        .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            } label: {
                HStack {
                    Label("Log Diagnostik BLE (\(bleManager.logs.count))", systemImage: "terminal.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(TVATheme.cream)
                }
            }
            .tint(TVATheme.amber)
        }
    }

    // MARK: - Helpers

    private func telemetryCell(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(TVATheme.mutedText)
            Text(value)
                .font(.system(.caption, design: .monospaced).weight(.medium))
                .foregroundStyle(TVATheme.cream)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(TVATheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 10))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.octagon.fill")
                .foregroundStyle(TVATheme.danger)
            Text(message)
                .font(.footnote)
                .foregroundStyle(TVATheme.cream)
            Spacer()
        }
        .padding(12)
        .background(TVATheme.danger.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(TVATheme.danger.opacity(0.5), lineWidth: 1))
    }

    private func statusColor(for state: BLEConnectionState) -> Color {
        switch state {
        case .authenticated: return TVATheme.success
        case .connectedReadOnly, .transferring: return TVATheme.amber
        case .scanning, .connecting, .discoveringServices, .authenticating: return TVATheme.warning
        case .bluetoothUnavailable, .error: return TVATheme.danger
        case .idle: return TVATheme.mutedText
        }
    }

    private func statusIcon(for state: BLEConnectionState) -> String {
        switch state {
        case .authenticated: return "checkmark.shield.fill"
        case .connectedReadOnly: return "link"
        case .transferring: return "arrow.up.circle.fill"
        case .scanning: return "wave.3.right"
        case .bluetoothUnavailable, .error: return "exclamationmark.triangle.fill"
        default: return "applewatch"
        }
    }

    private func logColor(for level: DiagnosticLogEntry.Level) -> Color {
        switch level {
        case .info: return TVATheme.cream.opacity(0.85)
        case .success: return TVATheme.success
        case .warning: return TVATheme.warning
        case .error: return TVATheme.danger
        case .proto: return TVATheme.amber
        }
    }
}
