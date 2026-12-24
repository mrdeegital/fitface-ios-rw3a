# FitFace iOS — Redmi Watch 3 Active Companion (TVA Edition)

Aplikasi **iOS native (Swift + SwiftUI + CoreBluetooth + CryptoKit + CommonCrypto)** yang terinspirasi dari disiplin validasi [FitFace Studio](https://github.com/satvikgosai/fitface-studio) dan dirancang khusus untuk **Redmi Watch 3 Active (`M2235W1`, `240×280`)** di **iPhone 12** melalui **SideStore** — berjalan **100% lokal & offline** tanpa server, tanpa jailbreak, tanpa private API, dan tanpa paid Apple Developer entitlements.

---

## Pemisahan & Kompatibilitas Dua Proyek

| Proyek | Lokasi | Peran & Format Bersama |
| --- | --- | --- |
| **Project 1 — TVA Loki Watch Face** | [`../watchfaces/tva-loki/`](../watchfaces/tva-loki/) | Desain, aset, compiler Mi-Create (`DeviceType=12`), dan output final **`TVA_Loki_TemPad_RW3A.bin`** (`407,088 B`, SHA-256 `107f1078...`) + 3 gambar **`240×280` Mi Fitness Photo-Dial PNG**. |
| **Project 2 — FitFace iOS** | [`./`](./) | Aplikasi iOS native (`.xcodeproj` + GitHub Actions macOS workflow → **`FitFace-iOS.ipa`**) yang membundel langsung output Project 1, mendukung impor `.bin`/`.face`/`.png` dari iOS **Files**, validasi Safety Gate, preview bezel `240×280` (`R55`), transfer BLE Xiaomi V1, dan ekspor 1-ketuk ke iPhone Photos untuk Mi Fitness. |

---

## Fitur Utama

- **Tab `Device`:** Pemindaian BLE menyeluruh (`CBCentralManager`) + deteksi perangkat yang sudah terhubung di iOS (`retrieveConnectedPeripherals`), dekode iklan **MiBeacon `0xFE95`** (menampilkan **Product ID `0x31EE`** dan **MAC asli `8C:CE:FD:E5:11:7E`** meski iOS menyembunyikan MAC), telemetri baterai & DIS (`0x180F`/`0x180A`), autentikasi Xiaomi V1 berbasis Keychain, progress bar transfer real-time, reconnect, dan konsol log diagnostik yang dapat dibagikan.
- **Tab `Watch Faces`:** Galeri offline lokal (otomatis terisi paket **TVA Loki Project 1** saat pertama kali dibuka), filter kategori, preview akurat bezel Redmi Watch 3 Active (`240×280`, `R=55px`), checklist validasi Safety Gate, tombol **Pasang via Direct BLE** (`.bin` V3), dan tombol **Simpan ke iPhone Photos** (Photo-Dial 100% aman via Mi Fitness).
- **Tab `Import`:** Impor langsung dari aplikasi **Files** iOS (`.bin`, `.face`, `.png`) dengan validasi header V3, dimensi PNG, dan pemblokiran permanen terhadap firmware OTA / ZIP / RPK / format tidak kompatibel.
- **Tab `Settings`:** Konfigurasi Target MAC (`8C:CE:FD:E5:11:7E`), penyimpanan **Xiaomi Auth Key (32 hex)** di **iOS Keychain lokal**, opsi auto-reconnect, pemulihan paket TVA bawaan, ekspor laporan diagnostik, serta catatan transparansi Mi Fitness & SideStore.

---

## Struktur Proyek

```text
fitface-ios/
├── FitFaceiOS.xcodeproj/                  # Project Xcode 15/16 siap buka & CI
│   ├── project.pbxproj
│   └── xcshareddata/xcschemes/FitFaceiOS.xcscheme
├── project.yml                            # Spesifikasi XcodeGen (opsional)
├── .github/workflows/build-ios-ipa.yml    # GitHub Actions macOS-15 → XCTest + FitFace-iOS.ipa
├── scripts/build_ipa_macos.sh             # Skrip build lokal di Mac
├── FitFaceiOS/
│   ├── Info.plist                         # SideStore-safe (0 paid entitlements)
│   ├── FitFaceiOSApp.swift
│   ├── Assets.xcassets/                   # AppIcon TVA 1024x1024 RGB + AccentColor
│   ├── Resources/BundledWatchFaces/       # Aset Project 1 TVA Loki (SHA-256 terverifikasi)
│   ├── Core/
│   │   ├── Models/WatchFaceModels.swift
│   │   ├── Format/{MiBeaconParser,WatchFaceValidator}.swift
│   │   ├── Crypto/XiaomiCrypto.swift      # HKDF + HMAC-SHA256 + RFC 3610 AES-128-CCM
│   │   ├── Protocol/{XiaomiProtobuf,XiaomiChannelV1}.swift
│   │   ├── Bluetooth/BLEWatchManager.swift
│   │   └── Storage/{KeychainStore,WatchFaceStore,PhotoLibraryExporter}.swift
│   └── UI/
│       ├── Theme/TVATheme.swift
│       ├── MainTabView.swift
│       └── Views/{DeviceView,WatchFacesView,ImportView,SettingsView}.swift
├── FitFaceiOSTests/                       # 5 suite XCTest (Crypto, Protobuf, Validator, MiBeacon, ChannelV1)
├── SIDESTORE_INSTALL_GUIDE.md             # Panduan build IPA via GitHub Actions & pasang via SideStore
└── IOS_COMPATIBILITY_AND_PROTOCOL.md      # Analisis protokol, keselamatan, pengujian & troubleshooting
```

---

## Dokumentasi Lanjutan

- **[SIDESTORE_INSTALL_GUIDE.md](SIDESTORE_INSTALL_GUIDE.md)** — Cara membangun `FitFace-iOS.ipa` otomatis melalui GitHub Actions dan memasangnya via SideStore di iPhone 12.
- **[IOS_COMPATIBILITY_AND_PROTOCOL.md](IOS_COMPATIBILITY_AND_PROTOCOL.md)** — Detail protokol Xiaomi BLE V1, analisis FitFace Studio vs. RW3A, status pengujian jujur, dan panduan troubleshooting.


---

## Catatan Aset Biner di Repository

Aset biner bawaan (`.bin` watch face dan PNG) disimpan di repository sebagai teks base64 (`*.b64`) beserta `bundled-assets.sha256`, supaya seluruh source bisa di-push sebagai UTF-8. GitHub Actions dan `scripts/build_ipa_macos.sh` menjalankan `scripts/restore_bundled_assets.py` terlebih dahulu untuk mengembalikan file biner aslinya dan memverifikasi SHA-256-nya sebelum build. Untuk build lokal manual di Xcode, jalankan sekali: `python3 scripts/restore_bundled_assets.py`.
