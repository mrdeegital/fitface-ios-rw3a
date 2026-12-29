# Changelog TVA Loki TemPad v5 — Redmi Watch 3 Active (M2235W1, FW 2.7.92, 240x280, DeviceType=12)

## Ringkasan Arsitektur Gerak v5 (100% Slot Terverifikasi RW3A)
- **Branch Timeline gerak tiap 1 detik (1 fps)** menggunakan slot **`3F_num_secLow`** (`0..9`, 10 frame `212x46` di `X=14, Y=143`):
  - Pulsa cahaya Nexus bergerak kiri -> kanan per detik (`x=18..189`, +19 px/detik) dengan ekor komet & riak garis Sacred Timeline.
  - Cabang oranye tumbuh, bercabang, dan menyala bergantian atas/bawah (`MONITORING` -> `BRANCHING` -> `NEXUS ALERT`).
  - Frame 8–9 memberi efek **RED LINE** mendekat/menyentuh garis batas merah (percikan merah-putih + bingkai peringatan merah) sebelum reset bersih ke Frame 0.
  - Seluruh label (`SACRED TIMELINE`, `MONITORING`/`BRANCHING`/`NEXUS ALERT`, `RED LINE`, `T+0s..T+9s`) tetap jelas dan tidak tertutup cabang.
- **Miss Minutes bergerak tiap 10 detik** menggunakan slot **`3E_num_secHigh`** (`0..5`, 4 pose bersih transparan `30x28` di `X=183, Y=12`):
  - Pose 0 (`:00`): Base / pose ramah referensi.
  - Pose 1 (`:10`, `:40`): Tangan kanan melambai tinggi + garis gerak.
  - Pose 2 (`:20`, `:50`): Badan melayang naik +3 px, kaki terangkat, kedua tangan terangkat ceria.
  - Pose 3 (`:30`): Kedip mata kanan (wink) & senyum lebar, tangan kiri terangkat.
  - Posisi tetap di atas label `"ms minutes"` tanpa menutupi label, `TEMPAD // 117E`, atau lengkungan bezel.
- **Kotak `SEC` kanan jam** diganti badge statis **`TVA` + jam pasir temporal + `LIVE`** di `bg_tva.png` (karena slot `3E` & `3F` direlokasi untuk gerak Miss Minutes & Timeline).
- **Slot `18_imgList_stepsPercent` dilepas** agar tidak menimpa Timeline `3F` di koordinat yang sama.

## No Regression — Verifikasi Biner
- **Ukuran biner:** `202468` byte (`197.72` KB, jauh di bawah batas aman `256 KB`).
- **SHA-256:** `0BA19E363D5E72383A5E91463074D5B8F4469AAD016678F36AE9A99E0FB65016`
- **Paritas 11 widget Diag (`11, 0F, 0E, 0D, 04, 09, 0A, 1C, 31, 32, 27`):** `11/11` slot, `80/80` blob **100% identik byte-per-byte** terhadap `TVA_Diag_MultiDigit_RW3A.bin`, dipack pertama di offset `<= 35.49 KB`, seluruh byte `Blanking/Alignment = 0x00`.
- **Round-trip `unpack.exe`:** `19` widget, `144` PNG (`image_62`: `10` frame Miss Minutes, `image_63`: `10` frame Timeline).
