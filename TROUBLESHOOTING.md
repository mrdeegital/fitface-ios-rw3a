# Panduan Troubleshooting — FitFace-iOS Standalone (iPhone 12 + Redmi Watch 3 Active)

Gunakan panduan ini bersama tab **Diagnostics** (ekspor laporan diagnostik lewat tombol Share) untuk menyelesaikan kendala umum secara aman tanpa factory reset atau unpair jam.

---

## 1. Kendala Bluetooth Discovery & Koneksi

### Jam tidak muncul saat mengetuk `Pindai BLE`
- **Penyebab 1:** Aplikasi **Mi Fitness** sedang memegang koneksi BLE aktif sehingga jam tidak memancarkan paket iklan BLE baru.
  - **Solusi:** Cek apakah jam muncul di baris perangkat dengan badge *"Terhubung di iOS"*. Jika tetap tidak merespons, tutup paksa **Mi Fitness** dari App Switcher iPhone (**JANGAN** pilih *Forget This Device* di Settings Bluetooth iOS!), tunggu 5 detik, lalu ketuk **Pindai BLE** lagi.
- **Penyebab 2:** Izin Bluetooth untuk FitFace iOS ditolak.
  - **Solusi:** Buka **Settings iPhone → FitFace iOS → Bluetooth** → aktifkan.

### MAC Address tampil `Disembunyikan iOS (UUID)`
- iOS CoreBluetooth memang menyembunyikan MAC address perangkat keras. FitFace-iOS membaca MAC asli (`8C:CE:FD:E5:11:7E`) dari payload iklan **MiBeacon `0xFE95`**. Ketika jam sudah terhubung ke iOS tanpa advertising baru, iOS hanya memberikan UUID lokal — koneksi tetap bisa dilakukan dengan memilih nama **`Redmi Watch 3 Active 117E`**.

---

## 2. Kendala Autentikasi Xiaomi BLE V1

### Muncul error `Watch HMAC verification failed`
- **Penyebab:** Xiaomi Auth Key (32 karakter hex) di tab **Settings** salah ketik, kurang/lebih karakter, atau jam sudah pernah di-pair ulang di Mi Fitness sehingga key berubah.
- **Solusi:** Verifikasi ulang 32 karakter hex Auth Key terbaru dari akun Xiaomi Anda, masukkan ulang di **Settings → Simpan ke Keychain**, lalu ulangi autentikasi.

### Muncul error `Timeout (12s) saat menunggu Watch Nonce (CMD 1:26)`
- **Penyebab:** Sesi GATT `0xFE95` sedang dikunci oleh Mi Fitness di background, atau jam berada di luar jangkauan optimal.
- **Solusi:** Tutup Mi Fitness di App Switcher, dekatkan iPhone 12 ke jam (< 30 cm), putuskan lalu **Reconnect** di tab **Home**.

---

## 3. Kendala Import & Safety Gate Validation

### File `.bin` / `.face` ditolak di tab `Import`
Periksa pesan **Safety Gate** pada kartu hasil validasi:
- **`OTA BLOCKED` / `ZIP BLOCKED`:** File adalah firmware OTA atau arsip ZIP/RPK/APK — diblokir permanen demi mencegah brick/bootloop.
- **`V2 BLOCKED` (`5A A5`):** File adalah watch face format V2 (Mi Band 7/8/S1), bukan format V3 Redmi Watch 3 Active.
- **`FIT3 BLOCKED`:** File berasal dari FitFace Studio untuk Samsung Galaxy Fit3 (`256×402`), tidak kompatibel dengan chipset Actions `ATS3085L` RW3A.
- **`Dimensi thumbnail bukan 156×182`:** File adalah V3 untuk model Xiaomi lain (misalnya Redmi Watch 3 `390×450` dengan thumbnail `234×270`), bukan Redmi Watch 3 Active (`240×280` / `156×182`).

---

## 4. Kendala Transfer Watch Face BLE (`0x0055`)

### Jam menolak di tahap `CMD 4:4` (`installStatus = 2`)
- **Arti:** Watch face dengan slot ID yang sama sudah terpasang di jam.
- **Solusi:** Buka tab **Home** → cari watch face tersebut pada daftar **Watch Face di Smartwatch** → ketuk **Aktifkan** (atau hapus dulu bila ingin install ulang versi revisi).

### Jam menolak di tahap `CMD 22:0` (`errno != 0`)
- **Penyebab:** Slot penyimpanan watch face kustom di jam penuh atau baterai jam terlalu rendah.
- **Solusi:** Pastikan baterai Redmi Watch 3 Active > 25%, hapus 1 watch face kustom lama yang tidak aktif melalui tab **Home**, lalu ulangi instalasi.

### Transfer berhenti / banyak `NACK` atau putus di tengah jalan
- **Solusi:**
  1. Tutup Mi Fitness di App Switcher dan jangan membuka aplikasi wearable lain selama transfer.
  2. Biarkan layar iPhone 12 tetap menyala & dekat dengan jam (< 30 cm) selama 15–40 detik proses transfer.
  3. Di tab **Settings**, naikkan **Timeout per Tahap** (misal 20–25 detik) dan **Maksimum Retry Paket** ke `4x–5x`.
  4. Coba ulang melalui tombol **Coba Lagi Install via BLE** — protokol mendukung `resumePosition` bila jam meminta lanjut dari offset terakhir.

---

## 5. Kendala Build & Sideload SideStore

### SideStore menolak instalasi (`Maximum number of apps / App IDs reached`)
- Akun Apple gratis dibatasi maksimal **3 aplikasi aktif** (termasuk SideStore sendiri) dan **10 App ID per 7 hari**.
- Nonaktifkan sementara 1 aplikasi sideload lain di SideStore (FitFace-iOS hanya memakai **1 App ID**), pastikan **StosVPN / WireGuard** aktif, lalu instal ulang `FitFace-iOS.ipa`.

### Aplikasi langsung tertutup setelah 7 hari
- Sertifikat akun Apple gratis kedaluwarsa tiap 7 hari. Buka **SideStore** dengan VPN lokal aktif → ketuk tombol **Refresh** pada **FitFace iOS**. Data watch face lokal di Core Data dan Auth Key di Keychain tetap aman.
