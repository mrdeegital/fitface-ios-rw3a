# Sample Watch Faces — Redmi Watch 3 Active (`M2235W1`, `240×280`)

Koleksi **custom watch face native Xiaomi V3** (`.bin` & `.face`) dan **Mi Fitness Photo-Dial Pack** untuk **Redmi Watch 3 Active (`M2235W1`, FW `2.7.92`, `240×280`, `R=55px`, `DeviceType=12`)**.

Seluruh watch face native di bawah ini telah melalui **verifikasi hardware & biner ketat**:
- Format **Xiaomi Watchface V3** (`00 00 06 07 00 02 00 01`) dengan thumbnail tertanam **`156×182`** (RLE-RGB565_LE).
- Ukuran biner ketat **`< 205 KB`** (jauh di bawah batas aman `256 KB` ATS3085L).
- Seluruh widget counter/date/weekday dipack di awal section (`< 40 KB`) dengan `Blanking="0" Alignment="0" Spacing="0"` untuk mencegah widget hilang di firmware RW3A.
- Sudah **pre-bundled** di dalam `FitFace-iOS.ipa` v2.1 dan juga tersedia terpisah di folder ini untuk diimpor langsung lewat aplikasi **Files iPhone** / **Share Sheet**.

---

## 1. Native Xiaomi V3 Watch Faces (`.bin` & `.face`)

| Watch Face | Preview | Animasi / Live Preview | Spesifikasi & File |
| --- | :---: | :---: | --- |
| **TVA Loki TemPad v5**<br>*(Flagship Animated Edition)* | <img src="tva-loki-tempad-v5/screenshots/tva_v5_mockup.png" width="200" alt="TVA Loki TemPad v5 Mockup" /> | <img src="tva-loki-tempad-v5/screenshots/preview_v5_watch_1fps.gif" width="160" alt="TVA Loki v5 1FPS Animation" /> | **Ukuran:** `202,468` B (`197.7 KB`)<br>**Fitur:** 1 FPS Sacred Timeline (10 frame, `3F`) + Miss Minutes 4 pose tiap 10 detik (`3E`) + Jam, Hari/Tgl, Baterai, Steps, BPM, KCAL<br>**Download:** [`.bin`](tva-loki-tempad-v5/TVA_Loki_TemPad_RW3A_v5.bin) • [`.face`](tva-loki-tempad-v5/TVA_Loki_TemPad_RW3A_v5.face) • [Project `.zip`](tva-loki-tempad-v5/TVA_Loki_TemPad_v5_final_project.zip) • [Changelog](tva-loki-tempad-v5/CHANGELOG.md) |
| **Hello Kitty Tea Party v1**<br>*(Kawaii Pastel Animated)* | <img src="hello-kitty-tea-party-v1/screenshots/hellokitty_v1_mockup.png" width="200" alt="Hello Kitty Tea Party v1 Mockup" /> | <img src="hello-kitty-tea-party-v1/screenshots/preview_HelloKitty_1fps.gif" width="160" alt="Hello Kitty 1FPS Animation" /> | **Ukuran:** `199,900` B (`195.2 KB`)<br>**Fitur:** Hello Kitty & Mimmy Tea Party pastel zero-seam palette, animasi 4 pose per detik (`3F`) + detik hidup + Jam, Hari/Tgl, BPM, Steps, Baterai<br>**Download:** [`.bin`](hello-kitty-tea-party-v1/HelloKitty_RW3A_v1.bin) • [`.face`](hello-kitty-tea-party-v1/HelloKitty_RW3A_v1.face) • [Project `.zip`](hello-kitty-tea-party-v1/HelloKitty_RW3A_v1_project.zip) • [Notes](hello-kitty-tea-party-v1/README.md) |
| **TVA Loki TemPad v4**<br>*(Classic Numeric SEC Edition)* | <img src="tva-loki-tempad-v4/screenshots/tva_v4_mockup.png" width="200" alt="TVA Loki TemPad v4 Mockup" /> | <img src="tva-loki-tempad-v4/screenshots/preview_v4_240x280_rounded_r55.png" width="160" alt="TVA Loki v4 Screen" /> | **Ukuran:** `201,564` B (`196.8 KB`)<br>**Fitur:** Kotak detik angka klasik (`SEC 00..59`) + Sacred Timeline 10-tahap berbasis progres langkah + seluruh 11 widget Diag-verified<br>**Download:** [`.bin`](tva-loki-tempad-v4/TVA_Loki_TemPad_RW3A_v4.bin) • [`.face`](tva-loki-tempad-v4/TVA_Loki_TemPad_RW3A_v4.face) • [Project `.zip`](tva-loki-tempad-v4/TVA_Loki_TemPad_v4_final_project.zip) • [Changelog](tva-loki-tempad-v4/CHANGELOG.md) |

### Sprite & Animation Detail Sheets

<p align="center">
  <img src="tva-loki-tempad-v5/screenshots/preview_v5_miss_minutes_4poses.png" width="46%" alt="Miss Minutes 4 Poses" />
  <img src="hello-kitty-tea-party-v1/screenshots/preview_HelloKitty_4poses.png" width="50%" alt="Hello Kitty 4 Poses" />
</p>

<p align="center">
  <img src="tva-loki-tempad-v5/screenshots/preview_v5_timeline_10frames.png" width="85%" alt="Sacred Timeline 10 Frames" />
</p>

---

## 2. Bonus: Official Mi Fitness Photo-Dial Wallpaper Pack (`240×280` PNG)

Jika ingin memasang tema lewat fitur resmi **Photo Watch Face** di aplikasi Mi Fitness (tanpa BLE kustom):

<p align="center">
  <img src="mifitness-photo-pack/screenshots/preview_studio_sheet.png" width="90%" alt="TVA Loki Mi Fitness Photo Pack" />
</p>

<p align="center">
  <img src="mifitness-photo-pack/screenshots/muse_photo_pack_sheet.png" width="90%" alt="Muse AI Photo-Dial Wallpaper Pack" />
</p>

- **TVA Loki Photo Pack:** [`TopClock`](mifitness-photo-pack/TVA_Loki_MiFitness_TopClock_240x280.png) • [`BottomClock`](mifitness-photo-pack/TVA_Loki_MiFitness_BottomClock_240x280.png) • [`CenterClock`](mifitness-photo-pack/TVA_Loki_MiFitness_CenterClock_240x280.png)
- **Muse AI Companion Pack:** [`Focus Amber`](mifitness-photo-pack/muse_focus_amber.png) • [`Charm Cyan`](mifitness-photo-pack/muse_charm_cyan.png) • [`Informatics Emerald`](mifitness-photo-pack/muse_informatics_emerald.png) • [`Dark OLED Minimal`](mifitness-photo-pack/muse_dark_oled_minimal.png)

---

## 3. Verifikasi Integritas (`SHA-256`)

Daftar lengkap checksum tersedia di [`CHECKSUMS.sha256`](CHECKSUMS.sha256).

| File | Size | SHA-256 |
| --- | ---: | --- |
| `TVA_Loki_TemPad_RW3A_v5.bin` / `.face` | `202,468 B` | `0ba19e363d5e72383a5e91463074d5b8f4469aad016678f36ae9a99e0fb65016` |
| `TVA_Loki_TemPad_RW3A_v4.bin` / `.face` | `201,564 B` | `742c92eba320a4a4b0f7c8fc4744d223b62c1f113557d6b4beb537d3c0d9fac6` |
| `HelloKitty_RW3A_v1.bin` / `.face` | `199,900 B` | `ea31333d2ae96c87a0c65dc7ae2ebc036f82befe6846ea4c79a30d8ae02f363a` |

---

## 4. Cara Pasang ke Redmi Watch 3 Active

1. **Via FitFace-iOS (iPhone 12 / SideStore — Direct BLE):**
   - Ketiga watch face native (`.bin`) sudah **otomatis muncul di tab Library** saat FitFace-iOS v2.1 dibuka.
   - Atau salin file `.bin` / `.face` ke aplikasi **Files iPhone** → buka tab **Import** di FitFace-iOS → validasi Safety Gate → **Install ke Redmi Watch 3 Active**.
2. **Edit Ulang dengan Mi-Create:**
   - Ekstrak file `*_project.zip` (`.fprj` + folder `images/`) untuk mengedit atau mengompilasi ulang dengan `DeviceType="12"` (`240×280`).
