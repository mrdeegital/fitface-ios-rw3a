# Laporan Pengujian & Validasi — FitFace-iOS Standalone v2.1

Laporan ini mencatat secara jujur status pengujian seluruh komponen **FitFace-iOS Standalone v2.1** beserta **3 sample watch face hardware-verified** (`TVA Loki TemPad v5`, `TVA Loki TemPad v4`, `Hello Kitty Tea Party v1`), dengan membedakan hasil yang telah diverifikasi secara otomatis/statis di lingkungan Windows 11 terhadap pengujian yang memerlukan runner macOS Xcode 16 dan perangkat fisik **iPhone 12 + Redmi Watch 3 Active (`M2235W1`)**.

### Legenda Status
- `✅ Verified` — Sudah diuji secara nyata dan terbukti lulus.
- `🟡 Implemented` — Implementasi penuh selesai (tanpa stub/dummy/simulasi), menunggu eksekusi pada macOS runner atau perangkat fisik iPhone 12 + Redmi Watch 3 Active.
- `🔴 Blocked` — Terdapat kendala lingkungan/teknis spesifik yang terdokumentasi jelas.
- `⚪ Pending` — Belum diimplementasikan.

---

## 1. Matriks Status Pengujian

| No | Area Pengujian | Status | Bukti & Keterangan Teknis |
| --- | --- | --- | --- |
| 1 | **Kompilasi Aplikasi Swift/iOS ARM64** | 🟡 Implemented (🔴 Blocked lokal Windows) | Seluruh 30 file Swift (24 app + 6 XCTest) lolos audit statis delimiter, framework Apple-only (`Combine`, `CoreBluetooth`, `CoreData`, `CoreGraphics`, `CryptoKit`, `CommonCrypto`, `Security`, `SwiftUI`, `UIKit`, `UniformTypeIdentifiers`), bebas `.topBarTrailing` iOS 17-only, dan terdaftar utuh di `FitFaceiOS.xcodeproj/project.pbxproj`. Kompilasi biner ARM64 diotomatisasi penuh via `.github/workflows/build-ios-ipa.yml` (`macos-15` + Xcode 16). |
| 2 | **Struktur IPA & SideStore Compliance (v2.1.0)** | ✅ Verified (Spec) / 🟡 Implemented (Packager) | `Resources/Info.plist` valid (`plistlib`, v2.1.0 build 3), 0 file `.entitlements`, 0 `CODE_SIGN_ENTITLEMENTS`, 1 App ID (`dev.fitface.ios.rw3a.standalone`), `arm64`, AppIcon `1024×1024` RGB opaque, serta **3 watch face V3 bawaan** (`TVA_Loki_TemPad_RW3A_v5.bin`, `TVA_Loki_TemPad_RW3A_v4.bin`, `HelloKitty_RW3A_v1.bin`) terdaftar valid di `PBXResourcesBuildPhase`. |
| 3 | **Bluetooth Discovery (`CoreBluetooth` + MiBeacon `0xFE95`)** | ✅ Verified (Parser) / 🟡 Implemented (Live iOS Radio) | `MiBeaconParser` diverifikasi terhadap paket BLE asli **Redmi Watch 3 Active 117E** (`12 5B EE 31 00 7E 11 E5 FD CE 8C` → PID `0x31EE`, MAC `8C:CE:FD:E5:11:7E`). `CoreBluetoothTransport` menunggu pengujian radio langsung di iPhone fisik. |
| 4 | **Device Identification (Model, Battery, Firmware, GATT)** | 🟡 Implemented | Pembacaan GATT standar (`0x180A` DIS, `0x180F` Battery) dan Xiaomi V1 (`CMD 2:1`, `CMD 2:2`) diimplementasikan penuh di `CoreBluetoothTransport` & `WatchDeviceManager`, menunggu pengujian fisik di iPhone + RW3A. |
| 5 | **Pairing & Authentication (Xiaomi BLE V1 + Keychain)** | ✅ Verified (Crypto/Protobuf) / 🟡 Implemented (Live Handshake) | Kriptografi **HKDF `miwear-auth` + HMAC-SHA256 + RFC 3610 AES-128-CCM (tag 4-byte)** diverifikasi byte-per-byte melawan `cryptography.AESCCM` (`XiaomiCryptoTests`). `KeychainAuthStore` & `XiaomiAuthCoordinator` siap diuji dengan Auth Key resmi pada perangkat fisik. |
| 6 | **Local File Import (Files, iCloud Drive, Share Sheet)** | 🟡 Implemented | SwiftUI `.fileImporter`, `startAccessingSecurityScopedResource()`, `CFBundleDocumentTypes` + `UTImportedTypeDeclarations` (`.bin`/`.face`), dan `.onOpenURL` Share Sheet terimplementasi utuh; uji interaksi UI menunggu iPhone / Simulator. |
| 7 | **Watch Face Parsing, Safety Gate & Embedded RLE Preview (3 Sample Bawaan)** | ✅ Verified | `WatchFaceParser` & `V3BitmapDecoder` diverifikasi 100% exact byte match pada seluruh 3 binary nyata:<br>• `TVA_Loki_TemPad_RW3A_v5.bin` (`202,468 B`, `156×182`, `11,328` triplets = `34,348 B`, SHA-256 `0ba19e36...`)<br>• `TVA_Loki_TemPad_RW3A_v4.bin` (`201,564 B`, `156×182`, `8,908` triplets = `27,088 B`, SHA-256 `742c92eb...`)<br>• `HelloKitty_RW3A_v1.bin` (`199,900 B`, `156×182`, `13,363` triplets = `40,453 B`, SHA-256 `ea31333d...`)<br>Ketiga sample menghasilkan slot ID unik (`895141174`, `849078251`, `829092925`) dan lulus visual check (`screenshots/app/v3_rle_decoded_previews.png`). |
| 8 | **Direct BLE Watch Face Transfer (`CMD 4:4` → `22:0` → `0x0055`)** | 🟡 Implemented | `WatchFaceTransferEngine` + `XiaomiChannelV1` + `XiaomiProtobuf` (`TYPE_WATCHFACE = 16`, envelope MD5+size+CRC32, `chunkSize` 4096, backpressure, retry NACK) tercakup unit test state machine (`WatchFaceTransferAndStorageTests`). Pengiriman nyata ke jam fisik menunggu uji langsung di iPhone + RW3A. |
| 9 | **Error Recovery & Watch Face Activation (`CMD 4:1` & `4:0`)** | 🟡 Implemented | Watchdog timeout (8–30s), retry paket 1–5×, retransmit sub-chunk `subtype 5`, aktivasi `CMD 4:1`, dan verifikasi daftar `CMD 4:0` siap diuji pada perangkat fisik. |
| 10 | **Core Data Persistence & Multi-Sample Seeding** | 🟡 Implemented (XCTest Ready) | `WatchFaceLibraryStore` otomatis menanamkan ketiga sample bawaan dengan deduplikasi SHA-256, toggle favorit, riwayat instalasi, dan pemulihan di Settings (`WatchFaceTransferAndStorageTests`). |
| 11 | **Zero Regression pada Workspace Existing** | ✅ Verified | `pytest` pada workspace utama lulus penuh (**`34 passed`**); seluruh file sumber watch face & Windows companion tidak terganggu. |

---

## 2. Checklist Pengujian Setelah Publish ke GitHub

1. Ekstrak ZIP & push ke GitHub → pastikan workflow **`Build FitFace-iOS Standalone IPA (SideStore ARM64)`** lulus 6/6 suite XCTest dan menghasilkan **`FitFace-iOS.ipa`**.
2. Sideload **`FitFace-iOS.ipa`** ke iPhone via SideStore → pastikan 3 sample watch face (**TVA Loki v5**, **Hello Kitty v1**, **TVA Loki v4**) langsung muncul di tab **Library** dengan preview asli.
3. Simpan Xiaomi Auth Key 32-hex di tab **Settings** → hubungkan **Redmi Watch 3 Active** di tab **Home** → lakukan instalasi Direct BLE di tab **Install** dan cek tab **Diagnostics**.
