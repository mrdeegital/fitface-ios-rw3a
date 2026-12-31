# Changelog

## v3.0.0 — FitFace Multi-Watch (Android + iOS)
- **Single-source `VERSION` (`3.0.0`):** Dipakai otomatis oleh Gradle Android, XcodeGen/Info.plist iOS, dan workflow GitHub Release (`FitFace-v3.0.0-android.apk`, `FitFace-v3.0.0-ios.ipa`, `CHECKSUMS.sha256`).
- **Arsitektur Adapter Multi-Watch (Android & iOS):**
  - `XiaomiBleV1WatchAdapter` untuk Redmi Watch 3 Active (`M2235W1`, teruji fisik FW `2.7.92`) dan Redmi Watch 3 Lite (`teruji protokol`).
  - `ExperimentalXiaomiV1Adapter` (Redmi Watch 3 `M2216W1`) dan `ExperimentalHyperOSStubAdapter` (Redmi Watch 4, Watch 5, Watch 5 Active, Watch 5 Lite) sebagai stub eksperimental jujur yang memblokir upload belum teruji.
- **Aplikasi Android Native Lengkap (`android/`):** BLE GATT `0xFE95`, AES-128-CCM, per-device Auth Key di Android Keystore (`EncryptedSharedPreferences`), parser V3 + dekoder preview RLE-RGB565_LE, transfer watch face + guard slot penuh/`installStatus=255`, serta `NotificationListenerService` nyata untuk meneruskan navigasi Google Maps & Waze via BLE `CMD 7:0`/`7:1` + Auto Screen Wake (`7:7` + `2:15`).
- **Perbaikan & Paritas iOS (`ios/`):** Mempertahankan jalur install v2.1.0 dan rollback parser CMD `4:4` (field `5` flat + field `9` nested + raw hex), peningkatan penanganan runtime `installStatus=255` dengan daftar face jam + konfirmasi hapus face custom (`canDelete=true`), penyimpanan Auth Key per perangkat di Keychain, folder `BundledWatchFaces/` terverifikasi SHA-256, dan Live Nav ANCS jujur.
- **Unit Test Lintas Platform:** Cakupan parser CMD `4:4` (field `5` + field `9` + absent + `255`), guard slot penuh & proteksi face pabrik, whitelist BLE, stub adapter, kripto AES-128-CCM, dan parser notifikasi navigasi Android.
