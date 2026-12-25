<p align="center">
  <img src="screenshots/banner_showcase.png" alt="FitFace iOS v2.1 Banner & Redmi Watch 3 Active Watch Faces" width="100%" />
</p>

<h1 align="center">FitFace-iOS Standalone v2.1 — Direct BLE Watch Face Manager</h1>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-iOS%2016%2B%20(ARM64)-FF9E22?style=for-the-badge&logo=apple&logoColor=white" alt="iOS 16+" />
  <img src="https://img.shields.io/badge/Target-Redmi%20Watch%203%20Active%20(M2235W1)-E85D04?style=for-the-badge" alt="Redmi Watch 3 Active" />
  <img src="https://img.shields.io/badge/Sideload-SideStore%20Ready%20(1%20App%20ID)-3FD17D?style=for-the-badge" alt="SideStore Ready" />
  <img src="https://img.shields.io/badge/CI-GitHub%20Actions%20IPA%20Builder-2088FF?style=for-the-badge&logo=githubactions&logoColor=white" alt="GitHub Actions" />
  <img src="https://img.shields.io/badge/License-MIT-A2917E?style=for-the-badge" alt="MIT License" />
</p>

Aplikasi **iOS native standalone** (Swift 5, SwiftUI, CoreBluetooth, CryptoKit, CommonCrypto, Core Data, Keychain) yang dibangun untuk **iPhone (SideStore)** sebagai pengganti Mi Fitness khusus untuk **impor, validasi Safety Gate, dekode preview RLE-RGB565 asli, dan pemasangan custom watch face `.bin` / `.face` langsung via BLE ke Redmi Watch 3 Active (`M2235W1`, `240×280`)** secara lokal dan 100% offline.

> **Baru di v2.1:** Kini sudah dilengkapi **3 sample watch face hardware-verified bawaan di dalam aplikasi** (**TVA Loki TemPad v5 Animated**, **Hello Kitty Tea Party v1 Animated**, dan **TVA Loki TemPad v4 Classic SEC**), plus folder [`sample-watchfaces/`](sample-watchfaces/) lengkap dengan file `.bin`, `.face`, source project `.fprj`, Mi Fitness Photo-Dial Pack, serta workflow GitHub Actions yang otomatis membangun **`FitFace-iOS.ipa`** & menerbitkan GitHub Release lengkap dengan seluruh sample watch face!

---

## Tampilan Aplikasi FitFace-iOS

<p align="center">
  <img src="screenshots/app/fitface_ios_screens_overview.png" alt="FitFace iOS App Screens Overview" width="100%" />
</p>

<details>
<summary><b>Bukti Decoder Preview Native V3BitmapDecoder (RLE-RGB565_LE langsung dari .bin)</b></summary>
<br />
<p align="center">
  <img src="screenshots/app/v3_rle_decoded_previews.png" alt="V3BitmapDecoder RLE-RGB565 Decoded Thumbnails" width="92%" />
</p>
</details>

---

## Galeri Sample Watch Faces (Hardware-Verified RW3A `240×280`)

Seluruh sample di bawah ini **sudah terbundel otomatis di dalam `FitFace-iOS.ipa`** dan tersedia untuk diunduh langsung di [`sample-watchfaces/`](sample-watchfaces/README.md):

<table>
  <thead>
    <tr>
      <th align="center">TVA Loki TemPad v5<br><em>(Flagship Animated)</em></th>
      <th align="center">Hello Kitty Tea Party v1<br><em>(Kawaii Pastel Animated)</em></th>
      <th align="center">TVA Loki TemPad v4<br><em>(Classic Numeric SEC)</em></th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td align="center">
        <img src="screenshots/tva-loki-v5/tva_v5_mockup.png" width="240" alt="TVA Loki TemPad v5" /><br/>
        <img src="screenshots/tva-loki-v5/preview_v5_watch_1fps.gif" width="150" alt="TVA Loki v5 Live 1FPS" />
      </td>
      <td align="center">
        <img src="screenshots/hello-kitty-v1/hellokitty_v1_mockup.png" width="240" alt="Hello Kitty Tea Party v1" /><br/>
        <img src="screenshots/hello-kitty-v1/preview_HelloKitty_1fps.gif" width="150" alt="Hello Kitty v1 Live 1FPS" />
      </td>
      <td align="center">
        <img src="screenshots/tva-loki-v4/tva_v4_mockup.png" width="240" alt="TVA Loki TemPad v4" /><br/>
        <img src="screenshots/tva-loki-v4/preview_v4_240x280_rounded_r55.png" width="150" alt="TVA Loki v4 Preview" />
      </td>
    </tr>
    <tr>
      <td>
        • <b>197.7 KB</b> (<code>202,468 B</code>)<br/>
        • 1 FPS Sacred Timeline (10 frame)<br/>
        • Miss Minutes 4 pose tiap 10 dtk<br/>
        • 11/11 Diag-verified widgets<br/>
        • <a href="sample-watchfaces/tva-loki-tempad-v5/TVA_Loki_TemPad_RW3A_v5.bin">Download <code>.bin</code></a> | <a href="sample-watchfaces/tva-loki-tempad-v5/TVA_Loki_TemPad_RW3A_v5.face"><code>.face</code></a> | <a href="sample-watchfaces/tva-loki-tempad-v5/TVA_Loki_TemPad_v5_final_project.zip">Source</a>
      </td>
      <td>
        • <b>195.2 KB</b> (<code>199,900 B</code>)<br/>
        • 4 pose animasi tiap 1 detik<br/>
        • Shared master palette (zero seam)<br/>
        • BPM, Steps, Battery, Date, Live Sec<br/>
        • <a href="sample-watchfaces/hello-kitty-tea-party-v1/HelloKitty_RW3A_v1.bin">Download <code>.bin</code></a> | <a href="sample-watchfaces/hello-kitty-tea-party-v1/HelloKitty_RW3A_v1.face"><code>.face</code></a> | <a href="sample-watchfaces/hello-kitty-tea-party-v1/HelloKitty_RW3A_v1_project.zip">Source</a>
      </td>
      <td>
        • <b>196.8 KB</b> (<code>201,564 B</code>)<br/>
        • Kotak detik angka klasik (<code>SEC</code>)<br/>
        • Timeline 10-tahap progres steps<br/>
        • 11/11 Diag-verified widgets<br/>
        • <a href="sample-watchfaces/tva-loki-tempad-v4/TVA_Loki_TemPad_RW3A_v4.bin">Download <code>.bin</code></a> | <a href="sample-watchfaces/tva-loki-tempad-v4/TVA_Loki_TemPad_RW3A_v4.face"><code>.face</code></a> | <a href="sample-watchfaces/tva-loki-tempad-v4/TVA_Loki_TemPad_v4_final_project.zip">Source</a>
      </td>
    </tr>
  </tbody>
</table>

### Detail Animasi & Bonus Mi Fitness Photo-Dial Pack

<p align="center">
  <img src="screenshots/tva-loki-v5/preview_v5_miss_minutes_4poses.png" width="46%" alt="Miss Minutes 4 Poses" />
  <img src="screenshots/hello-kitty-v1/preview_HelloKitty_4poses.png" width="50%" alt="Hello Kitty 4 Poses" />
</p>

<details>
<summary><b>Lihat Bonus Mi Fitness Photo-Dial Wallpapers (TVA Loki 3 Layout + Muse AI 4 Tema)</b></summary>
<br />
<p align="center">
  <img src="screenshots/mifitness-photo-pack/preview_studio_sheet.png" width="90%" alt="TVA Mi Fitness Photo Pack" /><br/><br/>
  <img src="screenshots/mifitness-photo-pack/muse_photo_pack_sheet.png" width="90%" alt="Muse AI Photo Pack" />
</p>
</details>

---

## Cara Publish ke GitHub & Build `FitFace-iOS.ipa` Otomatis (Tanpa Mac)

Repository ini sudah **siap publish langsung ke GitHub** lengkap dengan `.github/workflows/build-ios-ipa.yml` (`macos-15` + Xcode 16):

```bash
git init
git add .
git commit -m "FitFace-iOS v2.1 + Hardware-Verified RW3A Sample Watch Faces"
git branch -M main
git remote add origin https://github.com/<USERNAME>/<REPO_NAME>.git
git push -u origin main

# Opsional: buat tag agar GitHub Release otomatis melampirkan FitFace-iOS.ipa + semua sample watch face!
git tag v2.1.0
git push origin v2.1.0
```

Setelah di-push, buka tab **Actions** → **Build FitFace-iOS Standalone IPA (SideStore ARM64)** untuk mengunduh artifact **`FitFace-iOS-IPA`** (atau buka halaman **Releases** bila membuat tag `v2.1.0`) lalu instal ke iPhone melalui **SideStore**.

---

## Fitur Utama FitFace-iOS

1. **Direct BLE Connection & MiBeacon `0xFE95`:** Memindai dan menghubungkan **Redmi Watch 3 Active (`M2235W1`)**, membaca Product ID `0x31EE` & MAC asli, baterai, firmware, auto-reconnect, serta mengelola watch face yang terpasang langsung di jam (aktifkan/hapus custom face).
2. **Local File Import + Native V3 Preview Decoder:** Mengimpor file `.bin` / `.face` dari aplikasi **Files** (`On My iPhone`, `iCloud Drive`) maupun **Share Sheet**, memvalidasi struktur V3 & Safety Gate Anti-OTA, dan **mendekode preview asli `156×182` langsung dari byte RLE-RGB565_LE di dalam `.bin`** tanpa membutuhkan file gambar terpisah.
3. **Direct BLE Installation Engine (Independen dari Mi Fitness):** Mengirim watch face langsung via `CMD 4:4` → `CMD 22:0` (`TYPE_WATCHFACE = 16`) → `0x0055` dengan progress bar real-time, kecepatan KB/s, watchdog timeout, retry paket otomatis, aktivasi `CMD 4:1`, dan verifikasi daftar `CMD 4:0`.
4. **Core Data Library & 3 Sample Watch Face Pre-Bundled:** Sudah langsung memuat **TVA Loki TemPad v5**, **Hello Kitty Tea Party v1**, dan **TVA Loki TemPad v4**, lengkap dengan fitur **Favorit**, **Riwayat Instalasi**, **Reinstall**, dan tombol pulihkan sample bawaan di Settings.

---

## Struktur Repository

```text
FitFace-iOS/
├── .github/workflows/    # build-ios-ipa.yml (macOS-15 Xcode 16 → 6 XCTest + FitFace-iOS.ipa + GitHub Release)
├── App/                  # @main FitFaceiOSApp wiring seluruh modul
├── Bluetooth/            # CoreBluetoothTransport (scan, retrieveConnected, GATT, backpressure queue)
├── DeviceProtocol/       # XiaomiProtobuf (Protobuf2 + Safety Gate whitelist) & XiaomiChannelV1
├── Authentication/       # XiaomiCrypto (RFC 3610 AES-128-CCM), KeychainAuthStore, XiaomiAuthCoordinator
├── WatchFaceParser/      # WatchFaceParser (V3 Safety Gate), V3BitmapDecoder (RLE-RGB565_LE), MiBeaconParser
├── WatchFaceTransfer/    # WatchFaceTransferEngine (CMD 4:4 → 22:0 → 0x0055 chunks, timeout/retry, 4:1, 4:0)
├── DeviceManager/        # WatchDeviceManager (orkestrasi koneksi, auth, on-watch face manager, haptics)
├── Storage/              # CoreDataStack (programmatic iOS 16–18) & WatchFaceLibraryStore
├── Views/                # 6 halaman SwiftUI OLED TVA (Home, Library, Import, Install, Settings, Diagnostics)
├── Models/               # Model data, telemetri, spesifikasi RW3A, transfer state
├── Diagnostics/          # DiagnosticLogger & eksportir laporan diagnostik
├── Resources/            # Info.plist (0 paid entitlements), AppIcon 1024, 3 Bundled Sample Watch Faces (.bin)
├── Tests/                # 6 suite XCTest (Crypto, Protobuf, Parser+RLE Preview 3 faces, MiBeacon, ChannelV1, Transfer)
├── FitFaceiOS.xcodeproj/ # Project Xcode 15/16 siap build ARM64 & CI
├── scripts/              # build_ipa_macos.sh untuk build lokal di macOS
├── sample-watchfaces/    # Paket lengkap semua sample watch face (.bin, .face, .fprj source, photo pack, SHA-256)
└── screenshots/          # Showcase banner, UI preview, mockup bezel RW3A, dan animasi GIF 1 FPS
```

---

## Dokumentasi Lengkap

- **[SIDESTORE_INSTALL_GUIDE.md](SIDESTORE_INSTALL_GUIDE.md)** — Build `FitFace-iOS.ipa` via GitHub Actions & panduan instalasi SideStore di iPhone 12.
- **[sample-watchfaces/README.md](sample-watchfaces/README.md)** — Katalog lengkap semua sample watch face, checksum SHA-256, dan cara instalasi.
- **[DEVICE_COMPATIBILITY.md](DEVICE_COMPATIBILITY.md)** — Perbandingan perangkat, protokol Xiaomi BLE V1, format V3 RLE-RGB565, dan coexistence Mi Fitness.
- **[TEST_REPORT.md](TEST_REPORT.md)** — Status pengujian jujur (`✅ Verified`, `🟡 Implemented`, `🔴 Blocked`, `⚪ Pending`).
- **[TROUBLESHOOTING.md](TROUBLESHOOTING.md)** — Solusi kendala BLE, Auth Key, Safety Gate, transfer chunk, dan SideStore.
