# FitFace Multi-Watch — Konsep & Arsitektur (`v3.0.0`)

## 1. Tujuan & Batasan Utama
**FitFace Multi-Watch** adalah aplikasi pendamping mandiri lintas platform (**Android** & **iOS**) untuk mengelola watch face dan notifikasi navigasi pada keluarga smartwatch **Redmi Watch** secara lokal via BLE, tanpa server cloud dan tanpa mengorbankan keamanan perangkat.

Prinsip inti:
- **Basis terbukti dipertahankan utuh:** Alur instalasi **Redmi Watch 3 Active (`M2235W1`, FW `2.7.92`, 240×280)** dari iOS v2.1.0 (+ rollback regresi v2.2.0 di jalur CMD `4:4`) dijadikan acuan perilaku identik di Android dan iOS.
- **Jujur pada kompatibilitas:** Varian yang protokol upload-nya belum terverifikasi di perangkat fisik diisolasi sebagai **adapter stub eksperimental** — tidak pernah berpura-pura mengirim binary watch face.
- **Keamanan non-negosiabel:** Whitelist perintah BLE ketat, blokir permanen OTA/Factory Reset/RPK, Auth Key per perangkat disimpan hanya di Keychain/Keystore lokal, dan dilarang unpair/forget/reset sebagai langkah rutin.

## 2. Arsitektur Berlapis (Paritas Android & iOS)

```text
UI (Compose / SwiftUI: Home • Live Nav • Library • Import • Install • Settings + Diagnostics)
        │
        ▼
WatchDeviceManager (profil aktif, auto-match model/PID, per-device Auth Key lookup)
   ├── WatchProtocolAdapterRegistry
   │     ├── XiaomiBleV1WatchAdapter        (Teruji fisik: RW3 Active; Teruji protokol: RW3 Lite)
   │     ├── ExperimentalXiaomiV1Adapter    (Eksperimental: RW3 M2216W1 — read/notif saja, upload diblokir)
   │     └── ExperimentalHyperOSStubAdapter (Stub: RW4, RW5, RW5 Active, RW5 Lite — upload/write diblokir)
   ├── BLE Transport (Android BluetoothGatt / iOS CoreBluetooth: 0xFE95, 0x180A, 0x180F)
   ├── XiaomiChannelV1 (framing chunk, ACK/NACK, AES-128-CCM counter increment di 0x0051/52, 0 di 0x0055)
   ├── XiaomiAuthCoordinator + XiaomiCrypto (HKDF "miwear-auth", HMAC-SHA256, RFC 3610 AES-128-CCM tag 4B)
   ├── WatchFaceParser + V3BitmapDecoder (Safety Gate Anti-OTA/ZIP/V2/Fit3 + RLE-RGB565_LE 156×182)
   ├── WatchFaceTransferEngine (CMD 4:4 → 22:0 → 0x0055 → 4:1 → 4:0 + guard slot penuh & status=255)
   └── Live Navigation Bridge
         ├── Android: NotificationListenerService nyata (Google Maps & Waze) → BLE CMD 7:0 / 7:1
         └── iOS: UNUserNotificationCenter (ANCS + Mi Fitness "Other") + Auto Wake (7:7 + 2:15)
```

## 3. Adapter Protokol per Keluarga Perangkat

| Keluarga Adapter | Target Model | Perilaku di v3.0.0 |
| --- | --- | --- |
| `XiaomiBleV1WatchAdapter` | Redmi Watch 3 Active (`M2235W1`), Redmi Watch 3 Lite (`M2235W1-CN`/`M2247W1`) | Implementasi penuh Xiaomi BLE V1 (`0xFE95`, `0x0051`/`0x0052`/`0x0055`), install V3 240×280 (thumb 156×182), daftar/ganti/hapus face custom, baterai/info, wake screen, notif `7:0`/`7:1`. |
| `ExperimentalXiaomiV1Adapter` | Redmi Watch 3 (`M2216W1`) | Ditandai `isExperimentalStub = true`. Read/list/wake/notif memakai Protobuf V1 yang sama; `buildInstallStartCommand` & upload `0x0055` **diblokir** hingga binary 390×450 (thumb 234×270) teruji di unit fisik. |
| `ExperimentalHyperOSStubAdapter` | Redmi Watch 4 (`M2315W1`), Watch 5 (`M2427W1`), Watch 5 Active (`M2351W1`), Watch 5 Lite (`M2352W1`) | Stub eksplisit (`supportsDirectWatchFaceInstall = false`). Menolak semua operasi tulis/upload dengan error jelas agar tidak mengirim payload HyperOS yang belum terverifikasi. |

## 4. Alur Inti: Auth, Install Watchface, Slot Penuh, & Navigasi

1. **Autentikasi Mutual BLE V1 (`1:26` → `1:27`):**
   - Ambil Auth Key 32-hex **per perangkat** (berdasarkan MAC / UUID peripheral) dari iOS Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`) atau Android Keystore (`MasterKey AES256-GCM` + `EncryptedSharedPreferences`). Key tidak pernah masuk log/ekspor/ZIP.
   - Kirim `phoneNonce` (16B) pada `1:26` → verifikasi `watchHMAC` menggunakan kunci turunan HKDF `"miwear-auth"` → kirim `appHMAC` + `deviceInfo` terenkripsi counter `0` pada `1:27`. Setelah `ok`, seluruh command dienkripsi AES-128-CCM (nonce 12B, MAC tag 4B).
2. **Instalasi Watch Face (`4:4` → `22:0` → `0x0055` → `4:1` → `4:0`):**
   - **Pre-flight:** Safety Gate `WatchFaceParser` memblokir OTA (`60 5A 5A .. 7E`), ZIP/RPK (`50 4B 03 04`), V2 (`5A A5`), Fit3, dan dimensi selain 156×182. Aplikasi juga mengambil daftar face segar (`CMD 4:0`).
   - **Parser CMD `4:4` ganda:** Membaca **kedua** skema: flat field `5` (`installStatus`) DAN nested field `9` (`{1: id, 2: status, 4: chunkSize}` yang dipakai FW 2.7.92), sambil selalu mencatat `rawHex` respons mentah di diagnostik.
   - **Penanganan Slot Penuh & `installStatus=255`:** Baik saat pre-flight mendeteksi slot custom penuh maupun saat jam membalas `installStatus=255` di CMD `4:4`, engine menampilkan daftar face di jam (`nama`, `id`, `canDelete`, `aktif`), menawarkan hapus face custom (`canDelete=true`) **hanya setelah konfirmasi user**, tidak pernah memaksa penghapusan face pabrik (`canDelete=false`), dan menyimpan raw bytes CMD `4:4` di log.
   - **Upload Mass Data:** `CMD 22:0` terkunci ke `uploadType == 16` (`TYPE_WATCHFACE`), lalu streaming chunk 4096 B ke `0x0055` (`incrementNonce = false`) dengan retry terbatas per paket, diikuti `CMD 4:1` (aktifkan) dan `CMD 4:0` (verifikasi).
3. **Notifikasi Navigasi & Auto Screen Wake:**
   - **Android:** `NavNotificationListenerService` menangkap notifikasi ongoing nyata dari Google Maps (`com.google.android.apps.maps`) dan Waze (`com.waze`), memformat panah arah, melakukan deduplikasi, lalu meneruskan via BLE `CMD 7:0` (dan `7:1` saat selesai) + tombol *Send Test Notification* + *Auto Screen Wake* (`7:7` + `2:15`).
   - **iOS:** Mematuhi batas iOS non-jailbreak (tanpa fake intercept Maps/Waze): menggunakan jalur resmi iOS ANCS + Mi Fitness kategori `"Other"` + panduan setup jujur + *Send Test Notification* (termasuk delay lock-screen 3s & opsional BLE `7:0`) + *Auto Screen Wake* (`7:7` + `2:15`).

## 5. Keputusan Desain Penting
- **Satu pintu `VERSION` (`3.0.0`):** Dibaca Gradle Android, disinkronkan ke XcodeGen/Info.plist di CI, dan menentukan nama artefak Release (`FitFace-v3.0.0-android.apk`, `FitFace-v3.0.0-ios.ipa`, `CHECKSUMS.sha256`).
- **iOS ramah SideStore:** Bundle ID tunggal `dev.fitface.ios.rw3a.standalone`, 1 App ID, 0 paid entitlements, unsigned ARM64, dan folder `BundledWatchFaces/` terverifikasi SHA-256 saat build.
- **Zero-dependency crypto & protobuf:** Menghindari konflik pustaka eksternal di CI dan memudahkan audit keamanan byte-demi-byte.
