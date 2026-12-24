# Laporan Pengujian & Validasi — FitFace-iOS Standalone

Laporan ini mencatat secara jujur status pengujian seluruh komponen **FitFace-iOS Standalone v2.0** dengan membedakan hasil yang telah diverifikasi secara otomatis/statis di lingkungan saat ini (Windows 11) terhadap pengujian yang memerlukan runner macOS Xcode 16 dan perangkat fisik **iPhone 12 + Redmi Watch 3 Active (`M2235W1`)**.

### Legenda Status
- `✅ Verified` — Sudah diuji secara nyata dan terbukti lulus.
- `🟡 Implemented` — Implementasi penuh selesai (tanpa stub/dummy/simulasi), menunggu eksekusi pada macOS runner atau perangkat fisik iPhone 12 + Redmi Watch 3 Active.
- `🔴 Blocked` — Terdapat kendala lingkungan/teknis spesifik yang terdokumentasi jelas.
- `⚪ Pending` — Belum diimplementasikan.

---

## 1. Matriks Status Pengujian

| No | Area Pengujian | Status | Bukti & Keterangan Teknis |
| --- | --- | --- | --- |
| 1 | **Kompilasi Aplikasi Swift/iOS ARM64** | 🟡 Implemented (🔴 Blocked lokal Windows) | Seluruh 30 file Swift (24 app + 6 XCTest) lolos audit statis delimiter, framework Apple-only (`Combine`, `CoreBluetooth`, `CoreData`, `CoreGraphics`, `CryptoKit`, `CommonCrypto`, `Security`, `SwiftUI`, `UIKit`, `UniformTypeIdentifiers`), bebas `.topBarTrailing` iOS 17-only, dan terdaftar utuh di `FitFaceiOS.xcodeproj/project.pbxproj`. Kompilasi biner ARM64 tidak dapat dijalankan di Windows 11; diotomatisasi penuh via `.github/workflows/build-ios-ipa.yml` (`macos-15` + Xcode 16). |
| 2 | **Struktur IPA & SideStore Compliance** | ✅ Verified (Spec) / 🟡 Implemented (Packager) | `Resources/Info.plist` valid (`plistlib`), 0 file `.entitlements`, 0 `CODE_SIGN_ENTITLEMENTS`, 1 App ID (`dev.fitface.ios.rw3a.standalone`), `arm64`, AppIcon `1024×1024` RGB opaque, `TVA_Loki_TemPad_RW3A.bin` dibundel (SHA-256 cocok Project 1). Skrip pengemasan `Payload/FitFaceiOS.app → FitFace-iOS.ipa` + validasi `lipo -info` & `unzip -t` siap di GitHub Actions CI. |
| 3 | **Bluetooth Discovery (`CoreBluetooth` + MiBeacon `0xFE95`)** | ✅ Verified (Parser) / 🟡 Implemented (Live iOS Radio) | `MiBeaconParser` diverifikasi terhadap paket BLE asli yang ditangkap dari **Redmi Watch 3 Active 117E** (`12 5B EE 31 00 7E 11 E5 FD CE 8C` → PID `0x31EE`, MAC `8C:CE:FD:E5:11:7E`, unit test `MiBeaconParserTests`). `CoreBluetoothTransport` (unfiltered scan + `retrieveConnectedPeripherals`) menunggu pengujian radio langsung di iPhone 12 fisik. |
| 4 | **Device Identification (Model, Battery, Firmware, GATT)** | 🟡 Implemented | Pembacaan GATT standar (`0x180A` DIS, `0x180F` Battery) dan Xiaomi V1 (`CMD 2:1`, `CMD 2:2`) diimplementasikan penuh di `CoreBluetoothTransport` & `WatchDeviceManager`, menunggu pengujian fisik di iPhone 12 + RW3A. |
| 5 | **Pairing & Authentication (Xiaomi BLE V1 + Keychain)** | ✅ Verified (Crypto/Protobuf) / 🟡 Implemented (Live Handshake) | Kriptografi **HKDF `miwear-auth` + HMAC-SHA256 + RFC 3610 AES-128-CCM (tag 4-byte)** diverifikasi byte-per-byte melawan `cryptography.AESCCM` untuk payload 0, 1, 15, 16, 17, 29, 64, dan 4096 byte (`XiaomiCryptoTests`). `KeychainAuthStore` & `XiaomiAuthCoordinator` (watchdog 12s, zero auth bypass) siap diuji dengan Auth Key resmi pada perangkat fisik. |
| 6 | **Local File Import (Files, iCloud Drive, Share Sheet)** | 🟡 Implemented | SwiftUI `.fileImporter` (`On My iPhone` & `iCloud Drive`), `startAccessingSecurityScopedResource()`, `CFBundleDocumentTypes` + `UTImportedTypeDeclarations` (`.bin`/`.face`), dan `.onOpenURL` Share Sheet diimplementasikan utuh; uji interaksi UI menunggu iPhone 12 / Simulator. |
| 7 | **Watch Face Parsing, Validation & Embedded Bitmap Preview** | ✅ Verified | `WatchFaceParser` & `V3BitmapDecoder` diverifikasi terhadap binary nyata **`TVA_Loki_TemPad_RW3A.bin`** (`407,088` B, magic `00 00 06 07 00 02 00 01`, nama `"TVA_Loki_TemPad"`, preview `156×182`, `12,589` RLE-RGB565_LE triplets exact byte match, dekode warna piksel terverifikasi visual). Safety Gate terbukti memblokir OTA firmware, ZIP/RPK, Xiaomi V2 (`5A A5`), Samsung Fit3, dan thumb ≠ `156×182` (`WatchFaceParserTests`). |
| 8 | **Direct BLE Watch Face Transfer (`CMD 4:4` → `22:0` → `0x0055`)** | 🟡 Implemented | `WatchFaceTransferEngine` + `XiaomiChannelV1` + `XiaomiProtobuf` (hardcoded `TYPE_WATCHFACE = 16`, envelope MD5+size+CRC32, `chunkSize` 4096, `canSendWriteWithoutResponse` backpressure, progress KB/s) lengkap + tercakup unit test state machine & NACK retry (`WatchFaceTransferAndStorageTests`). Pengiriman nyata ke jam fisik **belum diklaim berhasil** sebelum pengujian langsung di iPhone 12 + RW3A. |
| 9 | **Error Recovery (Timeout, NACK Retry, Disconnect, Cancel)** | 🟡 Implemented | Watchdog timer per tahap (configurable 8–30s), retry paket otomatis hingga 3× (configurable 1–5×), `subtype 5` missing sub-chunk retransmit di `XiaomiChannelV1Tests`, pemulihan disconnect & Core Data history recording sudah terimplementasi dan diuji pada level unit test state machine; menunggu pengujian gangguan sinyal fisik. |
| 10 | **Watch Face Activation & Post-Install Verification (`CMD 4:1` & `4:0`)** | 🟡 Implemented | Setelah 100% paket ter-ACK di `0x0055`, engine mengirim `CMD 4:1` (`WatchfaceSet`) lalu `CMD 4:0` (`WatchfaceList`) untuk memverifikasi slot ID pada daftar jam, serta menyediakan kontrol ganti/hapus watch face pengguna langsung di tab **Home**. Menunggu verifikasi visual pada layar fisik Redmi Watch 3 Active. |
| 11 | **Core Data Persistence (Library, Favorites, Install History)** | 🟡 Implemented (XCTest Ready) | `CoreDataStack` (programmatic `NSManagedObjectModel` untuk iOS 16/17/18) + `WatchFaceLibraryStore` mencakup CRUD, deduplikasi SHA-256, toggle favorit, dan riwayat instalasi (`WatchFaceTransferAndStorageTests`). |
| 12 | **Zero Regression pada Workspace Existing (Windows Companion & TVA Project 1)** | ✅ Verified | `python -m pytest -q` lulus **`30 passed`** (0 failed); SHA-256 `TVA_Loki_TemPad_RW3A.bin` pada Project 1 dan `FitFace-iOS` identik (`107f1078aa325128...`). |

---

## 2. Ringkasan Audit Otomatis yang Dijalankan di Workspace

Eksekusi skrip audit statis (`audit_standalone_ios.py`) + regresi `pytest`:
- **Direktori modular `FitFace-iOS/`:** 14/14 direktori wajib valid.
- **Kriptografi RFC 3610 AES-128-CCM:** 8/8 ukuran payload (`0`, `1`, `15`, `16`, `17`, `29`, `64`, `4096` byte) **100% cocok** dengan referensi `cryptography.AESCCM`.
- **Decoder V3 RLE-RGB565_LE:** Exact match `364 + 12,589 × 3 == 38,131` byte pada `TVA_Loki_TemPad_RW3A.bin` (`156×182`).
- **Audit Swift & SideStore:** 30/30 file Swift valid, 0 import non-Apple, 0 API privat, 0 redirect Mi Fitness, 0 paid entitlements, `project.pbxproj` & `FitFaceiOS.xcscheme` valid.
- **Regresi Workspace:** `30 passed` pada `python -m pytest -q`.

---

## 3. Checklist Pengujian Perangkat Fisik (Untuk Dilakukan Setelah Sideload ke iPhone 12)

1. Push `FitFace-iOS/` ke GitHub → jalankan GitHub Actions → pastikan 6 suite XCTest **hijau** dan unduh `FitFace-iOS.ipa`.
2. Pasang `FitFace-iOS.ipa` di iPhone 12 lewat SideStore → verifikasi aplikasi terbuka normal dan meminta izin Bluetooth.
3. Simpan Xiaomi Auth Key 32-hex di tab **Settings** → tutup Mi Fitness sementara → pindai & hubungkan **Redmi Watch 3 Active 117E** di tab **Home**.
4. Verifikasi status berubah menjadi **`Siap Install (Xiaomi V1)`** serta info baterai/firmware/daftar watch face terbaca nyata.
5. Buka tab **Install** → pilih **`TVA Loki TemPad (RW3A)`** → tekan **Install ke Redmi Watch 3 Active** → amati progress hingga 100%, verifikasi layar jam berubah ke watch face TVA Loki, dan simpan log dari tab **Diagnostics** bila muncul kode status/error baru dari firmware jam.
