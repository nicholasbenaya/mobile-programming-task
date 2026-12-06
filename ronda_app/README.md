# RondaDigital (`ronda_app/`)

Panduan lengkap menjalankan, menyiapkan backend, dan menguji aplikasi **RondaDigital V3** di komputer lokal. RondaDigital adalah platform keamanan dan patroli lingkungan multi-tenant berbasis Flutter dan Supabase untuk **Admin Wilayah**, **Petugas Patroli**, dan **Warga**.

## 1. Ringkasan Arsitektur & Fitur V3

RondaDigital memisahkan data setiap wilayah secara ketat melalui `site_id` pada PostgreSQL Row-Level Security (RLS) di seluruh 14 tabel dan bucket penyimpanan privat (`patrol-evidence`), dipadukan dengan arsitektur Flutter berlapis:

- **Tema System Black & White V3 (`lib/core/theme/`)**: Kanvas bersih System Light (`#FFFFFF`) dan OLED Dark (`#000000`) menggunakan `ThemeExtension` (`CivicTokens`), kartu borderless bernuansa lembut (`#F4F6F9` Light / `#14161C` Dark), serta **Ambient Mood Hero Widgets** (Daytime Sky untuk ronde normal, Peak Night `00:00 - 04:59 WIB` Indigo + Amber untuk jam rawan, dan Active SOS Crimson saat keadaan darurat).
- **Navigasi Seragam 4 Tab & Shared Role Timeline (`lib/presentation/`)**: Floating Pill Bottom Dock seragam (`Beranda | Peta | Jadwal | Wilayah`) yang otomatis beralih menjadi `NavigationRail` pada layar tablet (`>= 600 dp`), menampilkan transparansi patroli progresif sesuai peran:
  - **Warga Umum (belum gabung wilayah)**: Peta wilayah aktif radius `<= 1 km` dan panduan darurat `110 / 112`.
  - **Warga Aktif**: Ringkasan agregat ketercapaian ronde patroli, status keamanan wilayah, laporan lingkungan, dan titip rumah kosong pribadi.
  - **Petugas Patroli**: Akses 1-jempol untuk pindai QR, daftar per pos, jadwal regu, buku mutasi, dan tanggapan darurat.
  - **Admin Wilayah**: Tinjauan inline flag audit, grafik kepatuhan ronde, **Tabel Audit Sortable**, manajemen pos + poster QR statis, dan ekspor CSV/PDF On-Demand maupun Bulanan.
- **Check-In Forensik Dual-GPS & Sinkronisasi Offline (`lib/domain/`, `lib/data/`)**:
  - Ronde patroli kolektif **2 jam normal / 1 jam jam rawan (`00:00 - 04:59 WIB`)**.
  - Validasi koordinat ganda (saat pindai QR dan saat ambil foto kamera langsung), ekstraksi metadata EXIF JPEG pra-kompresi dalam pure Dart, hash SHA-256, alur cadangan **Laporkan Stiker QR Rusak / Hilang**, serta **Antrean Tanpa Sinyal** berbasis SQLite v2 (`sqflite`) dengan rekonsiliasi waktu `monotonic_ms` di `SyncWorker`.
- **Operasional Regu, Keamanan & Kepatuhan Play Store**:
  - **Jadwal Regu 8 Jam x 3 & Buku Mutasi (`15 - 30 menit` akhir shift)**: Penyusun jadwal otomatis multi-petugas, anti-bentrok, tukar jaga antar-petugas (`>= 3 jam` sebelum shift), dan konfirmasi serah terima regu.
  - **SOS Darurat 2-Tier**: Pilihan `1. Darurat Petugas Jaga` vs `2. Darurat Massal Radius 200 m` (tahan tombol 3 detik), fitur petugas `Siarkan ke Warga 200 m`, pelacak lokasi live dengan ring 200 m, serta panduan `110 / 112` di luar jangkauan 1 km.
  - **Laporan Lingkungan Anonim & Titip Rumah Kosong**: Kategori laporan lingkungan 5+1 dengan sakelar **Sembunyikan Nama Saya** (`Warga (Anonim)` bagi sesama warga, tetap terlihat bagi pengurus/petugas untuk verifikasi), serta pengajuan **Titip Rumah Kosong** dengan persetujuan pengurus dan pemeriksaan kamera tanpa QR (`<= 30 m`).
  - **Kepatuhan Google Play Store**: Dialog **Prominent Disclosure** (`PermissionDisclosureDialog`) sebelum prompt izin Lokasi/Kamera OS dan fitur **Hapus Akun Permanen** (`delete_my_account`) langsung di dalam aplikasi.

## 2. Dukungan Platform Saat Ini (Android & iOS Native)

Proyek `ronda_app/` dirancang dan diuji secara native untuk:
- **HP Android fisik** (direkomendasikan untuk pengujian GPS, kamera langsung, dan pemindai QR).
- **Android Emulator** (menggunakan simulasi lokasi GPS dan kamera virtual).
- **iOS** (perangkat fisik atau simulator untuk alur non-kamera).

> [!IMPORTANT]
> **`flutter run -d chrome` (Flutter Web) belum didukung saat ini.**
> Folder `ronda_app/web/` sengaja tidak dibuat karena 14 modul inti aplikasi menggunakan API native yang tidak tersedia di browser (`dart:io`, database SQLite OS melalui `sqflite`, ekstraksi EXIF/kompresi gambar via `flutter_image_compress`, serta pemindai kamera QR native `mobile_scanner`). Gunakan HP Android fisik, Android Emulator, atau iOS untuk menjalankan aplikasi.

## 3. Persiapan Lokal Langkah demi Langkah

### Prasyarat
- Flutter SDK aktif (Dart SDK `^3.13.3`) dan `flutter doctor` bersih untuk target Android/iOS.
- Android Studio / Android SDK (untuk `adb` atau Android Emulator) atau Xcode (untuk iOS).
- Akun dan proyek Supabase yang sudah aktif.

### Langkah Persiapan
1. Ambil pembaruan terbaru lalu masuk ke folder aplikasi:
   ```bash
   git pull origin main
   cd ronda_app
   ```
2. Salin berkas template `.env.example` menjadi `.env.local` (berkas ini diabaikan Git dan **tidak boleh di-commit**):

   **Windows PowerShell:**
   ```powershell
   Copy-Item .env.example .env.local
   ```

   **macOS / Linux (bash/zsh):**
   ```bash
   cp .env.example .env.local
   ```
3. Buka `.env.local` dan isi kredensial dari Supabase Dashboard (**Project Settings -> API**):
   ```dotenv
   SUPABASE_URL=https://<project-ref-anda>.supabase.co
   SUPABASE_ANON_KEY=<supabase-anon-key-anda>
   ```
4. **Catatan Firebase FCM (`google-services.json` / `GoogleService-Info.plist`)**:
   - Kedua berkas konfigurasi Firebase (`ronda_app/android/app/google-services.json` dan `ronda_app/ios/Runner/GoogleService-Info.plist`) sudah masuk `.gitignore` dan **bersifat opsional** untuk pengujian UI serta alur Supabase lokal (jika tidak ada, `PushNotificationService.initialize` otomatis melewati inisialisasi FCM secara aman tanpa crash).
   - Berkas tersebut **wajib** ditempatkan secara lokal hanya saat Anda ingin menguji pengiriman alarm push SOS latar belakang secara live atau ketika membangun APK/AAB rilis Android (`com.google.gms.google-services`).
   - Detail alarm SOS: Android Channel ID `rondadigital_sos_alarm_v2` (`Importance.max`, `AudioAttributesUsage.alarm`, pola getar, dan sirene native `USAGE_ALARM`), aset audio `assets/audio/sos_alarm.wav` dan `android/app/src/main/res/raw/sos_alarm.wav` (28.8 KB), serta deep-link `/sos/:sosId`.

## 4. Persiapan Backend Supabase & Data Demo Siap Pakai

### A. Terapkan Migrasi SQL (`0001` sampai `0007`)
Terapkan seluruh migrasi idempoten di `ronda_app/supabase/migrations/` secara berurutan:
1. `0001_core_multi_tenant.sql`: Tabel inti multi-tenant, view `checkpoints_public`, dan trigger profil.
2. `0002_rls_helpers.sql`: Helper RLS `SECURITY DEFINER`, Haversine/HMAC QR, dan RPC wilayah.
3. `0003_patrol_checkins_audit.sql`: Tabel `patrol_checkins`, `checkin_audit_logs`, dan RPC check-in/audit.
4. `0004_schedule_swap_handover.sql`: Template shift, jadwal anti-bentrok, tukar jaga, dan Buku Mutasi.
5. `0005_sos_reports_empty_house.sql`: `sos_events` (anti-spam 30 detik), `incident_reports`, `empty_house_watches`, dan `device_tokens`.
6. `0006_storage_and_realtime.sql`: Bucket privat `patrol-evidence` (batas 2 MB), RLS Storage per wilayah, dan publikasi Realtime.
7. `0007_v3_domain_delta.sql`: Konfigurasi ronde `2j/1j`, persetujuan rumah kosong (`review_empty_house_watch`), kolom Dual-GPS/EXIF/QR-Damaged/`monotonic_delta_ms`, SOS 2-Tier (`find_nearby_public_sites`, `trigger_nearby_sos`, `broadcast_sos_to_residents`), view anonim `incident_reports_feed`, dan RPC `delete_my_account`.

Jalankan melalui Supabase CLI dari dalam `ronda_app/`:
```bash
supabase login
supabase link --project-ref <project-ref-anda>
supabase db push
```
Atau jalankan masing-masing berkas `0001..0007` secara berurutan di Supabase Dashboard (**SQL Editor**). Panduan lengkap beserta query verifikasi pascamigrasi tersedia di `ronda_app/supabase/README.md`.

### B. Deploy Edge Functions SOS & Secrets FCM
Atur secret Firebase hanya di sisi server Supabase (jangan pernah ditaruh di kode Flutter):
```bash
supabase secrets set FIREBASE_PROJECT_ID=<firebase-project-id-anda>
supabase secrets set FIREBASE_SERVICE_ACCOUNT_JSON='<isi-service-account-json>'
```
Deploy kedua Edge Function dari dalam `ronda_app/`:
```bash
supabase functions deploy dispatch-sos-alert
supabase functions deploy escalate-stale-sos
```
Jadwalkan `escalate-stale-sos` via Supabase Cron setiap 1 menit agar panggilan SOS yang belum ditanggapi melewati SLA `sos_escalation_minutes` otomatis dieskalasi.

### C. Seed Data Demo Siap Pakai (`DEMO2026`)
Untuk langsung menguji seluruh 3 peran tanpa registrasi manual, jalankan `ronda_app/supabase/seed/demo_seed.sql` di Supabase **SQL Editor**. Script ini idempoten dan membuat wilayah `Wilayah Uji Coba RT 01 (Demo)` (kode undangan **`DEMO2026`**), 6 akun demo aktif (1 Admin, 4 Petugas untuk uji jadwal regu `officersPerShift >= 2` dan `Tukar Jaga` antar-petugas, serta 1 Warga), 3 pos (`POS-01`, `POS-02`, `POS-03`), 3 template shift 8 jam (`Shift Pagi`, `Shift Sore`, `Shift Malam`), jadwal regu 2 petugas per shift (hari ini `Shift Malam`, besok `Shift Sore`, dan besok `Shift Malam`), serta 1 catatan Buku Mutasi belum terbaca.

Akun demo siap pakai (kata sandi untuk semua akun: **`RondaDemo123!`**):

| Peran | Email | Kata Sandi | Nama Tampilan | Unit / Pos |
| :--- | :--- | :--- | :--- | :--- |
| `admin` | `admin.demo@rondadigital.test` | `RondaDemo123!` | Admin Demo | Sekretariat RT 01 |
| `officer` | `petugas.demo@rondadigital.test` | `RondaDemo123!` | Petugas Demo | Pos Kamling Utama |
| `officer` | `petugas2.demo@rondadigital.test` | `RondaDemo123!` | Petugas Demo 2 | Pos Gerbang Utama |
| `officer` | `petugas3.demo@rondadigital.test` | `RondaDemo123!` | Petugas Demo 3 | Pos Simpang Blok B |
| `officer` | `petugas4.demo@rondadigital.test` | `RondaDemo123!` | Petugas Demo 4 | Pos Taman Belakang |
| `resident` | `warga.demo@rondadigital.test` | `RondaDemo123!` | Warga Demo | Blok A No. 12 |

**Pembersihan sebelum produksi:** Jalankan `ronda_app/supabase/seed/demo_cleanup.sql` di Supabase **SQL Editor** untuk menghapus wilayah `DEMO2026` beserta keenam akun `@rondadigital.test` secara bersih.

## 5. Cara Menjalankan Aplikasi di Lokal (3 Opsi)

Pastikan terminal berada di dalam folder `ronda_app/` dan dependensi sudah terpasang:
```bash
flutter pub get
```

### Opsi A: HP Android Fisik (Direkomendasikan)
Paling akurat untuk menguji kamera QR/foto langsung, GPS asli, dan haptic tombol tahan SOS 3 detik.
1. Aktifkan **Developer Options** lalu nyalakan **USB Debugging** (atau **Wireless Debugging**) di HP Android Anda.
2. Sambungkan HP ke komputer, lalu cek ID perangkat:
   ```bash
   flutter devices
   ```
3. Jalankan aplikasi dengan konfigurasi `.env.local`:
   ```bash
   flutter run -d <device_id> --dart-define-from-file=.env.local
   ```

### Opsi B: Android Emulator
Cocok untuk pengujian cepat tanpa perangkat fisik.
1. Buka **Android Studio -> Device Manager**, lalu jalankan AVD (disarankan Android API 33/34+).
2. Di panel samping emulator (**Extended Controls `...`**):
   - Buka **Location** untuk mengatur koordinat GPS uji (sesuaikan dengan koordinat pos wilayah demo agar masuk radius 30 m).
   - Buka **Camera** dan pastikan mode **VirtualScene** atau webcam host aktif untuk menguji layar kamera.
3. Jalankan aplikasi ke emulator:
   ```bash
   flutter run -d emulator-5554 --dart-define-from-file=.env.local
   ```

### Opsi C: Build & Install APK Rilis Ringan (14.69 MB)
Cocok untuk menguji performa build produksi R8 (minified, resource-shrunk, tree-shaken). Pastikan berkas lokal `ronda_app/android/app/google-services.json` sudah terpasang sebelum build:
```bash
flutter build apk --release --split-per-abi --tree-shake-icons --dart-define-from-file=.env.local
adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

## 6. Panduan Skenario Uji Cepat End-to-End (5 Menit)

Ikuti urutan ini untuk memverifikasi seluruh alur utama V3:

1. **Tema System Light & OLED Dark (`#FFFFFF` / `#000000`)**:
   - Buka tab **Wilayah** -> ubah preferensi tema antara **Sistem**, **Terang**, dan **Gelap**. Pastikan permukaan kartu borderless, kontras teks, dan Ambient Mood Hero Card tampil tajam di kedua mode.
2. **Alur Warga Umum (Unregistered)**:
   - Daftar akun baru (atau uji akun yang belum tergabung ke wilayah). Periksa peta wilayah aktif radius `<= 1 km` serta kartu panduan **110 / 112** saat berada di luar jangkauan wilayah aktif, lalu gabung ke wilayah demo menggunakan kode **`DEMO2026`**.
3. **Alur Admin Wilayah (`admin.demo@rondadigital.test`)**:
   - Buka tab **Peta**, tambah atau ubah Pos Patroli, lalu buka **Poster QR Statis** pos untuk mencetak/membagikan stiker QR.
   - Buka tab **Jadwal**, lihat indikator `2j Normal / 1j Rawan (00:00 - 04:59 WIB)`, dan jalankan **Penyusun Jadwal Otomatis** dengan 2 petugas per shift.
4. **Alur Petugas Patroli (`petugas.demo@rondadigital.test`, serta `petugas2.demo` hingga `petugas4.demo@rondadigital.test` untuk uji regu dan `Tukar Jaga`)**:
   - Ketuk **Pindai QR & Ambil Foto** (setujui dialog **Prominent Disclosure** pada penggunaan pertama). Uji pindai stiker QR pos atau ketuk **Laporkan Stiker QR Rusak / Hilang** saat berada dalam radius pos.
   - Aktifkan **Mode Pesawat**, lakukan 1 pemeriksaan pos untuk memastikan data masuk ke **Antrean Tanpa Sinyal**, lalu matikan Mode Pesawat dan amati sinkronisasi otomatis beserta rekonsiliasi waktu ronde.
   - Buka tab **Jadwal -> Buku Mutasi** untuk mengonfirmasi serah terima regu dan menulis catatan mutasi baru.
5. **Alur Warga Aktif (`warga.demo@rondadigital.test`)**:
   - Buka menu **Laporan Lingkungan**, buat laporan baru dengan mengaktifkan sakelar **Sembunyikan Nama Saya**, lalu pastikan sesama warga melihat pelapor sebagai `Warga (Anonim)` sementara Admin/Petugas tetap melihat identitas asli untuk verifikasi.
   - Buka menu **Titip Rumah Kosong**, kirim pengajuan baru (status `Menunggu Persetujuan Pengurus`), setujui dari akun Admin (**Setujui Pantauan**), lalu lakukan pemeriksaan foto tanpa QR dari akun Petugas dalam radius `<= 30 m` dan lihat riwayat foto tampil pada akun Warga.
   - Uji tombol **SOS Darurat 2-Tier**: ketukan singkat (`< 3 detik`) tidak memicu alarm; tahan penuh **3 detik** untuk mengirim sinyal, cek pelacak live + ring 200 m, lalu batalkan panggilan uji melalui **Batalkan Panggilan Darurat**.
6. **Audit Forensik & Ekspor Laporan (`admin.demo@rondadigital.test`)**:
   - Buka **Tabel Audit** untuk memeriksa bukti foto, hash SHA-256, jarak GPS, dan lakukan tinjauan manual pada entri bertanda flag.
   - Buka panel **Ekspor Laporan** dan uji pembuatan berkas **CSV** serta **PDF** untuk periode **On-Demand** maupun **Bulanan**.

## 7. Verifikasi Kualitas, Ukuran APK V3 & Checklist Google Play Store (`.aab`)

### A. Perintah Verifikasi Kualitas
Jalankan dari dalam folder `ronda_app/`:
```bash
# Analisis statis (harus keluar 0 tanpa peringatan/error)
flutter analyze

# Seluruh rangkaian unit test dan widget test
flutter test --timeout=30s
```

Hasil gerbang QA V3 terakhir yang terverifikasi:
- `flutter analyze`: **0 issues**
- `flutter test --timeout=30s`: **170/170 tes lulus**
- Audit hygiene (`lib/**`, `test/**`, `README.md`, `supabase/README.md`): **0 em/en dash, 0 emoji dekoratif, 0 kredensial hardcoded, 0 jargon pengembang di layar pengguna, 0 panggilan `print()`**

### B. Ukuran APK Rilis V3 Terukur
Build rilis Android menggunakan `compileSdk = maxOf(flutter.compileSdkVersion, 37)`, R8 minification (`isMinifyEnabled = true`), resource shrinking (`isShrinkResources = true`), kompresi native `.so` (`useLegacyPackaging = true`), split ABI, serta tree-shaking ikon (`98.6%` reduksi `MaterialIcons-Regular.otf`: `1,645,184 -> 23,480` bytes).

| Artefak Rilis (`build/app/outputs/flutter-apk/`) | Bytes | Ukuran (MB) | Batas Target |
| :--- | ---: | ---: | :--- |
| `app-arm64-v8a-release.apk` | 15,406,250 | **14.69 MB** | LULUS (`<= 25 MB`) |
| `app-armeabi-v7a-release.apk` | 14,770,836 | **14.09 MB** | LULUS |
| `app-x86_64-release.apk` | 15,956,013 | **15.22 MB** | LULUS |

### C. Checklist Rilis Google Play Store (`.aab`)
Sebelum mengunggah App Bundle ke Google Play Console, pastikan seluruh 5 poin berikut terpenuhi:

1. **Manifest Foreground-Only (`android/app/src/main/AndroidManifest.xml`)**:
   - Terverifikasi nol izin `ACCESS_BACKGROUND_LOCATION`, nol `READ_MEDIA_IMAGES` / `READ_MEDIA_VIDEO` / `READ_EXTERNAL_STORAGE` / `WRITE_EXTERNAL_STORAGE`, nol `USE_EXACT_ALARM`, dan nol `RECEIVE_BOOT_COMPLETED` yang tidak terpakai; merged release manifest bersih tanpa izin terlarang.
2. **Dialog Prominent Disclosure Sebelum Prompt Izin OS**:
   - `PermissionDisclosureDialog` (`lib/presentation/shared/permission_disclosure_dialog.dart`) tampil sebelum permintaan izin Lokasi/Kamera OS pada `PatrolMapScreen`, `QrScanScreen`, `ForensicCameraScreen`, dan `EmptyHouseCheckinScreen`, menjelaskan penggunaan GPS khusus foreground (tidak pernah melacak di latar belakang) dan kamera langsung.
3. **Penghapusan Akun Permanen di Dalam Aplikasi**:
   - Tersedia pada **Wilayah -> Pengaturan Akun -> Hapus Akun Permanen** (memanggil RPC `delete_my_account` dari `0007_v3_domain_delta.sql`) lengkap dengan dialog konfirmasi yang jelas.
4. **Deklarasi Data Safety & Kebijakan Privasi di Play Console**:
   - Deklarasikan penggunaan lokasi presisi foreground (Fungsionalitas Aplikasi & Pencegahan Kecurangan untuk geofence patroli, peta wilayah terdekat, dan SOS), foto lapangan (Fungsionalitas Aplikasi, tersimpan privat per wilayah di Supabase Storage), serta data akun (nama, email, nomor WhatsApp).
   - Cantumkan URL Kebijakan Privasi publik dan URL bantuan penghapusan akun yang selaras dengan alur `Hapus Akun Permanen`.
5. **Penandatanganan Keystore & Build App Bundle (`.aab`)**:
   - Siapkan keystore rilis lokal melalui `ronda_app/android/key.properties` (diabaikan Git; jangan pernah commit `.jks` atau `.keystore`) dan pasang berkas produksi `ronda_app/android/app/google-services.json`.
   - Bangun App Bundle produksi:
     ```bash
     cd ronda_app
     flutter build appbundle --release --tree-shake-icons --dart-define-from-file=.env.local
     ```
   - Unggah `build/app/outputs/bundle/release/app-release.aab` ke jalur **Internal Testing** terlebih dahulu untuk memverifikasi notifikasi FCM, pindai QR, kamera langsung, dan penghapusan akun pada perangkat Android fisik.
