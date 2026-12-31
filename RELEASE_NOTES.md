# FitFace Live v2.2.1 (Build 7) — Rollback Jalur Install RW3A + Notif Navigasi Maps (ANCS)

Target perangkat: **Redmi Watch 3 Active (`M2235W1`, FW 2.7.92, 240×280)**, iPhone non-jailbreak, instalasi via **SideStore / LiveContainer** (unsigned ARM64 IPA, bundle ID `dev.fitface.ios.rw3a.standalone`, 1 App ID, 0 paid entitlements).

## Perbaikan Utama (Rollback Jalur Install ke Perilaku Terbukti Work)

1. **Perbaikan Regresi Parser CMD 4:4 (`installStatus=255`):**
   - Mengembalikan parser respons `CMD 4:4` dari v2.0.2 yang sempat tertimpa saat rilis v2.1.0 dan terbawa ke v2.2.0.
   - Parser kini membaca **keduanya**: **field 5 flat** (`installStatus`) **DAN field 9 nested** (`{1: id, 2: status, 4: chunkSize}` — format nyata firmware RW3A 2.7.92). Status yang kosong (`ABSENT`) tidak lagi disamarkan menjadi `255`.
   - Urutan instalasi tetap identik dengan jalur terbukti work: `CMD 4:4` → `CMD 22:0` (`TYPE_WATCHFACE = 16`) → Mass Data `0x0055` (`chunkSize` 4096, `incrementNonce = false`) → `CMD 4:1` → `CMD 4:0`.
2. **Penanganan Slot Penuh Secara Eksplisit Sebelum CMD 4:4:**
   - Sebelum mengirim `CMD 4:4`, FitFace membaca daftar watch face terbaru di jam (`CMD 4:0`: nama, ID, `canDelete`, aktif/tidak) dan menampilkannya di tab **Install**, **Home**, dan **Diagnostics**.
   - Jika slot watch face custom penuh, FitFace berhenti dengan pesan jelas dan menawarkan penghapusan **1 watch face custom (`canDelete=true`)** dengan konfirmasi pengguna sebelum lanjut install.
   - Watch face bawaan pabrik (`canDelete=false`) dilindungi keras dan tidak pernah ditawarkan/dipaksa dihapus.
3. **Diagnostic Mentah CMD 4:4:**
   - Setiap respons `CMD 4:4` (terutama saat gagal) mencatat **raw bytes (hex)** + hasil parsing **field 5**, **field 9** (`id`, `status`, `chunkSize`), dan `topStatus` di log, panel Diagnostics, dan pesan error Install agar penyebab penolakan (slot penuh vs ID bentrok vs file ditolak) langsung terlihat.

## Fitur Dipertahankan: Notifikasi Nyata saat Navigasi Maps

- **Batas iOS Non-Jailbreak (Transparan):** FitFace Live **tidak melakukan intercept langsung** ke Google Maps atau Waze (dibatasi sandbox iOS non-jailbreak).
- **Jalur Resmi yang Digunakan:** Notifikasi standar iOS dari aplikasi Maps diteruskan ke Redmi Watch 3 Active melalui **iOS ANCS + Mi Fitness kategori `"Other"` (Lainnya)** — petunjuk arah hanya muncul di jam saat Maps benar-benar menampilkan notifikasi standar iOS (mis. saat layar terkunci / di background dengan *Live Activities* & *Glanceable directions* OFF).
- **Send Test Notification:** Memicu notifikasi iOS lokal sungguhan (dengan opsi jeda 3 detik untuk mengunci layar iPhone) agar bisa langsung diuji lewat jalur iOS ANCS + Mi Fitness `"Other"`.
- **Auto Screen Wake (`CMD 7:7` + `CMD 2:15`):** Menyalakan layar jam otomatis saat notifikasi arah masuk.
- **Panduan Setup di Dalam App:** Langkah mengaktifkan notifikasi Maps di iOS, mengizinkan kategori `"Other"` di Mi Fitness, mematikan Focus/DND yang memblokir, serta catatan jujur keterbatasan Waze di iOS.

## Keamanan & Whitelist BLE

- **Diizinkan:** Auth (`1:26`, `1:27`), System (`2:1`, `2:2`, `2:15`), Watchface (`4:0`, `4:1`, `4:2`, `4:4`, `22:0` khusus `uploadType == 16`), Notification/Wake (`7:0`, `7:1`, `7:6`, `7:7`).
- **Diblokir Permanen:** OTA Firmware (`17:*`, `2:5`), Factory Reset (`2:10`), RPK (`20:*`).
- **Auth Key & Pairing:** Auth key hanya disimpan di iOS Keychain (tidak pernah dicatat di log). Jangan unpair, Forget Bluetooth, atau factory reset jam agar auth key tidak berubah.

## Bundled Watch Faces (`BundledWatchFaces/`) Terverifikasi SHA-256

- `HelloKitty_RW3A_v1.bin` — `ea31333d2ae96c87a0c65dc7ae2ebc036f82befe6846ea4c79a30d8ae02f363a`
- `TVA_Loki_TemPad_RW3A_v4.bin` — `742c92eba320a4a4b0f7c8fc4744d223b62c1f113557d6b4beb537d3c0d9fac6`
- `TVA_Loki_TemPad_RW3A_v5.bin` — `0ba19e363d5e72383a5e91463074d5b8f4469aad016678f36ae9a99e0fb65016`
