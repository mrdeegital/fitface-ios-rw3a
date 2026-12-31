import SwiftUI

struct DiagnosticsView: View {
    @EnvironmentObject private var deviceManager: WatchDeviceManager
    @EnvironmentObject private var logger: DiagnosticLogger

    @State private var selectedCategory: DiagnosticLogEntry.Category? = nil
    @State private var showErrorsOnly = false

    private var filteredEntries: [DiagnosticLogEntry] {
        logger.entries.filter { entry in
            if showErrorsOnly && entry.level != .error && entry.level != .warning {
                return false
            }
            if let cat = selectedCategory, entry.category != cat {
                return false
            }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    liveInspectorCard
                    troubleshootingCard
                    logConsoleCard
                }
                .padding(16)
            }
            .background(TVATheme.oledBlack.ignoresSafeArea())
            .navigationTitle("Diagnostics")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    ShareLink(item: deviceManager.exportDiagnosticsReport()) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Ekspor Laporan Diagnostik")
                }
            }
        }
    }

    // MARK: - Live GATT & Session Inspector

    private var liveInspectorCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Inspektor Sesi & GATT")
                    .font(.headline)
                    .foregroundStyle(TVATheme.cream)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    statBox("Bluetooth", deviceManager.isBluetoothPoweredOn ? "ON" : "OFF")
                    statBox("Status", deviceManager.connectionState.rawValue)
                    statBox("Write MTU", "\(deviceManager.telemetry.negotiatedWriteMTU) B")
                    statBox("Keychain Key", KeychainAuthStore.shared.hasValidAuthKey(forDevice: deviceManager.activeAuthDeviceScope) ? "Ada (16 B)" : "Kosong")
                }

                if !deviceManager.telemetry.discoveredServiceUUIDs.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("GATT Services Terdeteksi:")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(TVATheme.amber)
                        Text(deviceManager.telemetry.discoveredServiceUUIDs.joined(separator: ", "))
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(TVATheme.cream)
                    }
                }

                if !deviceManager.telemetry.discoveredCharacteristicUUIDs.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Characteristics:")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(TVATheme.amber)
                        Text(deviceManager.telemetry.discoveredCharacteristicUUIDs.joined(separator: "\n"))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(TVATheme.muted)
                    }
                }

                if !deviceManager.telemetry.installedWatchFaces.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Watch Face di Jam (\(deviceManager.telemetry.installedWatchFaces.count) item • custom=\(deviceManager.telemetry.customWatchFaces.count), bawaan=\(deviceManager.telemetry.factoryWatchFaces.count)):")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(TVATheme.amber)
                        ForEach(deviceManager.telemetry.installedWatchFaces) { face in
                            Text("• \(face.name) | id=\(face.id) | active=\(face.isActive) | canDelete=\(face.canDelete)")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(TVATheme.cream)
                        }
                    }
                }

                if let rawAck = deviceManager.telemetry.lastRawInstallAckDiagnostic {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Last Raw CMD 4:4 Response:")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(TVATheme.amber)
                        Text(rawAck)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(TVATheme.cream)
                    }
                }
            }
        }
    }

    // MARK: - Troubleshooting Cards

    private var troubleshootingCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Panduan Troubleshooting Cepat")
                    .font(.headline)
                    .foregroundStyle(TVATheme.amber)

                tipRow(
                    title: "Jam tidak muncul saat Pindai BLE",
                    body: "Tutup sementara Mi Fitness dari App Switcher (jangan unpair!) agar jam kembali responsif, lalu ketuk Pindai BLE di tab Home."
                )
                tipRow(
                    title: "Auth Step 1/2 gagal atau HMAC mismatch",
                    body: "Pastikan 32 karakter hex Auth Key di Settings cocok dengan pairing terakhir. Pairing ulang di Mi Fitness akan mengganti Auth Key."
                )
                tipRow(
                    title: "Transfer berhenti / NACK pada 0x0055",
                    body: "Hapus 1 watch face kustom lama di jam (tab Home), dekatkan iPhone 12 (< 30 cm), naikkan timeout di Settings, lalu coba lagi."
                )
            }
        }
    }

    // MARK: - Live Log Console

    private var logConsoleCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Console Log (\(filteredEntries.count))")
                        .font(.headline)
                        .foregroundStyle(TVATheme.cream)
                    Spacer()
                    Toggle("Warn/Err", isOn: $showErrorsOnly)
                        .labelsHidden()
                        .tint(TVATheme.amber)
                    Text("Err")
                        .font(.caption2)
                        .foregroundStyle(TVATheme.muted)
                    Button("Clear", role: .destructive) {
                        logger.clear()
                    }
                    .font(.caption)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        filterChip(title: "Semua", active: selectedCategory == nil) {
                            selectedCategory = nil
                        }
                        ForEach(DiagnosticLogEntry.Category.allCases, id: \.rawValue) { cat in
                            filterChip(title: cat.rawValue, active: selectedCategory == cat) {
                                selectedCategory = (selectedCategory == cat) ? nil : cat
                            }
                        }
                    }
                }

                if filteredEntries.isEmpty {
                    Text("Tidak ada entri log pada filter saat ini.")
                        .font(.caption)
                        .foregroundStyle(TVATheme.muted)
                        .padding(.vertical, 12)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(filteredEntries.suffix(150).reversed()) { entry in
                                Text(entry.formattedLine)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(levelColor(entry.level))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .frame(minHeight: 180, maxHeight: 320)
                    .padding(10)
                    .background(Color.black.opacity(0.70), in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }

    private func statBox(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(TVATheme.muted)
            Text(value)
                .font(.system(.caption, design: .monospaced).weight(.semibold))
                .foregroundStyle(TVATheme.cream)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(TVATheme.charcoalElevated, in: RoundedRectangle(cornerRadius: 10))
    }

    private func tipRow(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(TVATheme.cream)
            Text(body).font(.caption2).foregroundStyle(TVATheme.muted)
        }
    }

    private func filterChip(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.caption2, design: .monospaced).weight(.semibold))
                .foregroundStyle(active ? .black : TVATheme.cream)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(active ? TVATheme.amber : TVATheme.charcoalElevated, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func levelColor(_ level: DiagnosticLogEntry.Level) -> Color {
        switch level {
        case .info: return TVATheme.cream.opacity(0.85)
        case .success: return TVATheme.success
        case .warning: return TVATheme.warning
        case .error: return TVATheme.danger
        case .proto: return TVATheme.amber
        }
    }
}
