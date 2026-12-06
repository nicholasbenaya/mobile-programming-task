# Panduan & Inventaris Media Dokumentasi RondaDigital (`ronda_app/docs/media/`)

Direktori ini menyimpan seluruh tangkapan layar (*screenshot*) dan berkas video demo (atau acuan penamaan lokalnya) yang dirujuk oleh kedua laporan proyek:

- [`ronda_app/LAPORAN.md`](../../LAPORAN.md) (baseline branch `main`, merujuk 3 video demo dan 12 screenshot inti `01..12`).
- [`ronda_app/LAPORAN_UX_WARM_SLATE.md`](../../LAPORAN_UX_WARM_SLATE.md) (versi pre-merge PR #63 `feat/ux-natural-nav-and-warm-slate`, merujuk 4 video demo dan 16 screenshot `01..16`).

---

## 1. Struktur Folder yang Diharapkan

```text
ronda_app/docs/media/
├── README.md
├── screenshots/
│   ├── 01-login-dan-onboarding-wilayah.png
│   ├── 02-beranda-warga-dan-sos-2-tier.png
│   ├── ...
│   └── 16-tab-profil-seragam-dan-kelola-wilayah.png
└── videos/
    ├── 01-demo-end-to-end.mp4
    ├── 02-demo-forensic-checkin-offline.mp4
    ├── 03-demo-sos-physical-alarm.mp4
    └── 04-demo-ux-warm-slate-nav.mp4
```

> [!TIP]
> Untuk video demo berukuran besar (`> 15 MB`), disarankan mengunggah video ke **YouTube (Unlisted)** atau **Google Drive (Anyone with the link can view)** lalu mengganti tanda `[PLACEHOLDER_LINK_YOUTUBE_ATAU_GDRIVE_VIDEO_XX]` pada Bab 6.1 di kedua laporan agar ukuran repositori Git tetap ringan.

---

## 2. Inventaris Lengkap Screenshot (`docs/media/screenshots/`)

| No | Nama File Screenshot | Dipakai di Laporan | Peran / Akun Demo | Mode Disarankan | Fokus Visual Utama |
| :---: | :--- | :---: | :--- | :---: | :--- |
| 01 | `docs/media/screenshots/01-login-dan-onboarding-wilayah.png` | `LAPORAN.md` & `UX_WARM_SLATE` | Guest / akun multi-wilayah | Light | Form login, daftar `Wilayah Anda`, tombol `Gabung Wilayah` & `Buat Wilayah Baru` |
| 02 | `docs/media/screenshots/02-beranda-warga-dan-sos-2-tier.png` | `LAPORAN.md` & `UX_WARM_SLATE` | `warga.demo@rondadigital.test` | Light | Hero Keamanan, kartu penuh SOS 2-Tier tahan 3 detik, ubin Laporan/Titip Rumah, ronde agregat |
| 03 | `docs/media/screenshots/03-beranda-petugas-shift-aktif.png` | `LAPORAN.md` & `UX_WARM_SLATE` | `petugas.demo@rondadigital.test` | Dark | Hero Shift Malam + CTA `Pindai Pos Terdekat`, daftar pos kolektif, status rekan regu |
| 04 | `docs/media/screenshots/04-peta-pos-patroli-dan-poster-qr.png` | `LAPORAN.md` & `UX_WARM_SLATE` | `admin.demo@rondadigital.test` | Light | Peta OSM pos `POS-01..POS-03`, radius `30 m`, dan pratinjau poster QR `RD1|...` |
| 05 | `docs/media/screenshots/05-scan-qr-dan-kamera-forensik.png` | `LAPORAN.md` & `UX_WARM_SLATE` | `petugas.demo@rondadigital.test` | Dark | Viewfinder QR + senter, kamera langsung + HUD GPS, lembar konfirmasi strip `JetBrains Mono` |
| 06 | `docs/media/screenshots/06-antrean-offline-sinkronisasi.png` | `LAPORAN.md` & `UX_WARM_SLATE` | `petugas.demo@rondadigital.test` | Dark | Banner check-in tanpa sinyal dan `OfflineQueueSheet` dengan tombol `Sinkronkan Sekarang` |
| 07 | `docs/media/screenshots/07-pelacak-sos-realtime-dan-alarm.png` | `LAPORAN.md` & `UX_WARM_SLATE` | `petugas.demo@rondadigital.test` | Dark | Hero merah SOS + timer SLA, `SosTrackerMapCard` radius `200 m`, dan panel aksi responden/pelapor |
| 08 | `docs/media/screenshots/08-jadwal-regu-dan-tukar-jaga.png` | `LAPORAN.md` & `UX_WARM_SLATE` | `petugas.demo` / `admin.demo` | Light | `table_calendar` jadwal shift regu dan lembar pengajuan/persetujuan `Tukar Jaga` |
| 09 | `docs/media/screenshots/09-buku-mutasi-serah-terima.png` | `LAPORAN.md` & `UX_WARM_SLATE` | `petugas.demo@rondadigital.test` | Dark | `HandoverBookView`, catatan shift sebelumnya tersemat, dan tombol `Konfirmasi Terima Shift` |
| 10 | `docs/media/screenshots/10-laporan-lingkungan-anonim-dan-titip-rumah.png` | `LAPORAN.md` & `UX_WARM_SLATE` | `warga.demo` & `petugas.demo` | Light | Feed laporan berlabel `Warga (Anonim)`, filter Titip Rumah, dan `Ajukan Titip Rumah` |
| 11 | `docs/media/screenshots/11-audit-forensik-admin-dan-override.png` | `LAPORAN.md` & `UX_WARM_SLATE` | `admin.demo@rondadigital.test` | Light | Foto bukti zoomable, mini-map pos vs GPS, tabel forensik, tombol `Tolak Manual` & `Setujui Manual` |
| 12 | `docs/media/screenshots/12-dasbor-kepatuhan-dan-ekspor-pdf-csv.png` | `LAPORAN.md` & `UX_WARM_SLATE` | `admin.demo@rondadigital.test` | Light | Grafik kepatuhan ronde per periode dan `ExportReportSheet` (CSV Lengkap & PDF Ringkas) |
| 13 | `docs/media/screenshots/13-perbandingan-light-dark-warm-pine-slate-dock.png` | `LAPORAN_UX_WARM_SLATE.md` | `warga.demo` / `admin.demo` | Light + Dark | Perbandingan berdampingan Warm Alabaster `#F8F9FA` vs Warm Graphite `#111315` dan Expanding Pill Dock `360 dp` |
| 14 | `docs/media/screenshots/14-quick-switcher-dan-wilayah-utama-default.png` | `LAPORAN_UX_WARM_SLATE.md` | Akun 2+ wilayah aktif | Light | `SiteQuickSwitcherSheet` dari header AppBar dengan lencana `Wilayah Utama` |
| 15 | `docs/media/screenshots/15-eskalasi-beranda-staf-dan-sheet-sos.png` | `LAPORAN_UX_WARM_SLATE.md` | `admin.demo` / `petugas.demo` | Light + Dark | Bar ringkas `Panggilan Darurat SOS`, kartu entry Admin, banner persetujuan cepat, dan Modal Bottom Sheet SOS 2-Tier |
| 16 | `docs/media/screenshots/16-tab-profil-seragam-dan-kelola-wilayah.png` | `LAPORAN_UX_WARM_SLATE.md` | `admin.demo@rondadigital.test` | Light | `UnifiedProfileTab` 4-bagian (termasuk edit profil pribadi Admin) dan `/admin/site-management` |

---

## 3. Inventaris Video Demo (`docs/media/videos/`)

| No | Path Lokal Opsional | Dipakai di Laporan | Durasi Disarankan | Format Disarankan |
| :---: | :--- | :---: | :---: | :--- |
| 01 | `docs/media/videos/01-demo-end-to-end.mp4` | `LAPORAN.md` & `UX_WARM_SLATE` | 3 hingga 4 menit | MP4 (H.264, `1080p`, 30 fps) atau tautan YouTube/Google Drive |
| 02 | `docs/media/videos/02-demo-forensic-checkin-offline.mp4` | `LAPORAN.md` & `UX_WARM_SLATE` | 2 hingga 3 menit | MP4 (H.264, `1080p`, 30 fps) atau tautan YouTube/Google Drive |
| 03 | `docs/media/videos/03-demo-sos-physical-alarm.mp4` | `LAPORAN.md` & `UX_WARM_SLATE` | 2 hingga 3 menit | MP4 (H.264, `1080p`, 30 fps) atau tautan YouTube/Google Drive |
| 04 | `docs/media/videos/04-demo-ux-warm-slate-nav.mp4` | `LAPORAN_UX_WARM_SLATE.md` | 2 hingga 3 menit | MP4 (H.264, `1080p`, 30 fps) atau tautan YouTube/Google Drive |

---

## 4. Pedoman Kualitas Tangkapan Layar & Rekaman untuk GitHub

1. **Resolusi & Rasio Layar Ponsel:** Gunakan rasio potret ponsel standar (`9:19.5` atau `9:20`, misalnya `1080 x 2400 px` atau emulator `390 x 844 dp @3x`) dalam format **PNG** agar teks `Plus Jakarta Sans` dan angka forensik `JetBrains Mono` tetap tajam saat ditampilkan di GitHub.
2. **Komposisi Berdampingan (Screenshot 13 & 15):** Untuk tangkapan perbandingan Light vs Dark atau Beranda vs Modal Sheet, gabungkan 2 tangkapan potret secara horizontal dengan jarak `24 px` dan rasio akhir sekitar `16:10` (lebar total `1600 px`) sehingga nyaman dibaca tanpa guliran vertikal berlebihan.
3. **Kebersihan Bilah Status & Privasi:** Aktifkan mode bersih (sembunyikan notifikasi pribadi, nomor telepon asli, atau alamat rumah sungguhan). Gunakan akun uji coba `@rondadigital.test` (`DEMO2026`) atau data uji coba non-sensitif.
4. **Konsistensi Nama File:** Pastikan nama file persis sama (huruf kecil, dipisah tanda hubung `-`) seperti pada tabel di atas agar seluruh gambar pada `LAPORAN.md` dan `LAPORAN_UX_WARM_SLATE.md` otomatis tampil di GitHub segera setelah berkas ditambahkan.
