import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var deviceManager: WatchDeviceManager
    @EnvironmentObject private var library: WatchFaceLibraryStore

    let onOpenDiagnostics: () -> Void

    @State private var showAdvanced = false
    @State private var targetMACInput = ""
    @State private var authKeyInput = ""
    @State private var deviceIDInput = ""
    @State private var hasStoredKey = false
    @State private var showKeyPlain = false
    @State private var feedbackText: String?
    @State private var feedbackIsError = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Profil Smartwatch (Multi-Watch)") {
                    Picker("Model Target", selection: $deviceManager.selectedProfileID) {
                        ForEach(WatchProfileCatalog.all) { profile in
                            Text("\(profile.marketingName) (\(profile.primaryModelCode))").tag(profile.id)
                        }
                    }
                    HStack {
                        Text("Status Dukungan")
                        Spacer()
                        StatusPill(
                            deviceManager.selectedWatchProfile.supportStatus.rawValue,
                            color: deviceManager.selectedWatchProfile.supportStatus == .physicallyVerified
                                ? TVATheme.success
                                : (deviceManager.selectedWatchProfile.supportStatus == .protocolVerified ? TVATheme.amber : TVATheme.warning)
                        )
                    }
                    Text("\(deviceManager.selectedWatchProfile.protocolFamily.rawValue) • \(deviceManager.selectedWatchProfile.screenSummary) • \(deviceManager.selectedWatchProfile.notes)")
                        .font(.caption2)
                        .foregroundStyle(TVATheme.muted)
                }

                Section("FitFace") {
                    Toggle("Auto-Reconnect Saat Terputus", isOn: $deviceManager.autoReconnectEnabled)
                    Button {
                        library.restoreBundledWatchFaces()
                        showFeedback("Semua sample watch face bawaan (3) dipulihkan.", isError: false)
                    } label: {
                        Label("Pulihkan Sample Watch Face Bawaan", systemImage: "sparkles")
                    }
                }

                if let feedbackText {
                    Section {
                        Label(feedbackText, systemImage: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(feedbackIsError ? TVATheme.danger : TVATheme.success)
                    }
                }

                // All technical Bluetooth, MAC, Keychain, and diagnostic controls hidden under Advanced Settings
                Section {
                    DisclosureGroup("Advanced Settings & Diagnostics", isExpanded: $showAdvanced) {
                        HStack {
                            Text("Target MAC")
                            Spacer()
                            TextField("AA:BB:CC:DD:EE:FF (opsional)", text: $targetMACInput)
                                .font(.system(.body, design: .monospaced))
                                .multilineTextAlignment(.trailing)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .onSubmit { saveTargetMAC() }
                        }
                        Button("Simpan Target MAC") { saveTargetMAC() }

                        if deviceManager.hasSavedPeripheral {
                            Button("Lupakan Perangkat di FitFace", role: .destructive) {
                                deviceManager.forgetSavedDevice()
                                showFeedback("Identitas perangkat di FitFace dihapus (pairing iOS tetap aman).", isError: false)
                            }
                        }

                        HStack {
                            Text("Keychain Auth Key (Per Perangkat)")
                            Spacer()
                            StatusPill(
                                hasStoredKey ? "Tersimpan" : "Belum Diatur",
                                color: hasStoredKey ? TVATheme.success : TVATheme.warning
                            )
                        }
                        Text("Scope perangkat aktif: \(deviceManager.activeAuthDeviceScope ?? "default")")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(TVATheme.muted)

                        HStack {
                            if showKeyPlain {
                                TextField("32 karakter hex Xiaomi Auth Key", text: $authKeyInput)
                                    .font(.system(.footnote, design: .monospaced))
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                            } else {
                                SecureField("32 karakter hex Xiaomi Auth Key", text: $authKeyInput)
                                    .font(.system(.footnote, design: .monospaced))
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                            }
                            Button {
                                showKeyPlain.toggle()
                            } label: {
                                Image(systemName: showKeyPlain ? "eye.slash" : "eye")
                                    .foregroundStyle(TVATheme.amber)
                            }
                            .buttonStyle(.plain)
                        }

                        TextField("Companion Device ID (opsional)", text: $deviceIDInput)
                            .font(.system(.footnote, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                        HStack {
                            Button("Simpan ke Keychain") { saveCredentials() }
                                .disabled(authKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && deviceIDInput == (KeychainAuthStore.shared.load(.deviceID, deviceScope: deviceManager.activeAuthDeviceScope) ?? ""))
                            Spacer()
                            if hasStoredKey {
                                Button("Hapus Key", role: .destructive) {
                                    let scope = deviceManager.activeAuthDeviceScope
                                    KeychainAuthStore.shared.delete(.authKeyHex, deviceScope: scope)
                                    KeychainAuthStore.shared.delete(.deviceID, deviceScope: scope)
                                    authKeyInput = ""
                                    deviceIDInput = ""
                                    hasStoredKey = KeychainAuthStore.shared.hasValidAuthKey(forDevice: scope)
                                    showFeedback("Kredensial perangkat dihapus dari iOS Keychain lokal.", isError: false)
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Timeout BLE")
                                Spacer()
                                Text("\(Int(deviceManager.transferTimeoutSeconds))s")
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(TVATheme.amber)
                            }
                            Slider(value: $deviceManager.transferTimeoutSeconds, in: 8...30, step: 1)
                        }

                        Stepper(
                            "Retry Paket: \(deviceManager.maxTransferRetries)x",
                            value: $deviceManager.maxTransferRetries,
                            in: 1...5
                        )

                        Button {
                            onOpenDiagnostics()
                        } label: {
                            Label("Open Diagnostics & BLE Logs", systemImage: "waveform.path.ecg")
                        }
                    }
                } footer: {
                    Text("Technical Bluetooth settings are optional for Live Navigation (iOS ANCS works without an Auth Key). Only needed for direct BLE watchface install or firmware screen-wake toggle.")
                }

                Section("About & Safety") {
                    row("App", "FitFace v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.0.0") (Build \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "8"))")
                    row("Profil Aktif", "\(deviceManager.selectedWatchProfile.marketingName) (\(deviceManager.selectedWatchProfile.primaryModelCode))")
                    row("SideStore", "1 App ID • 0 Paid Entitlements")
                    row("Safety Gate", "OTA Firmware, RPK & Factory Reset Blocked")
                }
            }
            .scrollContentBackground(.hidden)
            .background(TVATheme.oledBlack.ignoresSafeArea())
            .navigationTitle("Settings")
            .onAppear {
                targetMACInput = deviceManager.targetMAC
                let scope = deviceManager.activeAuthDeviceScope
                deviceIDInput = KeychainAuthStore.shared.load(.deviceID, deviceScope: scope) ?? ""
                hasStoredKey = KeychainAuthStore.shared.hasValidAuthKey(forDevice: scope)
            }
        }
    }

    private func row(_ key: String, _ value: String) -> some View {
        HStack {
            Text(key).foregroundStyle(TVATheme.muted)
            Spacer()
            Text(value)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(TVATheme.cream)
                .multilineTextAlignment(.trailing)
        }
    }

    private func saveTargetMAC() {
        let norm = MiBeaconParser.normalizeMAC(targetMACInput)
        targetMACInput = norm
        deviceManager.targetMAC = norm
        showFeedback("Target MAC disimpan: \(norm)", isError: false)
    }

    private func saveCredentials() {
        let scope = deviceManager.activeAuthDeviceScope
        let trimmedKey = authKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedKey.isEmpty {
            do {
                _ = try XiaomiCrypto.parseAuthKey(hexString: trimmedKey)
                guard KeychainAuthStore.shared.save(trimmedKey, for: .authKeyHex, deviceScope: scope) else {
                    showFeedback("Gagal menyimpan ke iOS Keychain.", isError: true)
                    return
                }
                authKeyInput = ""
            } catch {
                showFeedback(error.localizedDescription, isError: true)
                return
            }
        }
        KeychainAuthStore.shared.save(deviceIDInput, for: .deviceID, deviceScope: scope)
        hasStoredKey = KeychainAuthStore.shared.hasValidAuthKey(forDevice: scope)
        Haptics.notify(.success)
        showFeedback("Kredensial tersimpan aman di iOS Keychain lokal (per perangkat).", isError: false)
    }

    private func showFeedback(_ text: String, isError: Bool) {
        feedbackText = text
        feedbackIsError = isError
    }
}
