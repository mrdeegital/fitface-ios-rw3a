# Panduan Build & Instalasi FitFace-iOS Standalone melalui SideStore (iPhone 12)

Panduan ini telah diperbarui untuk **FitFace-iOS Standalone v2.1** — aplikasi iOS native yang dirancang khusus untuk **mengimpor dan memasang custom watch face langsung dari local files iPhone ke Redmi Watch 3 Active (`M2235W1`) melalui Bluetooth LE tanpa perlu membuka Mi Fitness untuk penggunaan sehari-hari**, kini hadir dengan **3 sample watch face hardware-verified bawaan** (**TVA Loki TemPad v5**, **Hello Kitty Tea Party v1**, dan **TVA Loki TemPad v4**).

---

## 1. Mendapatkan File `FitFace-iOS.ipa` (ARM64 Physical Device)

Karena workspace lokal menggunakan Windows 11 (tanpa macOS/Xcode), kompilasi biner ARM64 iOS dilakukan secara otomatis dan gratis melalui **GitHub Actions `macos-15` runner (Xcode 16)** yang telah disiapkan di `.github/workflows/build-ios-ipa.yml`.

### Opsi A — Otomatis via GitHub Actions (Direkomendasikan, Tanpa Mac)
1. Ekstrak **`FitFace-iOS-v2.1-GitHub-Ready.zip`** dan buat repository GitHub baru (boleh **Public** atau **Private**), misalnya `FitFace-iOS-RW3A`.
2. Push isi folder repository ke GitHub:
   ```powershell
   cd FitFace-iOS
   git init
   git add .
   git commit -m "FitFace-iOS Standalone v2.1 + Sample Watch Faces"
   git branch -M main
   git remote add origin https://github.com/<USERNAME>/FitFace-iOS-RW3A.git
   git push -u origin main
   ```
3. Buka tab **Actions** → pilih workflow **Build FitFace-iOS Standalone IPA (SideStore ARM64)** → tunggu hingga selesai hijau (atau klik **Run workflow**).
4. Workflow otomatis mengeksekusi:
   - **6 suite `XCTest`** di iOS Simulator (`XiaomiCryptoTests`, `XiaomiProtobufTests`, `WatchFaceParserTests` + `V3BitmapDecoder` untuk ketiga sample bawaan, `MiBeaconParserTests`, `XiaomiChannelV1Tests`, `WatchFaceTransferAndStorageTests`).
   - Build Release ARM64 untuk perangkat fisik (`-sdk iphoneos`, unsigned agar dapat di-sign ulang oleh SideStore).
   - Validasi arsitektur `lipo -info` (`arm64`), `Info.plist`, dan keberadaan **3 file watch face bawaan** (`TVA_Loki_TemPad_RW3A_v5.bin`, `TVA_Loki_TemPad_RW3A_v4.bin`, `HelloKitty_RW3A_v1.bin`) di dalam bundle.
   - Pengemasan `Payload/FitFaceiOS.app` → **`FitFace-iOS.ipa`** + `FitFace-iOS.ipa.sha256`.
5. Unduh artifact **`FitFace-iOS-IPA`** (ekstrak ZIP untuk mendapatkan `FitFace-iOS.ipa`).
6. *(Direkomendasikan)* Buat tag rilis:
   ```powershell
   git tag v2.1.0
   git push origin v2.1.0
   ```
   GitHub Actions otomatis menerbitkan halaman **Releases** berisi **`FitFace-iOS.ipa`**, `FitFace-iOS.ipa.sha256`, **`RW3A-Sample-WatchFaces-Pack.zip`**, serta seluruh file `.bin` / `.face` untuk diunduh langsung dari Safari iPhone!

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
- iPhone dengan **iOS 16.0 atau lebih baru** (teruji kompatibel dengan iOS 16/17/18).
- **SideStore** terpasang + VPN lokal SideStore (**StosVPN** / **WireGuard**) dalam keadaan **Aktif**.
- Tersisa minimal **1 slot aplikasi aktif** & **1 App ID** (FitFace-iOS dirancang sebagai **1 target / 1 App ID**, **0 app extension**, **0 paid entitlements**).

### Langkah Instalasi
1. Simpan **`FitFace-iOS.ipa`** ke aplikasi **Files** di iPhone (`On My iPhone` atau `iCloud Drive`).
2. Aktifkan VPN lokal SideStore (**StosVPN** / **WireGuard**).
3. Buka **SideStore** → tab **My Apps** → ketuk tombol **`+`** di sudut kiri atas.
4. Pilih **`FitFace-iOS.ipa`** dari aplikasi Files.
5. Tunggu proses signing ulang oleh SideStore selesai (15–30 detik).
6. Jika diminta pertama kali: buka **Settings → General → VPN & Device Management** → pilih Apple ID Anda → ketuk **Trust**.
7. Buka **FitFace iOS** dari Home Screen iPhone dan izinkan akses **Bluetooth**.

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
3. Pilih **`Redmi Watch 3 Active 117E`** (badge **`TARGET`** / **`RW3A`** hasil dekode iklan MiBeacon `0xFE95` PID `0x31EE`) → ketuk **Hubungkan**.
4. FitFace iOS otomatis menjalankan autentikasi **Xiaomi BLE V1** memakai kunci di Keychain hingga status berubah menjadi **`Siap Install (Xiaomi V1)`**.
5. Buka tab **Library** untuk memilih salah satu dari **3 sample watch face bawaan** (**TVA Loki TemPad v5 Animated**, **Hello Kitty Tea Party v1**, **TVA Loki TemPad v4**), atau buka tab **Import** untuk memuat file `.bin` / `.face` kustom lain dari aplikasi **Files** / **Share Sheet**.
6. Periksa **preview bitmap asli** hasil dekode langsung dari file `.bin` dan hasil **Safety Gate** (`SIAP INSTALL`) → lanjut ke tab **Install**.
7. Pastikan seluruh **Pre-Flight Checklist** hijau → ketuk **Install ke Redmi Watch 3 Active**.
8. Pantau progress transfer real-time (chunk, KB/s, aktivasi `CMD 4:1`, verifikasi daftar `CMD 4:0`) hingga selesai dan watch face aktif di layar jam.
