# Daftar Uji Verifikasi Fitur & Best Practices QA: RondaDigital V3 (`ronda_app/`)

Dokumen ini menjadi panduan pengujian manual dan verifikasi end-to-end untuk seluruh fitur **RondaDigital V3** (10 Use Case, sistem antarmuka V3 System Black/White, ketahanan offline, keamanan multi-tenant RLS, serta kepatuhan Google Play Store).

---

## 1. Best Practices Pengujian RondaDigital V3

Terapkan lima prinsip berikut sebelum dan selama menjalankan daftar uji agar hasil verifikasi mencerminkan kondisi lapangan yang sebenarnya.

### 1.1 Kombinasi Perangkat Uji yang Tepat
- **Susunan ideal (2 perangkat):** Gunakan 1 HP Android fisik untuk peran **Petugas** (menguji kamera langsung, ekstraksi EXIF, senter, GPS asli, Mode Pesawat, dan bunyi alarm SOS) bersamaan dengan 1 Android Emulator di Android Studio atau HP kedua untuk peran **Admin / Warga** (menampilkan Poster QR di layar untuk dipindai, menyetujui pengajuan Rumah Kosong, dan melihat sinkronisasi Realtime secara langsung).
- **Jika hanya memakai Android Emulator:**
  - Atur koordinat GPS lewat tombol `...` (**Extended Controls**) -> **Location** -> klik titik lokasi -> **Set Location**.
  - Untuk memindai QR lewat kamera laptop, ubah pengaturan emulator pada **Device Manager -> Edit -> Show Advanced Settings -> Camera (Back)** dari `VirtualScene` ke `Webcam0`. Jika tetap memakai `VirtualScene`, gunakan skenario **Laporkan Stiker QR Rusak / Hilang** saat berada di dalam radius pos untuk menguji pengambilan foto bukti.
- **Catatan platform:** Jalankan pengujian di **Android (HP fisik / Emulator)** atau **iOS**. Target `flutter run -d chrome` belum didukung karena proyek memakai `dart:io`, SQLite OS native (`sqflite`), pemindai QR, dan kamera forensik native.

### 1.2 Pisahkan Data Uji, Akun Demo, dan Data Produksi
- Gunakan [supabase/seed/demo_seed.sql](supabase/seed/demo_seed.sql) untuk menyiapkan wilayah `DEMO2026`, 3 pos awal (`POS-01` sampai `POS-03`), jadwal regu 2 petugas per shift (hari ini `Shift Malam`, besok `Shift Sore`, dan besok `Shift Malam`), serta 6 akun aktif (1 Admin, 4 Petugas, 1 Warga) dengan kata sandi yang sama (`RondaDemo123!`):
  - **Admin:** `admin.demo@rondadigital.test` (`Admin Demo`, `Sekretariat RT 01`)
  - **Petugas 1:** `petugas.demo@rondadigital.test` (`Petugas Demo`, `Pos Kamling Utama`)
  - **Petugas 2:** `petugas2.demo@rondadigital.test` (`Petugas Demo 2`, `Pos Gerbang Utama`)
  - **Petugas 3:** `petugas3.demo@rondadigital.test` (`Petugas Demo 3`, `Pos Simpang Blok B`)
  - **Petugas 4:** `petugas4.demo@rondadigital.test` (`Petugas Demo 4`, `Pos Taman Belakang`)
  - **Warga:** `warga.demo@rondadigital.test` (`Warga Demo`, `Blok A No. 12`)
- **Lindungi akun demo utama saat menguji Hapus Akun:** Jangan jalankan skenario **Hapus Akun Permanen** (`TC-K01`) pada `admin.demo@rondadigital.test` sebelum seluruh pengujian Admin selesai. Daftarkan 1 akun baru khusus (misalnya `hapus.uji@example.com`) untuk menguji penghapusan akun.
- Sebelum rilis produksi, hapus seluruh data uji menggunakan [supabase/seed/demo_cleanup.sql](supabase/seed/demo_cleanup.sql) dan bersihkan folder foto uji di bucket privat `patrol-evidence`.

### 1.3 Uji Jalur Negatif, Anti-Kecurangan, dan Isolasi RLS
- Aplikasi keamanan lapangan tidak cukup hanya diuji saat semua syarat terpenuhi. Uji juga setiap penolakan sistem:
  - QR dari wilayah lain atau versi QR lama yang sudah dicabut.
  - Lokasi di luar radius geofence dan aplikasi Fake GPS (`isMocked`).
  - Perpindahan lokasi (`> 30 m`) atau jeda waktu (`> 120 detik`) antara langkah Scan QR dan pengambilan Foto.
  - Isolasi multi-tenant (`site_id`): data wilayah A tidak boleh pernah terbaca dari wilayah B.
  - Privasi antar-warga: nama pelapor anonim harus tersamar sebagai `Warga (Anonim)` dan pengajuan Rumah Kosong warga lain tidak boleh terlihat sama sekali.

### 1.4 Verifikasi Ketahanan UI (Dual-Theme, 3 State, Layar Lebar, dan Tanpa Sinyal)
- Jalankan pengujian pada **Mode Terang (`#FFFFFF`)** dan **Mode Gelap OLED (`#000000`)** untuk memastikan teks, ikon, badge status, dan peta tetap jelas dibaca (kontras WCAG AA).
- Periksa tiga status pada setiap halaman berbasis data: **Loading** (saat memuat), **Empty** (saat data kosong dengan arahan langkah lanjut), dan **Error** (saat jaringan terputus atau token bermasalah, dengan tombol coba lagi).
- Uji **Tabel Audit Patroli** pada dua ukuran layar: ponsel (`360 - 390 dp` tampilan kartu) dan tablet / layar lebar (`>= 840 dp` / `1024 px` tampilan belah 2 panel tabel + inspektor forensik).

### 1.5 Jalankan Gerbang Otomatis Sebelum Uji Manual
- Selalu pastikan kode lokal bersih dengan menjalankan kedua perintah berikut dari folder `ronda_app/`:
  ```powershell
  flutter analyze
  flutter test --timeout=30s
  ```
- Target lulus: `flutter analyze` keluar dengan `No issues found!` dan seluruh 170 tes unit serta widget lulus 100%.

---

## 2. Pre-Flight Checklist (Persiapan Lingkungan)

Pastikan seluruh poin berikut tercentang sebelum menjalankan pengujian fitur:

- [ ] **PF-01 (Migrasi SQL `0001..0007`):** Seluruh migrasi di `ronda_app/supabase/migrations/` sudah dijalankan di Supabase dan 7 pengecekan verifikasi `0007_v3_domain_delta.sql` berstatus `PASS`.
- [ ] **PF-02 (Edge Functions SOS V3):** `dispatch-sos-alert` dan `escalate-stale-sos` versi terbaru sudah di-deploy ke Supabase beserta secret `FIREBASE_PROJECT_ID` dan `FIREBASE_SERVICE_ACCOUNT_JSON`.
- [ ] **PF-03 (Konfigurasi Lokal):** File `ronda_app/.env.local` sudah terisi `SUPABASE_URL` dan `SUPABASE_ANON_KEY` yang valid (tidak ter-commit ke Git).
- [ ] **PF-04 (Konfigurasi FCM Opsional):** Jika menguji bunyi push alarm latar belakang di HP fisik, `ronda_app/android/app/google-services.json` (dengan `package_name` `id.rondadigital.ronda_app`) sudah terpasang.
- [ ] **PF-05 (Data Demo):** `supabase/seed/demo_seed.sql` sudah dijalankan sehingga keenam akun demo (1 Admin, 4 Petugas, dan 1 Warga) beserta jadwal regu wilayah `DEMO2026` siap dipakai.
- [ ] **PF-06 (Tes Otomatis Hijau):** `flutter analyze` menghasilkan 0 isu dan `flutter test --timeout=30s` meluluskan seluruh 170 tes.

---

## 3. Daftar Uji Fungsional Seluruh Fitur (`TC-A01` - `TC-K03`)

### Modul A: Autentikasi, Lupa Kata Sandi & Mode Warga Umum (`UC-01`, `UC-02`)

- [ ] **TC-A01 | Registrasi Akun Baru ke Base UI Warga Umum**
  - **Peran:** Pengguna Baru
  - **Langkah:** Buka layar **Daftar**, isi nama lengkap, nomor WhatsApp, email baru, dan kata sandi (`>= 6` karakter), lalu kirim. Uji juga input tidak valid (email tanpa `@`, sandi `< 6` karakter).
  - **Hasil Diharapkan:** Validasi menolak input salah dengan pesan Bahasa Indonesia yang jelas. Setelah daftar berhasil, pengguna langsung mendarat di **Beranda** (mode Warga Umum, belum gabung wilayah) dengan dock 4 tab aktif tanpa layar buntu.

- [ ] **TC-A02 | Login Kredensial Salah & Lupa Kata Sandi**
  - **Peran:** Pengguna Terdaftar
  - **Langkah:** Coba login dengan sandi salah. Setelah error muncul, ketuk **Lupa kata sandi?**, masukkan email terdaftar, lalu kirim.
  - **Hasil Diharapkan:** Error login tampil rapi tanpa crash. Sheet Lupa Kata Sandi memanggil reset email Supabase Auth dan menampilkan konfirmasi pengiriman tautan pemulihan.

- [ ] **TC-A03 | Peta Umum Radius `<= 1 km` Tanpa Kebocoran Data Privat**
  - **Peran:** Warga Umum (Belum Gabung Wilayah)
  - **Langkah:** Buka tab **Beranda**, **Peta**, **Jadwal**, dan **Wilayah** saat belum memiliki wilayah aktif.
  - **Hasil Diharapkan:** Beranda dan Peta hanya menampilkan ringkasan wilayah aktif dalam radius `<= 1 km` (tidak ada titik pos ronda, tidak ada pin petugas, dan tidak ada rumah kosong yang bocor). Tab **Jadwal** menampilkan kartu ajakan **Gabung Wilayah** atau **Buat Wilayah Baru**.

- [ ] **TC-A04 | SOS Terdekat Warga Umum (`<= 1 km` vs `> 1 km`)**
  - **Peran:** Warga Umum (Belum Gabung Wilayah)
  - **Langkah:** (1) Set GPS dalam radius `<= 1 km` dari wilayah aktif `DEMO2026`, tahan tombol SOS 3 detik. (2) Set GPS jauh (`> 1 km` dari wilayah aktif mana pun), tahan tombol SOS 3 detik.
  - **Hasil Diharapkan:** Pada radius `<= 1 km`, sinyal SOS terkirim ke wilayah aktif terdekat dan membuka pelacak SOS. Di luar `1 km`, sistem menampilkan panduan menghubungi nomor darurat nasional **`110 / 112`**.

---

### Modul B: Multi-Wilayah, Kode Undangan & Persetujuan Anggota (`UC-01`, `UC-02`)

- [ ] **TC-B01 | Buat Wilayah Baru Tanpa Poligon & Dukungan Wilayah Beririsan**
  - **Peran:** Pengguna Baru / Warga Umum
  - **Langkah:** Buka **Buat Wilayah Baru**, isi nama wilayah, jenis wilayah, ringkasan alamat, ketuk peta untuk menentukan titik pusat (atau gunakan titik yang berdekatan/beririsan dengan `DEMO2026`), atur radius default (`30 - 200 m`), lalu simpan.
  - **Hasil Diharapkan:** Wilayah terbentuk tanpa perlu menggambar poligon, pembuat langsung aktif berperan sebagai **Admin Wilayah**, dan wilayah baru dapat berdampingan dengan wilayah lain tanpa konflik.

- [ ] **TC-B02 | Gabung Kode Undangan (Mode Persetujuan Pengurus vs Otomatis)**
  - **Peran:** Warga Umum & Admin
  - **Langkah:** (1) Pada wilayah dengan **Wajib Persetujuan Pengurus** aktif, masukkan kode undangan 8 karakter (`DEMO2026`) dari akun baru. Cek banner status pending di Beranda Warga. Login sebagai Admin di tab **Wilayah**, setujui anggota dan tetapkan peran (`Warga` atau `Petugas`). (2) Uji juga saat opsi persetujuan dimatikan.
  - **Hasil Diharapkan:** Pada mode persetujuan, Warga melihat banner `Menunggu Persetujuan Pengurus` (bukan layar kunci buntu) dan langsung mendapat akses sesuai peran pilihan Admin setelah disetujui. Pada mode otomatis, pengguna langsung aktif sebagai `Warga`.

- [ ] **TC-B03 | Ganti Wilayah Aktif & Isolasi Multi-Tenant RLS (`site_id`)**
  - **Peran:** Pengguna Anggota 2 Wilayah
  - **Langkah:** Gabung atau buat 2 wilayah berbeda (Wilayah A dan Wilayah B). Gunakan tombol **Ganti Wilayah** di app bar, lalu cek tab **Peta**, **Jadwal**, **Laporan**, dan **Audit**.
  - **Hasil Diharapkan:** Seluruh daftar pos, jadwal, laporan, rumah kosong, dan sinyal SOS berubah total mengikuti wilayah aktif; data Wilayah A tidak pernah muncul di Wilayah B.

- [ ] **TC-B04 | Pengaturan Ronde & Regenerasi Kode Undangan Wilayah**
  - **Peran:** Admin
  - **Langkah:** Buka tab **Wilayah**, ubah pengaturan durasi **Ronde Normal (mnt)** (rentang `30 - 240`) dan **Jam Rawan (mnt)** (rentang `30 - 120`), simpan, lalu klik buat ulang kode undangan.
  - **Hasil Diharapkan:** Perubahan tersimpan ke tabel `sites`, kode undangan lama langsung tidak berlaku untuk pendaftaran baru, dan kode baru bisa disalin.

---

### Modul C: Visual V3 System B/W, Ambient Hero & Shared Role Timeline (`DESIGN.md` V3)

- [ ] **TC-C01 | Dual-Theme System Light (`#FFFFFF`) & OLED Dark (`#000000`)**
  - **Peran:** Semua Peran
  - **Langkah:** Buka tab **Wilayah -> Mode Tampilan**, ganti antara **Ikuti Sistem**, **Terang**, dan **Gelap** sambil meninjau seluruh 4 tab.
  - **Hasil Diharapkan:** Kanvas latar belakang murni `#FFFFFF` (Terang) dan `#000000` (Gelap), kartu memakai permukaan lembut tanpa garis pinggir kotak bertumpuk, dan semua teks terbaca jelas tanpa kontras pudar.

- [ ] **TC-C02 | 3 Suasana `V3AmbientHeroCard`**
  - **Peran:** Warga / Petugas / Admin
  - **Langkah:** Amati kartu hero di **Beranda** pada jam normal (`05:00 - 23:59 WIB`), pada jam rawan malam (`00:00 - 04:59 WIB`, bisa diuji via perubahan jam perangkat atau unit test), dan saat ada sinyal SOS aktif.
  - **Hasil Diharapkan:** Tampilan berubah sesuai suasana: Daytime Sky (ronde 2 jam), Peak Night Indigo + Amber (ronde 1 jam dengan indikator kentongan), dan Crimson Darurat saat SOS aktif.

- [ ] **TC-C03 | Dock 4 Tab Seragam & Tata Letak Layar Lebar (`>= 840 dp`)**
  - **Peran:** Semua Peran
  - **Langkah:** Cek bilah navigasi bawah pada layar ponsel (`Beranda | Peta | Jadwal | Wilayah`). Putar perangkat ke mode landscape / buka di emulator tablet (`>= 840 dp`).
  - **Hasil Diharapkan:** Di ponsel muncul `V3FloatingPillDock` 4 tab tanpa overflow atau teks terpotong; pada layar lebar `>= 840 dp` otomatis beralih menjadi `NavigationRail` di sisi kiri.

- [ ] **TC-C04 | Granularitas Progresif Shared Role Timeline**
  - **Peran:** Warga -> Petugas -> Admin (di wilayah yang sama)
  - **Langkah:** Bandingkan isi tab **Beranda** dari ketiga peran secara berurutan.
  - **Hasil Diharapkan:**
    - **Warga** hanya melihat progres ronde agregat (misalnya `2 dari 3 pos terpantau`), tanpa membocorkan pos spesifik mana yang belum didatangi.
    - **Petugas** melihat tombol aksi cepat 1 jempol **`Pindai Pos Terdekat`**, daftar periksa tiap pos pada ronde aktif, dan daftar prioritas Rumah Kosong.
    - **Admin** melihat ringkasan antrean audit bermasalah, grafik batang kepatuhan ronde (`V3RoundBarChart`), dan akses cepat ke Tabel Audit serta Ekspor.

---

### Modul D: Kelola Pos Hybrid & Poster QR Statis (`UC-04`)

- [ ] **TC-D01 | Tambah & Ubah Pos Hybrid Tanpa Jam Target Wajib**
  - **Peran:** Admin
  - **Langkah:** Di tab **Peta**, tambah 1 pos dengan **ketuk peta bebas** dan 1 pos dengan tombol **`Pakai Lokasi Saya`**. Periksa form editor pos.
  - **Hasil Diharapkan:** Kedua metode mengunci koordinat dengan benar, radius geofence dapat diatur, dan tidak ada kolom jam target pindai wajib per pos karena seluruh pos mengikuti ronde kolektif.

- [ ] **TC-D02 | Validasi Kode Pos Unik & Status Aktif/Nonaktif**
  - **Peran:** Admin
  - **Langkah:** Coba simpan pos dengan kode yang sudah ada (misalnya `POS-01`). Lalu ubah status 1 pos menjadi nonaktif.
  - **Hasil Diharapkan:** Kode duplikat ditolak dengan pesan jelas. Pos nonaktif tidak lagi dihitung sebagai target wajib ronde aktif.

- [ ] **TC-D03 | Poster QR Statis Khusus Admin (Tersembunyi dari HP Petugas)**
  - **Peran:** Admin & Petugas
  - **Langkah:** Login sebagai Admin -> buka detail pos -> buka **Poster QR** -> uji ekspor/bagikan PNG atau PDF. Lalu login sebagai **Petugas** dan buka detail pos yang sama di peta.
  - **Hasil Diharapkan:** Admin dapat melihat dan mencetak ulang QR statis. Pada akun **Petugas**, gambar dan kode mentah QR **tidak ditampilkan** di layar untuk mencegah kecurangan scan dari ponsel sendiri.

- [ ] **TC-D04 | Cetak Ulang QR vs Regenerasi Darurat (`Buat Ulang Kode QR Baru`)**
  - **Peran:** Admin & Petugas
  - **Langkah:** (1) Cetak ulang poster QR: cek bahwa versi QR tetap sama. (2) Tekan opsi darurat **Buat Ulang Kode QR Baru** lalu coba pindai poster QR versi lama dari akun Petugas.
  - **Hasil Diharapkan:** Cetak ulang mempertahankan versi QR agar stiker cadangan tetap valid. Setelah regenerasi darurat, stiker QR lama langsung ditolak saat dipindai Petugas.

---

### Modul E: Check-In Patroli Forensik Dual-GPS, EXIF & QR Rusak (`UC-03`)

- [ ] **TC-E01 | Google Play Prominent Disclosure Lokasi & Kamera**
  - **Peran:** Petugas (Instalasi Baru / Pertama Kali)
  - **Langkah:** Buka alur check-in atau muat ulang lokasi di Peta pertama kali -> tekan **Nanti Saja** (tolak). Ulangi lagi lalu tekan **Lanjutkan** (setuju). Tutup penuh aplikasi lalu buka kembali dan lakukan check-in kedua.
  - **Hasil Diharapkan:** Saat ditolak, OS tidak memicu kamera/lokasi dan aplikasi tetap stabil. Saat disetujui, status tersimpan permanen sehingga dialog Prominent Disclosure tidak berulang-ulang pada sesi berikutnya.

- [ ] **TC-E02 | Alur Check-In 3 Langkah Normal (`auto_verified`)**
  - **Peran:** Petugas
  - **Langkah:** Berdiri dalam radius pos (atau set GPS emulator pada titik pos) -> Langkah 1: pindai QR pos (uji juga tombol Senter) -> Langkah 2: amati HUD Dual-GPS lalu ambil foto langsung dari kamera (pastikan tidak ada tombol pilih dari galeri) -> Langkah 3: isi catatan opsional lalu kirim.
  - **Hasil Diharapkan:** Check-in tercatat `auto_verified`, hash SHA-256 dan metadata EXIF (bila tersedia dari kamera) tersimpan, foto terunggah ke bucket privat `patrol-evidence`, dan status pos berubah menjadi terverifikasi bagi seluruh anggota regu di ronde berjalan.

- [ ] **TC-E03 | Mode Darurat `Laporkan Stiker QR Rusak / Hilang`**
  - **Peran:** Petugas & Admin
  - **Langkah:** (1) Saat di luar radius pos, buka layar Scan QR dan periksa tombol **`Laporkan Stiker QR Rusak / Hilang`**. (2) Masuk ke dalam radius pos, tombol menjadi aktif -> tekan -> ambil foto langsung kondisi stiker/pos -> kirim -> periksa hasilnya di Tabel Audit Admin.
  - **Hasil Diharapkan:** Tombol nonaktif saat di luar radius. Saat dijalankan dari dalam radius, check-in tetap masuk ke server dengan status `flagged_review` dan alasan flag `Stiker QR Rusak / Hilang` agar Admin dapat meninjau foto serta mencetak ulang stiker.

- [ ] **TC-E04 | Uji Negatif Anti-Kecurangan Lapis 1**
  - **Peran:** Petugas
  - **Langkah:** Uji masing-masing skenario berikut:
    1. Pindai QR dari wilayah lain atau QR sembarang.
    2. Pindai QR valid, lalu tunggu `> 120 detik` atau pindahkan titik GPS emulator sejauh `> 35 m` sebelum mengambil foto (`QR_TO_PHOTO_DRIFT_EXCEEDED`).
    3. Kirim check-in dari lokasi di luar geofence ekstrem.
    4. Aktifkan aplikasi Mock Location / Fake GPS di HP fisik lalu coba check-in.
  - **Hasil Diharapkan:** QR asing langsung ditolak di layar scan; drift QR-ke-Foto, jarak ekstrem, dan Fake GPS menghasilkan penolakan / status `auto_rejected` beserta alasan flag yang tercatat jelas di Tabel Audit Admin.

---

### Modul F: Antrean Tanpa Sinyal (SQLite v2) & Rekonsiliasi `monotonic_ms` (`UC-03`, `UC-09`)

- [ ] **TC-F01 | Check-In Saat Mode Pesawat (Offline Queue)**
  - **Peran:** Petugas
  - **Langkah:** Aktifkan **Mode Pesawat** (matikan Wi-Fi & data seluler) -> lakukan 1 atau 2 check-in pos (QR normal atau QR rusak) -> buka sheet **`Antrean Tanpa Sinyal`**.
  - **Hasil Diharapkan:** Foto dan metadata Dual-GPS + SHA-256 tersimpan aman di SQLite lokal (`offline_checkin_queue`), muncul di daftar antrean dengan status menunggu sinyal tanpa pesan error mentah.

- [ ] **TC-F02 | Sinkronisasi Otomatis FIFO & Idempotensi**
  - **Peran:** Petugas & Admin
  - **Langkah:** Matikan Mode Pesawat hingga internet pulih; atau tekan tombol **`Sinkronkan Semua Sekarang`** berulang kali. Periksa daftar audit di akun Admin.
  - **Hasil Diharapkan:** `SyncWorker` mengunggah foto dan mengirim RPC `submit_patrol_checkin` secara berurutan, antrean kosong setelah selesai, dan di database Supabase hanya muncul tepat 1 baris per `client_event_id` (bebas duplikat).

- [ ] **TC-F03 | Rekonsiliasi Batas Ronde Offline (`01:59 -> 02:01 WIB`)**
  - **Peran:** Petugas & Admin (dan terverifikasi juga di `patrol_round_engine_test.dart` & `offline_checkin_queue_test.dart`)
  - **Langkah:** Ambil check-in offline tepat sebelum pergantian jam ronde (misalnya menit `:59`), lalu nyalakan internet dan sinkronkan setelah melewati menit `:01` jam berikutnya.
  - **Hasil Diharapkan:** Check-in tetap tercatat sah pada jendela ronde saat foto diambil (mengacu pada `captured_at_client` yang tervalidasi `monotonic_delta_ms`), bukan ronde saat paket tiba di server, dan status `missed` sementara pada jendela tersebut ikut terkoreksi.

- [ ] **TC-F04 | Manipulasi Jam HP & Reboot Saat Antre Offline**
  - **Peran:** Petugas & Admin
  - **Langkah:** (1) Saat offline, mundurkan jam sistem HP secara manual `> 10 menit`, lakukan check-in, lalu sinkronkan tanpa me-reboot HP. (2) Uji juga skenario antrean offline lalu tutup paksa / reboot HP sebelum sinkronisasi (atau jalankan `flutter test test/unit/data/offline_checkin_queue_test.dart`).
  - **Hasil Diharapkan:** Manipulasi jam tanpa reboot memicu `CLOCK_TAMPER_DETECTED` (`auto_rejected`). Sesi reboot terdeteksi sebagai `device_rebooted = true` dan bila keterlambatan `> 30 menit` masuk `flagged_review` (`OFFLINE_REBOOT_UNVERIFIED_CLOCK`) untuk ditinjau Admin.

---

### Modul G: Jadwal Regu 8 Jam, Auto-Scheduler, Tukar Jaga & Buku Mutasi (`UC-05`)

- [ ] **TC-G01 | Tampilan Kalender & Banner Aturan Ronde `2j / 1j`**
  - **Peran:** Admin, Petugas, & Warga
  - **Langkah:** Buka tab **Jadwal** pada semua peran dan pilih beberapa tanggal di kalender.
  - **Hasil Diharapkan:** Banner atas menampilkan pola 8 jam x 3 regu berkelanjutan serta label tepat **`2j Normal / 1j Rawan (00:00 - 04:59 WIB)`**. Warga hanya melihat tampilan read-only tanpa tombol edit Admin.

- [ ] **TC-G02 | Penyusun Jadwal Otomatis Multi-Petugas (`officersPerShift >= 2`)**
  - **Peran:** Admin
  - **Langkah:** Buka **Penyusun Jadwal Otomatis**, pilih minimal 2 petugas aktif, atur **Jumlah Petugas per Shift = 2**, tentukan rentang tanggal, lalu jalankan.
  - **Hasil Diharapkan:** Jadwal regu terisi 2 petugas per shift secara merata tanpa satu petugas pun dijadwalkan pada 2 shift yang saling bertabrakan.

- [ ] **TC-G03 | Tambah Shift Manual & Penolakan Tabrakan Shift**
  - **Peran:** Admin
  - **Langkah:** Tambahkan shift manual untuk 1 petugas, lalu coba tambahkan lagi shift di jam yang sama atau tumpang tindih untuk petugas tersebut.
  - **Hasil Diharapkan:** Penambahan pertama berhasil; penambahan kedua ditolak oleh validasi tabrakan (di klien maupun trigger PostgreSQL).

- [ ] **TC-G04 | Tukar Jaga Peer-to-Peer (`>= H-3j`)**
  - **Peran:** Petugas A & Petugas B (misalnya `petugas3.demo@rondadigital.test` / `petugas4.demo@rondadigital.test` pada `Shift Sore` besok dan `petugas.demo@rondadigital.test` / `petugas2.demo@rondadigital.test` pada `Shift Malam` besok)
  - **Langkah:** (1) Coba ajukan tukar jaga pada shift yang dimulai `< 3 jam` lagi. (2) Ajukan tukar jaga pada shift yang dimulai `> 3 jam` lagi ke Petugas B -> login sebagai Petugas B -> tekan **Terima** pada kotak masuk tukar jaga.
  - **Hasil Diharapkan:** Pengajuan `< 3 jam` ditolak sesuai aturan. Pengajuan `>= 3 jam` yang diterima Petugas B langsung memindahkan kepemilikan shift secara atomik di kalender kedua petugas.

- [ ] **TC-G05 | Buku Mutasi Regu (`15 - 30 Menit` Akhir Shift)**
  - **Peran:** Petugas A & Petugas B
  - **Langkah:** Buka sub-tab **Buku Mutasi** -> tulis catatan kondisi lapangan dan status aset/kunci -> kirim. Login sebagai Petugas B -> lihat kartu catatan belum dikonfirmasi yang disematkan di atas -> tekan **Konfirmasi Terima Tugas Regu**.
  - **Hasil Diharapkan:** Catatan mutasi tersimpan dan langsung muncul sebagai pinned card di akun petugas berikutnya. Setelah dikonfirmasi, status berubah menjadi `Diterima Regu` beserta nama dan waktu penerimaan.

---

### Modul H: SOS Darurat 2-Tier & Eskalasi (`UC-06`)

- [ ] **TC-H01 | Pengaman Tekan Tahan 3 Detik**
  - **Peran:** Warga
  - **Langkah:** Ketuk singkat tombol merah SOS (sekitar 1 detik) lalu lepas. Ulangi dengan menahan penuh selama 3 detik.
  - **Hasil Diharapkan:** Ketukan singkat membatalkan pengisian lingkaran tanpa memicu SOS. Tahan penuh 3 detik baru mengirim sinyal SOS ke server.

- [ ] **TC-H02 | SOS Tingkat 1: `Darurat Petugas Jaga` (`regu`)**
  - **Peran:** Warga, Petugas, Admin, & Warga Lain
  - **Langkah:** Pilih tingkat **`Darurat Petugas Jaga`** (misalnya kategori Pencurian / Medis), tahan tombol SOS 3 detik. Amati perangkat Petugas, Admin, dan akun Warga lain.
  - **Hasil Diharapkan:** `ActiveSosBanner` merah, pin SOS live di peta, dan notifikasi alarm FCM masuk ke perangkat **Petugas & Admin** wilayah. Warga lain tidak menerima siaran darurat massal.

- [ ] **TC-H03 | SOS Tingkat 2: `Darurat Massal Radius 200 m` & Tombol `Siarkan ke Warga`**
  - **Peran:** Warga, Petugas/Admin, & Warga Lain
  - **Langkah:** (1) Uji kirim SOS dengan pilihan **`Darurat Massal Radius 200 m`** (misalnya Kebakaran). (2) Pada SOS tingkat Regu yang sedang aktif, login sebagai Petugas/Admin -> buka pelacak SOS -> tekan **`Siarkan ke Warga 200 m`**.
  - **Hasil Diharapkan:** Lingkaran jangkauan 200 m tampil di peta pelacak, kolom `broadcast_to_residents_at` terisi, dan peringatan darurat tersiar ke perangkat warga aktif wilayah.

- [ ] **TC-H04 | Penanganan Respon Petugas, Batal Alarm Palsu & Eskalasi SLA**
  - **Peran:** Petugas & Pelapor
  - **Langkah:** (1) Sebagai Petugas, tekan berurutan **Tandai Menuju Lokasi** -> **Tandai Saya Sudah di Lokasi** -> **Selesaikan SOS** (isi catatan). (2) Buat 1 SOS uji lagi lalu sebagai Pelapor tekan **Batalkan Panggilan Darurat**. (3) Jika cron `escalate-stale-sos` aktif, biarkan 1 SOS uji tidak diakui melewati `sos_escalation_minutes`.
  - **Hasil Diharapkan:** Status dan waktu respon (untuk metrik median respon SOS) terbarui secara Realtime di layar Pelapor dan Petugas. Pembatalan menandai status `cancelled_false_alarm`. SOS yang melewati SLA otomatis tereskalasi.

---

### Modul I: Laporan Lingkungan Anonim & Titip Rumah Kosong (`UC-07`, `UC-08`)

- [ ] **TC-I01 | Laporan Lingkungan 5+1 Kategori & Feed Bersama Anti-Duplikasi**
  - **Peran:** Warga A & Warga B (di wilayah yang sama)
  - **Langkah:** Sebagai Warga A, buat laporan baru (pilih salah satu dari 5+1 kategori seperti `Lampu, Air & Internet` atau `Jalan & Saluran Air`, lengkapi judul, deskripsi, foto opsional, dan titik lokasi). Login sebagai Warga B lalu buka menu Laporan Lingkungan.
  - **Hasil Diharapkan:** Laporan Warga A terlihat di feed Warga B sehingga warga mengetahui kendala tersebut sudah dilaporkan dan tidak membuat laporan ganda.

- [ ] **TC-I02 | Mode Anonim (`Sembunyikan Nama Saya`)**
  - **Peran:** Warga A (Pelapor), Warga B (Pembaca), & Petugas/Admin
  - **Langkah:** Sebagai Warga A, kirim laporan baru dengan mengaktifkan toggle **`Sembunyikan Nama Saya`**. Buka laporan tersebut dari akun **Warga B**, lalu buka lagi dari akun **Petugas / Admin**.
  - **Hasil Diharapkan:** Pada akun **Warga B**, nama pelapor ditampilkan sebagai **`Warga (Anonim)`** dan ID pelapor tersamar melalui view `incident_reports_feed`. Pada akun **Petugas / Admin**, nama pelapor asli tetap terlihat untuk verifikasi tindak lanjut.

- [ ] **TC-I03 | Triage Laporan oleh Petugas/Admin**
  - **Peran:** Petugas / Admin & Warga A
  - **Langkah:** Sebagai Petugas/Admin, buka detail laporan -> ubah status ke **Diproses** lalu **Selesai** dengan catatan penyelesaian.
  - **Hasil Diharapkan:** Perubahan status dan catatan penyelesaian langsung terlihat di akun Warga A.

- [ ] **TC-I04 | Titip Rumah Kosong: Pengajuan & Isolasi Privasi Antar-Warga (RLS)**
  - **Peran:** Warga A (Pemilik Rumah), Warga B (Warga Lain), & Admin
  - **Langkah:** Sebagai Warga A, ajukan **Titip Rumah Kosong** (label rumah, tanggal mulai-selesai, kontak darurat, pin lokasi rumah). Pastikan status awal adalah **`Menunggu Persetujuan Pengurus`**. Login sebagai **Warga B** lalu cek daftar Titip Rumah Kosong dan tab **Peta**.
  - **Hasil Diharapkan:** Warga B melihat **0 baris** data rumah kosong milik Warga A dan tidak ada pin rumah kosong milik Warga A di peta Warga B.

- [ ] **TC-I05 | Persetujuan Admin, Pemeriksaan Tanpa QR (`<= 30 m`) & `Saya Sudah Kembali`**
  - **Peran:** Admin, Petugas, & Warga A
  - **Langkah:** (1) Login Admin -> setujui pengajuan Rumah Kosong Warga A. (2) Login Petugas -> lihat pin ungu prioritas di tab **Peta** -> coba periksa dari jarak `> 30 m` (harus ditolak) -> dekati `<= 30 m` -> buka `EmptyHouseCheckinScreen` -> ambil foto kamera langsung tanpa QR -> kirim. (3) Login Warga A -> buka detail pengajuan rumah kosong untuk melihat riwayat foto pemeriksaan petugas -> tekan tombol **`Saya Sudah Kembali`**.
  - **Hasil Diharapkan:** Pemeriksaan `> 30 m` diblokir; pemeriksaan `<= 30 m` sukses tanpa QR dan foto bukti tampil ke pemilik rumah. Setelah Warga A menekan **Saya Sudah Kembali**, status berubah menjadi `returned` dan pin prioritas langsung hilang dari peta Petugas.

---

### Modul J: Tabel Audit Level-2 Sortable, Kepatuhan & Ekspor CSV/PDF (`UC-10`)

- [ ] **TC-J01 | Responsivitas Tabel Audit (`390 dp` vs `>= 840 dp`)**
  - **Peran:** Admin
  - **Langkah:** Buka **Tabel Audit Patroli** dari Beranda Admin pada ponsel (`390 dp`) lalu buka pada emulator tablet/landscape (`>= 840 dp` / `1024 px`).
  - **Hasil Diharapkan:** Pada ponsel tampil daftar kartu rapi yang membuka halaman detail saat diketuk; pada layar lebar tampil antarmuka belah 2 panel (tabel di kiri, inspektor forensik lengkap di kanan).

- [ ] **TC-J02 | Pengurutan 4 Kolom & Inspeksi Forensik**
  - **Peran:** Admin
  - **Langkah:** Urutkan daftar berdasarkan **Kendala/Flag**, **Waktu**, **Titik Pos**, dan **Petugas**. Buka 1 baris audit, perbesar foto bukti, cek peta mini perbandingan Pos vs GPS Petugas, hash SHA-256, waktu EXIF, dan drift Dual-GPS.
  - **Hasil Diharapkan:** Pengurutan naik/turun bekerja instan, foto bukti termuat lewat signed URL privat, dan seluruh metadata forensik tampil rapi menggunakan font monospace.

- [ ] **TC-J03 | Override Audit Manual & Catatan Imutabel**
  - **Peran:** Admin
  - **Langkah:** Pada check-in berstatus `flagged_review` atau `auto_rejected`, pilih **Setujui** atau **Tolak**. Coba kirim dengan catatan kosong atau `< 5` karakter. Lalu isi catatan `>= 5` karakter dan simpan.
  - **Hasil Diharapkan:** Catatan `< 5` karakter ditolak. Setelah tersimpan, status efektif berubah (`manual_approved` / `manual_rejected`), entri baru muncul di riwayat audit imutabel (`checkin_audit_logs`), dan angka kepatuhan di dashboard terbarui.

- [ ] **TC-J04 | Dashboard Kepatuhan & Ekspor CSV/PDF Bulanan serta On-Demand**
  - **Peran:** Admin
  - **Langkah:** Buka **Dashboard Kepatuhan**, amati `V3RoundBarChart` dan kartu metrik. Buka **Ekspor Laporan** -> uji ekspor **CSV** dan **PDF** untuk mode **Bulanan** sekaligus mode **On-Demand** (**Hari Ini**, **Shift Malam Ini**, dan **Rentang Tanggal Khusus**).
  - **Hasil Diharapkan:** File CSV dan PDF berhasil dibuat serta dibuka/dibagikan melalui OS share sheet. PDF memuat ringkasan metrik, tabel kepatuhan ronde `2j/1j`, kinerja per petugas, dan tabel log ringkas dengan ukuran file ringan.

---

### Modul K: Kepatuhan Google Play Store, Hapus Akun Permanen & Rilis

- [ ] **TC-K01 | Alur Wajib `Hapus Akun Permanen`**
  - **Peran:** Akun Uji Khusus (`hapus.uji@example.com`)
  - **Langkah:** Login dengan akun uji khusus -> buka tab **Wilayah** -> tekan **Hapus Akun Permanen** -> cek dialog konfirmasi -> tekan **Ya, Hapus Akun Saya**. Setelah keluar ke layar Login, coba login ulang menggunakan email & sandi akun tersebut.
  - **Hasil Diharapkan:** RPC `delete_my_account` menghapus keanggotaan, profil, token perangkat, dan akun `auth.users` secara atomik; sesi langsung diarahkan ke layar Login; percobaan login ulang gagal.

- [ ] **TC-K02 | Audit Izin Aplikasi di Pengaturan OS Android**
  - **Peran:** Penguji QA (HP Android Fisik / Emulator)
  - **Langkah:** Buka **Settings -> Apps -> RondaDigital -> Permissions** di perangkat Android.
  - **Hasil Diharapkan:** Hanya muncul izin **Camera**, **Location** (hanya opsi *Allow only while using the app*, tanpa *Allow all the time*), dan **Notifications**. Tidak ada izin *Photos and videos* (`READ_MEDIA_IMAGES`) atau *Files and media*.

- [ ] **TC-K03 | Verifikasi Build Rilis & Kebersihan Copy UI**
  - **Peran:** Penguji QA / Developer
  - **Langkah:** Jalankan build rilis split ABI:
    ```powershell
    cd ronda_app
    flutter build apk --release --split-per-abi --tree-shake-icons --dart-define-from-file=.env.local
    ```
    Periksa ukuran `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` dan tinjau teks antarmuka seluruh layar.
  - **Hasil Diharapkan:** Ukuran `app-arm64-v8a-release.apk` tetap `<= 25 MB` (baseline V3 terukur `14.69 MB`), tidak ada jargon developer internal (`Privat RLS`, `Opsi C`, `monotonic_ms`, `Q1-Q11`), tidak ada emoji dekoratif, dan tidak ada tombol mati.

---

## 4. Lembar Rekapitulasi Pengujian (QA Sign-Off)

Isi tabel berikut setelah satu siklus pengujian penuh selesai dilakukan sebelum unggah ke **Google Play Console (Internal / Closed Testing)**:

| Informasi Uji | Keterangan |
| :--- | :--- |
| Tanggal Pengujian | `YYYY-MM-DD` |
| Nama Penguji | |
| Perangkat Fisik / OS | (Contoh: Samsung A54 / Android 14) |
| Emulator / Layar Lebar | (Contoh: Pixel 7 API 35 / Tablet 1024 px) |
| Versi Commit Git | (Hasil `git rev-parse --short HEAD`) |
| Ukuran `arm64-v8a` APK | (Target `<= 25 MB`) |

| Modul | Total Kasus | Lulus | Gagal | Catatan Temuan |
| :--- | :---: | :---: | :---: | :--- |
| Pre-Flight (`PF-01..06`) | 6 | | | |
| A. Autentikasi & Warga Umum | 4 | | | |
| B. Multi-Wilayah & RLS | 4 | | | |
| C. Visual V3 & Timeline | 4 | | | |
| D. Kelola Pos & QR Statis | 4 | | | |
| E. Check-In Dual-GPS & QR Rusak | 4 | | | |
| F. Offline SQLite & `monotonic_ms` | 4 | | | |
| G. Jadwal Regu & Buku Mutasi | 5 | | | |
| H. SOS 2-Tier & Eskalasi | 4 | | | |
| I. Laporan Anonim & Rumah Kosong | 5 | | | |
| J. Audit Level-2 & Ekspor | 4 | | | |
| K. Play Store & Rilis | 3 | | | |
| **Total** | **51** | | | **Status Rilis: `[ ] SIAP` / `[ ] PERLU PERBAIKAN`** |
