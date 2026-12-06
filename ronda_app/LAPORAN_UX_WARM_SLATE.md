# Laporan Proyek Akhir: RondaDigital

**Sistem Patroli Keamanan Lingkungan, Verifikasi Forensik, dan Darurat SOS Multi-Wilayah Berbasis Flutter & Supabase**

> [!IMPORTANT]
> **Status Branch Pre-Merge (PR #63):** Laporan ini mendokumentasikan kondisi aktual aplikasi **RondaDigital** (`ronda_app/`) pada branch **`feat/ux-natural-nav-and-warm-slate`** (commit `7d23cac`, **PR #63**) yang mencakup 4 Pilar pembaruan UX, Navigasi Natural, Eskalasi Peran Proporsional, serta palet **Warm Graphite & Deep Pine-Slate**. Setelah PR #63 di-merge ke `main`, tim cukup menimpa `ronda_app/LAPORAN.md` dengan berkas ini melalui satu perintah:
> ```powershell
> Copy-Item ronda_app/LAPORAN_UX_WARM_SLATE.md ronda_app/LAPORAN.md -Force
> ```

## Identitas Proyek & Tim Pengembang

| Informasi | Keterangan |
| :--- | :--- |
| **Nama Produk** | **RondaDigital** (Direktori aktif: `ronda_app/`) |
| **Mata Kuliah / Institusi** | Pemrograman Bergerak, Departemen Teknik Komputer, Institut Teknologi Sepuluh Nopember (ITS) |
| **Kelompok** | Kelompok 4 |
| **Platform Target** | Flutter Mobile (Android utama, kompatibel iOS) |
| **Backend & Push** | Supabase (PostgreSQL + RLS + Auth + Storage + Realtime + Edge Functions) dan Firebase Cloud Messaging (FCM HTTP v1) |
| **Status Verifikasi Branch** | 11 Migrasi SQL (`0001..0011`), SQLite v3, `flutter analyze` 0 issues, **`240/240` automated tests lulus**, 0 leaked timers |

| No | Nama Anggota | NRP |
| :---: | :--- | :---: |
| 1 | Nicholas Benaya | `5024241050` |
| 2 | Jordi | `5024241029` |
| 3 | Devi Putri Sekar Arum | `5024241049` |
| 4 | Fito Dwi Ardiansah | `5024241053` |
| 5 | Muhamad Risqi Aditiya | `5024221010` |

---

## Daftar Isi

1. [Bab 1: Latar Belakang, Permasalahan Lapangan & Solusi Strategis](#bab-1-latar-belakang-permasalahan-lapangan--solusi-strategis)
2. [Bab 2: Model Multi-Tenant (`site_id` RLS) & Matriks Hak Akses (RBAC)](#bab-2-model-multi-tenant-site_id-rls--matriks-hak-akses-rbac)
3. [Bab 3: Arsitektur Sistem & Spesifikasi Teknis](#bab-3-arsitektur-sistem--spesifikasi-teknis)
4. [Bab 4: Sistem Desain Visual & Arsitektur Navigasi](#bab-4-sistem-desain-visual--arsitektur-navigasi)
5. [Bab 5: Penjelasan Fitur Inti & Alur Operasional End-to-End](#bab-5-penjelasan-fitur-inti--alur-operasional-end-to-end)
6. [Bab 6: Dokumentasi Visual (Placeholder Video Demo & Screenshot Aplikasi)](#bab-6-dokumentasi-visual-placeholder-video-demo--screenshot-aplikasi)
7. [Bab 7: Hasil Pengujian Otomatis, Akun Demo Siap Pakai & Panduan Menjalankan di HP Fisik](#bab-7-hasil-pengujian-otomatis-akun-demo-siap-pakai--panduan-menjalankan-di-hp-fisik)

---

## Bab 1: Latar Belakang, Permasalahan Lapangan & Solusi Strategis

### 1.1 Permasalahan Lapangan

Pengelolaan keamanan lingkungan pada tingkat RT/RW, desa, perumahan, klaster, maupun fasilitas lokal di Indonesia masih sering bergantung pada buku catatan kertas, lembar tanda tangan pos, serta grup pesan instan yang terpisah-pisah. Kondisi tersebut memunculkan empat celah operasional utama:

1. **Patroli tidak terverifikasi:** Petugas jaga atau anggota ronda dapat melewati pos patroli atau memalsukan kehadiran apabila bukti patroli hanya berupa tanda tangan manual atau foto kiriman chat tanpa metadata lokasi dan waktu yang dapat diaudit.
2. **Kerentanan stiker QR statis biasa:** Stiker QR biasa yang ditempel di pos dapat difoto satu kali lalu dipindai dari rumah atau pos jaga tanpa petugas benar-benar mendatangi lokasi fisik pos.
3. **Jadwal jaga dan serah terima yang terpecah:** Rotasi shift, tukar jaga antar-rekan, dan catatan buku mutasi tersebar di percakapan chat sehingga sering terjadi kekosongan regu jaga atau hilangnya informasi kejadian dari shift sebelumnya.
4. **Respons darurat yang lambat, friksi multi-wilayah, dan laporan tanpa pelacakan:** Warga membutuhkan kanal panggilan darurat yang membunyikan sirene di ponsel petugas ketika layar terkunci, pengguna multi-wilayah membutuhkan pemilih wilayah yang cepat dan deterministik, sementara laporan gangguan fasilitas dan permintaan pantauan rumah kosong membutuhkan alur yang rapi serta perlindungan privasi.

### 1.2 Solusi Strategis RondaDigital (Termasuk 4 Pilar UX Fase 15)

**RondaDigital** dibangun sebagai aplikasi seluler **multi-tenant** siap pakai yang memungkinkan setiap desa, RT/RW, perumahan, klaster, atau fasilitas mengelola keamanan lingkungannya secara mandiri tanpa perubahan kode sumber maupun perangkat keras khusus. Pada rilis **`feat/ux-natural-nav-and-warm-slate` (PR #63)**, pondasi operasional RondaDigital disempurnakan melalui empat pilar UX utama:

1. **Pilar 1 (Wilayah Utama Default 2-Lapis & Quick Switcher):** Menyimpan pilihan wilayah utama pada `profiles.default_site_id` (Supabase) sekaligus cache lokal SQLite v3 (`user_site_preferences`) agar pengguna multi-wilayah langsung masuk ke wilayah utama saat pembukaan aplikasi berikutnya, serta dapat berpindah wilayah 1 ketuk langsung dari judul header (`SiteQuickSwitcherSheet`).
2. **Pilar 2 (Navigasi Natural 4 Tab `Beranda | Peta | Jadwal | Profil` & Route Asli):** Menghapus sub-tampilan palsu `_HomeSubView` ("Kembali ke Beranda") dan menggantinya dengan route `GoRouter` mandiri (`/reports`, `/admin/audit`, `/admin/audit/:checkinId`, `/admin/compliance`, `/admin/site-management`), tab `Profil` 4-bagian yang seragam untuk semua peran (termasuk edit profil pribadi Admin), serta `PopScope` pengembali tab ke `Beranda`.
3. **Pilar 3 (Eskalasi Peran Proporsional & Paritas Basis Warga):** Beranda Warga menampilkan kartu SOS 2-Tier penuh, sementara Beranda Petugas dan Admin memprioritaskan tugas operasional dengan bar ringkas 1 baris **`Panggilan Darurat SOS`** yang membuka Modal Bottom Sheet SOS 2-Tier Tahan 3 Detik. Petugas dan Admin juga memperoleh hak pribadi **Ajukan Titip Rumah** serta pemisahan UX pelapor SOS mandiri (`Batalkan (Salah Pencet)`) dari tombol responden rekan.
4. **Pilar 4 (Warm Graphite & Deep Pine-Slate, Hierarki Radius & Expanding Pill Dock):** Mengganti kontras hitam-putih pekat dengan palet hangat **Warm Alabaster (`#F8F9FA`)**, **Warm Graphite (`#111315`)**, dan **Deep Pine-Slate (`#1E3A3A` / `#E8ECEF`)** terverifikasi WCAG AA, hierarki radius proporsional (`10/12/16/18/24/999`), serta **Expanding Pill Dock** bebas teks terpotong pada layar `360 dp`.

---

## Bab 2: Model Multi-Tenant (`site_id` RLS) & Matriks Hak Akses (RBAC)

### 2.1 Arsitektur Multi-Tenant Berbasis `site_id` & Resolusi Wilayah Awal

Setiap wilayah operasional direpresentasikan oleh satu baris pada tabel `sites` dengan kode undangan unik 8 karakter (`invite_code`). Keanggotaan pengguna disimpan pada tabel `site_memberships` dengan pasangan unik `(site_id, user_id)`, atribut `role` (`admin`, `officer`, `resident`), dan `status` (`pending`, `active`, `suspended`).

Pada PR #63, migrasi `0011_profile_default_site.sql` menambahkan kolom `profiles.default_site_id` dan RPC `set_my_default_site` yang bersinergi dengan tabel lokal SQLite v3 `user_site_preferences` melalui fungsi murni `resolveStartupSite`:
- **0 wilayah aktif:** Langsung masuk ke mode Warga Umum (`Base Warga`) dengan banner status tertunda jika memiliki pengajuan `pending`.
- **1 wilayah aktif:** Otomatis membuka wilayah aktif tersebut.
- **2+ wilayah aktif:** Otomatis membuka `default_site_id` (jika valid dan aktif); apabila belum ditetapkan, mengarahkan ke `SiteOnboardingScreen` untuk memilih wilayah aktif dan mencentang opsi **Jadikan sebagai Wilayah Utama saat membuka aplikasi**.

Seluruh 14 tabel aplikasi di PostgreSQL serta bucket privat `patrol-evidence` tetap terisolasi ketat oleh RLS berbasis fungsi `SECURITY DEFINER` (`is_active_site_member`, `current_site_role`, `is_site_admin`, `is_site_staff`).

### 2.2 Peran Pengguna & Eskalasi Kemampuan (`Warga -> Petugas -> Admin`)

| Peran | Kode | Deskripsi Tanggung Jawab Utama |
| :--- | :--- | :--- |
| **Admin Wilayah** | `admin` | Seluruh kemampuan Warga (SOS 2-Tier via sheet, laporan lingkungan, Titip Rumah pribadi, edit profil pribadi di tab `Profil`) ditambah pengelolaan wilayah, anggota, pos patroli & poster QR, jadwal regu, audit manual Lapis 2, persetujuan cepat di Beranda, serta dasbor kepatuhan dan ekspor CSV/PDF. |
| **Petugas Patroli** | `officer` | Seluruh kemampuan Warga (SOS 2-Tier via sheet, laporan lingkungan, Titip Rumah pribadi, edit profil pribadi) ditambah shift aktif 1-ibu-jari `Pindai Pos Terdekat`, check-in forensik online/offline, cek foto rumah kosong prioritas tanpa QR, tukar jaga peer-to-peer, Buku Mutasi, serta respons & penyelesaian SOS rekan/warga. |
| **Warga Aktif** | `resident` | Bergabung melalui kode/QR undangan, memantau status agregat keamanan (tanpa bocoran jadwal pindai pos individu), memicu SOS 2-Tier langsung di Beranda, mengirim laporan gangguan (termasuk mode anonim), serta mengelola Titip Rumah / Mudik privat. |
| **Warga Umum (0 Wilayah)** | Base Warga | Melihat peta radar publik wilayah aktif `<= 1 km` (tanpa bocoran pos atau rumah kosong), memicu SOS ke wilayah terdekat (`trigger_nearby_sos`) atau panduan `110 / 112` di luar 1 km, serta memilih **Gabung Wilayah** atau **Buat Wilayah Baru**. |

### 2.3 Matriks Hak Akses (RBAC)

| Kapabilitas Sistem | Admin Wilayah | Petugas Patroli | Warga Aktif | Warga Umum (0 Wilayah) |
| :--- | :---: | :---: | :---: | :---: |
| Buat wilayah baru / gabung kode undangan & pindah cepat header | Ya | Ya | Ya | Ya |
| Atur Wilayah Utama Default (`profiles.default_site_id` + SQLite v3) | Ya | Ya | Ya | Tidak |
| Edit profil pribadi (Nama, WhatsApp, Alamat Unit) di tab `Profil` | Ya | Ya | Ya | Ya |
| Kelola anggota & pengaturan operasional (`/admin/site-management`) | Ya | Tidak | Tidak | Tidak |
| Tambah/ubah pos patroli & cetak/cabut poster QR | Ya | Lihat saja | Ringkasan agregat | Tidak |
| Susun jadwal regu & penyusun otomatis | Ya | Lihat jadwal | Lihat jadwal aktif | Tidak |
| Ajukan & terima tukar jaga peer-to-peer | Audit & override | Ya | Tidak | Tidak |
| Tulis & konfirmasi Buku Mutasi shift | Ya | Ya | Tidak | Tidak |
| Check-in pos forensik QR + foto (shift aktif) | Jika dijadwalkan | Ya (wajib shift aktif) | Tidak | Tidak |
| Audit manual Lapis 2 (`/admin/audit`) & override status check-in | Ya | Lihat status sendiri | Tidak | Tidak |
| Picu SOS 2-Tier (`resolveReliableSosCoordinates`) | Ya (Compact Bar -> Sheet) | Ya (Compact Bar -> Sheet) | Ya (Kartu Penuh Inline) | Ya (terdekat `<= 1 km`) |
| UX Pelapor SOS Mandiri vs Responden di `SosDetailTrackerScreen` | Terpisah (`Batalkan (Salah Pencet)` vs Responden) | Terpisah (`Batalkan (Salah Pencet)` vs Responden) | Lacak & batalkan milik sendiri | Lacak & batalkan milik sendiri |
| Buat laporan lingkungan (termasuk mode anonim) | Ya + triase | Ya + triase | Ya (anonim ke sesama warga) | Tidak |
| Titip Rumah Kosong / Mudik (`/reports?tab=empty-house`) | Ajukan pribadi + lihat semua + setujui/tolak | Ajukan pribadi + lihat aktif + foto cek tanpa QR | Ajukan/batalkan milik sendiri saja (RLS privat) | Tidak |
| Dasbor kepatuhan & ekspor CSV/PDF (`/admin/compliance`) | Ya | Tidak | Tidak | Tidak |

---

## Bab 3: Arsitektur Sistem & Spesifikasi Teknis

### 3.1 Diagram Arsitektur Sistem

```mermaid
flowchart LR
    subgraph Client["Aplikasi Seluler Flutter (ronda_app - PR 63)"]
        UI["Layar Material 3 Warm Pine-Slate (go_router Asli, Expanding Pill Dock, Riverpod)"]
        Prefs["Preferensi Lokal SQLite v3 (user_site_preferences dan resolveStartupSite)"]
        MapCal["Peta OSM (flutter_map) dan Kalender Regu (table_calendar)"]
        Capture["Pipeline Forensik (mobile_scanner, Kamera Langsung, EXIF, SHA-256, Anti-Mock GPS)"]
        Offline["Antrean Offline SQLite v3 (sqflite FIFO dan SyncWorker)"]
        Alarm["Penerima Notifikasi dan Sirene Fisik (firebase_messaging, USAGE_ALARM)"]
    end

    subgraph Cloud["Layanan Cloud Supabase (mycdwryuxtapcaxpvxas) dan Firebase"]
        Auth["Supabase Auth (Email dan Kata Sandi)"]
        DB["PostgreSQL Multi-Tenant (14 Tabel, RLS site_id, 11 Migrasi SQL)"]
        RPC["Security-Definer RPC (Check-In, Audit Override, Swap, FCM Claim, set_my_default_site)"]
        Storage["Supabase Storage Privat (Bucket patrol-evidence, Maks 2 MB, Signed URL)"]
        Realtime["Supabase Realtime WSS (sos_events, patrol_schedules, checkins)"]
        Edge["Deno Edge Functions (dispatch-sos-alert dan escalate-stale-sos)"]
        FCM["Firebase Cloud Messaging HTTP v1 (Channel rondadigital_sos_alarm_v2)"]
    end

    UI --> Prefs
    UI --> MapCal
    UI --> Capture
    Capture --> Offline
    UI --> Auth
    UI --> DB
    Prefs --> RPC
    Offline --> RPC
    Capture --> Storage
    DB --> Realtime
    Realtime --> UI
    DB --> Edge
    Edge --> FCM
    FCM --> Alarm
```

### 3.2 Tabel Dependensi Aktual (`ronda_app/pubspec.yaml`)

PR #63 tidak menambahkan satu pun dependensi pihak ketiga baru, sehingga seluruh penyempurnaan UX, navigasi, preferensi wilayah lokal, dan sistem warna Warm Pine-Slate tetap mempertahankan anggaran ukuran APK rilis `arm64-v8a` (`<= 25 MB`).

| Paket | Versi (`pubspec.yaml`) | Peran Utama |
| :--- | :---: | :--- |
| `supabase_flutter` | `^2.18.3` | Autentikasi, PostgREST, pemanggilan RPC, Storage privat, dan stream Realtime |
| `flutter_riverpod` | `^3.5.0` | Manajemen state reaktif termasuk `UserSitePreferencesController` dan `scheduleHubSectionProvider` |
| `go_router` | `^18.1.4` | Routing deklaratif penuh (`/reports`, `/admin/audit`, `/admin/compliance`, `/admin/site-management`, `/sos/:sosId`) |
| `flutter_map` | `^8.3.2` | Kanvas peta interaktif OpenStreetMap untuk patroli, audit mini-map, dan pelacak SOS |
| `latlong2` | `^0.10.1` | Struktur koordinat lintang/bujur untuk `flutter_map` dan kalkulasi jarak |
| `table_calendar` | `^3.3.0` | Kalender interaktif jadwal regu jaga bulanan/mingguan |
| `mobile_scanner` | `^7.5.0` | Pemindai QR pos patroli real-time lengkap dengan kontrol senter malam |
| `qr_flutter` | `^4.1.0` | Render kode QR pos patroli dan kode undangan wilayah |
| `image_picker` | `^1.2.4` | Pengambilan foto bukti langsung dari kamera perangkat |
| `flutter_image_compress` | `^2.5.1` | Kompresi JPEG native (maksimal `1600 px`, kualitas `78`) sebelum perhitungan SHA-256 |
| `geolocator` | `^14.0.1` | Pengambilan lokasi GPS presisi tinggi, akurasi meter, dan deteksi `isMocked` |
| `sqflite` | `^2.4.6` | Penyimpanan antrean offline dan tabel `user_site_preferences` (skema v3) menggunakan SQLite bawaan OS |
| `path` | `^1.9.1` | Manipulasi jalur file lintas platform |
| `path_provider` | `^2.1.6` | Direktori penyimpanan lokal untuk foto antrean offline dan berkas ekspor sementara |
| `connectivity_plus` | `^7.3.2` | Pemantauan kembalinya jaringan internet untuk pemicu otomatis `SyncWorker` |
| `crypto` | `^3.0.8` | Hash integritas foto `SHA-256` dan verifikasi HMAC payload QR |
| `uuid` | `^4.6.0` | Pembuatan `client_event_id` unik untuk sinkronisasi idempoten tanpa duplikasi |
| `intl` | `^0.20.3` | Pemformatan tanggal dan waktu lokal Indonesia (`id_ID` / WIB) |
| `firebase_core` | `^5.2.0` | Inisialisasi runtime Firebase di perangkat Android/iOS |
| `firebase_messaging` | `^17.1.0` | Penerimaan pesan push SOS prioritas tinggi pada kondisi foreground/background/terminated |
| `flutter_local_notifications` | `^23.0.4` | Saluran notifikasi darurat Android (`rondadigital_sos_alarm_v2`) dan banner peringatan |
| `pdf` | `^3.13.1` | Pembuatan laporan kepatuhan PDF ringkas dan poster QR pos patroli siap cetak |
| `share_plus` | `^13.3.1` | Membagikan file ekspor CSV, PDF, dan poster QR lewat lembar berbagi OS |

### 3.3 Inventaris 11 Migrasi SQL (`0001..0011`) & SQLite Skema v3

Branch `feat/ux-natural-nav-and-warm-slate` memperluas skema dari 10 menjadi **11 migrasi SQL** (seluruhnya aditif dan kompatibel mundur; migrasi `0011` sudah diterapkan langsung pada proyek Supabase `mycdwryuxtapcaxpvxas`):

1. `0001_core_multi_tenant.sql`: Ekstensi `pgcrypto`, `profiles`, `sites`, `site_memberships`, `checkpoints` (kolom `qr_secret` terlindungi dan view `checkpoints_public`), serta trigger profil otomatis.
2. `0002_rls_helpers.sql`: Fungsi pembantu tenant `SECURITY DEFINER`, helper Haversine/HMAC, kebijakan RLS inti, dan RPC pengelolaan wilayah & QR.
3. `0003_patrol_checkins_audit.sql`: `patrol_checkins`, `checkin_audit_logs` imutabel, `submit_patrol_checkin`, `review_patrol_checkin`, dan `get_site_patrol_summary`.
4. `0004_schedule_swap_handover.sql`: `shift_templates`, `patrol_schedules` (anti-bentrok), `shift_swaps` (satu pending aktif + kedaluwarsa H-3 jam), `shift_handovers`, dan `accept_shift_swap`.
5. `0005_sos_reports_empty_house.sql`: `sos_events` (anti-spam 30 detik), `incident_reports`, `empty_house_watches` privat RLS, dan `device_tokens`.
6. `0006_storage_and_realtime.sql`: Bucket privat `patrol-evidence` (2 MB), kebijakan RLS Storage per jalur, dan publikasi `supabase_realtime`.
7. `0007_v3_domain_delta.sql`: Aturan ronde 2j/1j, alur persetujuan Titip Rumah, Dual-GPS + EXIF + bypass QR rusak + `monotonic_delta_ms`, SOS 2-Tier + radar publik 1 km, anonimisasi `incident_reports_feed`, dan `delete_my_account`.
8. `0008_incident_resolution_photo_and_shift_cleanup.sql`: Konsolidasi template shift, foto bukti penyelesaian laporan (`resolution_photo_path`, `resolved_at`), dan izin signed URL foto penyelesaian SOS untuk pelapor.
9. `0009_realtime_replica_identity_and_strict_shift_checkin.sql`: `REPLICA IDENTITY FULL` pada `sos_events` dan `patrol_schedules`, pencatatan `updated_at`, serta penegakan shift aktif + rekonsiliasi offline pada `submit_patrol_checkin`.
10. `0010_fcm_device_token_claim_rpc.sql`: RPC `register_my_device_token` dan `unregister_my_device_token` untuk alih kepemilikan token FCM antar-akun pada satu perangkat fisik.
11. `0011_profile_default_site.sql` **(Baru pada PR #63, sudah aktif di `mycdwryuxtapcaxpvxas`)**: Menambahkan kolom nullable `default_site_id uuid REFERENCES public.sites(id) ON DELETE SET NULL` pada `public.profiles`, indeks parsial `idx_profiles_default_site_id`, serta RPC `SECURITY DEFINER` `public.set_my_default_site(p_site_id uuid)` yang memverifikasi keanggotaan aktif sebelum menyimpan pilihan wilayah utama pengguna.

**SQLite Lokal Skema v3 (`OfflineDatabase`):** Menambahkan tabel `user_site_preferences` (`user_id`, `default_site_id`, `last_active_site_id`, `updated_at`) untuk pembacaan `0 ms` saat cold start dan sinkronisasi latar belakang terhadap `profiles.default_site_id`.

### 3.4 Storage Privat, Edge Functions & Sirene Fisik Android `USAGE_ALARM`

- **Private Storage (`patrol-evidence`):** Tetap privat (`public = false`, maks 2 MB) dengan signed URL terverifikasi RLS.
- **Edge Functions (`dispatch-sos-alert` & `escalate-stale-sos`):** Mengirim notifikasi FCM HTTP v1 pada channel Android **`rondadigital_sos_alarm_v2`** (`PRIORITY_MAX`, audio `sos_alarm`) untuk Tier 1 (`regu`) dan Tier 2 (`massal` radius 200 m), lengkap dengan eskalasi SLA otomatis per menit.
- **Native Android `USAGE_ALARM` Siren:** Memutar `assets/audio/sos_alarm.wav` melalui `AudioAttributes.USAGE_ALARM` ketika peringatan SOS kritis diterima dan menghentikannya otomatis saat petugas membuka pelacak atau menanggapi insiden.

---

## Bab 4: Sistem Desain Visual & Arsitektur Navigasi

### 4.1 Palet Warm Graphite & Deep Pine-Slate (Pilar 4, Terverifikasi WCAG AA)

PR #63 memperbarui sistem visual dari hitam-putih pekat menjadi palet sipil operasional **Warm Alabaster & Warm Graphite** dengan aksen **Deep Pine-Slate** dan **Muted Brass** agar nyaman dibaca baik di bawah sinar matahari maupun sepanjang shift patroli malam.

| Mode | Token (`CivicTokens`) | Latar / Teks | Rasio Kontras | Status WCAG AA |
| :--- | :--- | :--- | :---: | :---: |
| Light | `canvas` / `surface` / `surfaceNested` | `#F8F9FA` / `#FFFFFF` / `#F3F5F7` | Ground Plane | PASS |
| Light | `inkPrimary` on `canvas` / `surface` | `#181A1B` on `#F8F9FA` / `#FFFFFF` | `16.57:1` / `17.46:1` | PASS |
| Light | `inkSecondary` on `surface` / `surfaceNested` | `#525860` on `#FFFFFF` / `#F3F5F7` | `7.18:1` / `6.57:1` | PASS |
| Light | `onBrandPrimary` on `brandPrimary` | `#FFFFFF` on `#1E3A3A` (Deep Pine-Slate) | `12.20:1` | PASS |
| Light | `accentOperational` on `surface` | `#8A5A19` on `#FFFFFF` | `5.90:1` | PASS |
| Light | `onAccentFill` on `accentFill` | `#181A1B` on `#D4A359` (Muted Brass) | `7.64:1` | PASS |
| Light | `borderInteractive` on `surface` | `#687078` on `#FFFFFF` | `5.03:1` | PASS (UI `>= 3:1`) |
| Light | `statusPriority` on `statusPriorityTint` | `#1E3A3A` on `#E6EFEF` | `10.43:1` | PASS |
| Dark | `canvas` / `surface` / `surfaceElevated` | `#111315` / `#181B1F` / `#21262D` | Warm Graphite | PASS |
| Dark | `inkPrimary` on `canvas` / `surface` | `#F3F4F6` on `#111315` / `#181B1F` | `16.92:1` / `15.70:1` | PASS |
| Dark | `inkSecondary` on `surface` / `surfaceElevated` | `#A0A6B1` on `#181B1F` / `#21262D` | `7.06:1` / `6.22:1` | PASS |
| Dark | `onBrandPrimary` on `brandPrimary` | `#111315` on `#E8ECEF` | `15.67:1` | PASS |
| Dark | `accentOperational` on `surface` | `#D4A857` on `#181B1F` | `7.85:1` | PASS |
| Dark | `onAccentFill` on `accentFill` | `#111315` on `#C89B54` | `7.33:1` | PASS |
| Dark | `borderInteractive` on `surface` | `#6E7681` on `#181B1F` | `3.76:1` | PASS (UI `>= 3:1`) |
| Dark | `statusPriority` on `statusPriorityTint` | `#A7D3CE` on `#192B2B` | `9.04:1` | PASS |

**3 Ambient Mood Hero Cards pada PR #63:**
1. **Ronde Normal / Siang (`daytimeSky` Deep Pine-Slate):** Gradien `#1E3A3A` ke `#264646` (judul `#FFFFFF` kontras `10.26:1`, CTA `#FFFFFF` berteks `#1E3A3A` kontras `12.20:1`).
2. **Jam Rawan `00:00 - 04:59 WIB` (`peakNightIndigoAmber` Night Graphite + Muted Brass):** Gradien `#161B22` ke `#1B222C` (judul `#FFFFFF` kontras `16.01:1`, lencana `#D4A857`, CTA `#C89B54` berteks `#111315` kontras `7.33:1`).
3. **Darurat SOS Aktif (`activeSosCrimson`):** Gradien `#B91C1C` ke `#DC2626` (judul `#FFFFFF`, CTA `#FFFFFF` berteks `#991B1B` kontras `8.31:1`).

**Hierarki Radius Proporsional (Nihil `StadiumBorder` pada Kontrol Standar):**
- `radiusChip = 10 dp`: `StatusBadge`, `Chip`, dan lencana dalam Hero Card.
- `radiusControl = 12 dp`: `FilledButton`, `OutlinedButton`, `TextButton`, `SegmentedButton`, `TextField`, `SnackBar`, dan pintasan cepat `V3QuickActionPillRow`.
- `radiusBento = 16 dp`: `V3BentoMetricTile` dan pembungkus konsentris `SegmentedButton` (`12 dp + 4 dp padding = 16 dp`).
- `radiusCard = 18 dp`: Kartu utama, `V3AmbientHeroCard`, `CompactSosEmergencyBar`, dan `Dialog`.
- `radiusSheet = 24 dp`: Sudut atas `BottomSheet` (termasuk lembar SOS 2-Tier, `SiteQuickSwitcherSheet`, dan `SiteOperationalSettingsSheet`).
- `radiusFull = 999 dp`: Dibatasi khusus untuk `V3FloatingPillDock`, tombol bulat tahan 3 detik `SosHoldButton`, avatar/titik status, dan pegangan geser lembaran bawah.

### 4.2 Arsitektur Navigasi Natural (Pilar 2: Expanding Pill Dock & Real `GoRouter` Routes)

PR #63 mengganti tab ke-4 menjadi **`Profil`** (`Beranda | Peta | Jadwal | Profil`) dengan **Expanding Pill Dock** (`200 ms`, `Curves.easeOutCubic`): tab aktif menampilkan **Ikon + Label Penuh** tanpa pemotongan teks pada ponsel `360 dp`, sementara tab nonaktif menampilkan ikon terpusat berarea sentuh `>= 48x48 dp` dilengkapi `Semantics` dan `Tooltip`.

Seluruh sub-halaman palsu `_HomeSubView` dan bilah `"Kembali ke Beranda"` dihapus total dan diganti route `GoRouter` asli dengan tombol kembali standar:
- `/reports`, `/reports?tab=incidents`, `/reports?tab=sos`, `/reports?tab=empty-house` (`ReportsHubScreen`, `showAppBar: true`)
- `/admin/audit` dan `/admin/audit/:checkinId` (`AdminAuditListScreen` & `AdminAuditDetailScreen`, dijaga RBAC Admin)
- `/admin/compliance` (`ComplianceDashboardScreen`, dijaga RBAC Admin)
- `/admin/site-management` (`SiteMembersSettingsScreen` + `SiteOperationalSettingsSheet`, dijaga RBAC Admin)
- `/sos/:sosId` (`SosDetailTrackerScreen`)

`RoleShell` dibungkus `PopScope` sehingga menekan tombol Kembali perangkat di tab `Peta`, `Jadwal`, atau `Profil` selalu mengembalikan pengguna ke tab `Beranda` terlebih dahulu sebelum keluar dari aplikasi.

---

## Bab 5: Penjelasan Fitur Inti & Alur Operasional End-to-End

### 5.1 Autentikasi, Wilayah Utama Default, Quick Switcher & Tab Profil Seragam
Pengguna masuk dengan Email dan Kata Sandi melalui Supabase Auth. Saat memiliki dua atau lebih wilayah aktif tanpa wilayah utama, `SiteOnboardingScreen` yang telah diperbarui menampilkan daftar **`Wilayah Anda`** di posisi paling atas lengkap dengan lencana peran, kotak centang **`Jadikan sebagai Wilayah Utama saat membuka aplikasi`**, pilihan `Gabung Wilayah` / `Buat Wilayah Baru`, dan tombol `Keluar dari Akun` di bagian bawah.

Di dalam `RoleShell`, mengetuk nama wilayah pada header AppBar (berikon `Icons.keyboard_arrow_down_rounded`) langsung membuka **`SiteQuickSwitcherSheet`** untuk berpindah wilayah aktif 1 ketuk, menetapkan atau melepas tanda **`Wilayah Utama`**, atau membuka halaman `/onboarding` (dengan tombol kembali yang tetap aktif). Tab **`Profil`** kini seragam untuk Warga, Petugas, dan Admin dalam 4 bagian terstruktur:
1. **Profil Pribadi** (edit Nama Lengkap, Nomor WhatsApp, Alamat Unit, kini juga tersedia bagi Admin).
2. **Wilayah & Tampilan** (wilayah aktif, kode undangan, akses cepat `Kelola Anggota & Pengaturan Wilayah` bagi Admin, serta pengatur tema Sistem/Terang/Gelap).
3. **Pintasan Layanan & Pengawasan** (pintasan route asli ke `/reports`, `/reports?tab=sos`, dan khusus Admin ke `/admin/audit` serta `/admin/compliance`).
4. **Diagnostik Notifikasi Darurat & Aksi Akun** (uji saluran alarm lokal, keluar akun, dan hapus akun permanen).

### 5.2 Eskalasi Peran Proporsional di Beranda (`SharedTimelineHomeScreen`)
- **Beranda Warga (`resident`):** (1) `V3AmbientHeroCard` status keamanan -> (2) Kartu penuh **`Bantuan Darurat Wilayah`** (`SosEmergencyTriggerCard` dengan pemilih 2-Tier + 5 kategori + tombol bulat tahan 3 detik) -> (3) Dua ubin besar **`Laporan Lingkungan`** (`/reports?tab=incidents`) dan **`Titip Rumah / Mudik`** (`/reports?tab=empty-house`) -> (4) Lini Masa Ronde Wilayah yang dapat diketuk (berpindah ke tab `Peta`) serta kartu `Laporan Lingkungan Terbaru` yang seluruhnya dapat diketuk tanpa kartu mati, ditambah tombol `+ Buat Laporan`.
- **Beranda Petugas (`officer`):** (1) `V3AmbientHeroCard` shift aktif (`Pindai Pos Terdekat` 1 ibu jari, atau kartu status di luar jam shift) -> (2) Bar ringkas 1 baris **`Panggilan Darurat SOS`** (`CompactSosEmergencyBar`, mengetuk **`Picu SOS`** membuka Modal Bottom Sheet SOS 2-Tier Tahan 3 Detik) -> (3) Dua ubin **`Laporan & Titip Rumah`** (`/reports` dengan jumlah laporan terbuka + rumah pantauan) dan **`Buku Mutasi`** (langsung membuka tab `Jadwal` pada bagian `HandoverBookView`) -> (4) Daftar pos ronde aktif / status antrean offline + tombol `+ Buat Laporan`.
- **Beranda Admin (`admin`):** (1) `V3AmbientHeroCard` pengawasan wilayah (`Buka Tabel Audit Lengkap` -> `/admin/audit`) -> (2) **`CompactSosEmergencyBar`** (`Picu SOS` -> Modal Bottom Sheet SOS 2-Tier) -> (3) Kartu akses utama **`Antrean Audit Pos`** (`/admin/audit`), **`Laporan & Titip Rumah`** (`/reports`), dan **`Kepatuhan & Ekspor`** (`/admin/compliance`), ditambah banner **`Menunggu Persetujuan`** saat ada permohonan anggota baru (`/admin/site-management`) atau pengajuan Titip Rumah (`/reports?tab=empty-house` plus tombol `Tolak` / `Setujui` langsung) -> (4) Grafik batang kepatuhan ronde (`V3RoundBarChart`) dan Lini Masa Ronde Wilayah yang dapat diketuk menuju `/admin/audit`.

### 5.3 Peta Patroli OSM, Poster QR & Check-In Forensik Dual-GPS Offline-First
Alur pemetaan OpenStreetMap (`flutter_map`), pembuatan poster QR bertanda tangan `RD1|...|HMAC`, pencabutan `qr_token_version`, pemindaian QR + kamera bukti langsung tanpa galeri, perekaman Dual-GPS + EXIF pra-kompresi + hash `SHA-256`, fallback stiker QR rusak (`QR_BYPASSED_DAMAGED`), penegakan shift aktif (`0009`), serta penyimpanan antrean offline SQLite FIFO (`monotonic_delta_ms`) berjalan konsisten di seluruh perangkat. Evaluasi Lapis 1 otomatis dan Audit Manual Lapis 2 Admin (`AdminAuditListScreen` + `AdminAuditDetailScreen` pada `/admin/audit` dan `/admin/audit/:checkinId`) mencatat seluruh override pada `checkin_audit_logs`.

### 5.4 Jadwal Regu Kolektif, Tukar Jaga & Buku Mutasi
`ScheduleHubScreen` memadukan `table_calendar` dengan penyusun jadwal otomatis `8 Jam x 3 Shift` (ronde normal 2 jam dan jam rawan `00:00 - 04:59 WIB` 1 jam), tukar jaga peer-to-peer atomik (`accept_shift_swap`, kedaluwarsa H-3 jam), serta Buku Mutasi serah terima yang kini dapat diakses langsung dari ubin **`Buku Mutasi`** di Beranda Petugas melalui `scheduleHubSectionProvider`. Pembungkus `SegmentedButton` pada `ScheduleHubScreen` dan `ReportsHubScreen` menggunakan radius konsentris `radiusBento` (`16 dp`) dan `radiusControl` (`12 dp`).

### 5.5 Darurat SOS 2-Tier, Resolusi GPS Andal & Pemisahan UX Pelapor Staf vs Responden
Baik kartu inline Warga maupun Modal Bottom Sheet Petugas/Admin menggunakan komponen terpadu `SosEmergencyTriggerCard` yang selalu menyelesaikan koordinat melalui `resolveReliableSosCoordinates` dan memformat catatan lokasi dengan `LocationService.formatSosAddressNoteWithGpsStatus` sebelum membuka `SosDetailTrackerScreen`.

Pada `SosDetailTrackerScreen` (melalui `SosTrackerActionPanel`), UX pelapor dan responden dipisahkan tegas:
- **Staf yang Memicu SOS Sendiri (`role.isStaff && sos.reporterId == currentUserId`):** Melihat kartu status menunggu respons rekan jaga, tombol **`Batalkan (Salah Pencet)`**, opsi **`Siarkan ke Warga 200 m`**, serta kartu terpisah **`Penanganan Mandiri (Cadangan)`** (`Tangani / Selesaikan Sendiri`), tanpa menampilkan tombol responden primer (`Tanggapi & Menuju Lokasi`, `Tandai Saya Sudah di Lokasi`, `Selesaikan SOS`).
- **Rekan Petugas / Admin Penanggap (`role.isStaff && sos.reporterId != currentUserId`):** Melihat tombol aksi responden lengkap (`Tanggapi & Menuju Lokasi` -> `Tandai Saya Sudah di Lokasi` -> `Selesaikan SOS`, plus `Siarkan ke Warga 200 m`).

### 5.6 Laporan Lingkungan Anonim, Paritas Titip Rumah Staf & Ekspor Kepatuhan
- **Laporan Lingkungan:** Mode anonim (`Sembunyikan Nama Saya`) tetap dilindungi view `incident_reports_feed` dan wajib foto bukti saat penutupan laporan.
- **Paritas Titip Rumah (`EmptyHouseListView`):** Selain menyaring seluruh pantauan wilayah (`Semua`, `Perlu Persetujuan`, `Pantauan Aktif`), Petugas dan Admin kini juga memiliki tombol **`Ajukan Titip Rumah`** untuk menitipkan rumah pribadi mereka saat mudik atau bepergian.
- **Kepatuhan & Ekspor (`/admin/compliance`):** Admin meninjau tren kepatuhan ronde dan mengekspor laporan CSV Lengkap atau PDF Ringkas melalui rute mandiri yang terintegrasi dengan tombol kembali OS.

---

## Bab 6: Dokumentasi Visual (Placeholder Video Demo & Screenshot Aplikasi)

Seluruh berkas media diletakkan pada direktori [`docs/media/`](docs/media/README.md) (lihat [`docs/media/README.md`](docs/media/README.md) untuk tabel inventaris lengkap dan standar resolusi tangkapan layar).

### 6.1 Placeholder Video Demo Aplikasi (4 Video)

| No | Judul Video Demo | Tautan Hosting (Placeholder) | Path Lokal Opsional | Durasi Disarankan | Skenario Rekaman Utama |
| :---: | :--- | :--- | :--- | :---: | :--- |
| 1 | **Demo End-to-End Multi-Wilayah & 3 Peran** | `[PLACEHOLDER_LINK_YOUTUBE_ATAU_GDRIVE_VIDEO_01]` | `docs/media/videos/01-demo-end-to-end.mp4` | 3 hingga 4 menit | Login `admin.demo` (pengawasan, audit & jadwal), pindah akun `petugas.demo` (patroli & Buku Mutasi), lalu `warga.demo` (status keamanan, laporan anonim, dan Titip Rumah). |
| 2 | **Demo Check-In Forensik, Bypass QR & Antrean Offline** | `[PLACEHOLDER_LINK_YOUTUBE_ATAU_GDRIVE_VIDEO_02]` | `docs/media/videos/02-demo-forensic-checkin-offline.mp4` | 2 hingga 3 menit | Pindai poster QR `POS-01` dengan kamera langsung, aktifkan Mode Pesawat untuk check-in offline (`SQLite`), aktifkan sinyal kembali untuk sinkronisasi otomatis, lalu buka `/admin/audit` untuk Override Manual Admin. |
| 3 | **Demo Darurat SOS 2-Tier & Sirene Fisik `USAGE_ALARM`** | `[PLACEHOLDER_LINK_YOUTUBE_ATAU_GDRIVE_VIDEO_03]` | `docs/media/videos/03-demo-sos-physical-alarm.mp4` | 2 hingga 3 menit | Dua HP fisik (Warga dan Petugas, layar Petugas terkunci). Warga menahan tombol SOS 3 detik (Tier 2 Massal 200 m), sirene fisik berbunyi di HP Petugas, Petugas mengetuk notifikasi, melacak peta, dan menyelesaikan SOS dengan foto bukti; tunjukkan juga SOS staf lewat Modal Sheet (`Batalkan (Salah Pencet)`). |
| 4 | **Demo Pembaruan UX Natural Nav, Wilayah Utama & Warm Pine-Slate (PR #63)** | `[PLACEHOLDER_LINK_YOUTUBE_ATAU_GDRIVE_VIDEO_04]` | `docs/media/videos/04-demo-ux-warm-slate-nav.mp4` | 2 hingga 3 menit | Cold start akun multi-wilayah ke `SiteOnboardingScreen` (centang Wilayah Utama), auto-enter saat restart, pindah wilayah via `SiteQuickSwitcherSheet`, navigasi Expanding Pill Dock 4 tab (`Beranda | Peta | Jadwal | Profil`), tombol Kembali `PopScope`, perbandingan tema Light/Dark Warm Pine-Slate, serta Modal Bottom Sheet SOS Petugas/Admin. |

### 6.2 Placeholder Screenshot Aplikasi (16 Tangkapan Terstruktur)

#### 1. Login & Onboarding Wilayah
![Placeholder 01: Login dan Onboarding Wilayah](docs/media/screenshots/01-login-dan-onboarding-wilayah.png)
- **Layar yang diambil:** `LoginScreen` dan `SiteOnboardingScreen` yang telah diperbarui (`Wilayah Anda` di atas, tombol keluar di bawah).
- **Peran / Akun demo:** Akun multi-wilayah atau akun baru sebelum menetapkan wilayah utama.
- **Mode tema:** Mode Terang Warm Alabaster (`#F8F9FA`).
- **Elemen penting yang harus terlihat:** Form Login, daftar `Wilayah Anda`, kotak centang `Jadikan sebagai Wilayah Utama`, serta aksi `Gabung Wilayah` dan `Buat Wilayah Baru`.

#### 2. Beranda Warga & Kartu Penuh SOS 2-Tier
![Placeholder 02: Beranda Warga dan SOS 2-Tier](docs/media/screenshots/02-beranda-warga-dan-sos-2-tier.png)
- **Layar yang diambil:** `SharedTimelineHomeScreen` peran Warga.
- **Peran / Akun demo:** `warga.demo@rondadigital.test` (`resident`).
- **Mode tema:** Mode Terang Warm Alabaster (`#F8F9FA`).
- **Elemen penting yang harus terlihat:** Deep Pine-Slate Hero, kartu penuh **Bantuan Darurat Wilayah** dengan pemilih 2-Tier + tombol bulat tahan 3 detik, ubin **`Laporan Lingkungan`** & **`Titip Rumah / Mudik`**, serta kartu laporan terbaru yang dapat diketuk.

#### 3. Beranda Petugas (Shift Malam Aktif)
![Placeholder 03: Beranda Petugas Shift Aktif](docs/media/screenshots/03-beranda-petugas-shift-aktif.png)
- **Layar yang diambil:** `SharedTimelineHomeScreen` peran Petugas saat shift aktif.
- **Peran / Akun demo:** `petugas.demo@rondadigital.test` (`officer`).
- **Mode tema:** Mode Gelap Warm Graphite (`#111315`).
- **Elemen penting yang harus terlihat:** Night Graphite + Muted Brass Hero dengan CTA **`Pindai Pos Terdekat`**, bar ringkas **`Panggilan Darurat SOS`** (`Picu SOS`), ubin **`Laporan & Titip Rumah`** & **`Buku Mutasi`**, serta checklist pos ronde aktif.

#### 4. Peta Pos Patroli Interaktif & Poster QR Siap Cetak
![Placeholder 04: Peta Pos Patroli dan Poster QR](docs/media/screenshots/04-peta-pos-patroli-dan-poster-qr.png)
- **Layar yang diambil:** `PatrolMapScreen` + `CheckpointQrPosterSheet`.
- **Peran / Akun demo:** `admin.demo@rondadigital.test` (`admin`).
- **Mode tema:** Mode Terang Warm Alabaster (`#F8F9FA`).
- **Elemen penting yang harus terlihat:** Kanvas OpenStreetMap menampilkan pin pos `POS-01..POS-03`, lingkaran radius geofence `30 m`, dan pratinjau poster QR `RD1|...` dengan aksi ekspor dan regenerasi token.

#### 5. Pemindai QR Pos & Kamera Bukti Forensik Langsung
![Placeholder 05: Scan QR dan Kamera Forensik](docs/media/screenshots/05-scan-qr-dan-kamera-forensik.png)
- **Layar yang diambil:** `QrScanScreen` dan `ForensicCameraScreen` / `CheckinConfirmSheet`.
- **Peran / Akun demo:** `petugas.demo@rondadigital.test` (`officer`).
- **Mode tema:** Mode Gelap Warm Graphite (`#111315`).
- **Elemen penting yang harus terlihat:** Viewfinder QR + senter, fallback stiker QR rusak, HUD GPS live, serta strip metadata `JetBrains Mono` (`Koordinat`, `Jarak`, `Akurasi`, `SHA-256`).

#### 6. Antrean Offline Tanpa Sinyal & Rekonsiliasi Sinkronisasi
![Placeholder 06: Antrean Offline Sinkronisasi](docs/media/screenshots/06-antrean-offline-sinkronisasi.png)
- **Layar yang diambil:** Banner antrean offline di Beranda Petugas dan `OfflineQueueSheet`.
- **Peran / Akun demo:** `petugas.demo@rondadigital.test` (`officer`).
- **Mode tema:** Mode Gelap Warm Graphite (`#111315`).
- **Elemen penting yang harus terlihat:** Indikator jumlah check-in tersimpan tanpa sinyal, daftar antrean SQLite dengan waktu lokal, dan tombol **`Sinkronkan Sekarang`**.

#### 7. Pelacak Darurat SOS Real-Time (Responden & Pelapor Staf Mandiri)
![Placeholder 07: Pelacak SOS Real-Time dan Alarm](docs/media/screenshots/07-pelacak-sos-realtime-dan-alarm.png)
- **Layar yang diambil:** `SosDetailTrackerScreen` dengan `SosTrackerActionPanel`.
- **Peran / Akun demo:** `petugas.demo@rondadigital.test` (`officer`) menanggapi SOS warga, plus perbandingan ketika staf memicu SOS sendiri (`Batalkan (Salah Pencet)`).
- **Mode tema:** Mode Gelap Warm Graphite (`#111315`).
- **Elemen penting yang harus terlihat:** Hero merah darurat + timer SLA, `SosTrackerMapCard` (pin kejadian, posisi responden, radius `200 m`), kronologi forensik, dan panel aksi peran yang terpisah rapi.

#### 8. Jadwal Regu (`table_calendar`) & Tukar Jaga Peer-to-Peer
![Placeholder 08: Jadwal Regu dan Tukar Jaga](docs/media/screenshots/08-jadwal-regu-dan-tukar-jaga.png)
- **Layar yang diambil:** `ScheduleCalendarView` dan `ShiftSwapRequestSheet`.
- **Peran / Akun demo:** `petugas.demo@rondadigital.test` (`officer`) atau `admin.demo@rondadigital.test` (`admin`).
- **Mode tema:** Mode Terang Warm Alabaster (`#F8F9FA`).
- **Elemen penting yang harus terlihat:** `SegmentedButton` berbingkai konsentris `radiusBento`/`radiusControl`, kalender `table_calendar`, daftar shift aktif, dan lembar pengajuan **Tukar Jaga**.

#### 9. Buku Mutasi Serah Terima Shift
![Placeholder 09: Buku Mutasi Serah Terima](docs/media/screenshots/09-buku-mutasi-serah-terima.png)
- **Layar yang diambil:** `HandoverBookView` (dibuka langsung lewat ubin `Buku Mutasi` di Beranda Petugas).
- **Peran / Akun demo:** `petugas.demo@rondadigital.test` (`officer`).
- **Mode tema:** Mode Gelap Warm Graphite (`#111315`).
- **Elemen penting yang harus terlihat:** Catatan serah terima tersemat, tombol **`Konfirmasi Terima Shift`**, kondisi aset, dan tombol buat catatan mutasi baru.

#### 10. Laporan Lingkungan Anonim & Titip Rumah (Termasuk `Ajukan Titip Rumah` Staf)
![Placeholder 10: Laporan Lingkungan Anonim dan Titip Rumah](docs/media/screenshots/10-laporan-lingkungan-anonim-dan-titip-rumah.png)
- **Layar yang diambil:** Rute mandiri `/reports` (`ReportsHubScreen` dengan `AppBar` kembali) pada tab `Laporan` dan `Titip Rumah`.
- **Peran / Akun demo:** `warga.demo@rondadigital.test` (`resident`) dan `petugas.demo@rondadigital.test` (`officer`).
- **Mode tema:** Mode Terang Warm Alabaster (`#F8F9FA`).
- **Elemen penting yang harus terlihat:** Label `Warga (Anonim)`, filter status staf (`Semua`, `Perlu Persetujuan`, `Pantauan Aktif`), dan tombol **`Ajukan Titip Rumah`** yang kini tersedia juga untuk Petugas dan Admin.

#### 11. Antrean Audit Lapis 2 & Detail Override Forensik Admin (`/admin/audit`)
![Placeholder 11: Audit Forensik Admin dan Override](docs/media/screenshots/11-audit-forensik-admin-dan-override.png)
- **Layar yang diambil:** Rute mandiri `/admin/audit` (`AdminAuditListScreen` dengan `AppBar`) dan `/admin/audit/:checkinId` (`AdminAuditDetailScreen`).
- **Peran / Akun demo:** `admin.demo@rondadigital.test` (`admin`).
- **Mode tema:** Mode Terang Warm Alabaster (`#F8F9FA`).
- **Elemen penting yang harus terlihat:** Tombol kembali native (tanpa bilah palsu `"Kembali ke Beranda"`), foto bukti zoomable, mini-map pos vs GPS, tabel forensik `JetBrains Mono`, serta tombol **`Tolak Manual`** dan **`Setujui Manual`**.

#### 12. Dasbor Kepatuhan Ronde & Ekspor Rekap CSV/PDF (`/admin/compliance`)
![Placeholder 12: Dasbor Kepatuhan dan Ekspor PDF CSV](docs/media/screenshots/12-dasbor-kepatuhan-dan-ekspor-pdf-csv.png)
- **Layar yang diambil:** Rute mandiri `/admin/compliance` (`ComplianceDashboardScreen` dengan `AppBar`) dan `ExportReportSheet`.
- **Peran / Akun demo:** `admin.demo@rondadigital.test` (`admin`).
- **Mode tema:** Mode Terang Warm Alabaster (`#F8F9FA`).
- **Elemen penting yang harus terlihat:** Pemilih periode laporan, grafik kepatuhan ronde 2j vs 1j, dan tombol ekspor **CSV** serta **PDF Ringkas**.

#### 13. Perbandingan Tema Light & Dark Warm Pine-Slate serta Expanding Pill Dock
![Placeholder 13: Perbandingan Light Dark Warm Pine-Slate dan Expanding Pill Dock](docs/media/screenshots/13-perbandingan-light-dark-warm-pine-slate-dock.png)
- **Layar yang diambil:** Tangkapan berdampingan Mode Terang (`#F8F9FA` + Deep Pine-Slate `#1E3A3A`) dan Mode Gelap (`#111315` Warm Graphite + `#181B1F`) pada lebar layar `360 dp` / `390 dp`.
- **Peran / Akun demo:** `warga.demo@rondadigital.test` atau `admin.demo@rondadigital.test`.
- **Mode tema:** Keduanya (Light & Dark berdampingan).
- **Elemen penting yang harus terlihat:** Expanding Pill Dock 4 tab (`Beranda | Peta | Jadwal | Profil`) dengan label teks penuh tanpa terpotong pada tab aktif, ikon rapi pada tab nonaktif, serta hierarki radius proporsional (`10/12/16/18/24/999`).

#### 14. Quick Switcher Header & Lencana Wilayah Utama Default
![Placeholder 14: Quick Switcher dan Wilayah Utama Default](docs/media/screenshots/14-quick-switcher-dan-wilayah-utama-default.png)
- **Layar yang diambil:** `SiteQuickSwitcherSheet` yang dibuka dari tombol judul wilayah berikon panah bawah pada header `RoleShell`.
- **Peran / Akun demo:** Akun dengan minimal 2 wilayah aktif.
- **Mode tema:** Mode Terang Warm Alabaster (`#F8F9FA`).
- **Elemen penting yang harus terlihat:** Daftar wilayah aktif beserta lencana peran, penanda **`Wilayah Utama`**, aksi atur/lepas default, dan tombol menuju `/onboarding` untuk gabung atau buat wilayah baru.

#### 15. Eskalasi Beranda Staf (Petugas & Admin) + Modal Bottom Sheet SOS 2-Tier
![Placeholder 15: Eskalasi Beranda Staf dan Sheet SOS](docs/media/screenshots/15-eskalasi-beranda-staf-dan-sheet-sos.png)
- **Layar yang diambil:** Beranda Admin (kartu `Antrean Audit Pos`, `Laporan & Titip Rumah`, `Kepatuhan & Ekspor`, dan banner `Menunggu Persetujuan`) berdampingan dengan Modal Bottom Sheet `showSosEmergencyTriggerSheet` yang terbuka setelah mengetuk **`Picu SOS`**.
- **Peran / Akun demo:** `admin.demo@rondadigital.test` (`admin`) / `petugas.demo@rondadigital.test` (`officer`).
- **Mode tema:** Mode Terang & Mode Gelap.
- **Elemen penting yang harus terlihat:** Bar ringkas 1 baris `Panggilan Darurat SOS`, sudut atas sheet `24 dp`, pemilih 2-Tier (`1. Darurat Petugas Jaga` & `2. Darurat Massal Radius 200 m`), 5 chip kategori, dan tombol bulat merah tahan 3 detik.

#### 16. Tab `Profil` 4-Bagian Seragam & Rute `/admin/site-management`
![Placeholder 16: Tab Profil Seragam dan Kelola Wilayah](docs/media/screenshots/16-tab-profil-seragam-dan-kelola-wilayah.png)
- **Layar yang diambil:** `UnifiedProfileTab` (tab ke-4 `Profil` pada peran Admin) dan halaman `/admin/site-management` (`SiteMembersSettingsScreen` + `SiteOperationalSettingsSheet`).
- **Peran / Akun demo:** `admin.demo@rondadigital.test` (`admin`).
- **Mode tema:** Mode Terang Warm Alabaster (`#F8F9FA`).
- **Elemen penting yang harus terlihat:** Form edit Profil Pribadi Admin (Nama, WhatsApp, Alamat Unit), bagian Wilayah & Tampilan, Pintasan Layanan & Pengawasan, Diagnostik Notifikasi Darurat, serta halaman kelola anggota dan sheet pengaturan operasional wilayah.

---

## Bab 7: Hasil Pengujian Otomatis, Akun Demo Siap Pakai & Panduan Menjalankan di HP Fisik

### 7.1 Hasil Verifikasi Otomatis (Branch `feat/ux-natural-nav-and-warm-slate`, PR #63)

| Pemeriksaan | Perintah | Hasil pada PR #63 (`7d23cac`) |
| :--- | :--- | :--- |
| Analisis Statis Dart/Flutter | `flutter analyze --no-pub` | **Lulus (0 errors, 0 warnings, 0 infos)** |
| Pengujian Unit & Widget Otomatis | `flutter test --timeout=30s` | **240 / 240 pengujian lulus (100%), 0 leaked timers** |
| Pengujian Baru Fase 15 | `ux_natural_nav_and_role_escalation_test.dart`, `auth_onboarding_test.dart`, `theme_and_shared_test.dart` | Verifikasi cold start multi-wilayah + SQLite v3, `SiteQuickSwitcherSheet`, Expanding Pill Dock `360 dp` Light/Dark, `PopScope`, route asli `/reports` & `/admin/*`, Beranda Eskalasi Proporsional, Modal Bottom Sheet SOS 2-Tier + GPS aktif `resolveReliableSosCoordinates`, Staf `Ajukan Titip Rumah`, serta UX pelapor SOS mandiri vs responden. |
| Modularitas & Kebersihan Presentasi | Pemeriksaan jumlah baris & regex antislop | Seluruh file presentasi yang diubah/ditambahkan pada PR #63 mematuhi batas modularitas (`<= 350` baris), bebas em/en dash (`U+2014` / `U+2013`), dan bebas emoji dekoratif. |

### 7.2 Akun Demo Siap Pakai (`DEMO2026`)

Skrip `ronda_app/supabase/seed/demo_seed.sql` menyiapkan **Wilayah Uji Coba RT 01 (Demo)** (kode undangan **`DEMO2026`**), 3 pos patroli (`POS-01`, `POS-02`, `POS-03`), 3 template shift 8 jam (`Shift Pagi`, `Shift Sore`, `Shift Malam`), jadwal regu aktif hari ini dan besok, 1 catatan Buku Mutasi belum dibaca, serta 6 akun pengujian RFC 2606 `.test`:

| Peran | Email | Kata Sandi | Nama Tampilan | Unit / Pos |
| :--- | :--- | :---: | :--- | :--- |
| `admin` | `admin.demo@rondadigital.test` | `RondaDemo123!` | Admin Demo | Sekretariat RT 01 |
| `officer` | `petugas.demo@rondadigital.test` | `RondaDemo123!` | Petugas Demo | Pos Kamling Utama |
| `officer` | `petugas2.demo@rondadigital.test` | `RondaDemo123!` | Petugas Demo 2 | Pos Gerbang Utama |
| `officer` | `petugas3.demo@rondadigital.test` | `RondaDemo123!` | Petugas Demo 3 | Pos Simpang Blok B |
| `officer` | `petugas4.demo@rondadigital.test` | `RondaDemo123!` | Petugas Demo 4 | Pos Taman Belakang |
| `resident` | `warga.demo@rondadigital.test` | `RondaDemo123!` | Warga Demo | Blok A No. 12 |

Gunakan `ronda_app/supabase/seed/demo_cleanup.sql` untuk membersihkan data uji coba sebelum rilis produksi.

### 7.3 Panduan Menjalankan di HP Fisik & Promosi Laporan Pasca-Merge PR #63

1. **Siapkan Konfigurasi Lokal (Gitignored):**
   - Salin `ronda_app/.env.example` menjadi `ronda_app/.env.local` dan isi `SUPABASE_URL` serta `SUPABASE_ANON_KEY`.
   - Tempatkan `google-services.json` Firebase Android pada `ronda_app/android/app/google-services.json`.
2. **Pastikan Migrasi `0001..0011` & Edge Functions Aktif:**
   - Migrasi `0011_profile_default_site.sql` bersifat aditif dan sudah diterapkan pada proyek Supabase `mycdwryuxtapcaxpvxas`. Pada proyek Supabase baru, jalankan seluruh migrasi `0001..0011` berurutan (`supabase db push`) serta deploy `dispatch-sos-alert` dan `escalate-stale-sos`.
3. **Jalankan di HP Android Fisik:**
   ```powershell
   cd ronda_app
   flutter pub get
   flutter run --dart-define-from-file=.env.local
   ```
4. **Build APK Rilis Split-ABI (`arm64-v8a`):**
   ```powershell
   cd ronda_app
   flutter build apk --release --split-per-abi --tree-shake-icons --dart-define-from-file=.env.local
   ```
5. **Promosi Laporan Pasca-Merge PR #63 ke `main` (1 Langkah):**
   Begitu PR #63 (`feat/ux-natural-nav-and-warm-slate`) di-merge ke `main`, ganti `ronda_app/LAPORAN.md` dengan versi laporan ini agar laporan utama langsung sinkron tanpa perlu menyusun ulang:
   ```powershell
   Copy-Item ronda_app/LAPORAN_UX_WARM_SLATE.md ronda_app/LAPORAN.md -Force
   ```
