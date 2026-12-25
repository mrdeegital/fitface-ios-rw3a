import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var deviceManager: WatchDeviceManager
    @EnvironmentObject private var library: WatchFaceLibraryStore

    let onOpenDiagnostics: () -> Void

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
                Section {
                    HStack {
                        Text("Target MAC")
                        Spacer()
                        TextField("8C:CE:FD:E5:11:7E", text: $targetMACInput)
                            .font(.system(.body, design: .monospaced))
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .onSubmit { saveTargetMAC() }
                    }
                    Button("Simpan Target MAC") { saveTargetMAC() }
                    Toggle("Auto-Reconnect Saat Terputus", isOn: $deviceManager.autoReconnectEnabled)
                    if deviceManager.hasSavedPeripheral {
                        Button("Lupakan Perangkat di FitFace", role: .destructive) {
                            deviceManager.forgetSavedDevice()
                            showFeedback("Identitas perangkat di FitFace dihapus (pairing iOS tetap aman).", isError: false)
                        }
                    }
                } header: {
                    Text("Redmi Watch 3 Active (M2235W1)")
                } footer: {
                    Text("Dipakai untuk mencocokkan iklan MiBeacon 0xFE95 (Product ID 0x31EE) pada iPhone 12.")
                }

                Section {
                    HStack {
                        Text("Status Keychain")
                        Spacer()
                        StatusPill(
                            hasStoredKey ? "Auth Key Tersimpan" : "Belum Diatur",
                            color: hasStoredKey ? TVATheme.success : TVATheme.warning
                        )
                    }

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
                            .disabled(authKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && deviceIDInput == (KeychainAuthStore.shared.load(.deviceID) ?? ""))
                        Spacer()
                        if hasStoredKey {
                            Button("Hapus Key", role: .destructive) {
                                KeychainAuthStore.shared.delete(.authKeyHex)
                                KeychainAuthStore.shared.delete(.deviceID)
                                authKeyInput = ""
                                deviceIDInput = ""
                                hasStoredKey = false
                                showFeedback("Kredensial dihapus dari iOS Keychain lokal.", isError: false)
                            }
                        }
                    }
                } header: {
                    Text("Autentikasi Xiaomi BLE V1 (iOS Keychain)")
                } footer: {
                    Text("Disimpan secara lokal di Keychain (WhenUnlockedThisDeviceOnly, tanpa server/cloud). FitFace iOS tidak mem-bypass enkripsi; Auth Key sah diperlukan oleh firmware jam untuk membuka transfer BLE langsung tanpa Mi Fitness.")
                }

                if let feedbackText {
                    Section {
                        Label(feedbackText, systemImage: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(feedbackIsError ? TVATheme.danger : TVATheme.success)
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Timeout per Tahap")
                            Spacer()
                            Text("\(Int(deviceManager.transferTimeoutSeconds)) detik")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(TVATheme.amber)
                        }
                        Slider(value: $deviceManager.transferTimeoutSeconds, in: 8...30, step: 1)
                    }

                    Stepper(
                        "Maksimum Retry Paket: \(deviceManager.maxTransferRetries)x",
                        value: $deviceManager.maxTransferRetries,
                        in: 1...5
                    )
                } header: {
                    Text("Parameter Transfer BLE")
                }

                Section {
                    Button {
                        library.restoreBundledWatchFaces()
                        showFeedback("Semua sample watch face bawaan (TVA Loki v5, Hello Kitty v1, TVA Loki v4) dipulihkan.", isError: false)
                    } label: {
                        Label("Pulihkan Sample Watch Face Bawaan (3)", systemImage: "sparkles")
                    }

                    Button {
                        onOpenDiagnostics()
                    } label: {
                        Label("Buka Diagnostics & Log BLE", systemImage: "waveform.path.ecg")
                    }
                } header: {
                    Text("Pemeliharaan & Diagnostik")
                }

                Section {
                    row("Mode Operasional", "Standalone Direct BLE (Offline)")
                    row("Target Perangkat", "Redmi Watch 3 Active (M2235W1)")
                    row("Format Binary", "Xiaomi V3 (00 00 06 07) • 240×280")
                    row("SideStore Profile", "1 App ID • 0 Paid Entitlements")
                    row("Safety Gate", "OTA Firmware & Reset Diblokir")
                } header: {
                    Text("Independensi & Keamanan")
                } footer: {
                    Text("Penggunaan harian (impor file lokal → validasi → preview → install BLE) berjalan sepenuhnya di dalam FitFace iOS tanpa membuka Mi Fitness. Mi Fitness hanya relevan saat provisioning awal akun Xiaomi jam untuk memperoleh Auth Key.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(TVATheme.oledBlack.ignoresSafeArea())
            .navigationTitle("Settings")
            .onAppear {
                targetMACInput = deviceManager.targetMAC
                deviceIDInput = KeychainAuthStore.shared.load(.deviceID) ?? ""
                hasStoredKey = KeychainAuthStore.shared.hasValidAuthKey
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
        let trimmedKey = authKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedKey.isEmpty {
            do {
                _ = try XiaomiCrypto.parseAuthKey(hexString: trimmedKey)
                guard KeychainAuthStore.shared.save(trimmedKey, for: .authKeyHex) else {
                    showFeedback("Gagal menyimpan ke iOS Keychain.", isError: true)
                    return
                }
                authKeyInput = ""
            } catch {
                showFeedback(error.localizedDescription, isError: true)
                return
            }
        }
        KeychainAuthStore.shared.save(deviceIDInput, for: .deviceID)
        hasStoredKey = KeychainAuthStore.shared.hasValidAuthKey
        Haptics.notify(.success)
        showFeedback("Kredensial tersimpan aman di iOS Keychain lokal.", isError: false)
    }

    private func showFeedback(_ text: String, isError: Bool) {
        feedbackText = text
        feedbackIsError = isError
    }
}
