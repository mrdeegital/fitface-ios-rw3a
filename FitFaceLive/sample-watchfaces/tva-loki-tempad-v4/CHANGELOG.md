# Changelog TVA Loki TemPad v4 — Redmi Watch 3 Active (M2235W1, FW 2.7.92, 240x280, DeviceType=12)

## Verifikasi Akar Masalah (Diff Byte-per-Byte `Diag` vs `v3`)
1. Pada `v3` (`271.152` B), `.fprj` sebenarnya **sudah** memakai `Blanking="0" Alignment="0" Spacing="0"` (header `0x64..0x7B` identik `0x00` pada seluruh byte align seperti `Diag`), **tetapi**:
   - Glyph angka counter (`09`, `0F`, `0D`, `1C`, `31`, `27`) & delimiter (`0A`, `0E`, `32`) masih menyalin PNG v2 (`401..455` B per digit), bukan PNG dari `Diag` (`200..299` B per digit).
   - **Temuan kunci tambahan:** Elemen `04_imgList_batt` di `v3` sudah **10/10 blob identik byte-per-byte** dengan `Diag` (`420..756` B) dengan header `0x67=00, 0x68=C2` yang sama, namun tetap hilang di `v3` (`271.152` B, seksi widget `173,6 KB`, `0F..27` di offset `82,8..113,9 KB`), sedangkan di `Diag` (`64.596` B, seksi widget `45,3 KB`, `0F..27` di `24,4..45,3 KB`) semuanya tampil.
   - Ini menunjukkan selain memakai set PNG & parameter exact dari `Diag`, menurunkan ukuran total biner `< 256 KB` serta meletakkan seluruh widget counter di awal seksi widget (`< 40 KB`) sangat krusial.

## Perubahan v3 -> v4
1. **Salin persis SELURUH 11 widget counter/tanggal/hari dari project `Diag` yang terbukti tampil** (`11_imgList_weekEN`, `0F_num_day`, `0E_delim`, `0D_num_month`, `04_imgList_batt`, `09_num_batt`, `0A_delim`, `1C_num_steps`, `31_num_hrm`, `32_img_noHrm`, `27_num_calories`):
   - Seluruh file PNG (`d_week_*`, `d_day_*`, `d_slash`, `d_mon_*`, `d_blvl_*`, `d_bat_*`, `d_pct`, `d_stp_*`, `d_hrm_*`, `d_nohrm`, `d_cal_*`) disalin literal dari `Diag`, seluruhnya `Blanking="0" Alignment="0" Spacing="0"`, terverifikasi **100% identik byte-per-byte** terhadap blob di `TVA_Diag_MultiDigit_RW3A.bin`.
2. **Urutan packing prioritas counter + ukuran biner jauh di bawah 256 KB:**
   - Seluruh 11 widget dari `Diag` dipack pertama di offset `7,5..35,5 KB` (bahkan lebih rendah dari `Diag` `45,3 KB`), diikuti jam/detik (`38..3F`) dan timeline (`18`).
   - Background `bg_tva.png` diberi kotak latar `#000000` persis di belakang angka Diag (agar menyatu mulus tanpa batas kotak) dan dioptimasi RLE (24-warna MAXCOVERAGE); jam (`dig_hh..sl`) 8-warna MAXCOVERAGE; timeline 14-warna MAXCOVERAGE.
3. **No regression:** koordinat & struktur jam (`38..3C`), detik (`3E..3F`), `FRI` (`11`), Miss Minutes + `ms minutes`, timeline (`18`), ikon HR baked, label `KCAL`, dan footer `TVA FILE EDIT VIEW MODE HELP` dipertahankan.
