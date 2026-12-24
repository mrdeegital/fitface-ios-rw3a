import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var bleManager: BLEWatchManager
    @EnvironmentObject private var store: WatchFaceStore

    @State private var targetMACInput: String = ""
    @State private var authKeyInput: String = ""
    @State private var hasStoredKey: Bool = false
    @State private var feedbackMessage: String?
    @State private var feedbackIsError: Bool = false
    @State private var showKeyText: Bool = false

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

                    Button("Simpan Target MAC") {
                        saveTargetMAC()
                    }

                    Toggle("Auto-Reconnect Saat Terputus", isOn: $bleManager.autoReconnectEnabled)

                    if bleManager.savedPeripheralID != nil {
                        Button("Lupakan Perangkat Tersimpan di FitFace", role: .destructive) {
                            bleManager.forgetSavedDevice()
                            showFeedback("Identitas perangkat di FitFace dihapus. Pairing iOS & Mi Fitness tidak berubah.", isError: false)
                        }
                    }
                } header: {
                    Text("Redmi Watch 3 Active (M2235W1)")
                } footer: {
                    Text("MAC digunakan untuk mencocokkan iklan MiBeacon 0xFE95 (Product ID 0x31EE) karena iOS CoreBluetooth menyembunyikan MAC perangkat keras di API standar.")
                }

                Section {
                    HStack {
                        Text("Status Auth Key")
                        Spacer()
                        StatusPill(
                            hasStoredKey ? "Tersimpan di Keychain" : "Belum Diatur",
                            color: hasStoredKey ? TVATheme.success : TVATheme.mutedText
                        )
                    }

                    HStack {
                        if showKeyText {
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
                            showKeyText.toggle()
                        } label: {
                            Image(systemName: showKeyText ? "eye.slash" : "eye")
                                .foregroundStyle(TVATheme.amber)
                        }
                        .buttonStyle(.plain)
                    }

                    HStack {
                        Button("Simpan ke Keychain") {
                            saveAuthKey()
                        }
                        .disabled(authKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Spacer()

                        if hasStoredKey {
                            Button("Hapus Key", role: .destructive) {
                                KeychainStore.shared.deleteAuthKey()
                                authKeyInput = ""
                                hasStoredKey = false
                                showFeedback("Xiaomi Auth Key dihapus dari Keychain lokal.", isError: false)
                            }
                        }
                    }
                } header: {
                    Text("Autentikasi Xiaomi BLE V1 (Opsional)")
                } footer: {
                    Text("Auth Key disimpan lokal di iOS Keychain (WhenUnlockedThisDeviceOnly, tanpa cloud). FitFace iOS tidak pernah mem-bypass autentikasi atau mengekstrak kredensial Mi Fitness secara ilegal. Untuk pemasangan 100% tanpa Auth Key, gunakan mode Mi Fitness Photo-Dial 240×280 di tab Watch Faces.")
                }

                if let feedbackMessage {
                    Section {
                        Label(feedbackMessage, systemImage: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(feedbackIsError ? TVATheme.danger : TVATheme.success)
                    }
                }

                Section {
                    Button {
                        store.resetBundledTVAPack()
                        showFeedback("Paket Project 1 (TVA Loki TemPad .bin + 3 Photo-Dial PNG) disegarkan.", isError: false)
                    } label: {
                        Label("Pulihkan Paket TVA Loki Bawaan", systemImage: "sparkles")
                    }

                    ShareLink(item: bleManager.exportDiagnosticsText()) {
                        Label("Ekspor Laporan Diagnostik BLE", systemImage: "doc.text.magnifyingglass")
                    }
                } header: {
                    Text("Galeri & Diagnostik")
                }

                Section {
                    infoRow("Aplikasi", "FitFace iOS (TVA Edition)")
                    infoRow("Target Hardware", "Redmi Watch 3 Active (M2235W1)")
                    infoRow("Resolusi Layar", "240 × 280 px (R55) • Thumb 156 × 182")
                    infoRow("Protokol BLE", "Xiaomi BLE V1 (0xFE95 / 0x0051–0x0055)")
                    infoRow("Kompatibilitas SideStore", "1 App ID • 0 Paid Entitlements • Offline")
                    infoRow("Safety Gate", "OTA Firmware & Reset Diblokir Permanen")
                } header: {
                    Text("Kompatibilitas & Transparansi")
                } footer: {
                    Text("Catatan penting: Mi Fitness di iPhone 12 dapat memegang koneksi BLE aktif ke jam secara bersamaan. Jika transfer BLE V1 terhalang, tutup sementara Mi Fitness di App Switcher (jangan unpair!) atau gunakan jalur resmi Mi Fitness Photo-Dial PNG.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(TVATheme.background.ignoresSafeArea())
            .navigationTitle("Settings")
            .onAppear {
                targetMACInput = bleManager.targetMAC
                hasStoredKey = KeychainStore.shared.hasValidAuthKey
            }
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(TVATheme.mutedText)
            Spacer()
            Text(value)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(TVATheme.cream)
                .multilineTextAlignment(.trailing)
        }
    }

    private func saveTargetMAC() {
        let normalized = MiBeaconParser.normalizeMAC(targetMACInput)
        targetMACInput = normalized
        bleManager.targetMAC = normalized
        showFeedback("Target MAC diperbarui menjadi \(normalized).", isError: false)
    }

    private func saveAuthKey() {
        do {
            _ = try XiaomiCrypto.parseAuthKey(hexString: authKeyInput)
            let ok = KeychainStore.shared.saveAuthKeyHex(authKeyInput)
            hasStoredKey = KeychainStore.shared.hasValidAuthKey
            if ok {
                authKeyInput = ""
                showFeedback("Xiaomi Auth Key (16 byte) berhasil disimpan ke iOS Keychain lokal.", isError: false)
            } else {
                showFeedback("Gagal menulis ke iOS Keychain.", isError: true)
            }
        } catch {
            showFeedback(error.localizedDescription, isError: true)
        }
    }

    private func showFeedback(_ message: String, isError: Bool) {
        feedbackMessage = message
        feedbackIsError = isError
    }
}
