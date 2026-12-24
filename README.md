# FitFace-iOS Standalone — Direct BLE Watch Face Manager untuk Redmi Watch 3 Active

Aplikasi **iOS native standalone** (Swift 5, SwiftUI, CoreBluetooth, CryptoKit, CommonCrypto, Core Data, Keychain) yang dibangun untuk **iPhone 12** melalui **SideStore** sebagai pengganti Mi Fitness khusus untuk **impor, validasi, preview, dan pemasangan custom watch face langsung dari local files iPhone ke Redmi Watch 3 Active (`M2235W1`, `240×280`)** secara lokal dan offline.

---

## Arsitektur Modular (`FitFace-iOS/`)

```text
FitFace-iOS/
├── App/                  # @main FitFaceiOSApp wiring seluruh modul
├── Bluetooth/            # CoreBluetoothTransport (scan, retrieveConnected, GATT, backpressure queue)
├── DeviceProtocol/       # XiaomiProtobuf (Protobuf2 + Safety Gate whitelist) & XiaomiChannelV1
├── Authentication/       # XiaomiCrypto (RFC 3610 AES-128-CCM), KeychainAuthStore, XiaomiAuthCoordinator
├── WatchFaceParser/      # WatchFaceParser (V3 Safety Gate), V3BitmapDecoder (RLE-RGB565_LE), MiBeaconParser
├── WatchFaceTransfer/    # WatchFaceTransferEngine (CMD 4:4 → 22:0 → 0x0055 chunks, timeout/retry, 4:1, 4:0)
├── DeviceManager/        # WatchDeviceManager (orkestrasi koneksi, auth, on-watch face manager, haptics)
├── Storage/              # CoreDataStack (programmatic iOS 16–18) & WatchFaceLibraryStore
├── Views/                # 6 halaman SwiftUI OLED TVA (Home, Library, Import, Install, Settings, Diagnostics)
├── Models/               # Model data, telemetri, spesifikasi RW3A, transfer state
├── Diagnostics/          # DiagnosticLogger & eksportir laporan diagnostik
├── Resources/            # Info.plist (0 paid entitlements), Assets.xcassets (AppIcon 1024), Bundled TVA .bin
├── Tests/                # 6 suite XCTest (Crypto, Protobuf, Parser+RLE Preview, MiBeacon, ChannelV1, Transfer+CoreData)
├── FitFaceiOS.xcodeproj/ # Project Xcode 15/16 siap build ARM64 & CI
├── project.yml           # Spesifikasi XcodeGen opsional
├── scripts/              # build_ipa_macos.sh untuk build lokal di macOS
└── .github/workflows/    # build-ios-ipa.yml (GitHub Actions macOS-15 → XCTest + FitFace-iOS.ipa)
```

---

## Fitur Utama

1. **Direct BLE Connection & MiBeacon `0xFE95`:** Memindai dan menghubungkan **Redmi Watch 3 Active (`M2235W1`)**, membaca Product ID `0x31EE` & MAC asli `8C:CE:FD:E5:11:7E`, baterai, firmware, auto-reconnect, serta mengelola watch face yang terpasang langsung di jam (aktifkan/hapus custom face).
2. **Local File Import + Native V3 Preview Decoder:** Mengimpor file `.bin` / `.face` dari aplikasi **Files** (`On My iPhone`, `iCloud Drive`) maupun **Share Sheet**, memvalidasi struktur V3 & Safety Gate Anti-OTA, dan **mendekode preview asli `156×182` langsung dari byte RLE-RGB565_LE di dalam `.bin`** tanpa membutuhkan file gambar terpisah.
3. **Direct BLE Installation Engine (Independen dari Mi Fitness):** Mengirim watch face langsung via `CMD 4:4` → `CMD 22:0` (`TYPE_WATCHFACE = 16`) → `0x0055` dengan progress bar real-time, kecepatan KB/s, watchdog timeout, retry paket otomatis, aktivasi `CMD 4:1`, dan verifikasi daftar `CMD 4:0` — tanpa redirect ke Mi Fitness.
4. **Core Data Library & TVA Loki Pre-Bundled:** Sudah memuat **`TVA_Loki_TemPad_RW3A.bin`** dari Project 1, lengkap dengan fitur **Favorit**, **Riwayat Instalasi**, **Reinstall**, dan hapus file lokal.

---

## Dokumentasi Lengkap

- **[SIDESTORE_INSTALL_GUIDE.md](SIDESTORE_INSTALL_GUIDE.md)** — Build `FitFace-iOS.ipa` via GitHub Actions & panduan instalasi SideStore di iPhone 12.
- **[DEVICE_COMPATIBILITY.md](DEVICE_COMPATIBILITY.md)** — Perbandingan perangkat, protokol Xiaomi BLE V1, format V3 RLE-RGB565, dan coexistence Mi Fitness.
- **[TEST_REPORT.md](TEST_REPORT.md)** — Status pengujian jujur (`✅ Verified`, `🟡 Implemented`, `🔴 Blocked`, `⚪ Pending`).
- **[TROUBLESHOOTING.md](TROUBLESHOOTING.md)** — Solusi kendala BLE, Auth Key, Safety Gate, transfer chunk, dan SideStore.
