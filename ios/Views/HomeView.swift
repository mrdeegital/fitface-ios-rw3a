import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var deviceManager: WatchDeviceManager
    @EnvironmentObject private var library: WatchFaceLibraryStore

    let onOpenInstall: (UUID?) -> Void
    let onOpenSettings: () -> Void
    let onOpenDiagnostics: () -> Void

    @State private var filterText = ""
    @State private var facePendingDelete: InstalledWatchFaceSummary?

    private var filteredDevices: [DiscoveredWatchDevice] {
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return deviceManager.discoveredDevices }
        return deviceManager.discoveredDevices.filter { dev in
            dev.name.lowercased().contains(q)
                || (dev.miBeacon?.advertisedMAC?.lowercased().contains(q) == true)
                || dev.id.uuidString.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    heroConnectionCard

                    if let error = deviceManager.lastError {
                        errorBanner(error)
                    }

                    if deviceManager.connectionState.isConnected {
                        telemetryCard
                        onWatchFacesCard
                    }

                    scannerCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(TVATheme.oledBlack.ignoresSafeArea())
            .navigationTitle("FitFace iOS")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        onOpenDiagnostics()
                    } label: {
                        Image(systemName: "waveform.path.ecg")
                    }
                    .accessibilityLabel("Buka Diagnostics")
                }
            }
            .confirmationDialog(
                "Hapus watch face dari smartwatch?",
                isPresented: Binding(
                    get: { facePendingDelete != nil },
                    set: { if !$0 { facePendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let face = facePendingDelete {
                    Button("Hapus \"\(face.name)\"", role: .destructive) {
                        deviceManager.deleteUserWatchFaceOnWatch(face)
                        facePendingDelete = nil
                    }
                }
                Button("Batal", role: .cancel) { facePendingDelete = nil }
            } message: {
                if let face = facePendingDelete {
                    Text("Watch face custom \"\(face.name)\" (ID \(face.id)) akan dihapus\(face.isActive ? " setelah dialihkan sementara ke face bawaan pabrik" : ""). Watch face bawaan pabrik (canDelete=false) tidak pernah dihapus.")
                }
            }
        }
    }

    // MARK: - Hero Connection Card

    private var heroConnectionCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("STANDALONE BLE COMPANION")
                            .font(.system(.caption2, design: .monospaced).weight(.bold))
                            .foregroundStyle(TVATheme.amber)
                        Text(deviceManager.connectionState.isConnected ? deviceManager.telemetry.peripheralName : deviceManager.selectedWatchProfile.marketingName)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(TVATheme.cream)
                        Text("Model \(deviceManager.telemetry.modelNumber ?? deviceManager.selectedWatchProfile.primaryModelCode) • \(deviceManager.selectedWatchProfile.supportStatus.rawValue)\(deviceManager.targetMAC.isEmpty ? "" : " • \(deviceManager.targetMAC)")")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(TVATheme.muted)
                    }
                    Spacer()
                    StatusPill(
                        deviceManager.connectionState.rawValue,
                        color: stateColor(deviceManager.connectionState),
                        icon: stateIcon(deviceManager.connectionState)
                    )
                }

                HStack(spacing: 8) {
                    Image(systemName: deviceManager.isBluetoothPoweredOn ? "dot.radiowaves.left.and.right" : "exclamationmark.triangle.fill")
                        .foregroundStyle(deviceManager.isBluetoothPoweredOn ? TVATheme.amber : TVATheme.danger)
                    Text(deviceManager.bluetoothAdapterDescription)
                        .font(.footnote)
                        .foregroundStyle(TVATheme.cream.opacity(0.9))
                }

                HStack(spacing: 10) {
                    if deviceManager.connectionState == .scanning {
                        Button {
                            deviceManager.stopScan()
                        } label: {
                            Label("Hentikan", systemImage: "stop.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(TVATheme.burntOrange)
                    } else {
                        Button {
                            deviceManager.startScan()
                        } label: {
                            Label("Pindai BLE", systemImage: "antenna.radiowaves.left.and.right")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(TVATheme.amber)
                        .foregroundStyle(.black)
                        .disabled(!deviceManager.isBluetoothPoweredOn)
                    }

                    if deviceManager.connectionState.isConnected {
                        Button(role: .destructive) {
                            deviceManager.disconnect()
                        } label: {
                            Label("Putuskan", systemImage: "xmark.circle")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    } else if deviceManager.hasSavedPeripheral {
                        Button {
                            deviceManager.reconnectSavedDevice()
                        } label: {
                            Label("Reconnect", systemImage: "arrow.clockwise")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(!deviceManager.isBluetoothPoweredOn)
                    }
                }

                if deviceManager.connectionState == .authenticatedReady {
                    Button {
                        onOpenInstall(library.watchFaces.first?.id)
                    } label: {
                        Label("Pasang Watch Face Langsung via BLE", systemImage: "arrow.down.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(TVATheme.success)
                    .foregroundStyle(.black)
                }
            }
        }
    }

    // MARK: - Telemetry & Auth Card

    private var telemetryCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Status Smartwatch")
                        .font(.headline)
                        .foregroundStyle(TVATheme.cream)
                    Spacer()
                    if let bat = deviceManager.telemetry.batteryPercent {
                        StatusPill("\(bat)%", color: bat > 20 ? TVATheme.success : TVATheme.danger, icon: "battery.75")
                    }
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    metricTile("Model", deviceManager.telemetry.modelNumber ?? "Menunggu Auth/DIS")
                    metricTile("Firmware", deviceManager.telemetry.firmwareRevision ?? "Menunggu Auth/DIS")
                    metricTile("MAC (0xFE95)", deviceManager.telemetry.advertisedMAC ?? "iOS UUID")
                    metricTile("Write MTU", "\(deviceManager.telemetry.negotiatedWriteMTU) B/paket")
                    metricTile("Service 0xFE95", deviceManager.telemetry.hasXiaomiV1Service ? "Tersedia" : "Tidak Ada")
                    metricTile("Upload 0x0055", deviceManager.telemetry.hasDataUploadChar ? "Siap" : "Tidak Ada")
                }

                Divider().overlay(TVATheme.hairline)

                if deviceManager.connectionState == .authenticatedReady {
                    HStack {
                        StatusPill("Saluran AES-128-CCM Aktif", color: TVATheme.success, icon: "lock.shield.fill")
                        Spacer()
                        Button {
                            deviceManager.refreshWatchStatus()
                        } label: {
                            Label("Segarkan", systemImage: "arrow.triangle.2.circlepath")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                    }
                } else if deviceManager.telemetry.hasXiaomiV1Service {
                    VStack(alignment: .leading, spacing: 10) {
                        if KeychainAuthStore.shared.hasValidAuthKey(forDevice: deviceManager.activeAuthDeviceScope) {
                            Button {
                                deviceManager.authenticateXiaomiV1()
                            } label: {
                                Label(
                                    deviceManager.connectionState == .authenticating ? "Mengautentikasi..." : "Autentikasi Xiaomi V1",
                                    systemImage: "key.fill"
                                )
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(TVATheme.burntOrange)
                            .disabled(deviceManager.connectionState == .authenticating)
                        } else {
                            Text("Auth Key 32-hex belum diatur di Keychain. Masukkan Auth Key resmi di Settings untuk mengaktifkan instalasi BLE langsung.")
                                .font(.caption)
                                .foregroundStyle(TVATheme.warning)
                            Button {
                                onOpenSettings()
                            } label: {
                                Label("Atur Xiaomi Auth Key di Settings", systemImage: "key.viewfinder")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(TVATheme.burntOrange)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Installed Watch Faces on Smartwatch (CMD 4:0 / 4:1 / 4:2)

    private var onWatchFacesCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Watch Face di Smartwatch (\(deviceManager.telemetry.installedWatchFaces.count))")
                        .font(.headline)
                        .foregroundStyle(TVATheme.cream)
                    Spacer()
                    if deviceManager.connectionState == .authenticatedReady {
                        Button {
                            deviceManager.refreshWatchStatus()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(TVATheme.amber)
                    }
                }

                if deviceManager.telemetry.installedWatchFaces.isEmpty {
                    Text(deviceManager.connectionState == .authenticatedReady
                         ? "Ketuk tombol segarkan untuk membaca daftar watch face yang tersimpan di Redmi Watch 3 Active."
                         : "Selesaikan Autentikasi Xiaomi V1 untuk melihat, mengganti, atau menghapus watch face yang tersimpan di jam.")
                        .font(.caption)
                        .foregroundStyle(TVATheme.muted)
                } else {
                    ForEach(deviceManager.telemetry.installedWatchFaces) { face in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(face.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(TVATheme.cream)
                                    if face.isActive {
                                        StatusPill("Aktif", color: TVATheme.amber)
                                    }
                                }
                                Text("ID: \(face.id) • \(face.canDelete ? "Custom" : "Bawaan")")
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundStyle(TVATheme.muted)
                            }
                            Spacer()
                            if !face.isActive {
                                Button("Aktifkan") {
                                    deviceManager.activateWatchFaceOnWatch(id: face.id)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                            if face.canDelete {
                                Button(role: .destructive) {
                                    facePendingDelete = face
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            } else {
                                Image(systemName: "lock.fill")
                                    .font(.caption)
                                    .foregroundStyle(TVATheme.muted)
                            }
                        }
                        .padding(10)
                        .background(TVATheme.charcoalElevated, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
    }

    // MARK: - BLE Discovery List

    private var scannerCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Perangkat BLE Sekitar (\(filteredDevices.count))")
                        .font(.headline)
                        .foregroundStyle(TVATheme.cream)
                    Spacer()
                    if deviceManager.connectionState == .scanning {
                        ProgressView().tint(TVATheme.amber)
                    }
                }

                TextField("Filter nama, MAC 0xFE95, atau UUID...", text: $filterText)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)

                if filteredDevices.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "sensor.tag.radiowaves.forward")
                            .font(.largeTitle)
                            .foregroundStyle(TVATheme.muted)
                        Text(deviceManager.connectionState == .scanning
                             ? "Memindai sinyal BLE di sekitar iPhone 12..."
                             : "Ketuk 'Pindai BLE' untuk menemukan Redmi Watch 3 Active.")
                            .font(.subheadline)
                            .foregroundStyle(TVATheme.cream)
                            .multilineTextAlignment(.center)
                        Text("Tip: Jika Mi Fitness sedang berjalan di latar belakang, tutup sementara dari App Switcher (jangan unpair!) agar koneksi BLE V1 langsung bebas.")
                            .font(.caption)
                            .foregroundStyle(TVATheme.muted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredDevices) { dev in
                            HStack(alignment: .center, spacing: 10) {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(dev.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(TVATheme.cream)
                                        if dev.matchesTargetMAC {
                                            StatusPill("TARGET", color: TVATheme.success)
                                        } else if dev.isLikelyRedmiWatch3Active {
                                            StatusPill("RW3A", color: TVATheme.amber)
                                        }
                                    }
                                    Text("MAC: \(dev.displayMAC)")
                                        .font(.system(.caption2, design: .monospaced))
                                        .foregroundStyle(dev.miBeacon?.advertisedMAC != nil ? TVATheme.amber : TVATheme.muted)
                                    HStack(spacing: 8) {
                                        Text(dev.proximityLabel)
                                        if let pid = dev.miBeacon?.productID {
                                            Text(String(format: "PID 0x%04X", pid))
                                        }
                                    }
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundStyle(TVATheme.muted)
                                }
                                Spacer()
                                Button("Hubungkan") {
                                    deviceManager.connect(to: dev)
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .tint(dev.isLikelyRedmiWatch3Active ? TVATheme.amber : TVATheme.charcoalElevated)
                                .foregroundStyle(dev.isLikelyRedmiWatch3Active ? .black : TVATheme.cream)
                            }
                            .padding(12)
                            .background(TVATheme.charcoalElevated, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(dev.isLikelyRedmiWatch3Active ? TVATheme.amber.opacity(0.55) : TVATheme.hairline, lineWidth: 0.9)
                            )
                        }
                    }
                }
            }
        }
    }

    private func metricTile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption2).foregroundStyle(TVATheme.muted)
            Text(value)
                .font(.system(.caption, design: .monospaced).weight(.medium))
                .foregroundStyle(TVATheme.cream)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(TVATheme.charcoalElevated, in: RoundedRectangle(cornerRadius: 10))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.octagon.fill").foregroundStyle(TVATheme.danger)
            Text(message).font(.footnote).foregroundStyle(TVATheme.cream)
            Spacer()
        }
        .padding(12)
        .background(TVATheme.danger.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(TVATheme.danger.opacity(0.45), lineWidth: 1))
    }

    private func stateColor(_ state: BLEConnectionState) -> Color {
        switch state {
        case .authenticatedReady: return TVATheme.success
        case .connectedUnauthenticated, .transferring: return TVATheme.amber
        case .scanning, .connecting, .discoveringServices, .authenticating: return TVATheme.warning
        case .bluetoothUnavailable, .error: return TVATheme.danger
        case .idle: return TVATheme.muted
        }
    }

    private func stateIcon(_ state: BLEConnectionState) -> String {
        switch state {
        case .authenticatedReady: return "checkmark.shield.fill"
        case .transferring: return "arrow.up.circle.fill"
        case .scanning: return "wave.3.right"
        case .bluetoothUnavailable, .error: return "exclamationmark.triangle.fill"
        default: return "applewatch"
        }
    }
}
