# AGENTS.md — Aturan Keselamatan & Kontrak Pengembangan FitFace Multi-Watch

Setiap kontributor dan agen otomatis yang memodifikasi repo ini **WAJIB** mematuhi aturan berikut tanpa pengecualian:

## 1. Whitelist Perintah BLE Ketat (Android & iOS)
Hanya perintah Xiaomi BLE V1 berikut yang diizinkan di `XiaomiProtobuf`:
- **Auth:** `1:26`, `1:27`
- **System (Read-Only & Non-Destructive Wake):** `2:1`, `2:2`, `2:15`
- **Watch Face Management:** `4:0`, `4:1`, `4:2`, `4:4`, serta `22:0` **khusus `uploadType == 16` (`TYPE_WATCHFACE`)**
- **Notifications & Screen Wake:** `7:0`, `7:1`, `7:6`, `7:7`

**DIBLOKIR PERMANEN** (wajib gagal di unit test):
- Firmware OTA: `17:*`, `2:5`, serta binary dengan header OTA (`60 5A 5A .. 7E`)
- Factory Reset: `2:10`
- RPK / Mini-App / Arsip: `20:*`, serta file ZIP/RPK/APK (`50 4B 03 04`)

## 2. Keamanan Auth Key & Privasi
- Auth Key (32 karakter hex) disimpan **per perangkat** hanya di **iOS Keychain** (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`) dan **Android Keystore** (`EncryptedSharedPreferences` AES256-GCM).
- **DILARANG** menulis Auth Key, token akun Xiaomi, atau MAC pribadi ke source code, log diagnostik, laporan ekspor, commit Git, atau arsip ZIP.

## 3. Larangan Prosedur Merusak
- **DILARANG** menyarankan atau mengotomatiskan *unpair*, *forget Bluetooth device*, *unbind Mi Fitness*, atau *factory reset* jam sebagai langkah rutin.
- **DILARANG** menghapus watch face bawaan pabrik (`canDelete == false`). Saat slot penuh / `installStatus=255`, tampilkan daftar face di jam dan tawarkan penghapusan **hanya** untuk face custom (`canDelete == true`) dengan konfirmasi eksplisit pengguna.

## 4. Kejujuran Kompatibilitas & Platform
- **iOS non-jailbreak:** Tidak ada intercept langsung Google Maps/Waze. Jangan pernah menambahkan switch palsu; gunakan jalur jujur ANCS + Mi Fitness `"Other"` + Auto Screen Wake (`7:7` + `2:15`) + Send Test Notification.
- **Adapter Multi-Watch:** Varian yang belum teruji fisik (Redmi Watch 3 non-Active, Watch 4, Watch 5 / 5 Active / 5 Lite) wajib tetap berstatus stub eksperimental sampai diverifikasi langsung pada perangkat keras.
- **Parser CMD `4:4`:** Wajib membaca field `5` flat **dan** field `9` nested (`{1:id, 2:status, 4:chunkSize}`) serta mencatat `rawHex` respons saat gagal.
