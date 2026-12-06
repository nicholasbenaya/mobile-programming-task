# Laporan Proyek Akhir: RondaDigital

**Sistem Patroli Keamanan Lingkungan, Verifikasi Forensik, dan Darurat SOS Multi-Wilayah Berbasis Flutter & Supabase**

> [!NOTE]
> **Status Branch Laporan:** Laporan ini mendokumentasikan kondisi aktual aplikasi **RondaDigital** (`ronda_app/`) pada branch **`main`**. Varian ini menggunakan tema **System Black & White V3** (`#FFFFFF` Light / `#000000` Dark OLED), navigasi 4 tab seragam (`Beranda | Peta | Jadwal | Wilayah`), **10 migrasi SQL (`0001..0010`)**, basis data lokal **SQLite skema v2**, serta terverifikasi lulus **`flutter analyze` (0 issues)** dan **`223/223` automated tests**. Untuk pratinjau revisi UX & tema Warm Pine-Slate pada PR #63 (`feat/ux-natural-nav-and-warm-slate`), lihat [`LAPORAN_UX_WARM_SLATE.md`](LAPORAN_UX_WARM_SLATE.md).

## Identitas Proyek & Tim Pengembang

| Informasi | Keterangan |
| :--- | :--- |
| **Nama Produk** | **RondaDigital** (Direktori aktif: `ronda_app/`) |
| **Mata Kuliah / Institusi** | Pemrograman Bergerak, Departemen Teknik Komputer, Institut Teknologi Sepuluh Nopember (ITS) |
| **Kelompok** | Kelompok 4 |
| **Platform Target** | Flutter Mobile (Android utama, kompatibel iOS) |
| **Backend & Push** | Supabase (PostgreSQL + RLS + Auth + Storage + Realtime + Edge Functions) dan Firebase Cloud Messaging (FCM HTTP v1) |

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

Pengelolaan keamanan lingkungan pada tingkat RT/RW, desa, perumahan, klaster, maupun fasilitas lokal di Indonesia masih sering mengandalkan buku catatan kertas, lembar tanda tangan pos, serta grup pesan instan yang terpisah-pisah. Kondisi tersebut memunculkan empat celah operasional utama:

1. **Patroli tidak terverifikasi:** Petugas jaga atau anggota ronda dapat melewati pos patroli atau memalsukan kehadiran apabila bukti patroli hanya berupa tanda tangan manual atau foto kiriman chat tanpa metadata lokasi dan waktu yang dapat diaudit.
2. **Kerentanan stiker QR statis biasa:** Stiker QR biasa yang ditempel di pos dapat difoto satu kali lalu dipindai dari rumah atau pos jaga tanpa petugas benar-benar mendatangi lokasi fisik pos.
3. **Jadwal jaga dan serah terima yang terpecah:** Rotasi shift, tukar jaga antar-rekan, dan catatan buku mutasi tersebar di percakapan chat sehingga sering terjadi kekosongan regu jaga atau hilangnya informasi kejadian dari shift sebelumnya.
4. **Respons darurat yang lambat dan laporan tanpa pelacakan:** Warga tidak memiliki kanal panggilan darurat yang mampu membunyikan alarm di ponsel petugas jaga ketika layar terkunci, sementara laporan gangguan fasilitas dan permintaan pantauan rumah kosong saat mudik tidak memiliki jejak status penanganan maupun perlindungan privasi.

### 1.2 Solusi Strategis RondaDigital

**RondaDigital** dibangun sebagai aplikasi seluler **multi-tenant** siap pakai yang memungkinkan setiap desa, RT/RW, perumahan, klaster, atau fasilitas mengelola keamanan lingkungannya secara mandiri tanpa perubahan kode sumber maupun perangkat keras khusus berbiaya tinggi.

Empat pilar solusi yang diterapkan dalam RondaDigital meliputi:

1. **Isolasi Multi-Wilayah di Tingkat Basis Data (`site_id` RLS):** Satu akun pengguna dapat bergabung ke beberapa wilayah sekaligus dengan peran berbeda di tiap wilayah, sementara seluruh data patroli, bukti foto, jadwal, dan rumah kosong terisolasi ketat oleh PostgreSQL Row-Level Security (RLS).
2. **Check-In Forensik Anti-Manipulasi dengan Verifikasi Ganda:** Setiap check-in menggabungkan pemindaian QR bertanda tangan kriptografi (`RD1|...|HMAC`), pengecekan jarak geofence Haversine, deteksi lokasi palsu (`isMocked`), pengambilan foto kamera langsung (galeri diblokir), ekstraksi metadata EXIF pra-kompresi, serta hash integritas `SHA-256`. Evaluasi otomatis Lapis 1 dijalankan di sisi server dan dilengkapi audit manual Lapis 2 oleh Admin Wilayah untuk mengatasi *false positive* GPS akibat hujan atau bangunan rapat.
3. **Operasional Offline-First di Area Tanpa Sinyal:** Saat petugas berada di gang sempit atau area desa tanpa sinyal internet, check-in beserta foto dan waktu monotonik (`monotonic_delta_ms`) disimpan di SQLite lokal (`sqflite`) dengan kunci idempoten `client_event_id` (UUID), lalu disinkronkan otomatis begitu koneksi kembali.
4. **Darurat SOS 2-Tier dengan Sirene Fisik `USAGE_ALARM`:** Panggilan darurat dipicu dengan menahan tombol selama 3 detik (mencegah salah tekan), memilih tingkat **Darurat Petugas Jaga** atau **Darurat Massal Radius 200 m**, mengunci koordinat GPS aktif melalui `resolveReliableSosCoordinates`, serta mengirimkan notifikasi prioritas tinggi FCM HTTP v1 pada saluran Android `rondadigital_sos_alarm_v2` dan memutar sirene fisik `AudioAttributes.USAGE_ALARM`.

---

## Bab 2: Model Multi-Tenant (`site_id` RLS) & Matriks Hak Akses (RBAC)

### 2.1 Arsitektur Multi-Tenant Berbasis `site_id`

Setiap wilayah operasional direpresentasikan oleh satu baris pada tabel `sites` dengan kode undangan unik 8 karakter (`invite_code`). Keterikatan pengguna terhadap wilayah disimpan pada tabel `site_memberships` dengan pasangan unik `(site_id, user_id)`, atribut `role` (`admin`, `officer`, `resident`), dan `status` (`pending`, `active`, `suspended`).

Seluruh 14 tabel aplikasi di PostgreSQL serta bucket privat `patrol-evidence` di Supabase Storage dilindungi kebijakan RLS berbasis fungsi pembantu `SECURITY DEFINER` (`is_active_site_member`, `current_site_role`, `is_site_admin`, `is_site_staff`). Klien Flutter tidak pernah dipercaya ketika mengirimkan peran atau `site_id` secara langsung; server selalu memverifikasi keanggotaan aktif berdasarkan `auth.uid()`.

### 2.2 Peran Pengguna & Mode Warga Umum

| Peran | Kode | Deskripsi Tanggung Jawab Utama |
| :--- | :--- | :--- |
| **Admin Wilayah** | `admin` | Membuat dan mengatur wilayah, mengelola pos patroli di peta dan mencetak poster QR, menyetujui anggota baru serta menetapkan peran, menyusun jadwal regu (`8 Jam x 3`), melakukan audit manual Lapis 2 (override *false positive*/*false negative*), menindaklanjuti laporan dan pengajuan Titip Rumah, meninjau kepatuhan serta mengekspor CSV/PDF, dan memantau eskalasi SOS. |
| **Petugas Patroli** | `officer` | Melihat jadwal shift aktif dan peta patroli, melakukan check-in forensik QR + foto langsung (online maupun antrean offline), melakukan bypass teraudit bila stiker QR rusak, melakukan cek foto tanpa QR pada rumah kosong prioritas, mengajukan dan menerima tukar jaga peer-to-peer, menulis dan mengonfirmasi Buku Mutasi, serta menanggapi dan menyelesaikan alarm SOS. |
| **Warga Aktif** | `resident` | Bergabung melalui kode undangan atau QR wilayah, memantau status agregat keamanan lingkungan (tanpa kebocoran detail jadwal pindai pos individu), memicu SOS 2-Tier dan melacak petugas secara real-time, mengirim laporan gangguan (termasuk mode anonim), serta mengajukan pantauan Titip Rumah / Mudik yang privat. |
| **Warga Umum (0 Wilayah)** | Base Warga | Mode pengguna terautentikasi yang belum memiliki keanggotaan wilayah aktif (atau sedang menunggu persetujuan Admin). Dapat melihat peta radar publik wilayah aktif dalam radius `<= 1 km` (tanpa membocorkan titik pos patroli atau rumah kosong), memicu SOS darurat ke wilayah terdekat (`trigger_nearby_sos`) atau panduan `110 / 112` di luar radius 1 km, serta memilih **Gabung Wilayah** atau **Buat Wilayah Baru**. |

### 2.3 Matriks Hak Akses (RBAC)

| Kapabilitas Sistem | Admin Wilayah | Petugas Patroli | Warga Aktif | Warga Umum (0 Wilayah) |
| :--- | :---: | :---: | :---: | :---: |
| Buat wilayah baru / gabung kode undangan | Ya | Ya | Ya | Ya |
| Kelola pengaturan wilayah & persetujuan anggota | Ya | Tidak | Tidak | Tidak |
| Tambah/ubah pos patroli & cetak/cabut poster QR | Ya | Lihat saja | Ringkasan agregat | Tidak |
| Susun jadwal regu & penyusun otomatis | Ya | Lihat jadwal | Lihat jadwal aktif | Tidak |
| Ajukan & terima tukar jaga peer-to-peer | Audit & override | Ya | Tidak | Tidak |
| Tulis & konfirmasi Buku Mutasi shift | Ya | Ya | Tidak | Tidak |
| Check-in pos forensik QR + foto (shift aktif) | Jika dijadwalkan | Ya (wajib shift aktif) | Tidak | Tidak |
| Audit manual Lapis 2 & override status check-in | Ya | Lihat status sendiri | Tidak | Tidak |
| Picu SOS 2-Tier & batalkan alarm palsu sendiri | Ya | Ya | Ya | Ya (terdekat `<= 1 km`) |
| Tanggapi, tiba di lokasi, siarkan 200 m, selesaikan SOS | Ya | Ya | Lacak SOS sendiri | Lacak SOS sendiri |
| Buat laporan lingkungan (termasuk mode anonim) | Ya + triase | Ya + triase | Ya (identitas anonim disembunyikan ke sesama warga) | Tidak |
| Kelola Titip Rumah Kosong / Mudik | Lihat semua + setujui/tolak | Lihat aktif + foto cek tanpa QR | Buat/batalkan milik sendiri saja (RLS privat) | Tidak |
| Dasbor kepatuhan ronde & ekspor CSV/PDF | Ya | Tidak | Tidak | Tidak |

---

## Bab 3: Arsitektur Sistem & Spesifikasi Teknis

### 3.1 Diagram Arsitektur Sistem

```mermaid
flowchart LR
    subgraph Client["Aplikasi Seluler Flutter (ronda_app)"]
        UI["Layar Material 3 Light dan Dark (go_router dan Riverpod)"]
        MapCal["Peta OSM (flutter_map) dan Kalender Regu (table_calendar)"]
        Capture["Pipeline Forensik (mobile_scanner, Kamera Langsung, EXIF, SHA-256, Anti-Mock GPS)"]
        Offline["Basis Data Lokal SQLite v2 (sqflite dan SyncWorker FIFO)"]
        Alarm["Penerima Notifikasi dan Sirene Fisik (firebase_messaging, USAGE_ALARM)"]
    end

    subgraph Cloud["Layanan Cloud Supabase dan Firebase"]
        Auth["Supabase Auth (Email dan Kata Sandi)"]
        DB["PostgreSQL Multi-Tenant (14 Tabel, RLS site_id, 10 Migrasi SQL)"]
        RPC["Security-Definer RPC (Check-In Engine, Audit Override, Swap Atomik, FCM Claim)"]
        Storage["Supabase Storage Privat (Bucket patrol-evidence, Maks 2 MB, Signed URL)"]
        Realtime["Supabase Realtime WSS (sos_events, patrol_schedules, checkins)"]
        Edge["Deno Edge Functions (dispatch-sos-alert dan escalate-stale-sos)"]
        FCM["Firebase Cloud Messaging HTTP v1 (Channel rondadigital_sos_alarm_v2)"]
    end

    UI --> MapCal
    UI --> Capture
    Capture --> Offline
    UI --> Auth
    UI --> DB
    Offline --> RPC
    Capture --> Storage
    DB --> Realtime
    Realtime --> UI
    DB --> Edge
    Edge --> FCM
    FCM --> Alarm
```

### 3.2 Tabel Dependensi Aktual (`ronda_app/pubspec.yaml`)

RondaDigital menerapkan kebijakan anti-bloat agar ukuran APK rilis Android `arm64-v8a` (`--split-per-abi --tree-shake-icons`) tetap ringan (`<= 25 MB`) dengan mengutamakan paket pure-Dart dan binding bawaan sistem operasi.

| Paket | Versi (`pubspec.yaml`) | Peran Utama |
| :--- | :---: | :--- |
| `supabase_flutter` | `^2.18.3` | Autentikasi, PostgREST, pemanggilan RPC, Storage privat, dan stream Realtime |
| `flutter_riverpod` | `^3.5.0` | Manajemen state reaktif tanpa overhead *code generation* |
| `go_router` | `^18.1.4` | Routing deklaratif, proteksi sesi/peran, dan deep link SOS (`/sos/:sosId`) |
| `flutter_map` | `^8.3.2` | Kanvas peta interaktif OpenStreetMap untuk patroli, audit mini-map, dan pelacak SOS |
| `latlong2` | `^0.10.1` | Struktur koordinat lintang/bujur untuk `flutter_map` dan kalkulasi jarak |
| `table_calendar` | `^3.3.0` | Kalender interaktif jadwal regu jaga bulanan/mingguan |
| `mobile_scanner` | `^7.5.0` | Pemindai QR pos patroli real-time lengkap dengan kontrol senter malam |
| `qr_flutter` | `^4.1.0` | Render kode QR pos patroli dan kode undangan wilayah |
| `image_picker` | `^1.2.4` | Pengambilan foto bukti langsung dari kamera perangkat |
| `flutter_image_compress` | `^2.5.1` | Kompresi JPEG native (maksimal `1600 px`, kualitas `78`) sebelum perhitungan SHA-256 |
| `geolocator` | `^14.0.1` | Pengambilan lokasi GPS presisi tinggi, akurasi meter, dan deteksi `isMocked` |
| `sqflite` | `^2.4.6` | Penyimpanan antrean offline menggunakan SQLite bawaan OS |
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

**Paket yang sengaja tidak digunakan:** `google_maps_flutter`, `mapbox_maps_flutter`, `sqlite3_flutter_libs`, `google_fonts`, `syncfusion_*`, `getwidget`, dan `build_runner`/`freezed`. Seluruh font (`Plus Jakarta Sans` 400/500/700 dan `JetBrains Mono` 400) serta audio alarm (`assets/audio/sos_alarm.wav`) dibundel secara lokal agar tetap bekerja tanpa internet.

### 3.3 Inventaris 10 Migrasi SQL (`ronda_app/supabase/migrations/`)

Seluruh skema basis data pada branch `main` dibangun secara idempoten melalui 10 berkas migrasi berurutan:

1. `0001_core_multi_tenant.sql`: Ekstensi `pgcrypto`, tabel inti `profiles`, `sites`, `site_memberships`, `checkpoints` (perlindungan kolom `qr_secret` dan view `checkpoints_public`), serta trigger pembuatan profil otomatis.
2. `0002_rls_helpers.sql`: Fungsi pembantu tenant `SECURITY DEFINER`, kalkulasi jarak Haversine dan verifikasi HMAC QR, kebijakan RLS tabel inti, serta RPC `create_site_with_admin`, `join_site_by_code`, `regenerate_site_invite_code`, `update_my_unit_address`, `get_checkpoint_qr_payload`, dan `regenerate_checkpoint_qr`.
3. `0003_patrol_checkins_audit.sql`: Tabel `patrol_checkins`, jejak audit imutabel `checkin_audit_logs`, RPC `submit_patrol_checkin` (mesin integritas otomatis), `review_patrol_checkin` (override audit manual Admin), serta `get_site_patrol_summary`.
4. `0004_schedule_swap_handover.sql`: Tabel `shift_templates`, `patrol_schedules` (trigger pencegahan jadwal bentrok), `shift_swaps` (indeks unik satu permintaan aktif per shift dan kedaluwarsa otomatis 3 jam sebelum shift), `shift_handovers` (Buku Mutasi), dan RPC atomik `accept_shift_swap`.
5. `0005_sos_reports_empty_house.sql`: Tabel `sos_events` (dengan trigger anti-spam 30 detik), `incident_reports`, `empty_house_watches` (RLS ketat sehingga sesama warga selalu melihat 0 baris milik warga lain), dan `device_tokens`.
6. `0006_storage_and_realtime.sql`: Bucket privat `patrol-evidence` (batas ukuran file 2 MB), kebijakan RLS Storage berbasis jalur `<site_id>/<folder>/<auth.uid()>/<uuid>.jpg`, serta pendaftaran tabel ke publikasi `supabase_realtime`.
7. `0007_v3_domain_delta.sql`: Aturan ronde kolektif pada `sites` (`normal_round_minutes = 120`, jam rawan `00:00 - 04:59 WIB` dengan `peak_round_minutes = 60`), alur persetujuan Admin pada `empty_house_watches`, kolom Dual-GPS + EXIF + bypass QR rusak + `monotonic_delta_ms` pada `patrol_checkins`, SOS 2-Tier (`regu`/`massal`, radius 200 m, `find_nearby_public_sites`, `trigger_nearby_sos`, `broadcast_sos_to_residents`), anonimisasi laporan pada view `incident_reports_feed`, serta RPC penghapusan akun permanen `delete_my_account`.
8. `0008_incident_resolution_photo_and_shift_cleanup.sql`: Pembersihan idempoten duplikat template shift, kolom `resolution_photo_path` dan `resolved_at` beserta trigger sinkronisasi pada `incident_reports`, pembaruan view `incident_reports_feed`, serta izin signed URL foto bukti penyelesaian SOS bagi pelapor asli.
9. `0009_realtime_replica_identity_and_strict_shift_checkin.sql`: Pengaturan `REPLICA IDENTITY FULL` pada `sos_events` dan `patrol_schedules`, kolom `updated_at` untuk pencatatan waktu tutup shift, serta penegakan shift aktif pada `submit_patrol_checkin` (menolak check-in di luar jam tugas shift aktif dengan `ERRCODE 42501` sambil tetap menerima rekonsiliasi offline yang difoto sebelum shift ditutup).
10. `0010_fcm_device_token_claim_rpc.sql`: RPC `register_my_device_token` dan `unregister_my_device_token` (`SECURITY DEFINER`) agar perpindahan akun di satu perangkat Android fisik dapat mengalihkan kepemilikan token FCM secara bersih tanpa terbentur RLS `42501`.

### 3.4 Storage Privat, Edge Functions & Sirene Fisik Android `USAGE_ALARM`

- **Private Storage (`patrol-evidence`):** Bucket bersifat privat (`public = false`) dengan batas 2 MB per objek. Foto bukti check-in, laporan lingkungan, buku mutasi, dan penyelesaian SOS hanya dapat dilihat menggunakan *signed URL* berbatas waktu yang diverifikasi RLS berdasarkan `site_id` dan peran pemanggil.
- **Edge Function `dispatch-sos-alert`:** Menangani pengiriman push FCM HTTP v1 untuk seluruh transisi siklus hidup SOS (`open`, `is_escalation`, `acknowledged`, `on_scene`, `resolved`, dan `cancelled_false_alarm`) dengan pengecualian pelapor/pelaku aksi agar tidak memicu gema alarm di ponsel sendiri. Payload Android dikirim melalui saluran prioritas tertinggi **`rondadigital_sos_alarm_v2`** (`PRIORITY_MAX`, audio khusus `sos_alarm`).
- **Edge Function `escalate-stale-sos`:** Dijadwalkan berkala setiap 1 menit melalui Supabase Cron untuk mendeteksi SOS berstatus `open` yang melewati SLA wilayah (bawaan 3 menit), menandai `escalated_at`, dan menyiarkan ulang peringatan eskalasi ke seluruh Admin dan petugas wilayah.
- **Native Android `USAGE_ALARM` Siren:** Saat aplikasi aktif menerima peringatan SOS kritis atau pengguna masuk dari notifikasi SOS, klien Android memutar audio alarm `assets/audio/sos_alarm.wav` melalui `MethodChannel` ke `MediaPlayer` native dengan `AudioAttributes.USAGE_ALARM`, sehingga sirene tetap berbunyi lantang meski volume dering berada pada mode senyap, dan berhenti otomatis ketika petugas membuka pelacak atau menanggapi SOS.

---

## Bab 4: Sistem Desain Visual & Arsitektur Navigasi

### 4.1 Sistem Visual System Black & White V3 (`main`)

Branch `main` menerapkan sistem desain **System Black & White V3** yang memadukan kanvas kontras bersih dengan 3 kartu hero berbasis suasana operasional (*Ambient Mood Hero Cards*), diverifikasi memenuhi standar kontras WCAG AA (minimal `4.5:1` teks normal dan `3.0:1` elemen interaktif).

| Token Semantik (`CivicTokens`) | Mode Terang (`main`) | Mode Gelap OLED (`main`) | Fungsi Operasional |
| :--- | :---: | :---: | :--- |
| `canvas` | `#FFFFFF` | `#000000` | Latar belakang utama layar |
| `surface` | `#F4F6F9` | `#14161C` | Permukaan kartu utama tanpa bayangan berat |
| `surfaceSubtle` / `surfaceElevated` | `#E8ECF2` | `#1E212B` | Bidang isian, lembaran bawah, dan kontainer sekunder |
| `inkPrimary` | `#0F172A` | `#F8FAFC` | Judul dan teks utama berdaya baca tinggi |
| `inkSecondary` | `#475569` | `#A1A1AA` | Subjudul, metadata, dan catatan bantu |
| `brandPrimary` | `#111827` | `#FFFFFF` | Tombol aksi primer dan penekanan aktif |
| `accentOperational` | `#B45309` | `#F59E0B` | Indikator shift aktif dan fokus operasional |
| `statusVerified` / tint | `#047857` / `#ECFDF5` | `#34D399` / `#0B2E26` | Pos terverifikasi dan status aman |
| `statusFlagged` / tint | `#92400E` / `#FEF3C7` | `#FBBF24` / `#332207` | Perlu tinjauan Admin atau menunggu persetujuan |
| `statusEmergency` / tint | `#B91C1C` / `#FEE2E2` | `#DC2626` / `#3B1219` | Panggilan darurat SOS dan status ditolak |
| `statusPriority` / tint | `#5B21B6` / `#F3E8FF` | `#DDD6FE` / `#271745` | Pos sementara Titip Rumah Kosong |

**3 Ambient Mood Hero Cards pada `main`:**
1. **Ronde Normal / Siang (`daytimeSky`):** Gradien `#075985` ke `#0369A1` dengan CTA putih berteks `#075985`.
2. **Jam Rawan `00:00 - 04:59 WIB` (`peakNightIndigoAmber`):** Gradien `#111827` ke `#1E1B4B` dengan lencana amber `#FBBF24` dan CTA `#F59E0B` berteks `#111827`.
3. **Darurat SOS Aktif (`activeSosCrimson`):** Gradien `#B91C1C` ke `#DC2626` dengan CTA putih berteks `#991B1B`.

**Tipografi & Hierarki Radius (`main`):**
- **Font UI:** `Plus Jakarta Sans` (Regular 400, Medium 500, Bold 700) dibundel lokal untuk keterbacaan Bahasa Indonesia.
- **Font Forensik:** `JetBrains Mono` (Regular 400) dibatasi ketat pada koordinat GPS, jarak meter, stempel waktu WIB, kode pos, dan hash SHA-256.
- **Skala Radius:** `radiusChip = 12 dp`, `radiusControl = 16 dp`, `radiusBento = 18 dp`, `radiusCard = 24 dp`, `radiusSheet = 28 dp`, dan `radiusFull = 999 dp` untuk dok mengambang dan tombol SOS bulat.

### 4.2 Arsitektur Navigasi (`Beranda | Peta | Jadwal | Wilayah`)

Pada branch `main`, seluruh peran (`Admin`, `Petugas`, `Warga`) menggunakan 4 tab seragam pada `V3FloatingPillDock` (layar `< 840 dp`) dan `NavigationRail` (layar tablet `>= 840 dp`):

1. **Beranda:** Menampilkan `SharedTimelineHomeScreen` adaptif sesuai peran (Status Keamanan + tombol SOS untuk Warga; Hero Shift Aktif + `Pindai Pos Terdekat` + daftar pos untuk Petugas; Pengawasan Wilayah + ringkasan audit + grafik kepatuhan ronde untuk Admin), serta sub-tampilan internal untuk Laporan, Audit, dan Kepatuhan.
2. **Peta:** Kanvas interaktif `PatrolMapScreen` berbasis OpenStreetMap yang menyesuaikan informasi berdasarkan peran (Warga melihat status agregat aman tanpa jam pindai individu; Petugas melihat pos patroli, jarak live, dan pin rumah kosong prioritas; Admin dapat menambah/mengedit pos serta mencetak poster QR).
3. **Jadwal:** `ScheduleHubScreen` berisi `table_calendar` jadwal regu untuk semua peran, ditambah aksi Penyusun Otomatis & penugasan manual (Admin), Tukar Jaga peer-to-peer (Petugas), serta tab **Buku Mutasi** bagi Petugas dan Admin.
4. **Wilayah:** Menampilkan manajemen wilayah dan anggota (Admin), profil dan antrean SOS (Petugas), atau profil unit, pemilih wilayah, pengatur tema (Sistem/Terang/Gelap), diagnostik notifikasi, dan tombol keluar akun (Warga).

---

## Bab 5: Penjelasan Fitur Inti & Alur Operasional End-to-End

### 5.1 Autentikasi, Onboarding Multi-Wilayah & Manajemen Anggota
Pengguna mendaftar dengan Nama Lengkap, Nomor WhatsApp, Email, dan Kata Sandi melalui Supabase Auth, serta tersedia fitur reset sandi melalui email. Pengguna yang belum bergabung ke wilayah langsung masuk ke mode **Warga Umum** dan dapat memilih **Gabung Wilayah** (memasukkan kode undangan 8 karakter atau memindai QR undangan) maupun **Buat Wilayah Baru** (otomatis menginisialisasi titik peta pusat dari GPS pengguna dan menetapkan pembuat sebagai `admin`). Admin dapat mengatur kebijakan persetujuan otomatis atau manual, menetapkan peran anggota, serta menonaktifkan anggota. Pengguna juga dapat menghapus akun secara permanen melalui RPC `delete_my_account`.

### 5.2 Peta Patroli OSM & Poster QR Statis Bertanda Tangan HMAC
Admin menambahkan titik pos patroli pada peta OpenStreetMap (`flutter_map`) dengan mengetuk peta atau menggunakan lokasi GPS saat ini, menentukan kode pos (misalnya `POS-01`), nama pos, dan radius geofence (bawaan 30 m, rentang 10 hingga 200 m). Setiap pos memiliki `qr_secret` server-side yang tidak terekspos ke warga dan menghasilkan payload `RD1|<site_id>|<checkpoint_id>|<token_version>|<hmac>`. Admin dapat mengekspor **Poster QR Siap Cetak** dalam format PDF/gambar untuk ditempel di pos fisik, serta menjalankan **Cabut & Regenerasi Token QR Baru** kapan saja bila stiker rusak atau bocor.

### 5.3 Check-In Forensik Dual-GPS, Bypass QR Rusak & Antrean Offline SQLite
Saat bertugas dalam jam shift aktif, Petugas mengetuk **Pindai Pos Terdekat** atau memilih pos pada peta:
1. **Langkah 1 (Pindai QR + GPS Titik Scan):** `mobile_scanner` memindai stiker QR fisik (dilengkapi tombol senter malam) dan merekam koordinat serta waktu pindai QR. Bila stiker fisik rusak atau hilang saat petugas sudah berada di dalam radius geofence pos, tersedia alur fallback **Laporkan Stiker QR Rusak / Hilang** yang tetap mewajibkan foto bukti langsung dan ditandai otomatis untuk tinjauan Admin (`QR_BYPASSED_DAMAGED`).
2. **Langkah 2 (Kamera Langsung & Forensik):** Kamera langsung terbuka tanpa opsi galeri. Sistem membaca EXIF asli sebelum kompresi JPEG (`<= 1600 px`, q=78), menghitung hash `SHA-256`, mencatat koordinat GPS kedua, akurasi meter, jarak Haversine ke pos, selisih waktu/jarak QR-ke-foto, dan status anti-mock (`isMocked`).
3. **Langkah 3 (Pengiriman Online / Antrean Offline SQLite):** Jika online, foto diunggah ke bucket privat `patrol-evidence` dan diverifikasi melalui RPC `submit_patrol_checkin`. Jika tanpa sinyal, berkas foto dan payload JSON disimpan di SQLite lokal (`sqflite`) beserta `monotonic_delta_ms` dan `client_event_id`. Saat sinyal kembali, `SyncWorker` mengirim antrean secara FIFO sehingga patroli pukul `01:59 WIB` yang baru tersinkron pukul `02:01 WIB` tetap direkonsiliasi sah ke ronde `01:00 WIB`.

### 5.4 Mesin Verifikasi Ganda (Otomatis Lapis 1 & Audit Manual Admin Lapis 2)
Setiap check-in dievaluasi deterministik oleh mesin server-side menjadi `auto_verified`, `flagged_review`, atau `auto_rejected` berdasarkan aturan QR/HMAC, deteksi mock GPS, jarak geofence (ekstrem vs batas), akurasi GPS (`> 35 m`), kesesuaian jam shift, keterlambatan sinkronisasi, dan integritas `SHA-256`. Seluruh rekaman tetap disimpan dalam antrean audit (tidak pernah dihapus diam-diam).

Admin dapat membuka detail check-in yang menampilkan foto bukti zoomable (`InteractiveViewer`), mini-map perbandingan titik pos vs lokasi GPS petugas, serta tabel metadata forensik berhuruf `JetBrains Mono`. Admin dapat melakukan **Setujui Manual (`manual_approved`)** atau **Tolak Manual (`manual_rejected`)** dengan catatan audit wajib, dan setiap perubahan dicatat permanen pada `checkin_audit_logs` dengan status efektif `coalesce(manual_status, auto_status)`.

### 5.5 Penjadwalan Regu Kolektif, Tukar Jaga & Buku Mutasi
RondaDigital menerapkan pola patroli kolektif `8 Jam x 3 Shift` (Pagi, Sore, Malam) dengan jendela ronde 2 jam pada waktu normal dan 1 jam pada jam rawan (`00:00 - 04:59 WIB`). Admin dapat menyusun jadwal manual atau menjalankan **Penyusun Otomatis** multi-petugas per shift dengan deteksi bentrok otomatis. Petugas dapat mengajukan **Tukar Jaga** ke rekan shift lain (berlaku hingga H-3 jam sebelum shift mulai); saat rekan menyetujui, kepemilikan jadwal berpindah secara atomik melalui RPC `accept_shift_swap`. Sebelum berganti shift, petugas menuliskan kondisi gerbang, aset, dan catatan insiden di **Buku Mutasi** (mendukung foto dan simpan offline), lalu regu berikutnya menekan **Konfirmasi Terima Shift**.

### 5.6 Sistem Darurat SOS 2-Tier, Resolusi GPS Andal & Sirene Fisik
Panggilan darurat dipicu dengan memilih kategori (`Darurat Umum`, `Pencurian`, `Kebakaran`, `Darurat Medis`, `Orang Mencurigakan`), memilih tingkat peringatan (**1. Darurat Petugas Jaga** untuk regu jaga dan pengurus, atau **2. Darurat Massal Radius 200 m** yang sekaligus menyiarkan peringatan ke warga sekitar dalam radius 200 m), lalu menahan tombol merah selama 3 detik.

Sebelum mengirim payload, sistem selalu memanggil `resolveReliableSosCoordinates` untuk memperoleh posisi GPS perangkat yang paling segar (hanya jatuh ke titik pusat wilayah dengan catatan `(GPS pelapor tidak aktif)` apabila layanan lokasi benar-benar mati atau ditolak). Kejadian SOS langsung memicu Edge Function `dispatch-sos-alert` (FCM channel `rondadigital_sos_alarm_v2`), membunyikan sirene fisik `USAGE_ALARM`, dan membuka **Pelacak Darurat SOS** yang menampilkan peta live pin kejadian + posisi responden + cincin radius 200 m, penghitung SLA eskalasi, serta siklus aksi petugas (`Tanggapi & Menuju Lokasi` -> `Tandai Saya Sudah di Lokasi` -> `Selesaikan SOS` dengan catatan dan foto bukti opsional, `Siarkan ke Warga 200 m`, atau `Batalkan Panggilan Darurat`).

### 5.7 Laporan Lingkungan Non-SOS (Mode Anonim)
Warga, Petugas, dan Admin dapat melaporkan gangguan non-darurat (Lampu/Air/Internet, Keamanan, Gangguan Kerumunan, Jalan/Selokan, Kebersihan, atau Orang Mencurigakan) lengkap dengan foto dan lokasi. Laporan terlihat bersama di wilayah untuk mencegah pelaporan ganda. Apabila warga mengaktifkan **Sembunyikan Nama Saya**, view `incident_reports_feed` secara otomatis menampilkan `Warga (Anonim)` bagi sesama warga sementara Admin dan Petugas tetap dapat memverifikasi pelapor asli. Penutupan status laporan menjadi `Selesai` mewajibkan foto bukti penyelesaian.

### 5.8 Titip Rumah Kosong / Mudik (Privasi Ketat RLS)
Warga yang bepergian dapat mengajukan **Titip Rumah Kosong / Mudik** dengan label alamat, pin peta, rentang tanggal, kontak darurat, dan catatan khusus. Data ini bersifat privat di tingkat RLS (sesama warga tidak pernah dapat melihat rumah kosong milik warga lain). Setelah disetujui Admin, rumah tersebut muncul sebagai **Pos Sementara Prioritas** pada peta Petugas dan dapat diperiksa dengan foto bukti forensik tanpa QR dalam radius `<= 30 m`. Riwayat foto pantauan petugas langsung terlihat oleh pemilik rumah hingga pemilik menandai **Saya Sudah Kembali ke Rumah**.

### 5.9 Dasbor Kepatuhan Ronde & Ekspor Rekap CSV/PDF
Admin dapat memantau kepatuhan patroli pada rentang periode fleksibel (Hari Ini, Shift Aktif, Bulanan, maupun Rentang Kustom untuk demo) lengkap dengan grafik batang tren kepatuhan ronde 2 jam vs 1 jam jam rawan serta proporsi status verifikasi. Admin dapat mengekspor rekapitulasi operasional ringan dalam format **CSV Lengkap** maupun **PDF Ringkas** lalu membagikannya lewat OS Share Sheet (`share_plus`).

---

## Bab 6: Dokumentasi Visual (Placeholder Video Demo & Screenshot Aplikasi)

Seluruh berkas media diletakkan pada direktori [`docs/media/`](docs/media/README.md) (lihat [`docs/media/README.md`](docs/media/README.md) untuk daftar lengkap nama file dan standar resolusi tangkapan layar).

### 6.1 Placeholder Video Demo Aplikasi

| No | Judul Video Demo | Tautan Hosting (Placeholder) | Path Lokal Opsional | Durasi Disarankan | Skenario Rekaman Utama |
| :---: | :--- | :--- | :--- | :---: | :--- |
| 1 | **Demo End-to-End Multi-Wilayah & 3 Peran** | `[PLACEHOLDER_LINK_YOUTUBE_ATAU_GDRIVE_VIDEO_01]` | `docs/media/videos/01-demo-end-to-end.mp4` | 3 hingga 4 menit | Login `admin.demo` (buat/lihat pos & jadwal), pindah akun `petugas.demo` (patroli & Buku Mutasi), lalu `warga.demo` (pantau status keamanan, laporan anonim, dan Titip Rumah). |
| 2 | **Demo Check-In Forensik, Bypass QR & Antrean Offline** | `[PLACEHOLDER_LINK_YOUTUBE_ATAU_GDRIVE_VIDEO_02]` | `docs/media/videos/02-demo-forensic-checkin-offline.mp4` | 2 hingga 3 menit | Pindai poster QR `POS-01` dengan kamera langsung, aktifkan Mode Pesawat untuk check-in offline (`SQLite`), aktifkan sinyal kembali untuk sinkronisasi otomatis, lalu buka Audit Lapis 2 & Override Admin. |
| 3 | **Demo Darurat SOS 2-Tier & Sirene Fisik `USAGE_ALARM`** | `[PLACEHOLDER_LINK_YOUTUBE_ATAU_GDRIVE_VIDEO_03]` | `docs/media/videos/03-demo-sos-physical-alarm.mp4` | 2 hingga 3 menit | Dua HP fisik (Warga dan Petugas, layar Petugas terkunci). Warga menahan tombol SOS 3 detik (Tier 2 Massal 200 m), sirene fisik berbunyi di HP Petugas, Petugas mengetuk notifikasi, melacak peta, dan menyelesaikan SOS dengan foto bukti. |

### 6.2 Placeholder Screenshot Aplikasi (12 Tangkapan Inti)

#### 1. Login & Onboarding Wilayah
![Placeholder 01: Login dan Onboarding Wilayah](docs/media/screenshots/01-login-dan-onboarding-wilayah.png)
- **Layar yang diambil:** Halaman Masuk (`LoginScreen`) dan Halaman Onboarding / Base Warga (`UnregisteredHomeView` atau `SiteOnboardingScreen`).
- **Peran / Akun demo:** Belum masuk / akun baru tanpa wilayah.
- **Mode tema:** Mode Terang (`Light`).
- **Elemen penting yang harus terlihat:** Form Email & Kata Sandi, tautan `Lupa Kata Sandi?`, tombol **Gabung Wilayah** dan **Buat Wilayah Baru**, serta peta radar `<= 1 km` pada mode Warga Umum.

#### 2. Beranda Warga & Pemicu SOS 2-Tier
![Placeholder 02: Beranda Warga dan SOS 2-Tier](docs/media/screenshots/02-beranda-warga-dan-sos-2-tier.png)
- **Layar yang diambil:** `SharedTimelineHomeScreen` peran Warga.
- **Peran / Akun demo:** `warga.demo@rondadigital.test` (`resident`).
- **Mode tema:** Mode Terang (`Light`).
- **Elemen penting yang harus terlihat:** Hero `Status Keamanan`, kartu **Bantuan Darurat Wilayah** lengkap dengan tombol merah bulat tahan 3 detik, ringkasan ronde agregat (tanpa membocorkan kode pos individu `POS-01`), dan daftar laporan terbaru.

#### 3. Beranda Petugas (Shift Malam Aktif)
![Placeholder 03: Beranda Petugas Shift Aktif](docs/media/screenshots/03-beranda-petugas-shift-aktif.png)
- **Layar yang diambil:** `SharedTimelineHomeScreen` peran Petugas saat shift aktif.
- **Peran / Akun demo:** `petugas.demo@rondadigital.test` (`officer`).
- **Mode tema:** Mode Gelap (`Dark OLED`).
- **Elemen penting yang harus terlihat:** Ambient Hero Jam Rawan dengan CTA 1 ibu jari **`Pindai Pos Terdekat`**, daftar pos ronde aktif (`POS-01`, `POS-02`, `POS-03`), status kolektif rekan regu (`Selesai` / `Selesai oleh rekan`), dan kartu prioritas rumah kosong.

#### 4. Peta Pos Patroli Interaktif & Poster QR Siap Cetak
![Placeholder 04: Peta Pos Patroli dan Poster QR](docs/media/screenshots/04-peta-pos-patroli-dan-poster-qr.png)
- **Layar yang diambil:** `PatrolMapScreen` + pratinjau `CheckpointQrPosterSheet`.
- **Peran / Akun demo:** `admin.demo@rondadigital.test` (`admin`).
- **Mode tema:** Mode Terang (`Light`).
- **Elemen penting yang harus terlihat:** Kanvas OpenStreetMap menampilkan pin pos `POS-01..POS-03`, lingkaran radius geofence `30 m`, tombol kelola pos, dan poster QR `RD1|...` dengan tombol ekspor serta regenerasi token.

#### 5. Pemindai QR Pos & Kamera Bukti Forensik Langsung
![Placeholder 05: Scan QR dan Kamera Forensik](docs/media/screenshots/05-scan-qr-dan-kamera-forensik.png)
- **Layar yang diambil:** `QrScanScreen` dan `ForensicCameraScreen` / `CheckinConfirmSheet`.
- **Peran / Akun demo:** `petugas.demo@rondadigital.test` (`officer`).
- **Mode tema:** Mode Gelap (`Dark OLED`).
- **Elemen penting yang harus terlihat:** Viewfinder QR dengan tombol senter, opsi darurat stiker QR rusak, HUD GPS live (`Akurasi GPS`, `Jarak ke Pos`), serta lembar konfirmasi yang menampilkan thumbnail foto dan strip metadata `JetBrains Mono` (`Koordinat`, `Jarak`, `SHA-256`).

#### 6. Antrean Offline Tanpa Sinyal & Rekonsiliasi Sinkronisasi
![Placeholder 06: Antrean Offline Sinkronisasi](docs/media/screenshots/06-antrean-offline-sinkronisasi.png)
- **Layar yang diambil:** Banner antrean offline di Beranda Petugas dan `OfflineQueueSheet`.
- **Peran / Akun demo:** `petugas.demo@rondadigital.test` (`officer`).
- **Mode tema:** Mode Gelap (`Dark OLED`).
- **Elemen penting yang harus terlihat:** Lencana jumlah check-in tertunda tanpa sinyal, daftar item antrean SQLite dengan waktu tangkap lokal, status sinkronisasi, dan tombol **`Sinkronkan Sekarang`**.

#### 7. Pelacak Darurat SOS Real-Time & Alarm Fisik
![Placeholder 07: Pelacak SOS Real-Time dan Alarm](docs/media/screenshots/07-pelacak-sos-realtime-dan-alarm.png)
- **Layar yang diambil:** `SosDetailTrackerScreen` saat SOS berstatus aktif (`open` / `acknowledged`).
- **Peran / Akun demo:** `petugas.demo@rondadigital.test` (`officer`) menanggapi SOS dari `warga.demo@rondadigital.test`.
- **Mode tema:** Mode Gelap (`Dark OLED`).
- **Elemen penting yang harus terlihat:** Hero merah darurat + penghitung SLA, `SosTrackerMapCard` (pin lokasi pelapor, posisi petugas, dan cincin radius `200 m`), kronologi koordinat forensik, serta tombol **`Tanggapi & Menuju Lokasi`**, **`Siarkan ke Warga 200 m`**, dan **`Selesaikan SOS`**.

#### 8. Jadwal Regu (`table_calendar`) & Tukar Jaga Peer-to-Peer
![Placeholder 08: Jadwal Regu dan Tukar Jaga](docs/media/screenshots/08-jadwal-regu-dan-tukar-jaga.png)
- **Layar yang diambil:** `ScheduleCalendarView` dan `ShiftSwapRequestSheet`.
- **Peran / Akun demo:** `petugas.demo@rondadigital.test` (`officer`) atau `admin.demo@rondadigital.test` (`admin`).
- **Mode tema:** Mode Terang (`Light`).
- **Elemen penting yang harus terlihat:** Kalender `table_calendar` dengan penanda tanggal shift, daftar regu `Shift Malam` / `Shift Sore`, serta kartu pengajuan atau persetujuan **Tukar Jaga**.

#### 9. Buku Mutasi Serah Terima Shift
![Placeholder 09: Buku Mutasi Serah Terima](docs/media/screenshots/09-buku-mutasi-serah-terima.png)
- **Layar yang diambil:** `HandoverBookView` pada tab `Jadwal`.
- **Peran / Akun demo:** `petugas.demo@rondadigital.test` (`officer`).
- **Mode tema:** Mode Gelap (`Dark OLED`).
- **Elemen penting yang harus terlihat:** Catatan mutasi tersemat dari shift sebelumnya dengan tombol **`Konfirmasi Terima Shift`**, status aset pos, dan tombol tulis catatan mutasi baru.

#### 10. Laporan Lingkungan Anonim & Titip Rumah Kosong
![Placeholder 10: Laporan Lingkungan Anonim dan Titip Rumah](docs/media/screenshots/10-laporan-lingkungan-anonim-dan-titip-rumah.png)
- **Layar yang diambil:** `ReportsHubScreen` (`IncidentReportListView` dan `EmptyHouseListView`).
- **Peran / Akun demo:** `warga.demo@rondadigital.test` (`resident`) dan `admin.demo@rondadigital.test` (`admin`).
- **Mode tema:** Mode Terang (`Light`).
- **Elemen penting yang harus terlihat:** Feed laporan berlabel `Warga (Anonim)`, toggle `Sembunyikan Nama Saya`, serta kartu **Titip Rumah Kosong** lengkap dengan periode tanggal, status persetujuan, dan riwayat foto pantauan petugas.

#### 11. Antrean Audit Lapis 2 & Detail Override Forensik Admin
![Placeholder 11: Audit Forensik Admin dan Override](docs/media/screenshots/11-audit-forensik-admin-dan-override.png)
- **Layar yang diambil:** `AdminAuditListScreen` dan `AdminAuditDetailScreen`.
- **Peran / Akun demo:** `admin.demo@rondadigital.test` (`admin`).
- **Mode tema:** Mode Terang (`Light`).
- **Elemen penting yang harus terlihat:** Foto bukti patroli zoomable, mini-map perbandingan titik pos vs GPS petugas, tabel metadata forensik berhuruf `JetBrains Mono` (`Alasan Flag Otomatis`, `Jarak`, `Akurasi`, `SHA-256`), serta tombol **`Tolak Manual`** dan **`Setujui Manual`**.

#### 12. Dasbor Kepatuhan Ronde & Ekspor Rekap CSV/PDF
![Placeholder 12: Dasbor Kepatuhan dan Ekspor PDF CSV](docs/media/screenshots/12-dasbor-kepatuhan-dan-ekspor-pdf-csv.png)
- **Layar yang diambil:** `ComplianceDashboardScreen` dan `ExportReportSheet`.
- **Peran / Akun demo:** `admin.demo@rondadigital.test` (`admin`).
- **Mode tema:** Mode Terang (`Light`).
- **Elemen penting yang harus terlihat:** Pemilih periode (`Hari Ini`, `Shift Aktif`, `Bulanan`, `Kustom`), grafik batang kepatuhan ronde, ringkasan status verifikasi, dan opsi ekspor **CSV** serta **PDF Ringkas**.

---

## Bab 7: Hasil Pengujian Otomatis, Akun Demo Siap Pakai & Panduan Menjalankan di HP Fisik

### 7.1 Hasil Verifikasi Otomatis (Branch `main`)

| Pemeriksaan | Perintah | Hasil pada Branch `main` |
| :--- | :--- | :--- |
| Analisis Statis Dart/Flutter | `flutter analyze` | **Lulus (0 errors, 0 warnings, 0 infos)** |
| Pengujian Unit & Widget Otomatis | `flutter test --timeout=30s` | **223 / 223 pengujian lulus (100%), 0 leaked timers** |
| Cakupan Pengujian | `test/unit/**` & `test/widget/**` | Aturan domain (Haversine, HMAC QR, verifikasi ganda, bentrok jadwal, ronde 2j/1j), antrean offline SQLite, RBAC & RLS mapping, alur SOS 2-Tier + GPS andal + sirene `USAGE_ALARM`, laporan anonim, Titip Rumah, dan audit forensik Admin. |

### 7.2 Akun Demo Siap Pakai (`DEMO2026`)

Skrip idempoten `ronda_app/supabase/seed/demo_seed.sql` menyediakan 1 wilayah uji coba (**Wilayah Uji Coba RT 01 (Demo)**, kode undangan **`DEMO2026`**), 3 pos patroli (`POS-01`, `POS-02`, `POS-03`), 3 template shift 8 jam (`Shift Pagi`, `Shift Sore`, `Shift Malam`), jadwal regu aktif hari ini dan besok, 1 catatan Buku Mutasi belum dibaca, serta 6 akun pengujian RFC 2606 `.test` (tanpa data check-in atau metrik palsu).

| Peran | Email | Kata Sandi | Nama Tampilan | Unit / Pos |
| :--- | :--- | :---: | :--- | :--- |
| `admin` | `admin.demo@rondadigital.test` | `RondaDemo123!` | Admin Demo | Sekretariat RT 01 |
| `officer` | `petugas.demo@rondadigital.test` | `RondaDemo123!` | Petugas Demo | Pos Kamling Utama |
| `officer` | `petugas2.demo@rondadigital.test` | `RondaDemo123!` | Petugas Demo 2 | Pos Gerbang Utama |
| `officer` | `petugas3.demo@rondadigital.test` | `RondaDemo123!` | Petugas Demo 3 | Pos Simpang Blok B |
| `officer` | `petugas4.demo@rondadigital.test` | `RondaDemo123!` | Petugas Demo 4 | Pos Taman Belakang |
| `resident` | `warga.demo@rondadigital.test` | `RondaDemo123!` | Warga Demo | Blok A No. 12 |

Untuk membersihkan seluruh data uji coba sebelum produksi, jalankan `ronda_app/supabase/seed/demo_cleanup.sql` pada **Supabase SQL Editor**.

### 7.3 Panduan Menjalankan di HP Android Fisik

1. **Siapkan Konfigurasi Lingkungan (Lokal, Tidak Dikomit ke Git):**
   - Salin `ronda_app/.env.example` menjadi `ronda_app/.env.local`, lalu isi nilai `SUPABASE_URL` dan `SUPABASE_ANON_KEY` dari **Supabase Dashboard -> Project Settings -> API**.
   - Tempatkan berkas Firebase proyek Android di `ronda_app/android/app/google-services.json` (gitignored) agar penerimaan notifikasi SOS FCM berjalan di HP fisik.
2. **Terapkan Migrasi & Edge Functions di Supabase:**
   - Jalankan migrasi `0001..0010` secara berurutan melalui `supabase db push` atau **Supabase SQL Editor** (ikuti `ronda_app/supabase/README.md`).
   - Pastikan secrets `FIREBASE_PROJECT_ID` dan `FIREBASE_SERVICE_ACCOUNT_JSON` terpasang di Supabase, lalu deploy `dispatch-sos-alert` dan `escalate-stale-sos`.
   - Opsional untuk QA cepat: jalankan `ronda_app/supabase/seed/demo_seed.sql`.
3. **Jalankan di HP Android Fisik (USB Debugging Aktif):**
   ```powershell
   cd ronda_app
   flutter pub get
   flutter run --dart-define-from-file=.env.local
   ```
4. **Membangun APK Rilis Ringan (Split per ABI + Tree-Shake Icons):**
   ```powershell
   cd ronda_app
   flutter build apk --release --split-per-abi --tree-shake-icons --dart-define-from-file=.env.local
   ```
   Berkas APK `arm64-v8a` siap pasang berada di `ronda_app/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`.
