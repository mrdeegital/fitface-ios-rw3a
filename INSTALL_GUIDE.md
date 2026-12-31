# Panduan Instalasi (`INSTALL_GUIDE.md`)

> **Peringatan:** Jangan pernah *unpair*, *forget device*, atau *factory reset* jam sebagai langkah rutin. Tutup sementara Mi Fitness dari App Switcher saat memakai koneksi BLE langsung FitFace, lalu buka kembali Mi Fitness bila diperlukan.

## 1. Android (`FitFace-vX.Y.Z-android.apk`)
1. Unduh `FitFace-vX.Y.Z-android.apk` dan `CHECKSUMS.sha256` dari halaman GitHub Release, lalu verifikasi SHA-256.
2. Instal APK pada Android 8.0+ (izinkan *Install unknown apps* bila diminta).
3. Buka **Settings → Auth Key (Keystore)** dan masukkan 32 karakter hex Xiaomi Auth Key milik perangkat Anda.
4. Di tab **Home**, ketuk **Pindai BLE** (setujui izin Bluetooth `BLUETOOTH_SCAN` / `BLUETOOTH_CONNECT`; tidak memerlukan izin GPS pada Android 12+), hubungkan ke jam, dan autentikasi.
5. **Live Navigation (Maps/Waze):** Di tab **Live Nav**, buka *Pengaturan Notification Access* → aktifkan **FitFace Live Navigation Listener**, aktifkan Google Maps / Waze, dan nyalakan **Auto Screen Wake** (`CMD 7:7 + 2:15`). Uji dengan **Send Test Notification**.

## 2. iOS (`FitFace-vX.Y.Z-ios.ipa` via SideStore / AltStore)
1. Unduh `FitFace-vX.Y.Z-ios.ipa` dan verifikasi terhadap `CHECKSUMS.sha256`.
2. Instal melalui **SideStore** (unsigned ARM64, bundle ID `dev.fitface.ios.rw3a.standalone`, 1 App ID, 0 paid entitlements).
3. **Watch Face Direct BLE:** Tutup sementara Mi Fitness dari App Switcher → simpan Xiaomi Auth Key 32-hex di **Settings → Advanced Settings** (tersimpan di iOS Keychain lokal per perangkat) → hubungkan di tab **Home** → pasang dari tab **Install**.
4. **Live Navigation (ANCS — tidak wajib Auth Key / install watch face):**
   - Pastikan iOS Bluetooth → `(i)` jam → **Share System Notifications** aktif, dan di Mi Fitness → Notifications → **Other (Lainnya)** aktif.
   - Untuk Google Maps di iOS: aktifkan Notifications (Lock Screen, Banners, Time-Sensitive, Show Previews: Always) dan matikan *Live Activities* / *Glanceable directions*.
   - Di tab **Live Nav**, ketuk **Send Test Notification** (opsi delay 3 detik untuk uji saat layar terkunci) dan aktifkan **Auto Screen Wake** bila terhubung BLE V1.
5. **Jika slot penuh / `installStatus=255`:** Pilih salah satu watch face custom (`canDelete=true`) pada dialog konfirmasi untuk dihapus sebelum mengulang install. Watch face pabrik (`canDelete=false`) dilindungi dan tidak akan dihapus.
