# Flowchart 10 Use Case (Finalized): RondaDigital (`ronda_app/`)

Dokumen ini merupakan representasi Markdown (Mermaid) 1 banding 1 dari seluruh **10 Use Case** yang telah diperbarui pada papan FigJam [RondaDigital | Flowcharts](https://www.figma.com/board/VYMliVVX9y60mFzLud9PB8/RondaDigital-%E2%80%94-Sistem-Keseluruhan?node-id=0-1) (`fileKey: VYMliVVX9y60mFzLud9PB8`, canvas `0:1`).

---

## Ringkasan Keputusan Final (Q1 - Q11)

| Use Case | Ringkasan Aturan Final |
| :--- | :--- |
| **01 Sistem keseluruhan** | Base UI setelah login = **Beranda Warga**; wilayah tanpa batas poligon (bebas beririsan); warga belum gabung tetap bisa buka Peta Umum + SOS ke petugas terdekat (`<= 1km`); SOS 2 tingkat (Opsi C). |
| **02 Login dan keanggotaan wilayah** | Rate limit bawaan Supabase Auth + alur standar **Lupa Kata Sandi** (Q1); Peta umum wilayah terdekat tanpa membocorkan titik pos/rumah kosong + SOS terdekat aktif, sedangkan Jadwal & Lapor butuh wilayah aktif (Q2); persetujuan Admin menetapkan peran `Warga`/`Petugas`/`Admin` atau auto-approve `Warga` (Q3). |
| **03 Check-in patroli dan audit** | Patroli **kolektif per ronde** (regu berpencar): **2 jam** pada jam normal, otomatis **1 jam** pada jam rawan `00:00 - 04:59` sesuai tradisi pukul tiang malam (Q5). Jendela terlewat langsung tercatat `missed` tanpa susulan mundur (Q4), **tetapi acuan jendela adalah waktu ambil riil (`captured_at_client` tervalidasi `monotonic_ms`), bukan jam tiba di server**: scan offline `01:59` yang baru tersinkron `02:01` tetap sah `auto_verified` di ronde `01:00-01:59` dan otomatis merekonsiliasi status `missed`. QR statis 1x + mode darurat `QR_BYPASSED_DAMAGED` + Dual-GPS + EXIF + SHA-256 + Tabel Audit Sortable. |
| **04 Kelola pos dan QR cetak** | Pembuatan pos hybrid (ketuk peta bebas atau pakai GPS Admin saat ini); tanpa target jam per pos (mengikuti ronde kolektif, Q6); QR dibuat 1x dan cukup cetak ulang jika rusak (regenerasi QR hanya opsi darurat kebocoran). |
| **05 Jadwal, tukar shift, dan serah terima** | Shift 8 jam (3 shift / malam) tanpa jeda kosong 2 jam, istirahat bergantian dalam regu, serah terima **Buku Mutasi** pada **15-30 menit terakhir shift** (Q5); penjadwalan manual & Auto-Scheduler mendukung **multi-petugas (regu)** per shift (Q7); tukar shift peer-to-peer H-3 jam atomik. |
| **06 SOS darurat** | Pin SOS otomatis tampil live di Peta Interaktif; 2 tingkat kedaruratan (**Opsi C / Q8**): **Darurat Regu** (Keamanan/Medis -> Petugas & Admin) dan **Darurat Massal** (Kebakaran/Kritis -> Petugas, Admin & Warga radius `150-200m`), plus auto-eskalasi SLA atau tombol manual **"Siarkan ke Warga"**. Warga belum gabung wilayah diarahkan ke wilayah aktif terdekat `<= 1km` (atau `110`/`112`). |
| **07 Laporan insiden, gangguan, dan perbaikan** | Kategori diperluas mencakup gangguan ketertiban/kerumunan, keamanan, perbaikan utilitas (WiFi/listrik/air/lampu), drainase/selokan/jalan, dan kebersihan; terlihat seluruh warga satu wilayah untuk mencegah duplikasi dengan **opsi Mode Anonim** (Q9). |
| **08 Lapor Mudik dan rumah kosong** | Pengajuan warga perlu **persetujuan Admin** -> otomatis menjadi **Pos Check-In Sementara (Prioritas)** di peta Petugas & Admin (ikon & warna pembeda; rahasia dari warga lain via RLS) -> petugas check-in di radius `<= 30m` pakai **Foto Kamera Langsung + GPS + Anti-Mock + SHA-256** (tanpa stiker QR) -> nonaktif otomatis saat warga tandai **"Sudah Kembali"** atau lewat tanggal (Q10). |
| **09 Antrean offline dan sinkronisasi** | SQLite lokal (`client_event_id`), `SyncWorker` FIFO saat sinyal pulih, unggah foto upsert + RPC idempoten, backoff `5d, 15d, 45d, maks 5m`. |
| **10 Dashboard, audit, dan ekspor** | Pilih periode **Bulanan** atau **On-Demand** (hari ini / shift aktif / rentang custom demo, Q11); tampilkan **Kartu Metrik + Visualisasi Grafik**; **Tabel Audit Lapis 2 Sortable** (`Timestamp | Pos | Petugas | Gambar | Metadata Forensik | Alasan Flag (default None) | Actions`); ekspor **CSV / PDF** ringan (metrik + tabel log tanpa ratusan foto). |

---

## 01 Sistem keseluruhan

```mermaid
flowchart LR
    S["Mulai aplikasi"] --> D1{"Sesi login aktif?"}
    D1 -- "Tidak" --> P1["Masuk / Daftar akun (base role: Warga)"]
    P1 --> P2["Buka Base UI: Beranda Warga"]
    D1 -- "Ya" --> P2

    P2 --> D2{"Punya wilayah aktif?"}
    D2 -- "Belum" --> P3["Peta umum wilayah terdekat + SOS terdekat aktif; Jadwal & Lapor terkunci CTA"]
    P3 --> D3{"Buat atau gabung wilayah?"}
    D3 -- "Buat" --> P4["Buat wilayah baru (tanpa batas poligon, boleh beririsan); aktif jadi Admin"]
    D3 -- "Gabung" --> P5["Gabung kode 8 karakter / QR undangan (pending bila perlu persetujuan Admin)"]

    D2 -- "Ya" --> P6["Pilih wilayah aktif (multi-wilayah bebas beririsan)"]
    P4 --> P6
    P5 -- "Aktif" --> P6

    P6 --> D4{"Peran di wilayah aktif?"}
    D4 -- "Admin" --> R1["Beranda Admin (Tabel Audit, Grafik, Peta Pos, Jadwal)"]
    D4 -- "Petugas" --> R2["Beranda Petugas (Peta Ronde 2j/1j, Mutasi, SOS)"]
    D4 -- "Warga" --> R3["Beranda Warga (Peta, Jadwal, SOS, Lapor, Mudik)"]

    R1 --> D5{"Koneksi tersedia saat aksi tulis?"}
    R2 --> D5
    R3 --> D5
    D5 -- "Offline" --> DB1[("Antrean lokal SQLite (client_event_id)")]
    DB1 --> W1["SyncWorker FIFO saat jaringan pulih"]
    W1 --> DB2[("Supabase (Auth, Postgres RLS, Storage, Realtime)")]
    D5 -- "Ya" --> DB2

    DB2 --> D6{"Sinyal SOS darurat baru?"}
    D6 -- "Tidak" --> E1["Sinkron Realtime sesuai RLS site_id"]
    D6 -- "Ya (SOS)" --> P7["Pin SOS live di peta + Edge Function FCM (Regu / Massal Opsi C)"]
    P7 --> D7{"Diakui sebelum batas SLA?"}
    D7 -- "Lewat SLA" --> P8["Auto-eskalasi ke Admin, Petugas & Siaga Warga"]
    P8 --> E2["Petugas menuju lokasi & selesaikan SOS"]
    D7 -- "Ya" --> E2
```

---

## 02 Login dan keanggotaan wilayah

```mermaid
flowchart LR
    S["Mulai"] --> D1{"Sudah punya akun?"}
    D1 -- "Ya" --> P1["Masuk email & kata sandi (rate limit bawaan Supabase Auth)"]
    P1 --> D2{"Autentikasi berhasil?"}
    D2 -- "Gagal" --> P2["Tampilkan error / alur standar Lupa Kata Sandi (email reset)"]
    P2 -- "Coba lagi" --> P1
    D2 -- "Ya" --> P4["Masuk Base UI: Beranda Warga (base role: Warga)"]

    D1 -- "Belum" --> P3["Daftar & isi profil (nama, WA, email, sandi)"]
    P3 --> D3{"Data valid & email belum terdaftar?"}
    D3 -- "Tidak" --> P3e["Tampilkan error validasi / email terdaftar"]
    P3e --> P3
    D3 -- "Ya" --> P4

    P4 --> D4{"Punya keanggotaan wilayah aktif?"}
    D4 -- "Ya" --> END["Akses penuh sesuai peran aktif (Warga / Petugas / Admin)"]
    D4 -- "Belum" --> P5["Peta umum wilayah terdekat (tanpa bocor pos/mudik) + SOS terdekat aktif; Jadwal & Lapor terkunci"]
    P5 --> D5{"Ada pengajuan pending?"}
    D5 -- "Ya" --> P6["Banner Menunggu Persetujuan Admin"]
    P6 -- "Ditinjau Admin" --> P9["Admin setujui & tetapkan peran (Warga / Petugas / Admin)"]
    D5 -- "Tidak" --> D6{"Buat atau gabung wilayah?"}
    D6 -- "Buat" --> P7["Isi nama, tipe, titik tengah peta & radius (tanpa poligon; boleh beririsan) -> aktif jadi Admin"]
    D6 -- "Gabung" --> P8["Masukkan kode undangan 8 karakter / QR"]
    P8 --> D7{"Wajib persetujuan Admin?"}
    D7 -- "Ya" --> P9
    D7 -- "Tidak" --> P10["Auto-approve (peran awal Warga; Admin dapat ubah peran)"]
    P7 --> END
    P9 --> END
    P10 --> END
```

---

## 03 Check-in patroli dan audit

```mermaid
flowchart LR
    S["Petugas di shift aktif lihat Peta Ronde Kolektif (2j normal | 1j jam rawan 00:00-04:59)"] --> P1["Pilih pos di jendela aktif (acuan ronde = captured_at_client + monotonic_ms, bukan jam sync)"]
    P1 --> D1{"Stiker QR fisik di pos terbaca?"}
    D1 -- "Ya" --> P2["Langkah 1: Pindai QR pos (kunci GPS & waktu Scan QR; QR disembunyikan dari HP Petugas)"]
    P2 --> D2{"Format, site_id & versi QR valid?"}
    D2 -- "Tidak" --> P2e["Error QR tidak valid / bukan wilayah ini"]
    P2e -- "Scan ulang" --> P2
    D2 -- "Ya" --> P3["Langkah 2: Foto kamera langsung (tanpa galeri) + kunci GPS & waktu Foto + EXIF"]

    D1 -- "Rusak / Hilang" --> D3{"GPS petugas di dalam radius pos?"}
    D3 -- "Tidak" --> P3e["Tolak: dekati titik pos terlebih dahulu"]
    D3 -- "Ya" --> P3d["Mode QR_BYPASSED_DAMAGED: foto langsung kondisi stiker/pos rusak"]
    P3d --> P4["Kompres JPEG + hitung Hash SHA-256 + ukur jarak & jeda QR-ke-Foto"]
    P3 --> P4

    P4 --> P5["Langkah 3: Konfirmasi, pra-cek lokal & catatan opsional"]
    P5 --> D4{"Koneksi tersedia?"}
    D4 -- "Offline" --> DB1[("Simpan foto + SHA-256 + Dual-GPS ke SQLite (client_event_id)")]
    DB1 --> W1["SyncWorker FIFO saat jaringan pulih"]
    W1 --> P6["Unggah Storage privat + RPC submit_patrol_checkin (idempoten)"]
    D4 -- "Ya" --> P6

    P6 --> P7["Verifikasi Lapis 1: HMAC QR, Mock GPS, Jarak Pos, Selisih QR-ke-Foto, EXIF/Waktu, SHA-256, Akurasi"]
    P7 --> D5{"Hasil verifikasi otomatis?"}
    D5 -- "Lolos" --> R1["auto_verified di ronde saat foto diambil (scan 01:59 sync 02:01 tetap sah & rekonsiliasi status missed)"]
    D5 -- "Soft Flag" --> R2["flagged_review (GPS kurang akurat / QR rusak / HP reboot saat antre offline > 30m)"]
    D5 -- "Hard Fail" --> R3["auto_rejected (Mock GPS / jarak ekstrem / drift QR-Foto / manipulasi jam HP / hash rusak)"]
    R1 --> P8["Verifikasi Lapis 2: Tabel Audit Admin (Sortable by Flag, Foto, Metadata, Actions)"]
    R2 --> P8
    R3 --> P8
    P8 --> D6{"Admin override manual (catatan >= 5 kar)?"}
    D6 -- "Setujui" --> M1["manual_approved + log imutabel"]
    D6 -- "Tolak" --> M2["manual_rejected + log imutabel"]
    D6 -- "Tetap" --> END["Status efektif & kepatuhan ronde diperbarui"]
    M1 --> END
    M2 --> END
```

---

## 04 Kelola pos dan QR cetak

```mermaid
flowchart LR
    S["Admin buka Peta & Kelola Pos"] --> D1{"Pilih aksi pos?"}
    D1 -- "Tambah Pos" --> D2{"Cara tentukan titik pos?"}
    D2 -- "Peta Bebas" --> P1["Ketuk titik peta bebas (boleh beririsan dengan wilayah lain)"]
    D2 -- "GPS Saya" --> P2["Gunakan koordinat GPS Admin saat berada di lokasi"]
    P1 --> P3["Isi kode pos, nama & radius geofence (tanpa target jam; ikut ronde kolektif)"]
    P2 --> P3
    P3 --> D3{"Data valid & kode unik?"}
    D3 -- "Tidak" --> P3e["Tampilkan error validasi / kode duplikat"]
    P3e --> P3
    D3 -- "Ya" --> P4["Simpan pos (QR dibuat 1 kali saja secara permanen)"]
    P4 -- "Cetak QR" --> P5["Ambil payload QR khusus Admin (stiker rusak cukup cetak ulang)"]

    D1 -- "Cetak Ulang QR" --> P5
    D1 -- "Darurat Bocor" --> P6["Opsi darurat kebocoran: cabut & regenerasi token QR baru"]
    P6 --> P5
    P5 --> P7["Pratinjau & ekspor Poster QR (PNG / PDF)"]
    P7 --> END["Peta & daftar pos diperbarui"]
    D1 -- "Edit / Status" --> P8["Ubah detail pos atau aktifkan / nonaktifkan pos"]
    P8 --> END
```

---

## 05 Jadwal, tukar shift, dan serah terima

```mermaid
flowchart LR
    S["Siklus Jadwal Regu, Tukar Shift & Buku Mutasi"] --> P1["Template shift (8j x 3 / malam) + aturan ronde: 2j normal | 1j jam rawan 00:00-04:59"]
    P1 --> D1{"Metode susun jadwal?"}
    D1 -- "Manual" --> P2["Manual: pilih tanggal, template & regu multi-petugas (misal 2-3 orang)"]
    D1 -- "Otomatis" --> P3["Auto-Scheduler: periode, jumlah petugas per shift & rasio kerja:libur"]
    P2 --> D2{"Ada petugas bentrok jadwal?"}
    P3 --> D2
    D2 -- "Ya" --> P2e["Tolak konflik; sesuaikan regu"]
    D2 -- "Tidak" --> P4["Simpan roster kalender (table_calendar)"]
    P4 --> P5["Petugas lihat jadwal regu"]
    P5 --> D3{"Ajukan tukar shift?"}
    D3 -- "Ya" --> P6["Pilih rekan, shift balasan opsional & alasan"]
    P6 --> D4{">= H-3j, maks 1 pending & bebas bentrok?"}
    D4 -- "Tidak" --> P6x["Tolak pengajuan"]
    D4 -- "Ya" --> P7["Pending (kedaluwarsa H-3j)"]
    P7 --> D5{"Disetujui rekan / override Admin < H-3j?"}
    D5 -- "Tidak / Lewat" --> P7x["Status rejected / expired"]
    D5 -- "Ya" --> P8["RPC accept_shift_swap: tukar jadwal atomik"]
    D3 -- "Tidak" --> P9["Regu jalankan shift aktif (patroli kolektif berpencar & istirahat bergantian)"]
    P8 --> P9
    P9 --> P10["Tulis Buku Mutasi pada 15-30 menit terakhir shift (SQLite jika offline)"]
    P10 --> P11["Regu shift berikutnya baca catatan tersemat"]
    P11 --> END["Konfirmasi Terima Shift"]
```

---

## 06 SOS darurat

```mermaid
flowchart LR
    S["Warga (terdaftar/belum), Petugas, atau Admin darurat"] --> P1["Pilih tingkat & kategori (Darurat Regu / Darurat Massal) + tahan SOS 3 detik"]
    P1 --> D1{"Ditahan penuh 3 detik?"}
    D1 -- "Tidak" --> E0["Batal aman; SOS tidak dikirim"]
    D1 -- "Ya" --> D2{"Sudah gabung wilayah atau ada wilayah aktif <= 1km?"}
    D2 -- "Tidak ada" --> P2["Tidak ada wilayah aktif di sekitar: arahkan panggil 110 / 112"]
    D2 -- "Ada target" --> D3{"Ada SOS aktif / cooldown 30d?"}
    D3 -- "Ya" --> P3["Cegah duplikat; buka pelacak SOS aktif"]
    D3 -- "Tidak" --> P4["Simpan sos_events open + GPS + tampilkan Pin SOS live otomatis di Peta Interaktif"]
    P4 --> D4{"Tingkat kedaruratan (Opsi C)?"}
    D4 -- "Darurat Regu" --> P5["Darurat Regu (Keamanan/Medis): Realtime + FCM Alarm ke Petugas & Admin"]
    D4 -- "Massal / Kebakaran" --> P6["Darurat Massal (Kebakaran/Kritis): Alarm ke Petugas, Admin & Warga radius 150-200m"]
    P5 --> D5{"Perkembangan saat open?"}
    P6 --> D5
    D5 -- "Batal pelapor" --> E1["Pelapor batalkan: cancelled_false_alarm (+ alasan)"]
    D5 -- "Lewat SLA / Siar" --> P7["Lewat SLA / klik Siarkan ke Warga: eskalasi ke Admin, Petugas & Siaga Warga"]
    P7 -- "Direspons" --> P8["Petugas tanggapi: acknowledged (nama & jarak live) -> on_scene"]
    D5 -- "Petugas menuju lokasi" --> P8
    P8 --> P9["Isi catatan penyelesaian & foto opsional"]
    P9 --> E2["Status akhir: resolved & waktu respons tercatat"]
```

---

## 07 Laporan insiden, gangguan, dan perbaikan

```mermaid
flowchart LR
    S["Warga terdaftar, Petugas, atau Admin buat laporan"] --> P1["Pilih kategori (Gangguan Kerumunan, Keamanan, Utilitas WiFi/Listrik/Air, Selokan/Jalan, Kebersihan), judul, pin & foto"]
    P1 --> P2["Opsi Mode Anonim (sembunyikan nama pelapor di feed warga; Admin & Petugas tetap tahu)"]
    P2 --> D1{"Data & foto valid (<= 1.5 MB)?"}
    D1 -- "Tidak" --> P1e["Tampilkan perbaikan form"]
    P1e --> P1
    D1 -- "Ya" --> D2{"Koneksi tersedia?"}
    D2 -- "Offline" --> DB1[("Simpan offline_report_queue SQLite (client_event_id)")]
    DB1 --> W1["SyncWorker unggah saat jaringan pulih"]
    W1 --> P3["Tersimpan open; tampil di feed seluruh warga satu wilayah (cegah laporan duplikat)"]
    D2 -- "Ya" --> P3
    P3 --> P4["Admin / Petugas tinjau & triase laporan"]
    P4 --> D3{"Keputusan triase?"}
    D3 -- "Tindak lanjut" --> P5["Set in_progress (sedang ditangani / diperbaiki)"]
    P5 --> P6["Set resolved + catatan hasil"]
    D3 -- "Tolak" --> P7["Set rejected + alasan"]
    P6 --> END["Pelapor & warga wilayah lihat progres Realtime"]
    P7 --> END
```

---

## 08 Lapor Mudik dan rumah kosong

```mermaid
flowchart LR
    S["Warga terdaftar ajukan Lapor Rumah Kosong / Mudik"] --> P1["Isi label rumah, pin peta, tgl mulai-selesai, kontak darurat & catatan"]
    P1 --> D1{"Valid & tgl selesai >= mulai?"}
    D1 -- "Tidak" --> P1e["Perbaiki isian"]
    P1e --> P1
    D1 -- "Ya" --> DB1[("Simpan pending_approval di empty_house_watches (RLS: hanya pemilik, Petugas & Admin)")]
    DB1 --> D2{"Disetujui Admin wilayah?"}
    D2 -- "Tolak" --> E0["Ditolak Admin (cegah pin palsu)"]
    D2 -- "Setujui" --> P2["Otomatis jadi Pos Check-In Sementara (Prioritas) di peta Petugas & Admin (ikon & warna pembeda; rahasia dari warga lain)"]
    P2 -- "Masuk tgl pantau" --> P3["Petugas check-in di radius <= 30m: Foto Kamera Langsung + GPS + Anti-Mock + SHA-256 (tanpa stiker QR)"]
    P3 --> P4["Pemilik rumah terima riwayat pantauan & bukti foto; masuk kepatuhan ronde"]
    P4 --> D3{"Warga tandai Sudah Kembali / batal / lewat tanggal?"}
    D3 -- "Ronde berikut" --> P3
    D3 -- "Ya" --> END["Pos sementara otomatis nonaktif & hilang dari peta patroli"]
```

---

## 09 Antrean offline dan sinkronisasi

```mermaid
flowchart LR
    S["Kirim Check-In, Laporan, atau Buku Mutasi"] --> D1{"Koneksi tersedia?"}
    D1 -- "Ya" --> P1["Unggah Storage & kirim Supabase"]
    P1 --> D2{"Berhasil tanpa putus?"}
    D2 -- "Ya" --> E1["Tersimpan & antrean bersih"]
    D1 -- "Tidak" --> DB1[("Simpan payload + foto lokal ke SQLite (client_event_id)")]
    D2 -- "Tidak" --> DB1
    DB1 --> P2["Tampilkan badge jumlah antrean di header"]
    P2 --> D3{"Sinyal pulih / buka app / Sinkronkan Sekarang?"}
    D3 -- "Ya" --> P3["SyncWorker FIFO (Check-In, Laporan, Mutasi)"]
    P3 --> P4["Unggah foto Storage (upsert) & kirim idempoten (client_event_id + delta monotonic_ms agar scan 01:59 sync 02:01 tetap masuk ronde 01:00-01:59)"]
    P4 --> D4{"Respons server?"}
    D4 -- "Sukses" --> E1["Tersimpan, rekonsiliasi status ronde (hapus missed palsu) & antrean bersih"]
    D4 -- "Gagal sementara" --> P5["Backoff 5d, 15d, 45d, maks 5m"]
    P5 --> P3
    D4 -- "Gagal permanen" --> E2["Stop retry; tampilkan error di lembar antrean -> Tunggu tindakan pengguna"]
```

---

## 10 Dashboard, audit, dan ekspor

```mermaid
flowchart LR
    S["Admin buka Monitor, Audit & Rekap"] --> P1["Pilih periode: Bulanan atau On-Demand (hari ini / shift aktif / rentang custom demo)"]
    P1 --> D1{"Ada data pada periode ini?"}
    D1 -- "Tidak" --> E0["Empty State jujur & CTA awal"]
    D1 -- "Ya" --> P2["Tampilkan Kartu Metrik Riil + Visualisasi Grafik (Tren Kepatuhan Ronde 2j/1j & Proporsi Status)"]
    P2 --> D2{"Buka Tabel Audit Lapis 2?"}
    D2 -- "Ya" --> P3["Tabel Sortable (by Flag/Waktu/Pos): Timestamp | Pos | Petugas | Gambar | Metadata Forensik | Alasan Flag (default None) | Actions"]
    P3 --> D3{"Override manual (catatan >= 5 kar)?"}
    D3 -- "Setujui" --> P4["Set manual_approved + log imutabel + hitung ulang grafik"]
    D3 -- "Tolak" --> P5["Set manual_rejected + log imutabel + hitung ulang grafik"]
    D2 -- "Langsung ekspor" --> D4{"Ekspor rekap (Bulanan / On-Demand)?"}
    P4 --> D4
    P5 --> D4
    D4 -- "Tidak" --> END["Selesai"]
    D4 -- "Ya" --> D5{"Format ekspor?"}
    D5 -- "CSV" --> P6["Generate CSV tabel log check-in & audit lengkap"]
    D5 -- "PDF" --> P7["Generate PDF ringkasan metrik & tabel log (ringan tanpa ratusan foto)"]
    P6 --> P8["Buka Native Share Sheet"]
    P7 --> P8
    P8 --> END
```
