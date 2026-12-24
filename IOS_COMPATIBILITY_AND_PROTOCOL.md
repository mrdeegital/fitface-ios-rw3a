# Kompatibilitas iOS, Analisis Protokol BLE, dan Troubleshooting — FitFace iOS

Dokumen teknis ini merangkum hasil riset mendalam terhadap **FitFace Studio**, spesifikasi protokol **Redmi Watch 3 Active (`M2235W1`)**, keterbatasan **iOS CoreBluetooth & SideStore**, serta batas transparansi antara fitur yang sudah teruji secara statis/unit-test dan fitur yang membutuhkan pengujian pada perangkat fisik.

---

## 1. Analisis Perbandingan: FitFace Studio Asli vs. Redmi Watch 3 Active di iOS

| Aspek Teknis | FitFace Studio (`satvikgosai/fitface-studio`) | FitFace iOS (`fitface-ios/`) |
| --- | --- | --- |
| **Target Smartwatch** | Samsung Galaxy Fit3 (`SM-R390`) | **Redmi Watch 3 Active (`M2235W1`)** |
| **Resolusi Layar** | `256 × 402` AMOLED | **`240 × 280` TFT LCD (`R=55px`), Thumb `156 × 182`** |
| **Format Binary** | Samsung Fit3 binary container (hingga 4 MiB) | **Xiaomi Watchface V3 (`00 00 06 07 00 02 00 01`) + Mi Fitness Photo-Dial PNG `240×280`** |
| **Protokol Transport** | Android Bluetooth Classic RFCOMM/SPP via Samsung Accessory Service (`/system/WatchfaceSerevice`) | **iOS CoreBluetooth BLE GATT (`0xFE95`: `0x0051`/`0x0052`/`0x0055`) + iOS Photos Export untuk Mi Fitness** |
| **Platform & Runtime** | Android (Kotlin, Jetpack Compose, Room, Hilt) | **Native iOS (Swift 5, SwiftUI, CoreBluetooth, CryptoKit, CommonCrypto, Keychain, Photos)** |
| **Prinsip yang Diadaptasi** | Validasi struktural ketat sebelum transfer, preview jujur, penyimpanan lokal offline, zero silent mutation | **Dipertahankan penuh + Safety Gate Anti-OTA permanen untuk RW3A** |

> **Kesimpulan Arsitektur:** Kode transport Samsung Accessory/RFCOMM dari FitFace Studio tidak dapat dipakai di iOS maupun di Redmi Watch 3 Active. Karena itu, **FitFace iOS** mengadaptasi pola arsitektur dan disiplin validasi FitFace Studio, namun membangun ulang seluruh lapisan format, kriptografi, BLE GATT, dan UI secara native Swift untuk **Redmi Watch 3 Active** di **iPhone 12**.

---

## 2. Arsitektur Komunikasi & Alur Validasi

```mermaid
flowchart TD
    A["Project 1: TVA Loki Watch Face\n(.bin V3 407KB + 3x PNG 240x280)"] --> B["FitFace iOS Local Gallery\n(Documents/WatchFaces/)"]
    F["iPhone Files App\n(.bin / .face / .png)"] --> V["WatchFaceValidator\n(Safety Gate)"]
    V -->|"DIBLOKIR:\nOTA Firmware, ZIP/RPK,\nV2 5A A5, Fit3 .bin"| X["Ditolak sebelum\nmasuk galeri / BLE"]
    V -->|"VALID:\nXiaomi V3 (0000060700020001)"| B
    V -->|"VALID:\nPNG 240x280"| B

    B -->|"Jalur Aman 100%\n(Tanpa Auth Key)"| P["PhotoLibraryExporter\n(iPhone Photos .addOnly)"]
    P --> M["Mi Fitness Resmi iOS\n→ Photo-Dial → RW3A"]

    B -->|"Jalur Direct BLE\n(Dengan Auth Key di Keychain)"| C["BLEWatchManager\n(CoreBluetooth)"]
    C -->|"1. MiBeacon 0xFE95 Scan\nPID 0x31EE + MAC 8C:CE:FD:E5:11:7E"| W["Redmi Watch 3 Active\n(M2235W1)"]
    C -->|"2. Auth V1 (CMD 1:26 & 1:27)\nHMAC-SHA256 + AES-128-CCM"| W
    C -->|"3. CMD 4:4 → CMD 22:0 (type=16)\n→ Mass Data 0x0055 (4096B + CRC32) → CMD 4:1"| W
```

---

## 3. Rincian Protokol Xiaomi BLE V1 & Format Binary V3

Seluruh struktur protokol diaudit dari sumber primer **Gadgetbridge** (`XiaomiUuids.java`, `XiaomiAuthService.java`, `XiaomiCharacteristicV1.java`, `XiaomiWatchfaceService.java`, `XiaomiDataUploadService.java`, `XiaomiFWHelper.java`, `wear_account.proto`, `wear_watch_face.proto`, `wear_mass.proto`) dan diverifikasi terhadap file hasil kompilasi **Project 1 (`TVA_Loki_TemPad_RW3A.bin`)**:

1. **Deteksi MAC Asli di iOS lewat MiBeacon `0xFE95`:**
   - Secara default iOS CoreBluetooth menyembunyikan MAC address perangkat keras dan menggantinya dengan UUID acak per-iPhone.
   - Namun iklan BLE Redmi Watch 3 Active membawa service data `0xFE95`: `12 5B EE 31 00 7E 11 E5 FD CE 8C` (hasil tangkapan langsung perangkat nyata).
   - `MiBeaconParser.swift` mengekstrak **Product ID `0x31EE`** (Redmi Watch 3 Active) dan **6-byte MAC terbalik (`8C:CE:FD:E5:11:7E`)** secara langsung dari advertisement data iOS!
2. **Validasi Container Xiaomi Watchface V3 (`WatchFaceValidator.swift`):**
   - Magic 8-byte: `00 00 06 07 00 02 00 01` (cocok 100% dengan `TVA_Loki_TemPad_RW3A.bin`).
   - Panjang nama pada byte `0x14` (20) diikuti nama UTF-8 di `0x15` (`"TVA_Loki_TemPad"`).
   - Offset thumbnail pada byte `0x59` (89, UInt32 LE = `0x4C99C`), memuat dimensi thumbnail **`156 × 182`**.
   - **Safety Gate Permanen:** Menolak keras header OTA firmware (`0x60 0x5A 0x5A .. 0x7E`), arsip ZIP/RPK/APK (`PK\x03\x04`), ELF/PE, format Xiaomi V2 (`5A A5`), dan ukuran > 2 MiB.
3. **Kriptografi Xiaomi BLE V1 (100% Native Apple Frameworks):**
   - Penurunan kunci 64-byte: iteratif `HMAC-SHA256` dengan label `"miwear-auth"` via `CryptoKit`.
   - Enkripsi paket: **RFC 3610 AES-128-CCM (12-byte nonce, 4-byte / 32-bit MAC tag)** yang diimplementasikan bersih di atas `CommonCrypto` (`CCCrypt` AES-128-ECB) tanpa OpenSSL atau library pihak ketiga.
   - Diverifikasi byte-per-byte terhadap `cryptography.AESCCM(key, tag_length=4)` untuk payload 0, 1, 15, 16, 17, 29, 64, dan 4096 byte.
4. **Transfer Watch Face (`0x0052` + `0x0055`):**
   - `CMD 4:4` (`WatchfaceInstallStart(id, size)`) pada `0x0052`.
   - `CMD 22:0` (`DataUploadRequest(type=16, md5, size)`) — **`TYPE_WATCHFACE = 16` di-hardcode**; `TYPE_FIRMWARE = 32` dan `TYPE_RPK = 64` diblokir oleh `XiaomiProtocolSafetyError`.
   - Streaming Mass Data pada `0x0055` (`incrementNonce = false`, counter AES-CCM = `0`) dengan envelope `[0x00, 0x10, MD5(16B), sizeLE(4B), data[resume...], CRC32LE(4B)]`, dipecah per `chunkSize` (umumnya `4096` byte pada Redmi Watch 3 Active sesuai `wear_mass.proto`), dengan flow-control `peripheral.canSendWriteWithoutResponse`.
   - Setelah paket terakhir mendapat ACK, mengirim `CMD 4:1` (`WatchfaceSet`) lalu meminta pengguna mengonfirmasi tampilan fisik pada jam.

---

## 4. Transparansi Status Pengujian (Teruji vs. Memerlukan Perangkat Fisik)

Kami membedakan secara tegas status verifikasi setiap komponen:

| Komponen / Fitur | Status Verifikasi | Catatan Jujur |
| --- | --- | --- |
| **Kriptografi Xiaomi V1 (`HKDF`, `HMAC-SHA256`, `AES-128-CCM`, `CRC32`)** | **TERUJI (Vektor Silang Python ↔ Swift)** | Diuji byte-per-byte melawan `cryptography.AESCCM` + tersedia unit test `XiaomiCryptoTests.swift`. |
| **Parser MiBeacon `0xFE95` (`0x31EE` & `8C:CE:FD:E5:11:7E`)** | **TERUJI (Paket Asli Perangkat Nyata)** | Diverifikasi menggunakan paket BLE asli yang ditangkap dari Redmi Watch 3 Active 117E (`MiBeaconParserTests.swift`). |
| **Validator Binary V3 & Safety Gate Anti-OTA** | **TERUJI (Binary Asli Project 1)** | Diverifikasi terhadap `TVA_Loki_TemPad_RW3A.bin` (SHA-256 `107f1078...`, `407,088 B`, thumb `156×182`) + `WatchFaceValidatorTests.swift`. |
| **Struktur Xcode, `Info.plist`, SideStore Compliance** | **TERUJI STATIS DI WINDOWS** | 22 file Swift, 0 paid entitlements, 0 private API, AppIcon `1024×1024` RGB opaque, `pbxproj` & `xcscheme` valid. |
| **Kompilasi Xcode 16 & XCTest Simulator + Kemasan `.ipa` ARM64** | **SIAP DIJALANKAN DI GITHUB ACTIONS `macos-15`** | Karena host adalah Windows 11 tanpa Xcode, eksekusi `xcodebuild` berjalan otomatis di `.github/workflows/build-ios-ipa.yml`. |
| **Scan BLE Live, Auth V1, & Transfer `.bin` ke Redmi Watch 3 Active dari iPhone 12** | **MEMBUTUHKAN PENGUJIAN PERANGKAT FISIK** | Belum diuji live pada iPhone 12 fisik + jam; protokol telah diimplementasikan sesuai spesifikasi Gadgetbridge, namun validasi akhir wajib dilakukan di perangkat nyata Anda. |
| **Ekspor Photo-Dial `240×280` ke iPhone Photos → Mi Fitness** | **DIDUKUNG RESMI iOS / MI FITNESS** | Menggunakan `PHPhotoLibrary` `.addOnly` standar dan format PNG `240×280` resmi Mi Fitness. |

---

## 5. Keterbatasan iOS, SideStore, dan Mi Fitness (Wajib Diketahui)

1. **Koeksistensi dengan Mi Fitness di iPhone 12:**
   - Redmi Watch 3 Active hanya mendukung **1 koneksi BLE aktif pada satu waktu** (atau sesi terenkripsi tunggal pada layanan `0xFE95`).
   - Jika Mi Fitness sedang terhubung aktif, **FitFace iOS** tetap bisa mendeteksi jam lewat `retrieveConnectedPeripherals(withServices: [0xFE95, 0x180F, 0x180A])`, namun handshake autentikasi V1 bisa bertabrakan dengan sesi Mi Fitness.
   - **Solusi reversibel tanpa unpair:** Tutup sementara aplikasi Mi Fitness dari App Switcher saat menjalankan transfer BLE V1, lalu buka kembali Mi Fitness sesudahnya. **Jangan pernah memilih "Forget This Device" atau factory reset jam.**
2. **Kebutuhan Xiaomi Auth Key untuk Transfer `.bin` Langsung:**
   - Layanan `0xFE95` pada Redmi Watch 3 Active mewajibkan autentikasi terenkripsi menggunakan **16-byte Xiaomi Auth Key** milik akun Xiaomi yang terpasang di jam.
   - FitFace iOS **tidak** mem-bypass autentikasi atau mencuri kredensial dari sandbox Mi Fitness (yang juga diblokir oleh sandbox iOS).
   - Jika Anda belum memiliki Auth Key, gunakan **Jalur Photo-Dial `240×280` → Mi Fitness** yang sudah siap pakai 1-ketuk di tab **Watch Faces**.
3. **Batasan Sideloading SideStore (Akun Apple Gratis):**
   - Maksimal 3 aplikasi aktif dan 10 App ID per 7 hari; **FitFace iOS hanya memakai 1 App ID**.
   - Sertifikat berlaku 7 hari dan dapat di-refresh otomatis via SideStore + VPN lokal di iPhone.
   - Tidak menggunakan push notification, iCloud, App Groups, atau Background Processing berbayar.

---

## 6. Troubleshooting Cepat

| Masalah | Penyebab Kemungkinan | Solusi Aman |
| --- | --- | --- |
| Jam tidak muncul di hasil **Pindai BLE** | Jam sedang terhubung aktif ke Mi Fitness sehingga tidak mengirim iklan BLE baru | Pastikan Bluetooth aktif, ketuk **Pindai BLE** (cek perangkat berlabel *"Sudah terhubung di sistem iOS"*), atau tutup Mi Fitness sementara lalu pindai ulang. |
| **Autentikasi Xiaomi V1** gagal (`Watch HMAC mismatch`) | 32-hex Auth Key di tab Settings salah atau sudah berubah setelah re-pair di Mi Fitness | Periksa kembali 32 karakter hex Auth Key Anda di Settings → simpan ulang ke Keychain. |
| Transfer `.bin` berhenti / NACK pada paket tertentu | Intervensi Mi Fitness di background, layar jam tidur/jauh, atau slot watch face penuh | Hapus 1 watch face kustom lama di jam, dekatkan iPhone 12 (< 30 cm), tutup Mi Fitness sementara, lalu ulangi. |
| File impor ditolak di tab **Import** | File berupa firmware OTA, ZIP/RPK, Samsung Fit3 `.bin`, atau Xiaomi V2 (`5A A5`) | Pastikan file adalah container **Xiaomi V3 (`00 00 06 07 00 02 00 01`)** untuk Redmi Watch 3 Active (mis. hasil Project 1) atau PNG **`240×280`**. |
| SideStore gagal memasang IPA (`Failed to install` / App ID limit) | Kuota 3 aplikasi aktif atau 10 App ID akun Apple gratis penuh | Nonaktifkan 1 aplikasi sideload sementara di SideStore, pastikan VPN lokal aktif, lalu instal ulang `FitFace-iOS.ipa`. |
