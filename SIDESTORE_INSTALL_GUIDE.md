# Panduan Build & Instalasi FitFace-iOS Standalone melalui SideStore (iPhone 12)

Panduan ini telah diperbarui untuk arsitektur **FitFace-iOS Standalone v2.0** — aplikasi iOS native yang dirancang khusus untuk **mengimpor dan memasang custom watch face langsung dari local files iPhone ke Redmi Watch 3 Active (`M2235W1`) melalui Bluetooth LE tanpa perlu membuka Mi Fitness untuk penggunaan sehari-hari**.

---

## 1. Mendapatkan File `FitFace-iOS.ipa` (ARM64 Physical Device)

Karena workspace lokal menggunakan Windows 11 (tanpa macOS/Xcode), kompilasi biner ARM64 iOS dilakukan secara otomatis dan gratis melalui **GitHub Actions `macos-15` runner (Xcode 16)** yang telah disiapkan di `.github/workflows/build-ios-ipa.yml`.

### Opsi A — Otomatis via GitHub Actions (Direkomendasikan, Tanpa Mac)
1. Buat repository GitHub baru (boleh **Private**), misalnya `FitFace-iOS-RW3A`.
2. Push isi folder `FitFace-iOS/` (atau seluruh workspace) ke GitHub:
   ```powershell
   cd c:\Users\Administrator\Downloads\miwatch\FitFace-iOS
   git init
   git add .
   git commit -m "FitFace-iOS Standalone v2.0 for Redmi Watch 3 Active"
   git branch -M main
   git remote add origin https://github.com/<USERNAME>/FitFace-iOS-RW3A.git
   git push -u origin main
   ```
3. Buka tab **Actions** → pilih workflow **Build FitFace-iOS Standalone IPA (SideStore ARM64)** → klik **Run workflow** (jika belum berjalan otomatis).
4. Workflow otomatis mengeksekusi:
   - **6 suite `XCTest`** di iOS Simulator (`XiaomiCryptoTests`, `XiaomiProtobufTests`, `WatchFaceParserTests` + `V3BitmapDecoder`, `MiBeaconParserTests`, `XiaomiChannelV1Tests`, `WatchFaceTransferAndStorageTests`).
   - Build Release ARM64 untuk perangkat fisik (`-sdk iphoneos`, unsigned agar dapat di-sign ulang oleh SideStore).
   - Validasi arsitektur `lipo -info` (`arm64`), `Info.plist`, dan keberadaan `TVA_Loki_TemPad_RW3A.bin` di dalam bundle.
   - Pengemasan `Payload/FitFaceiOS.app` → **`FitFace-iOS.ipa`** + `FitFace-iOS.ipa.sha256`.
5. Unduh artifact **`FitFace-iOS-IPA`** (ekstrak ZIP untuk mendapatkan `FitFace-iOS.ipa`).
6. *(Opsional)* Buat tag rilis (`git tag v2.0.0 && git push origin v2.0.0`) agar `FitFace-iOS.ipa` langsung muncul di halaman **Releases** untuk diunduh langsung dari Safari iPhone 12.

### Opsi B — Build Lokal di macOS (Jika Menggunakan Mac dengan Xcode 16)
```bash
cd FitFace-iOS
chmod +x scripts/build_ipa_macos.sh
./scripts/build_ipa_macos.sh
# Output: FitFace-iOS/build/FitFace-iOS.ipa
```

---

## 2. Instalasi `FitFace-iOS.ipa` di iPhone 12 melalui SideStore

### Persyaratan SideStore (Akun Apple Gratis)
- iPhone 12 dengan **iOS 16.0 atau lebih baru** (teruji kompatibel dengan iOS 16/17/18).
- **SideStore** terpasang + VPN lokal SideStore (**StosVPN** / **WireGuard**) dalam keadaan **Aktif**.
- Tersisa minimal **1 slot aplikasi aktif** & **1 App ID** (FitFace-iOS dirancang sebagai **1 target / 1 App ID**, **0 app extension**, **0 paid entitlements**).

### Langkah Instalasi
1. Simpan **`FitFace-iOS.ipa`** ke aplikasi **Files** di iPhone 12 (`On My iPhone` atau `iCloud Drive`).
2. Aktifkan VPN lokal SideStore (**StosVPN** / **WireGuard**).
3. Buka **SideStore** → tab **My Apps** → ketuk tombol **`+`** di sudut kiri atas.
4. Pilih **`FitFace-iOS.ipa`** dari aplikasi Files.
5. Tunggu proses signing ulang oleh SideStore selesai (15–30 detik).
6. Jika diminta pertama kali: buka **Settings → General → VPN & Device Management** → pilih Apple ID Anda → ketuk **Trust**.
7. Buka **FitFace iOS** dari Home Screen iPhone 12 dan izinkan akses **Bluetooth**.

> **Refresh 7 Hari:** Dengan akun Apple gratis, refresh aplikasi setiap ≤ 7 hari langsung di iPhone melalui **SideStore** (saat terhubung Wi-Fi + VPN lokal) tanpa membutuhkan komputer.

---

## 3. Provisioning Awal (Satu Kali) & Penggunaan Harian Tanpa Mi Fitness

### Provisioning Awal (Hanya Sekali — Untuk Mendapatkan Xiaomi Auth Key)
Redmi Watch 3 Active (`M2235W1`) mewajibkan autentikasi kriptografi Xiaomi BLE V1 (`HMAC-SHA256` + `AES-128-CCM`) sebelum menerima file watch face `.bin`. FitFace-iOS **tidak pernah mem-bypass proteksi kriptografi**:
1. Pastikan Redmi Watch 3 Active Anda sudah pernah di-pair satu kali ke akun Xiaomi Anda. *(Jangan unpair / factory reset jam!)*
2. Ambil **Xiaomi Auth Key (32 karakter hex)** sah milik perangkat Anda (misalnya melalui alat open-source lokal `Xiaomi-cloud-tokens-extractor` menggunakan akun Xiaomi Anda sendiri).
3. Buka **FitFace iOS** → tab **Settings** → masukkan **Target MAC** (`8C:CE:FD:E5:11:7E`) dan **Xiaomi Auth Key (32 hex)** → ketuk **Simpan ke Keychain**.

### Alur Penggunaan Harian (100% Lokal di iPhone, Tanpa Mi Fitness, Tanpa PC, Tanpa Android)
1. Tutup sementara aplikasi **Mi Fitness** dari App Switcher iPhone (jangan unpair!) agar sesi BLE `0xFE95` tidak saling berebut.
2. Buka **FitFace iOS** → tab **Home** → ketuk **Pindai BLE** (atau **Reconnect** setelah koneksi pertama).
3. Pilih **`Redmi Watch 3 Active 117E`** (akan tampil badge **`TARGET`** / **`RW3A`** hasil dekode iklan MiBeacon `0xFE95` PID `0x31EE` + MAC `8C:CE:FD:E5:11:7E`) → ketuk **Hubungkan**.
4. FitFace iOS otomatis menjalankan autentikasi **Xiaomi BLE V1** memakai kunci di Keychain hingga status berubah menjadi **`Siap Install (Xiaomi V1)`**.
5. Buka tab **Import** → ketuk **Pilih File dari Files** (`On My iPhone` / `iCloud Drive`) atau gunakan **Share Sheet** dari aplikasi Files untuk memilih file `.bin` / `.face` (atau gunakan **`TVA Loki TemPad (RW3A)`** yang sudah tersedia di tab **Library**).
6. Periksa **preview bitmap asli** hasil dekode langsung dari file `.bin` dan hasil **Safety Gate** (`SIAP INSTALL`) → ketuk **Simpan & Lanjut ke Install BLE**.
7. Pada tab **Install**, pastikan seluruh **Pre-Flight Checklist** hijau → ketuk **Install ke Redmi Watch 3 Active**.
8. Pantau progress transfer real-time (chunk, KB/s, aktivasi `CMD 4:1`, verifikasi daftar `CMD 4:0`) hingga selesai dan watch face aktif di layar jam.
9. Untuk mengganti ke watch face lain di kemudian hari, cukup buka tab **Library** → ketuk **Install / Reinstall** atau ganti langsung watch face yang sudah tersimpan di jam lewat tab **Home** — tanpa membuka Mi Fitness.
