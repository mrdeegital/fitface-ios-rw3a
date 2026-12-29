# Analisis Kompatibilitas Perangkat & Protokol BLE — FitFace-iOS Standalone

Dokumen ini membedah secara presisi spesifikasi **Redmi Watch 3 Active (`M2235W1`)**, perbedaannya terhadap **Redmi Watch 3**, **Xiaomi Smart Band 8**, **FitFace Studio (Samsung Galaxy Fit3)**, dan **AmazFaces iOS**, serta arsitektur protokol yang diimplementasikan di `FitFace-iOS`.

---

## 1. Perbandingan Perangkat (Tidak Boleh Disamaratakan)

| Parameter Teknis | **Redmi Watch 3 Active** *(Target Utama)* | **Redmi Watch 3** *(Berbeda!)* | **Xiaomi Smart Band 8** *(Berbeda!)* | **Samsung Galaxy Fit3** *(FitFace Studio)* |
| --- | --- | --- | --- | --- |
| **Model Number** | `M2235W1` | `M2216W1` | `M2239B1` | `SM-R390` |
| **SoC / Platform** | Actions `ATS3085L` (Proprietary RTOS) | Apollo4 Plus / RTOS | Apollo4 Blue Lite / Vela-like | BES2500 / FreeRTOS |
| **Resolusi Layar** | **`240 × 280` TFT LCD (`R=55px`)** | `390 × 450` AMOLED | `192 × 490` AMOLED | `256 × 402` AMOLED |
| **Thumbnail Tertanam** | **`156 × 182` px** | `234 × 270` px | Berbeda (pill) | `preview.bin` khusus Fit3 |
| **Format Watch Face** | **Xiaomi V3 (`00 00 06 07 00 02 00 01`)** | V3 / V2 berbeda ukuran | Xiaomi V2 (`5A A5`) | Samsung Fit3 binary container |
| **MiBeacon Product ID** | **`0x31EE`** (terverifikasi over-the-air) | Berbeda | Berbeda | N/A |
| **Transport BLE** | **Xiaomi BLE V1 (`0xFE95`: `0x0051`–`0x0055`)** | Xiaomi BLE V1 / SPP | Xiaomi BLE V1 (`chunkSize` default 2048) | Android Bluetooth Classic RFCOMM/SPP |
| **Chunk Mass Data** | **`4096` byte** (`wear_mass.proto` RW3A) | Bervariasi | `2048` byte (field `chunkSize` absen) | 960 B chunks / 39,600 B window |
| **Kompatibel di FitFace-iOS** | **✅ Target Utama (Didukung Penuh)** | ❌ Diblokir Safety Gate (thumb ≠ 156×182) | ❌ Diblokir Safety Gate (`5A A5` V2) | ❌ Diblokir Safety Gate (Fit3) |

> **Implikasi Penting:** `WatchFaceParser` di FitFace-iOS secara sengaja **memblokir** watch face Redmi Watch 3 (`234×270`), Mi Band 8 (`5A A5`), dan FitFace Studio Samsung Fit3 (`256×402`) agar tidak pernah terkirim ke Redmi Watch 3 Active (`240×280` / thumb `156×182`).

---

## 2. Temuan Riset: AmazFaces iOS & FitFace Studio

1. **AmazFaces (`amazfitwatchfaces.com`):**
   - Aplikasi AmazFaces di iOS terutama mendukung perangkat **Amazfit / Zepp OS** dan beberapa Mi Band lama yang protokolnya berbasis Zepp/Huami.
   - **Redmi Watch 3 Active (`M2235W1`)** tidak berjalan di Zepp OS, melainkan RTOS Xiaomi Mi Fitness (`0xFE95` Protobuf2 + AES-128-CCM). Oleh karena itu AmazFaces iOS tidak menyediakan injeksi BLE langsung untuk RW3A.
   - Namun file `.bin` V3 khusus Redmi Watch 3 Active (`240×280`, magic `00 00 06 07 00 02 00 01`) dari komunitas AmazfitWatchFaces maupun hasil kompilasi **Project 1 (TVA Loki Watch Face)** dapat diimpor dari iPhone **Files** ke **FitFace-iOS** dan langsung didekode preview-nya.
2. **FitFace Studio (`satvikgosai/fitface-studio`):**
   - FitFace Studio menggunakan Android Bluetooth Classic SPP/RFCOMM dan Samsung Accessory Framework (`/system/WatchfaceSerevice`) yang eksklusif untuk Android + Samsung Galaxy Fit3.
   - FitFace-iOS mengadopsi prinsip rekayasa terbaiknya: **validasi ketat sebelum transfer (`Safety Gate`)**, **preview langsung dari binary tanpa gambar palsu**, **penyimpanan lokal offline**, dan **status jujur tanpa fake success**.

---

## 3. Arsitektur Protokol & Komunikasi BLE (iPhone 12 ↔ Redmi Watch 3 Active)

```mermaid
flowchart TD
    UI["SwiftUI 6-Page App\n(Home • Library • Import • Install • Settings • Diagnostics)"] --> DM["WatchDeviceManager"]
    DM --> BT["CoreBluetoothTransport\n(CBCentralManager + Backpressure Queue)"]
    DM --> AUTH["XiaomiAuthCoordinator\n(HKDF miwear-auth + HMAC-SHA256 + RFC 3610 AES-128-CCM)"]
    DM --> TX["WatchFaceTransferEngine\n(Chunking • Watchdog Timeout • NACK Retry • Verify)"]
    DM --> DB["WatchFaceLibraryStore\n(Core Data SQLite + Documents/WatchFaces)"]

    FILES["iPhone Files / iCloud Drive / Share Sheet\n(.bin / .face)"] --> PARSER["WatchFaceParser + V3BitmapDecoder\n(Magic 00000607 + 156x182 RLE-RGB565_LE Preview)"]
    PARSER -->|"DIBLOKIR:\nOTA, ZIP/RPK, V2 5AA5,\nFit3, Thumb != 156x182"| BLOCK["Safety Gate Reject"]
    PARSER -->|"VALID V3 RW3A"| DB

    BT <-->|"0xFE95 MiBeacon (PID 0x31EE + MAC 8C:CE:FD:E5:11:7E)\n0x180F Battery • 0x180A DIS\n0x0051 Read • 0x0052 Write • 0x0055 Mass Data"| WATCH["Redmi Watch 3 Active\n(M2235W1 • ATS3085L • 240x280)"]
```

### Rincian GATT Services & Characteristics (`0xFE95` Xiaomi BLE V1)
- **`0x180A` Device Information Service (Read-Only):** `2A24` Model, `2A25` Serial, `2A26` Firmware, `2A27` Hardware, `2A29` Manufacturer.
- **`0x180F` Battery Service (Read-Only / Notify):** `2A19` Battery Level.
- **`0xFE95` Xiaomi BLE V1 Service (Terenkripsi AES-128-CCM, MAC Tag 4-Byte):**
  - `00000051-0000-1000-8000-00805F9B34FB` — Command Read / Notify (`incrementNonce = true`).
  - `00000052-0000-1000-8000-00805F9B34FB` — Command Write / Notify (`incrementNonce = true`).
  - `00000053-0000-1000-8000-00805F9B34FB` — Activity Data (tidak dipakai untuk watch face).
  - `00000055-0000-1000-8000-00805F9B34FB` — **Watch Face Mass Data Upload** (`incrementNonce = false`, selalu menggunakan counter `0`).

### Reverse-Engineered Format Binary V3 & Decoder Preview Native
Hasil inspeksi langsung terhadap binary Xiaomi V3 Redmi Watch 3 Active ([`TVA_Loki_TemPad_RW3A_v5.bin`](sample-watchfaces/tva-loki-tempad-v5/TVA_Loki_TemPad_RW3A_v5.bin) `202,468` B, [`HelloKitty_RW3A_v1.bin`](sample-watchfaces/hello-kitty-tea-party-v1/HelloKitty_RW3A_v1.bin) `199,900` B, dan [`TVA_Loki_TemPad_RW3A_v4.bin`](sample-watchfaces/tva-loki-tempad-v4/TVA_Loki_TemPad_RW3A_v4.bin) `201,564` B) serta audit `XiaomiFWHelper.java`:
- **Offset `0x00..0x07`:** Magic `00 00 06 07 00 02 00 01` (Xiaomi V3).
- **Offset `0x14` (20):** Panjang nama UTF-8, diikuti nama di `0x15` (mis. `"TVA_Loki_TemPad"` atau `"HelloKitty_Tea"`).
- **Offset `0x59` (89, UInt32 LE):** `sec2Offset`, **Offset `0x5D` (93, UInt32 LE):** `sec2Size`.
- **Entry 0 di `sec2Offset`:** `type=0x01` (preview), **`width=156`**, **`height=182`**, `frames=1`, `relOffset`, `blobSize`.
- **Kompresi Bitmap (`V3BitmapDecoder.swift`):**
  - `2 × height` byte pertama (`364` byte): tabel kumulatif jumlah triplet per scanline (`UInt16 Big-Endian`).
  - Diikuti `totalTriplets` triplet 3-byte `[rgb565_lo, rgb565_hi, runLength_u8]` (`364 + totalTriplets × 3 == blobSize` — tepat hingga 1 byte pada ketiga sample bawaan!).
  - Memungkinkan **FitFace-iOS** merender preview visual asli langsung dari file `.bin` mana pun yang diimpor pengguna tanpa butuh PNG tambahan.

---

## 4. Keterbatasan Firmware, iOS, & Coexistence dengan Mi Fitness

1. **Provisioning Awal Auth Key:** Firmware Redmi Watch 3 Active mengunci layanan `0xFE95` dengan 16-byte Xiaomi Auth Key. Mi Fitness hanya relevan satu kali untuk initial pairing akun Xiaomi agar Auth Key tersedia. Setelah Auth Key disimpan di **iOS Keychain** FitFace-iOS, instalasi & pergantian watch face harian berjalan **independen tanpa Mi Fitness**.
2. **Coexistence BLE Single-Session:** Redmi Watch 3 Active hanya melayani 1 sesi aktif `0xFE95` pada satu waktu. Jika Mi Fitness aktif di background iPhone 12, tutup sementara Mi Fitness dari App Switcher saat menjalankan instalasi di FitFace-iOS (**jangan unpair/forget** jam dari iOS Settings).
3. **Verifikasi Firmware Enforcement:** Beberapa revisi firmware terbaru Xiaomi dapat menerapkan validasi slot ID atau menolak transfer bila slot watch face kustom di jam penuh; seluruh respons `installStatus` (CMD `4:4`) dan `errno` (CMD `22:0`) dicatat utuh di tab **Diagnostics** untuk transparansi penuh.
4. **Batasan iOS SideStore (Akun Apple Gratis):** Maksimal 3 aplikasi aktif dan 10 App ID per 7 hari; FitFace-iOS hanya memakai **1 App ID**, **0 entitlements berbayar**, dan dapat di-refresh berkala via SideStore.
