# FitFace Multi-Watch

Pendamping BLE lokal lintas platform (**Android** & **iOS**) untuk mengelola custom watch face dan notifikasi navigasi smartwatch **Redmi Watch**, dengan basis teruji fisik pada **Redmi Watch 3 Active (`M2235W1`, FW `2.7.92`)** dan arsitektur adapter multi-watch untuk keluarga Redmi Watch 3 / 4 / 5.

## Fitur Utama
- **Watch Face Direct BLE (`Xiaomi BLE V1 / 0xFE95`):** Scan, hubung, autentikasi AES-128-CCM, baca info/baterai, daftar face di jam (`CMD 4:0`), library lokal + impor `.bin`/`.face` dengan dekode preview RLE-RGB565_LE, install (`4:4` → `22:0` → `0x0055` → `4:1` → `4:0`), ganti aktif, dan hapus face custom.
- **Penanganan Slot Penuh & `installStatus=255`:** Parser CMD `4:4` membaca field `5` flat dan field `9` nested, mencatat raw bytes hex saat gagal, menampilkan daftar face di jam (`nama/id/canDelete/aktif`), dan menawarkan hapus face custom (`canDelete=true`) dengan konfirmasi tanpa menyentuh face pabrik (`canDelete=false`).
- **Live Navigation:**
  - **Android:** `NotificationListenerService` nyata menangkap notifikasi turn-by-turn Google Maps & Waze lalu meneruskannya ke jam via BLE (`CMD 7:0` / `7:1`) + Auto Screen Wake (`7:7` + `2:15`) + Test Notification.
  - **iOS:** Jalur resmi ANCS + Mi Fitness `"Other"` + Auto Screen Wake (`7:7` + `2:15`) + Send Test Notification (tanpa fake Maps/Waze intercept).
- **Keamanan:** Whitelist BLE ketat (OTA/Factory Reset/RPK diblokir permanen), Auth Key per perangkat hanya di Keychain/Keystore lokal.

## Struktur Repo
- `VERSION` — versi tunggal (`3.0.0`) untuk Android APK, iOS IPA, dan nama file Release.
- `android/` — proyek Gradle Kotlin + Jetpack Compose (`minSdk 26`, `targetSdk 35`) + unit test JUnit4.
- `ios/` — proyek SwiftUI + XcodeGen (`dev.fitface.ios.rw3a.standalone`, unsigned ARM64, 1 App ID, 0 paid entitlements, `BundledWatchFaces/` terverifikasi SHA-256) + 8 suite XCTest.
- `.github/workflows/build-and-release.yml` — CI uji unit + build `FitFace-vX.Y.Z-android.apk`, `FitFace-vX.Y.Z-ios.ipa`, dan `CHECKSUMS.sha256`.

## Dokumen Terkait
- [CONCEPT.md](CONCEPT.md) — arsitektur, adapter protokol, dan alur sistem.
- [COMPATIBILITY.md](COMPATIBILITY.md) — matriks kompatibilitas Redmi Watch 3 / 4 / 5.
- [INSTALL_GUIDE.md](INSTALL_GUIDE.md) — panduan instalasi Android APK & iOS IPA (SideStore).
- [CHANGELOG.md](CHANGELOG.md) — ringkasan perubahan versi.
- [AGENTS.md](AGENTS.md) — aturan keselamatan BLE dan privasi kunci.
