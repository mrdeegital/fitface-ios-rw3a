# Panduan Instalasi FitFace iOS melalui SideStore (iPhone 12)

Panduan ini menjelaskan langkah lengkap mulai dari mendapatkan file **`FitFace-iOS.ipa`** yang valid untuk arsitektur **iOS ARM64** hingga memasangnya di **iPhone 12** menggunakan **SideStore** (akun Apple Developer gratis, tanpa jailbreak, tanpa paid entitlements) dan menggunakannya bersama **Redmi Watch 3 Active (`M2235W1`, `8C:CE:FD:E5:11:7E`)**.

---

## 1. Mengapa IPA Dibangun via GitHub Actions macOS Runner?

Komputer workspace saat ini menjalankan **Windows 11** tanpa macOS/Xcode, sedangkan kompilasi biner native **iOS ARM64 (`iphoneos`)** secara teknis wajib menggunakan toolchain **Apple Xcode** di macOS.

Oleh karena itu, proyek ini menyertakan:
- Project Xcode lengkap siap pakai: `FitFaceiOS.xcodeproj` (+ `project.yml` XcodeGen).
- Workflow otomatis GitHub Actions macOS (`macos-15` + Xcode 16): `.github/workflows/build-ios-ipa.yml`.
- Skrip build lokal macOS (jika Anda memiliki Mac): `scripts/build_ipa_macos.sh`.

---

## 2. Cara Menghasilkan & Mengunduh `FitFace-iOS.ipa` (Gratis via GitHub Actions)

### Opsi A — GitHub Actions (Tanpa Mac, 100% Gratis)

1. Buat repository GitHub baru (boleh **Private** atau **Public**), misalnya `fitface-ios-rw3a`.
2. Push folder `fitface-ios/` (atau seluruh workspace `miwatch/`) ke repository tersebut:
   ```powershell
   cd c:\Users\Administrator\Downloads\miwatch\fitface-ios
   git init
   git add .
   git commit -m "Initial FitFace iOS for Redmi Watch 3 Active"
   git branch -M main
   git remote add origin https://github.com/<USERNAME>/fitface-ios-rw3a.git
   git push -u origin main
   ```
3. Buka repository Anda di browser → tab **Actions** → pilih workflow **Build FitFace iOS IPA (SideStore ARM64)** → jika belum berjalan otomatis, klik **Run workflow**.
4. Workflow akan otomatis:
   - Menjalankan seluruh unit test **XCTest** di iOS Simulator (`XiaomiCryptoTests`, `XiaomiProtobufTests`, `WatchFaceValidatorTests`, `MiBeaconParserTests`, `XiaomiChannelV1Tests`).
   - Mengompilasi `FitFaceiOS.app` untuk arsitektur fisik **`arm64`** (`-sdk iphoneos`, unsigned untuk SideStore re-signing).
   - Memverifikasi `lipo -info` (`arm64`), `Info.plist`, dan keberadaan `TVA_Loki_TemPad_RW3A.bin`.
   - Mengemas `Payload/FitFaceiOS.app` menjadi **`FitFace-iOS.ipa`** + `FitFace-iOS.ipa.sha256`.
5. Setelah status hijau (**Succeeded**), gulir ke bagian **Artifacts** dan unduh **`FitFace-iOS-IPA`** (berisi `FitFace-iOS.ipa`).
6. *(Opsional)* Jika Anda push tag versi (contoh: `git tag v1.0.0 && git push origin v1.0.0`), GitHub Actions otomatis membuat halaman **Releases** dengan tautan unduh langsung `FitFace-iOS.ipa` di iPhone!

### Opsi B — Build Langsung di macOS (Jika Tersedia Mac dengan Xcode 16)

```bash
cd fitface-ios
chmod +x scripts/build_ipa_macos.sh
./scripts/build_ipa_macos.sh
# Output: fitface-ios/build/FitFace-iOS.ipa
```

---

## 3. Instalasi `FitFace-iOS.ipa` di iPhone 12 via SideStore

### Persyaratan di iPhone 12
- iOS **16.0** atau lebih baru (dioptimalkan untuk iPhone 12).
- **SideStore** sudah terpasang dan aktif (dengan VPN lokal StosVPN / WireGuard aktif untuk proses signing).
- Tersisa minimal **1 slot App ID** & **1 slot aplikasi aktif** pada akun Apple gratis Anda (FitFace iOS **hanya menggunakan 1 App ID** — tanpa app extension, tanpa App Groups, tanpa paid entitlements).

### Langkah Instalasi
1. Transfer **`FitFace-iOS.ipa`** ke iPhone 12 (via AirDrop, iCloud Drive, atau langsung unduh dari GitHub Actions/Releases menggunakan Safari di iPhone ke aplikasi **Files**).
2. Aktifkan VPN lokal SideStore (**StosVPN** / **WireGuard**) di iPhone 12.
3. Buka aplikasi **SideStore** → tab **My Apps** → ketuk tombol **`+`** di kiri atas.
4. Pilih file **`FitFace-iOS.ipa`** dari aplikasi **Files**.
5. Jika SideStore menanyakan opsi *Remove App Extensions*, pilih saja tetap lanjutkan (aplikasi ini memang tidak memakai extension sehingga 100% aman di 1 App ID).
6. Tunggu proses re-signing dan instalasi selesai (sekitar 15–30 detik).
7. Buka **Settings → General → VPN & Device Management** (jika diminta) dan pastikan sertifikat Apple ID Anda dipercaya (**Trust**).
8. Buka **FitFace iOS** dari Home Screen iPhone 12 dan berikan izin **Bluetooth** saat diminta.

> **Tips Refresh 7 Hari:** SideStore dengan akun Apple gratis memerlukan refresh sertifikat setiap 7 hari sekali. Anda dapat menyegarkan **FitFace iOS** langsung dari iPhone via SideStore saat terhubung Wi-Fi + VPN lokal, tanpa perlu PC.

---

## 4. Cara Menggunakan FitFace iOS untuk Memasang Watch Face TVA Loki

Begitu dibuka pertama kali, **FitFace iOS** langsung berjalan **100% offline** dan sudah memuat paket bawaan dari **Project 1 (`TVA Loki Watch Face`)**:
- `TVA_Loki_TemPad_RW3A.bin` (`407,088` byte, format V3 native 20-widget).
- 3 desain `240×280` pixel-perfect untuk **Mi Fitness Photo-Dial** (`TopClock`, `BottomClock`, `CenterClock`).

### Jalur 1 — Pemasangan 100% Aman Tanpa Auth Key (Direkomendasikan Sehari-Hari)
1. Buka tab **Watch Faces** → filter **Photo-Dial** atau **TVA Loki**.
2. Pilih salah satu desain **TVA TemPad (Top/Bottom/Center Clock Dial)**.
3. Periksa preview `240×280` (`R55`) di bezel Redmi Watch 3 Active, lalu ketuk **Simpan ke iPhone Photos (Untuk Mi Fitness)**.
4. Buka aplikasi resmi **Mi Fitness** → **Perangkat** → **Tampilan Jam** → **Khusus / Foto** → pilih gambar TVA yang baru disimpan → **Terapkan**.
5. *Keunggulan:* 0% risiko, pairing Mi Fitness tetap utuh, tidak perlu Auth Key, dan bekerja 100% di iOS resmi.

### Jalur 2 — Pemasangan Langsung `.bin` via Direct BLE Xiaomi V1 (Membutuhkan Auth Key Resmi)
1. Buka tab **Settings** → pastikan Target MAC adalah `8C:CE:FD:E5:11:7E`.
2. Masukkan **Xiaomi Auth Key (32 karakter hex)** milik perangkat Anda yang diperoleh secara sah → ketuk **Simpan ke Keychain** *(tersimpan lokal di iOS Keychain, tanpa cloud)*.
3. Jika **Mi Fitness** sedang memegang sesi BLE aktif, tutup sementara Mi Fitness dari App Switcher (JANGAN unpair/lupakan jam di Settings iOS!).
4. Buka tab **Device** → ketuk **Pindai BLE**.
5. Pilih **`Redmi Watch 3 Active 117E`** (akan muncul badge `TARGET MAC` / `RW3A` hasil dekode iklan MiBeacon `0xFE95` Product ID `0x31EE`) → ketuk **Hubungkan**.
6. Setelah layanan `0xFE95` dan `0x0055` terdeteksi, ketuk **Autentikasi Xiaomi V1 (Keychain Key)**.
7. Setelah status menjadi **Terautentikasi (Xiaomi V1)**, buka tab **Watch Faces** → pilih **`TVA Loki TemPad (RW3A Native)`** (atau file `.bin` V3 yang Anda impor dari tab **Import**) → ketuk **Pasang ke Redmi Watch 3 Active**.
8. Pantau progress bar transfer hingga selesai dan konfirmasi perubahan tampilan langsung di layar jam Anda.

### Menambah Watch Face Baru dari Aplikasi Files iOS
1. Simpan file `.bin` / `.face` (V3 RW3A) atau `.png` (`240×280`) di aplikasi **Files** iPhone 12.
2. Buka tab **Import** di **FitFace iOS** → ketuk **Pilih File dari Files**.
3. Periksa laporan **Validasi Kompatibilitas & Safety Gate** (aplikasi otomatis menolak firmware OTA, ZIP/RPK, Samsung Fit3 `.bin`, dan V2 `5A A5`).
4. Ketuk **Simpan ke Galeri Watch Faces**.
