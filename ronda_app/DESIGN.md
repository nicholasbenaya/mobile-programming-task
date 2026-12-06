# Design System & Visual Direction: RondaDigital (Multi-Tenant)

> **Active Design Direction (Phase 15 Pilar 4):** Lihat [Bagian 11: Warm Graphite & Deep Pine-Slate, Hierarki Radius & Expanding Pill Dock](#11-v3-design-system-warm-graphite--deep-pine-slate-ambient-mood-widgets--expanding-pill-dock) untuk sistem desain aktif (`Warm Alabaster #F8F9FA` & `Warm Graphite #111315`, aksen `Deep Pine-Slate #1E3A3A` & `Muted Brass`, hierarki radius proporsional `10/12/16/18/24/999`, Expanding Pill Dock 4 tab seragam `Beranda | Peta | Jadwal | Profil`, dan Shared Role Timeline lintas peran). Bagian 9 dan 10 disimpan sebagai `[Archive V2]`.

| Field | Value |
| :--- | :--- |
| **Brand Name** | RondaDigital (placeholder geometric shield-pin mark `[LOGO]` until owner supplies final vector logo) |
| **Product Type** | Multi-Tenant Community Patrol, Shift Operations, Forensic Verification & Emergency SOS Mobile App (Flutter) |
| **Visual Language** | Civic Operational (authoritative high-contrast surfaces, structured field readability, disciplined patrol-amber focal accent, zero decorative clutter) |
| **Dial** | `ENERGY 2 / RHYTHM 2 / MOTION 1` |
| **Themes** | Dual Light Mode + Dark Mode (both first-class and WCAG AA verified; supports system default plus explicit user theme toggle for daytime admin review vs night-shift patrols) |

---

## 1. Design Read & Identity Direction

> Reading this as: operational field-security and neighborhood safety mobile app for site admins, night-shift patrol officers, and residents across Indonesian villages and housing estates, in a Civic Operational visual language, dial `ENERGY 2 / RHYTHM 2 / MOTION 1`.

### Why These Three Dials
- **ENERGY 2 (Balanced):** Clear operational authority without feeling lifeless or playful. High-contrast headers, decisive primary actions, and prominent SOS/scan affordances command attention when stress is high.
- **RHYTHM 2 (Consistent with purposeful breaks):** Operational lists (schedules, check-in logs, reports) follow predictable scannable density, broken intentionally by full-bleed map canvases, full-screen camera/QR viewfinders, and high-emphasis emergency banners when an active alert exists.
- **MOTION 1 (Functional feedback only):** Tactile press feedback, smooth sheet/route transitions, and deterministic progress rings (3-second SOS hold). Zero endless pulsing loops, floating icons, or decorative bounce animations.

### Liveliness Levers
1. **One focal point per screen:** Each screen organizes around the single decision the user needs to make (e.g., on Officer Map: the active checkpoint scan CTA; on Admin Audit: the evidence photo + GPS accuracy comparison; on Resident Home: active patrol reassurance + accessible SOS hold control).
2. **Hierarchical contrast:** Strong weight and scale separation between operational titles, structured status indicators, and crisp monospaced forensic readings (coordinates, distances, timestamps).
3. **Whitespace as structure:** Clear 16 dp screen gutters and 20-24 dp section separation group related data instead of wrapping every single element in heavy shadowed cards.
4. **One deliberate accent:** Signal Lantern Amber (`#B45309` light / `#F59E0B` dark) is reserved exclusively for active operational focus (current patrol window, active check-in prompt, selected calendar day, active navigation state).
5. **Identity motif:** Crisp 1 dp structured borders paired with compact **forensic data strips** (monospaced coordinate, timestamp, and verification state tags) that visually echo real field logbooks and inspection equipment.

---

## 2. Color System (WCAG AA Verified via `contrast-check.py`)

Active palette stays strictly disciplined: 1 neutral slate-ink family, 1 core brand color (Civic Patrol Navy / Steel), and 1 operational accent (Signal Lantern Amber). Semantic status hues (Forest Emerald for Verified, Crimson Alert for SOS/Rejected) appear strictly on real operational states, never as decoration.

### 2.1 Light Mode Tokens (Daytime Admin & Resident Use)

| Token | Hex | Role | Usage Rule |
| :--- | :--- | :--- | :--- |
| `canvas` | `#F4F6F8` | App scaffold background | Cool slate mist that cuts harsh white glare outdoors. |
| `surface` | `#FFFFFF` | Primary cards, sheets, app bars | Clean ground plane for data lists, forms, and map overlays. |
| `surfaceSubtle` | `#E9EEF3` | Input fills, recessed wells | Secondary info containers and inactive chips. |
| `inkPrimary` | `#0F172A` | Primary headings & body ink | Highest legibility under sunlight. |
| `inkSecondary` | `#475569` | Captions, metadata labels | Timestamps, secondary subtitles, helper text. |
| `brandPrimary` | `#153243` | Core Civic Patrol Navy | Primary action buttons, active headers, brand identity. |
| `onBrandPrimary` | `#FFFFFF` | Text/icons on `brandPrimary` | Button labels and primary icon glyphs. |
| `accentOperational` | `#B45309` | Signal Amber (text/icon on light) | Active shift indicator, selected calendar focus, active scan window label. |
| `accentFill` | `#F59E0B` | Signal Amber fill (high visibility) | Active checkpoint map halo, primary scan emphasis paired with `#0F172A` ink. |
| `borderHairline` | `#CBD5E1` | Structural dividers & card outlines | `1 dp` crisp separators. |
| `borderInteractive` | `#64748B` | Input outlines, outlined buttons | Meets WCAG 1.4.11 >= 3.0:1 non-text contrast. |
| `statusVerified` | `#047857` | Verified / On-time / Safe | Text & icon on `surface` or `statusVerifiedTint` (`#ECFDF5`). |
| `statusFlagged` | `#92400E` | Needs Manual Audit / Pending | Text & icon on `statusFlaggedTint` (`#FEF3C7`). |
| `statusEmergency` | `#B91C1C` | SOS Button Fill / Rejected / Missed | Solid SOS button (`#FFFFFF` ink) or alert text (`#991B1B` on `#FEE2E2`). |

### 2.2 Dark Mode Tokens (Night-Shift Patrol Comfort)

| Token | Hex | Role | Usage Rule |
| :--- | :--- | :--- | :--- |
| `canvas` | `#0B111A` | Night Watch scaffold | Low-glare deep navy charcoal to preserve officer night vision. |
| `surface` | `#131C2A` | Primary cards & list surfaces | Subtle tonal step above canvas without glowing shadows. |
| `surfaceElevated` | `#1B273A` | Bottom sheets, dialogs, nav bar | Clear elevation layer via surface tone instead of blur/glow. |
| `inkPrimary` | `#F1F5F9` | Primary headings & body ink | High readability in dark environments without pure-white halation. |
| `inkSecondary` | `#A3B3C6` | Captions & metadata labels | Readable secondary copy on both `surface` and `surfaceElevated`. |
| `brandPrimary` | `#5FA8D3` | Calm Steel Blue | Primary CTA buttons (paired with `#0B111A` dark ink) & focus rings. |
| `onBrandPrimary` | `#0B111A` | Ink on `brandPrimary` | Crisp dark text on steel blue controls. |
| `accentOperational` | `#F59E0B` | Signal Lantern Amber | Active shift window, active scan cue (paired with `#0B111A` ink on fill). |
| `borderHairline` | `#263449` | Card edges & dividers | Subtle structural lines. |
| `borderInteractive` | `#6E829B` | Input outlines, outlined controls | Meets WCAG 1.4.11 >= 3.0:1 non-text contrast against `#131C2A`. |
| `statusVerified` | `#34D399` | Verified / Safe | Text & icon on `surface` or `statusVerifiedTint` (`#0B2E26`). |
| `statusFlagged` | `#FBBF24` | Needs Manual Audit / Pending | Text & icon on `statusFlaggedTint` (`#332207`). |
| `statusEmergency` | `#FCA5A5` | Alert text/icon on dark tint (`#3B1219`) | Used for alert text; solid SOS buttons use `#B91C1C` or `#DC2626` with `#FFFFFF` ink. |

### 2.3 Verified WCAG AA Contrast Matrix (Computed)

| Mode | Foreground | Background | Ratio | Normal Text (4.5:1) | Large / UI (3.0:1) |
| :--- | :--- | :--- | :---: | :---: | :---: |
| Light | `#0F172A` (`inkPrimary`) | `#FFFFFF` (`surface`) | **17.85:1** | PASS | PASS |
| Light | `#0F172A` (`inkPrimary`) | `#F4F6F8` (`canvas`) | **16.48:1** | PASS | PASS |
| Light | `#475569` (`inkSecondary`) | `#FFFFFF` (`surface`) | **7.58:1** | PASS | PASS |
| Light | `#475569` (`inkSecondary`) | `#F4F6F8` (`canvas`) | **6.99:1** | PASS | PASS |
| Light | `#FFFFFF` (`onBrandPrimary`) | `#153243` (`brandPrimary`) | **13.38:1** | PASS | PASS |
| Light | `#B45309` (`accentOperational`) | `#FFFFFF` (`surface`) | **5.02:1** | PASS | PASS |
| Light | `#B45309` (`accentOperational`) | `#F4F6F8` (`canvas`) | **4.64:1** | PASS | PASS |
| Light | `#0F172A` (`inkPrimary`) | `#F59E0B` (`accentFill`) | **8.31:1** | PASS | PASS |
| Light | `#047857` (`statusVerified`) | `#ECFDF5` (`verifiedTint`) | **5.21:1** | PASS | PASS |
| Light | `#92400E` (`statusFlagged`) | `#FEF3C7` (`flaggedTint`) | **6.37:1** | PASS | PASS |
| Light | `#FFFFFF` (SOS label) | `#B91C1C` (`statusEmergency`) | **6.47:1** | PASS | PASS |
| Light | `#991B1B` (alert text) | `#FEE2E2` (`emergencyTint`) | **6.80:1** | PASS | PASS |
| Light | `#64748B` (`borderInteractive`) | `#F4F6F8` (`canvas`) | **4.39:1** | UI Border | PASS (1.4.11) |
| Dark | `#F1F5F9` (`inkPrimary`) | `#0B111A` (`canvas`) | **17.28:1** | PASS | PASS |
| Dark | `#F1F5F9` (`inkPrimary`) | `#131C2A` (`surface`) | **15.62:1** | PASS | PASS |
| Dark | `#F1F5F9` (`inkPrimary`) | `#1B273A` (`surfaceElevated`) | **13.71:1** | PASS | PASS |
| Dark | `#A3B3C6` (`inkSecondary`) | `#131C2A` (`surface`) | **8.00:1** | PASS | PASS |
| Dark | `#A3B3C6` (`inkSecondary`) | `#1B273A` (`surfaceElevated`) | **7.03:1** | PASS | PASS |
| Dark | `#0B111A` (`onBrandPrimary`) | `#5FA8D3` (`brandPrimary`) | **7.24:1** | PASS | PASS |
| Dark | `#5FA8D3` (`brandPrimary`) | `#131C2A` (`surface`) | **6.54:1** | PASS | PASS |
| Dark | `#5FA8D3` (focus ring) | `#1B273A` (`surfaceElevated`) | **5.74:1** | UI Focus | PASS (1.4.11) |
| Dark | `#F59E0B` (`accentOperational`) | `#131C2A` (`surface`) | **7.97:1** | PASS | PASS |
| Dark | `#0B111A` (ink on accent) | `#F59E0B` (`accentOperational`) | **8.81:1** | PASS | PASS |
| Dark | `#34D399` (`statusVerified`) | `#0B2E26` (`verifiedTint`) | **7.62:1** | PASS | PASS |
| Dark | `#FBBF24` (`statusFlagged`) | `#332207` (`flaggedTint`) | **9.16:1** | PASS | PASS |
| Dark | `#FCA5A5` (`statusEmergency`) | `#3B1219` (`emergencyTint`) | **8.60:1** | PASS | PASS |
| Dark | `#FFFFFF` (SOS label) | `#DC2626` (SOS dark fill) | **4.83:1** | PASS | PASS |
| Dark | `#6E829B` (`borderInteractive`) | `#131C2A` (`surface`) | **4.34:1** | UI Border | PASS (1.4.11) |

---

## 3. Typography System (Offline-Safe & Size-Conscious)

Bundle local `.ttf` font files directly in `ronda_app/assets/fonts/` instead of relying on runtime `google_fonts` downloads (guarantees offline rendering and keeps APK overhead under ~280 KB).

- **Primary UI Font:** `Plus Jakarta Sans` (weights `400 Regular`, `500 Medium`, `700 Bold`).
  - *Why:* Designed by an Indonesian foundry with clear open counters and crisp Bahasa Indonesia readability across compact phone screens and field light conditions.
- **Forensic Data Font:** `JetBrains Mono` (weight `400 Regular` only).
  - *Why:* Tabular monospace alignment makes GPS coordinates (`-7.28251, 112.79548`), Haversine distances (`14.2 m`), timestamps (`22:34:09 WIB`), invite codes, and SHA-256 checksums scannable without digit jitter. Strictly banned on marketing headlines or decorative banners (R-06).

### Mobile Type Scale (Respects System `textScaler` up to 200%)

| Style | Font | Size (sp) | Weight | Line Height | Usage |
| :--- | :--- | :---: | :---: | :---: | :--- |
| `headlineMedium` | Plus Jakarta Sans | 22 | 700 | 1.25 | Screen titles & onboarding headers. |
| `titleLarge` | Plus Jakarta Sans | 18 | 700 | 1.30 | Section headers, sheet titles, SOS alert titles. |
| `titleMedium` | Plus Jakarta Sans | 15 | 700 | 1.35 | Card titles, checkpoint names, officer names. |
| `bodyLarge` | Plus Jakarta Sans | 15 | 400 | 1.45 | Report descriptions, handover notes, dialogs. |
| `bodyMedium` | Plus Jakarta Sans | 13.5 | 400 | 1.45 | Secondary details, audit reasons, list subtitles. |
| `labelLarge` | Plus Jakarta Sans | 14 | 700 | 1.20 | Primary buttons, tab labels. |
| `labelSmall` | Plus Jakarta Sans | 12 | 500 | 1.25 | Status chips, navigation labels (never below 11.5 sp). |
| `forensicMono` | JetBrains Mono | 12.5 | 400 | 1.35 | GPS lat/lng, distance, accuracy, UTC/WIB timestamps, photo hash prefix. |

---

## 4. Layout, Spacing, Radius & Mobile Ergonomics

### 4.1 Spacing & Radius Scale
- **Spacing tokens:** `4`, `8`, `12`, `16` (default screen horizontal margin), `20`, `24` (section gap), `32`.
- **Radius hierarchy (R-11, never uniform pill-everything):**
  - `6 dp`: Forensic metadata chips and compact status tags (sharp, instrument-like).
  - `10 dp`: Inputs, buttons, list containers.
  - `14 dp`: Primary content cards and map overlay cards.
  - `20 dp` (top corners only): Modal bottom sheets.
  - `999 dp` (full circle): Reserved strictly for the circular 3-second SOS hold trigger, user avatars, and map recenter FAB.
- **Elevation & Shadow (R-12, R-13):**
  - Cards sit flat with `1 dp` `borderHairline` (elevation `0`).
  - Elevation (`2-4 dp`) is reserved strictly for floating map controls, bottom sheets, and active SOS alert banners. Zero neon glows or stacked glassmorphism.

### 4.2 Mobile Ergonomics & Responsive Reflow
- **Minimum tap target:** `48 x 48 dp` for primary actions and bottom navigation items; minimum `44 x 44 dp` with at least `8 dp` gap for icon actions and chips.
- **Responsive breakpoints:**
  - Compact Phone (`< 600 dp`): Single-column scroll, `NavigationBar` at bottom, full-width bottom sheets.
  - Medium / Tablet (`600-839 dp`): `NavigationRail` on left, 2-column grid for Admin Audit photo + forensic panel side-by-side.
  - Expanded (`>= 840 dp`): Persistent split pane for Map + Checkpoint Inspector or Audit List + Evidence Detail.
- **Safe areas & keyboard resilience:** Always wrap forms in scrollable views with `MediaQuery.viewInsetsOf(context).bottom` padding so the software keyboard never covers submit buttons or notes fields. Always reserve bottom navigation height (`SafeArea`) so list tails remain tappable.

---

## 5. Role-Based Navigation & Screen Map (Zero Dead Destinations)

Every role sees only the destinations it genuinely uses. Each navigation bar has 4 clear items with icon + Indonesian label (no bare icon-only bars, no hidden burger menus for primary flows).

### 5.1 Onboarding & Auth Flow (Unauthenticated / No Active Site)
1. **Sign In / Register Screen:** Clean Email + Password form, registration collects Full Name + WhatsApp Number.
2. **Site Selector / Onboarding Screen:** Lists joined sites (with role badge & pending approval status) plus two decisive actions: **Buat Wilayah Baru** and **Gabung Pakai Kode Undangan**.

### 5.2 Officer Shell (`officer`)
Bottom Nav (4 tabs):
1. **Patroli (Map-First Home):** Top compact shift status strip (shift name, hours, offline queue sync badge if > 0) + interactive `flutter_map` showing checkpoints, active SOS pin, and active Empty House pins + floating primary CTA **Scan Pos Patroli**. Bottom sheet lists shift checkpoints and live distance.
2. **Jadwal & Mutasi:** Top segmented switcher between **Jadwal & Tukar Shift** (`table_calendar` + incoming/outgoing peer swap cards) and **Buku Mutasi** (unread handover banner + chronological handover log + compose note button).
3. **Laporan:** Tabbed list of site non-SOS incident reports with status filter + **Buat Laporan** action.
4. **SOS & Profil:** Prominent **Tombol Darurat SOS (Tahan 3 Detik)**, active SOS incident queue with **Tanggapi / Menuju Lokasi** action, site switcher, theme toggle (Sistem / Terang / Gelap), and sign out.

### 5.3 Admin Wilayah Shell (`admin`)
Bottom Nav (4 tabs):
1. **Monitor & Audit:** Priority operational view built around the admin's key decisions:
   - Active SOS Alert Card (pinned at top only when an SOS is `open`/`escalated`).
   - Pending Manual Check-in Audit Queue (`Perlu Tinjauan` / `Ditolak Otomatis` count + direct list to inspect evidence).
   - Interactive Site Patrol Map toggle (with **Kelola Pos & Cetak QR** entry point).
   - Real compliance summary for current shift/month + **Ekspor Rekap (CSV/PDF)**.
2. **Jadwal:** `table_calendar` roster manager, **Buat Jadwal Otomatis**, manual assignment sheet, shift swap audit history, and **Buku Mutasi** viewer.
3. **Laporan:** Triage inbox for resident/officer non-SOS reports (`Baru`, `Diproses`, `Selesai`) + Empty House watch list (`Lapor Mudik`).
4. **Wilayah & Anggota:** Site settings (name, geofence radius, SOS escalation SLA), invite code copy/share, member approval & role assignment, theme toggle, site switcher, sign out.

### 5.4 Resident Shell (`resident`)
Bottom Nav (4 tabs):
1. **Beranda & SOS:** Centered around the resident's primary need: active security status of their site (active shift roster & verified patrol count today, using real data only) + clear, spacious **Tombol Darurat SOS (Tahan 3 Detik)** with active SOS tracker card when triggered.
2. **Peta & Jadwal:** Read-only patrol map showing checkpoint verification progress (never showing other residents' Empty House pins!) + transparent `table_calendar` duty roster.
3. **Lapor:** Submit Non-SOS incident/facility report + track own report statuses + **Lapor Rumah Kosong / Mudik** section (manage own temporary watch windows).
4. **Profil:** Unit address, emergency contact, site switcher, theme toggle, sign out.

---

## 6. Key Specialized Screen Blueprints

### 6.1 Forensic Check-In Flow (Officer)
- **Step 1 (QR Scanner):** Full-screen `mobile_scanner` viewfinder with framing bracket, torch toggle button (crucial for night patrol), and clear prompt: *"Arahkan kamera ke stiker QR di pos patroli."*
- **Step 2 (Mandatory Live Camera Capture):** Immediately transitions to live camera preview (no gallery button). Displays live GPS status bar at top (`Akurasi GPS: 12 m | Jarak ke Pos: 8 m | Mode: Online/Offline`) so the officer knows GPS lock quality before pressing capture.
- **Step 3 (Forensic Confirmation Sheet):** Shows captured photo thumbnail + monospaced forensic strip (`Waktu`, `Koordinat`, `Jarak`, `Akurasi`, `SHA-256`) + automated pre-check verdict badge (`Siap Terverifikasi` or `Akan Ditandai untuk Tinjauan Admin: <alasan>`) + optional short field note + **Kirim Check-In** CTA.

### 6.2 Admin Manual Audit & False-Positive Override Screen
- Top bar shows checkpoint name, officer name, and current status pill (`Perlu Tinjauan`, `Ditolak Otomatis`, `Terverifikasi`, `Disetujui Manual`, `Ditolak Manual`).
- **Evidence Section:** Full-width zoomable `InteractiveViewer` photo with subtle bottom scrim (`rgba(11,17,26,0.78)`) showing capture timestamp and checkpoint code.
- **Spatial Verification Mini-Map:** `flutter_map` snippet showing:
  - Checkpoint center + geofence radius circle (green/amber dashed border).
  - Officer recorded GPS pin + GPS accuracy uncertainty circle.
- **Forensic Metadata Table:** Monospaced rows for `Waktu Foto (Perangkat)`, `Waktu Diterima (Server)`, `Koordinat`, `Jarak ke Pos`, `Akurasi GPS`, `Deteksi Fake GPS`, `Mode Pengiriman (Online/Offline)`, `Integritas Foto (SHA-256)`, and triggered `Alasan Flag Otomatis`.
- **Sticky Action Bar (safe-area padded):** Two high-contrast buttons with clear separation: **Tolak Manual** (outlined emergency) and **Setujui Manual (Override)** (filled verified/primary). Tapping either opens a sheet requiring a concise `Catatan Audit` (e.g., *"Foto jelas menunjukkan Pos 2, GPS meleset karena hujan deras"*).

### 6.3 Status Indicator Discipline (Non-Color-Only, C-4)
Every status pairs **Icon + Indonesian Label + Semantic Color**:
- `auto_verified`: Check circle icon + `"Terverifikasi"` + Emerald
- `manual_approved`: Verified user icon + `"Disetujui Admin"` + Emerald
- `flagged_review`: Warning triangle icon + `"Perlu Tinjauan"` + Amber
- `auto_rejected`: Block/cancel icon + `"Ditolak Otomatis"` + Crimson
- `manual_rejected`: Cancel icon + `"Ditolak Admin"` + Crimson
- `offline_pending`: Cloud-off icon + `"Menunggu Sinkronisasi"` + Slate/Amber

---

## 7. Copywriting, UI States & Anti-Slop Rules

### 7.1 Bahasa Indonesia Operational Voice
- Direct, human, operational Bahasa Indonesia.
- Specific CTAs (R-15): Use `"Scan QR & Ambil Foto"`, `"Tahan 3 Detik untuk SOS"`, `"Setujui Check-In"`, `"Buat Wilayah Baru"`, `"Ajukan Tukar Shift"`. Never use generic `"Get Started"`, `"Explore"`, or buzzwords (`"Seamless"`, `"Revolutionary"`, `"AI Powered"`).
- Strict R-02 rule: Zero em dashes (`U+2014`) anywhere in UI strings.
- Zero decorative emojis in any widget text, dialog title, or notification copy.

### 7.2 Mandatory UI States (R-27)
Every async screen must implement all three states with actionable text (never bare spinners or vague `"Tidak ada data"`):
- **Loading:** Named context message or focused skeleton (e.g., `"Memuat jadwal patroli minggu ini..."`).
- **Empty:** Explains why empty + single clear next CTA (e.g., `"Belum ada titik patroli di wilayah ini. Tambahkan pos pertama di peta untuk mencetak kode QR."` + button `"Tambah Pos Patroli"`).
- **Error:** Explains failure plainly + recovery action (e.g., `"Gagal memuat data wilayah karena koneksi terputus."` + button `"Coba Lagi"`).

### 7.3 Design Decision Log (R-31 Compliance)
| Decision | One-Line Written Reason |
| :--- | :--- |
| Deep Patrol Navy (`#153243`) + Night Watch Dark (`#0B111A`) | Establishes civic operational trust by day and protects night-shift patrol officers from screen glare. |
| Single Lantern Amber Accent (`#B45309` / `#F59E0B`) | Concentrates visual attention on the active patrol window and primary action without competing with red SOS alerts. |
| `Plus Jakarta Sans` + `JetBrains Mono` (forensic only) | Ensures clean Bahasa Indonesia legibility while keeping coordinates, distances, and timestamps tabularly aligned for rapid audit. |
| Flat 1 dp bordered cards instead of shadowed/glass cards | Maintains crisp hierarchy in bright sunlight and dark shifts without visual noise or GPU blur overhead. |
| 4-tab role-scoped `NavigationBar` | Puts every primary operational task within one thumb tap on mobile without hiding critical actions behind a hamburger menu. |
| Local bundled fonts (3 sans + 1 mono) | Guarantees consistent offline typography in village blank spots while staying under 280 KB. |

---

## 8. Front End Delivery Gate (Run Before Every UI PR)

Before marking any UI task `in-review`, Front End must verify:
- [ ] Both Light Mode and Dark Mode render cleanly with zero broken contrast or invisible borders (R-25, R-34).
- [ ] Tested on narrow phone width (~360 dp) with zero horizontal overflow or RenderFlex errors, and forms scroll clear of the keyboard (R-03).
- [ ] All interactive buttons, tabs, sheets, and forms execute real actions (R-24, R-26).
- [ ] Empty, Loading, and Error states exist with explicit cause and action (R-27).
- [ ] Zero em dashes, zero decorative emojis, zero invented numbers/names (R-02, R-17, R-38).
- [ ] `flutter analyze` passes with 0 issues and widget tests cover the new screen states (R-35).

---

## 9. [Archive V2] Exploration V2 (Option A vs Option B)

> Status: **Diarsipkan (`[Archive V2]`)** di Figma dan digantikan oleh arah desain **V3** pada Bagian 11.

### 9.1 Tautan Figma Design (`5024241050's team`)

- **File Utama:** [RondaDigital - UI Exploration (Option A vs Option B)](https://www.figma.com/design/3I5qfQoZaQdXxKrcr1hY4i/RondaDigital---UI-Exploration--Option-A-vs-Option-B-) (`fileKey: 3I5qfQoZaQdXxKrcr1hY4i`)
- **Page 1 (`00 Foundations & Direction Comparison`):** [Buka Foundations & Perbandingan Token](https://www.figma.com/design/3I5qfQoZaQdXxKrcr1hY4i/RondaDigital---UI-Exploration--Option-A-vs-Option-B-?node-id=0-1)
- **Page 2 (`01 Option A - Tactical Command & Map-First`):** [Buka Option A (5 Layar Unggulan)](https://www.figma.com/design/3I5qfQoZaQdXxKrcr1hY4i/RondaDigital---UI-Exploration--Option-A-vs-Option-B-?node-id=2-2)
- **Page 3 (`02 Option B - Warm Civic Modern + Night Watch`):** [Buka Option B (5 Layar Unggulan)](https://www.figma.com/design/3I5qfQoZaQdXxKrcr1hY4i/RondaDigital---UI-Exploration--Option-A-vs-Option-B-?node-id=2-3)

### 9.2 Ringkasan Perbandingan Arah Visual

| Aspek | Option A: Tactical Command & Map-First | Option B: Warm Civic Modern + Night Watch |
| :--- | :--- | :--- |
| **Karakter Utama** | Kanvas peta penuh (full-bleed) dengan lembar taktis mengambang dan ruang komando modern. | Pendekatan editorial hangat untuk layar siang Warga & Admin, dipadukan mode gelap anti-silau Night Watch khusus shift malam Petugas. |
| **Palet Inti (WCAG AA)** | Canvas `#EEF2F6` / `#0B1220`, Surface `#FFFFFF` / `#121B2E`, Brand Navy `#0F2942`, Lantern Amber `#F59E0B`, Tactical Teal `#2DD4BF`, Emergency `#DC2626`. | Daylight Canvas `#F7F4EE`, Stone Border `#DDD6C8`, Forest Pine `#14453D`, Terracotta `#B43B0B`; Night Watch Canvas `#0C1312`, Surface `#131E1C`, Lantern Amber `#F59E0B`, Sage `#5EEAD4`. |
| **Tipografi** | `Plus Jakarta Sans` (Regular/Medium/SemiBold/Bold) + `JetBrains Mono` khusus koordinat, timestamp, dan hash forensik. | Sama (`Plus Jakarta Sans` + `JetBrains Mono` forensik), dengan hierarki judul editorial lebih tegas pada layar siang. |
| **Variabel Lokal Figma** | `Option A - Tactical` (22 variabel, mode Light & Dark) + `Layout & Radius` (11 variabel). | `Option B - Warm Civic` (21 variabel, mode Daylight & Night Watch) + `Layout & Radius` (11 variabel). |

### 9.3 Cakupan 3 Layar Unggulan per Opsi (Selaras `FLOWCHART.md` Q1-Q11)

1. **Beranda Warga (Base UI, `390x844`):**
   - **Belum Gabung Wilayah (`A1a` / `B1a`):** Peta umum wilayah aktif terdekat (`<= 1 km`) tanpa membocorkan titik pos patroli atau rumah kosong, tombol SOS terdekat aktif (tahan 3 detik), serta CTA Gabung Kode/QR & Buat Wilayah Baru dengan pratinjau Jadwal/Lapor terkunci.
   - **Wilayah Aktif (`A1b` / `B1b`):** Status ronde kolektif live (`01:00-01:59 | 2/3 Pos`), banner SOS live terhubung ke pin peta, kontrol **SOS 2 Tingkat (Opsi C)** (`Darurat Regu` vs `Darurat Massal 200m`), akses **Lapor Gangguan & Utilitas (Mode Anonim)**, dan **Lapor Rumah Kosong / Mudik (Privat RLS)**.
2. **Peta Patroli Kolektif Petugas (`A2` / `B2`, `390x844` Night Mode):**
   - Radar ronde aktif (`Ronde Jam Rawan 01:00 - 01:59 | Pukul Tiang 1x | 2/3 Pos Selesai Kolektif`), indikator pos yang sudah diselesaikan rekan regu, **Pos Sementara Rumah Kosong** berikon/warna prioritas (`<= 30m`, foto langsung tanpa QR), pill rekonsiliasi offline (`Sync 01:59 -> 02:01 WIB monotonic_ms sah`), CTA utama **Scan Pos Patroli**, dan fallback **Stiker QR Rusak / Hilang** di dalam radius.
3. **Monitor, Grafik Kepatuhan & Tabel Audit Lapis 2 Admin (`A3a`/`B3a` `390x844` + `A3b`/`B3b` `1024x768`):**
   - Switcher periode **On-Demand Demo** vs **Bulanan**, grafik batang tren kepatuhan ronde (2 jam normal vs 1 jam jam rawan `00:00-04:59`), proporsi status verifikasi, **Tabel Audit Lapis 2 Sortable** (`Timestamp & Tgl | Pos | Petugas | Foto | Metadata Forensik | Alasan Flag (default: None) | Aksi: Setujui / Tolak`), serta tombol ekspor **CSV** dan **PDF Ringkas**.

---

## 10. [Archive V2] Option B Full 10-Use-Case Figma Screen Suite

> Status: **Diarsipkan (`[Archive V2]`)** di Figma dan digantikan oleh **V3 Figma Redesign (`V3.0`..`V3.4`)** pada Bagian 11.

### 10.1 Tautan Langsung Halaman Figma Suite Option B (`fileKey: 3I5qfQoZaQdXxKrcr1hY4i`)

| Halaman | Nama Halaman Figma | Cakupan Use Case | Tautan Langsung |
| :--- | :--- | :--- | :--- |
| **Page 3 (Eksisting)** | `02 Option B - Warm Civic Modern + Night Watch` | 5 Layar Unggulan Option B (`B1a`, `B1b`, `B2`, `B3a`, `B3b`) | [Buka Page 3](https://www.figma.com/design/3I5qfQoZaQdXxKrcr1hY4i/RondaDigital---UI-Exploration--Option-A-vs-Option-B-?node-id=2-3) |
| **Page 4** | `03 Option B - UC01 & UC02 Auth, Base Warga & Multi-Wilayah` | UC-01, UC-02 (Q1-Q3) | [Buka Page 4](https://www.figma.com/design/3I5qfQoZaQdXxKrcr1hY4i/RondaDigital---UI-Exploration--Option-A-vs-Option-B-?node-id=14-2) |
| **Page 5** | `04 Option B - UC03, UC04 & UC09 Patroli Malam, Check-In Forensik, Kelola Pos & Offline Sync` | UC-03, UC-04, UC-09 (Q4-Q6 + `monotonic_ms`) | [Buka Page 5](https://www.figma.com/design/3I5qfQoZaQdXxKrcr1hY4i/RondaDigital---UI-Exploration--Option-A-vs-Option-B-?node-id=14-3) |
| **Page 6** | `05 Option B - UC05 & UC06 Jadwal Regu, Tukar Shift, Buku Mutasi & SOS 2 Tingkat` | UC-05, UC-06 (Q2, Q5, Q7, Q8 Opsi C) | [Buka Page 6](https://www.figma.com/design/3I5qfQoZaQdXxKrcr1hY4i/RondaDigital---UI-Exploration--Option-A-vs-Option-B-?node-id=14-4) |
| **Page 7** | `06 Option B - UC07, UC08 & UC10 Laporan Anonim, Rumah Kosong, Audit Detail & States` | UC-07, UC-08, UC-10 (Q9-Q11 + R-27 States) | [Buka Page 7](https://www.figma.com/design/3I5qfQoZaQdXxKrcr1hY4i/RondaDigital---UI-Exploration--Option-A-vs-Option-B-?node-id=14-5) |

### 10.2 Peta Layar Lengkap (28 Layar Baru di Pages 4-7)

#### Page 4 (`03 Option B - UC01 & UC02 Auth, Base Warga & Multi-Wilayah`, 8 Layar Daylight `390x844`)
- **`B4.1a` Login Screen:** Form Email & Kata Sandi, tautan `Lupa Kata Sandi?`, catatan rate limit bawaan Supabase Auth (Q1).
- **`B4.1b` Lupa Kata Sandi (Reset Email Sheet):** Bottom sheet kirim tautan reset email dan status tunggu kirim ulang (Q1).
- **`B4.2` Register Screen:** Input Nama Lengkap, Nomor WhatsApp, Email, Kata Sandi, dengan info base role awal `Warga`.
- **`B4.3` Beranda Warga - Belum Gabung + Banner Pending:** Peta umum wilayah aktif terdekat (`<= 1 km`, tanpa membocorkan titik pos atau rumah kosong), tombol SOS terdekat aktif, banner `Menunggu Persetujuan Admin`, kartu pratinjau `Jadwal Ronda` & `Lapor Gangguan` terkunci, serta CTA `Gabung Wilayah` dan `Buat Wilayah` (Q2).
- **`B4.4a` Gabung Wilayah Sheet:** Tab `Kode 8 Karakter` / `Pindai QR`, pratinjau wilayah, dan konfirmasi pengajuan gabung.
- **`B4.4b` Buat Wilayah Baru:** Nama wilayah, tipe, penentuan titik tengah peta & radius geofence tanpa poligon (boleh beririsan), pembuat langsung aktif sebagai Admin.
- **`B4.5a` Site Switcher & Profil Multi-Wilayah:** Daftar wilayah yang diikuti dengan lencana peran (`ADMIN`/`WARGA`), switch wilayah aktif, pengaturan tema (`Sistem` / `Daylight` / `Night Watch`), dan keluar akun.
- **`B4.5b` Admin Kelola Anggota & Persetujuan Role:** Toggle `Persetujuan Otomatis (Warga)`, daftar pengajuan `PENDING` dengan penetapan peran (`Warga` / `Petugas` / `Admin`) serta aksi `Tolak` / `Setujui` (Q3).

#### Page 5 (`04 Option B - UC03, UC04 & UC09 Patroli Malam, Check-In Forensik, Kelola Pos & Offline Sync`, 6 Layar `390x844`)
- **`B5.1` Step 1: Scan QR Pos (`Night Watch`):** Viewfinder pemindai QR fisik, tombol senter (`SENTER ON`), status GPS dalam radius, serta fallback darurat `Laporkan Stiker QR Rusak / Hilang` (tanpa menampilkan gambar QR di HP Petugas).
- **`B5.2` Step 2: Kamera Langsung Forensik (`Night Watch`):** Pratinjau kamera langsung tanpa galeri, HUD Dual-GPS live, akurasi, jarak ke pos, selisih QR-ke-Foto, dan status `OFFLINE`.
- **`B5.3` Step 3: Konfirmasi Forensik (`Night Watch`):** Thumbnail foto dengan scrim `captured_at_client`, strip mono Dual-GPS, EXIF, anti-mock, `SHA-256`, pra-cek Lapis 1, dan catatan lapangan opsional.
- **`B5.4` Antrean Offline & SyncWorker (`Night Watch`, UC-09):** Antrean FIFO SQLite untuk Check-In, Laporan, dan Buku Mutasi; sorotan rekonsiliasi sah `01:59 -> sync 02:01 WIB` via `monotonic_ms` (menghapus `missed` palsu), status backoff (`15d`), gagal permanen, serta tombol `Sinkronkan Sekarang (FIFO)`.
- **`B5.5a` Admin Kelola Pos Hybrid (`Daylight`, UC-04):** Penentuan titik pos via ketuk peta bebas ATAU `Gunakan GPS Saya Saat Ini`, kode pos, nama, radius, tanpa target jam per pos (Q6).
- **`B5.5b` Poster QR & Regenerasi Darurat (`Daylight`, UC-04):** Pratinjau poster QR permanen (`QR v1`), tombol ekspor `PNG` / `PDF`, serta zona darurat kebocoran `Cabut & Regenerasi Token QR Baru`.

#### Page 6 (`05 Option B - UC05 & UC06 Jadwal Regu, Tukar Shift, Buku Mutasi & SOS 2 Tingkat`, 5 Layar `390x844`)
- **`B6.1` Admin Jadwal & Auto-Scheduler (`Daylight`, Q5 & Q7):** Kalender `table_calendar`, aturan ronde kolektif `2j normal / 1j jam rawan 00:00-04:59`, regu multi-petugas per shift (`3 Org/Shift`), anti-bentrok, dan panel `Auto-Scheduler` (`8j x 3`, `Rasio 2:1`).
- **`B6.2` Petugas Jadwal & Tukar Shift (`Night Watch`):** Jadwal shift aktif, tombol `Ajukan Tukar Shift ke Rekan (>= H-3 jam)`, serta kotak masuk tukar shift peer-to-peer (`PENDING`, `ACCEPTED`, `EXPIRED`).
- **`B6.3` Buku Mutasi Shift (`Night Watch`, Q5):** Kartu tersemat dari shift sebelumnya dengan tombol `Konfirmasi Terima Shift (Regu Baru)`, form tulis mutasi 15-30 menit terakhir shift, dan indikator simpan SQLite offline.
- **`B6.4` SOS 2 Tingkat Opsi C (`Daylight`, Q2 & Q8):** Pilihan `1. Darurat Regu` (Keamanan/Medis) vs `2. Darurat Massal` (Kebakaran/Kritis, radius 200 m), pemicu tahan 3 detik, dan kartu fallback `110 / 112` bila di luar wilayah aktif `<= 1 km`.
- **`B6.5` SOS Detail Tracker Live (`Night Watch`, Q8):** Banner SOS aktif dengan timer SLA, pin peta live + radius 200 m, daftar jarak responden live, aksi petugas (`Menuju Lokasi`, `Di Lokasi`, `Selesaikan SOS`), `Siarkan ke Warga`, dan `Batal Alarm Palsu`.

#### Page 7 (`06 Option B - UC07, UC08 & UC10 Laporan Anonim, Rumah Kosong, Audit Detail & States`, 9 Layar `390x844` + `1024x768`)
- **`B7.1a` Feed Laporan Non-SOS (`Daylight`, Q9):** Filter kategori, laporan terlihat seluruh warga wilayah untuk cegah duplikasi, label `Pelapor: Anonim`, dan aksi triase Admin/Petugas.
- **`B7.1b` Form Buat Laporan Non-SOS (`Daylight`, Q9):** 5 kategori lengkap (Gangguan Kerumunan, Keamanan, Utilitas WiFi/Listrik/Air, Selokan/Jalan, Kebersihan), pin & foto (`<= 1.5 MB`), serta toggle `Mode Anonim`.
- **`B7.2` Lapor Rumah Kosong / Mudik (`Daylight`, Q10):** Lencana `PRIVAT RLS`, status `Pos Sementara Aktif` / `Tunggu Admin`, riwayat bukti foto pantauan petugas, dan tombol `Tandai Sudah Kembali`.
- **`B7.3` Check-In Pos Sementara Rumah Kosong (`Night Watch`, Q10):** Header prioritas ungu (`TANPA QR`), validasi jarak `<= 30 m` + anti-mock, dan kamera langsung forensik + `SHA-256`.
- **`B7.4a` Audit Lapis 2 & Override Modal (`Daylight`, Mobile `390x844`):** Foto zoomable, mini-map perbandingan pos vs GPS + jeda QR-ke-Foto, tabel metadata forensik mono, dan panel override `Tolak Manual` / `Setujui Manual` wajib catatan `>= 5` karakter.
- **`B7.4b` Audit Lapis 2 & Override (`Daylight`, Tablet `1024x768`):** Layout responsif 2 kolom dengan `NavigationRail` kiri, panel foto + mini-map tengah, serta tabel forensik + override & log imutabel kanan.
- **`B7.5` Ekspor Rekap CSV / PDF (`Daylight`, Q11):** Pemilih periode (`Bulanan`, `Hari Ini`, `Shift Aktif`, `Rentang Custom Demo`), pratinjau metrik riil ringan tanpa ratusan foto, format `CSV Lengkap` vs `PDF Ringkas`, dan tombol `Generate & Buka Share Sheet`.
- **`B7.6a` & `B7.6b` Komponen State Wajib R-27 (`Daylight` + `Night Watch`):** Contoh lengkap `Loading State`, `Empty State`, dan `Error State` dengan penyebab jelas dan aksi pemulihan langsung.

---

## 11. V3 Design System: Warm Graphite & Deep Pine-Slate, Ambient Mood Widgets & Expanding Pill Dock

> Status: Sistem desain aktif pada `ronda_app/` (Phase 15 Pilar 4). Menyempurnakan pondasi V3 dengan palet **Warm Graphite & Deep Pine-Slate** yang terverifikasi WCAG AA pada Mode Terang dan Mode Gelap, hierarki radius proporsional (`10 / 12 / 16 / 18 / 24 / 999`), serta **Expanding Pill Dock** 4 tab seragam (`Beranda | Peta | Jadwal | Profil`). Halaman V2 lama (`00..06`) diberi awalan `[Archive V2] ` tanpa dihapus.

### 11.1 Design Read & Aturan Styling Pilar 4

> Reading this as: multi-tenant neighborhood patrol, shift operations, forensic verification, and emergency SOS mobile app for Indonesian residents, patrol officers, and site admins, in a Warm Graphite & Deep Pine-Slate Civic Operational visual language, dial `ENERGY 2 / RHYTHM 2 / MOTION 1`.

1. **Permukaan Tonal Hangat & Input Terbatas Rapi:** Mode Terang menggunakan kanvas Warm Alabaster `#F8F9FA` dengan kartu putih `#FFFFFF`, permukaan bersarang `#F3F5F7`, dan input berlatar `#F3F5F7` berbingkai `1 dp` `#E2E6EA` agar kolom isian di atas kartu putih tetap jelas. Mode Gelap menggunakan Warm Graphite `#111315`, permukaan kartu `#181B1F`, dan elevasi `#21262D` berbingkai halus `#262C34` agar ramah mata sepanjang shift malam tanpa efek hitam pekat keras.
2. **Menghapus Jargon Developer dari UI:** Seluruh istilah internal (`Privat RLS`, `Q1-Q11`, `Opsi C`, `monotonic_ms`, `SQLite`, `FIFO`, `>= 5 kar`, `QR_BYPASSED_DAMAGED`, `MOCK_GPS_DETECTED`) diganti menjadi Bahasa Indonesia alami (`Hanya terlihat oleh Petugas & Pengurus`, `Tersinkron otomatis pukul 02:01 (Masuk Ronde 01:00)`, `Sembunyikan Nama Saya`, `Stiker QR Rusak`, `Lokasi Palsu Terdeteksi`, `Halo, Pak Budi`). Nihil tanda pisah em dash (`U+2014`) dan nihil emoji dekoratif.
3. **3 Ambient Mood Hero Widgets:** Semua peran mengikuti tema sistem Terang (`#F8F9FA`) atau Gelap (`#111315`), sementara urgensi operasional dibawa oleh Widget Hero:
   - **Siang / Ronde Normal 2 Jam (`daytimeSky` Deep Pine-Slate):** Gradien `#1E3A3A` ke `#264646` (judul `#FFFFFF` kontras `10.26:1`, subjudul `#E2ECE9` kontras `8.50:1`, tombol CTA `#FFFFFF` berteks `#1E3A3A` kontras `12.20:1`).
   - **Jam Rawan `00:00 - 04:59` 1 Jam (`peakNightIndigoAmber` Night Graphite + Muted Brass):** Gradien `#161B22` ke `#1B222C` (judul `#FFFFFF` kontras `16.01:1`, subjudul `#E2E8F0` kontras `12.99:1`, lencana `#D4A857` dengan latar `0x33D4A857`, tombol CTA `#C89B54` berteks `#111315` kontras `7.33:1`).
   - **Darurat SOS Aktif (`activeSosCrimson`):** Gradien `#B91C1C` ke `#DC2626` (judul `#FFFFFF` kontras `4.83:1` hingga `6.47:1`, subjudul `#FEE2E2`, tombol CTA `#FFFFFF` berteks `#991B1B` kontras `8.31:1`).
4. **Hierarki Radius Proporsional (Nihil `StadiumBorder` pada Tombol/Chip Standar):**
   - `radiusChip = 10 dp`: `StatusBadge`, `Chip`, dan lencana pil di dalam `V3AmbientHeroCard`.
   - `radiusControl = 12 dp`: `FilledButton`, `ElevatedButton`, `OutlinedButton`, `TextButton`, `SegmentedButton`, `TextField`, `SnackBar`, dan tombol CTA di `V3AmbientHeroCard`.
   - `radiusBento = 16 dp`: `V3BentoMetricTile` dan ubin ringkasan 2 kolom.
   - `radiusCard = 18 dp`: Kartu utama (`CardTheme`), `V3AmbientHeroCard`, dan `Dialog`.
   - `radiusSheet = 24 dp`: Sudut atas `BottomSheet`.
   - `radiusFull = 999 dp`: Dibatasi HANYA untuk `V3FloatingPillDock`, tombol bulat tahan 3 detik SOS (`SosHoldButton`), serta indikator avatar/titik status.
5. **Expanding Pill Dock 4 Tab Seragam (`Beranda | Peta | Jadwal | Profil`):**
   - Kapsul mengambang `#181B1F` di Mode Terang (pil aktif `#FFFFFF` / teks `#181A1B`, ikon nonaktif `#C9CFD6`) dan `#1F242B` di Mode Gelap (pil aktif `#E8ECEF` / teks `#111315`, ikon nonaktif `#A0A6B1`).
   - Tab aktif menampilkan **Ikon + Label Teks Penuh** (`Beranda`, `Peta`, `Jadwal`, `Profil`) tanpa pemotongan teks pada ponsel `360 dp` dengan animasi `200 ms` `Curves.easeOutCubic` (`AnimatedContainer` + `AnimatedSize`).
   - Tab nonaktif menampilkan **Ikon saja** terpusat dengan area sentuh minimal `>= 48x48 dp`, dilengkapi `Semantics(label, button: true, selected)` dan `Tooltip(message: label)` untuk aksesibilitas penuh.

### 11.2 Token Warna Warm Graphite & Deep Pine-Slate (Matriks Kontras WCAG AA Terverifikasi)

| Mode | Token (`CivicTokens` / `AppColors`) | Latar / Teks | Rasio Kontras | Status WCAG AA |
| :--- | :--- | :--- | :---: | :---: |
| Light | `inkPrimary` on `canvas` | `#181A1B` on `#F8F9FA` | **16.57:1** | PASS |
| Light | `inkPrimary` on `surface` | `#181A1B` on `#FFFFFF` | **17.46:1** | PASS |
| Light | `inkSecondary` on `surface` / `surfaceNested` | `#525860` on `#FFFFFF` / `#F3F5F7` | **7.18:1 / 6.57:1** | PASS |
| Light | `onBrandPrimary` on `brandPrimary` | `#FFFFFF` on `#1E3A3A` | **12.20:1** | PASS |
| Light | `accentOperational` on `surface` | `#8A5A19` on `#FFFFFF` | **5.90:1** | PASS |
| Light | `onAccentFill` on `accentFill` | `#181A1B` on `#D4A359` | **7.64:1** | PASS |
| Light | `borderInteractive` on `surface` | `#687078` on `#FFFFFF` | **5.03:1** | PASS (UI >= 3:1) |
| Light | `dockInactiveForeground` on `dockBackground` | `#C9CFD6` on `#181B1F` | **11.01:1** | PASS |
| Light | `dockActiveForeground` on `dockActiveBackground` | `#181A1B` on `#FFFFFF` | **17.46:1** | PASS |
| Light | `statusVerified` on `statusVerifiedTint` | `#047857` on `#ECFDF5` | **5.21:1** | PASS |
| Light | `statusFlagged` on `statusFlaggedTint` | `#92400E` on `#FEF3C7` | **6.37:1** | PASS |
| Light | `statusEmergencyText` on `statusEmergencyTint` | `#991B1B` on `#FEE2E2` | **6.97:1** | PASS |
| Light | `statusPriority` on `statusPriorityTint` | `#1E3A3A` on `#E6EFEF` | **10.43:1** | PASS |
| Dark | `inkPrimary` on `canvas` | `#F3F4F6` on `#111315` | **16.92:1** | PASS |
| Dark | `inkPrimary` on `surface` | `#F3F4F6` on `#181B1F` | **15.70:1** | PASS |
| Dark | `inkSecondary` on `surface` / `surfaceElevated` | `#A0A6B1` on `#181B1F` / `#21262D` | **7.06:1 / 6.22:1** | PASS |
| Dark | `onBrandPrimary` on `brandPrimary` | `#111315` on `#E8ECEF` | **15.67:1** | PASS |
| Dark | `accentOperational` on `surface` | `#D4A857` on `#181B1F` | **7.85:1** | PASS |
| Dark | `onAccentFill` on `accentFill` | `#111315` on `#C89B54` | **7.33:1** | PASS |
| Dark | `borderInteractive` on `surface` | `#6E7681` on `#181B1F` | **3.76:1** | PASS (UI >= 3:1) |
| Dark | `dockInactiveForeground` on `dockBackground` | `#A0A6B1` on `#1F242B` | **6.38:1** | PASS |
| Dark | `dockActiveForeground` on `dockActiveBackground` | `#111315` on `#E8ECEF` | **15.67:1** | PASS |
| Dark | `statusVerified` on `statusVerifiedTint` | `#34D399` on `#0B2E26` | **7.62:1** | PASS |
| Dark | `statusFlagged` on `statusFlaggedTint` | `#FBBF24` on `#332207` | **9.16:1** | PASS |
| Dark | `statusEmergencyText` on `statusEmergencyTint` | `#FCA5A5` on `#3B1219` | **8.60:1** | PASS |
| Dark | `statusPriority` on `statusPriorityTint` | `#A7D3CE` on `#192B2B` | **9.04:1** | PASS |
| Ambient | Deep Pine-Slate Hero (`#FFFFFF` / `#E2ECE9`) | on `#1E3A3A` -> `#264646` | **10.26:1 / 8.50:1** | PASS |
| Ambient | Deep Pine-Slate Hero CTA (`#1E3A3A`) | on `#FFFFFF` | **12.20:1** | PASS |
| Ambient | Night Graphite Hero (`#FFFFFF` / `#D4A857`) | on `#161B22` -> `#1B222C` | **16.01:1 / 7.27:1** | PASS |
| Ambient | Night Graphite 1-Thumb CTA (`#111315`) | on `#C89B54` | **7.33:1** | PASS |
| Ambient | Active SOS Crimson Hero (`#FFFFFF`) | on `#B91C1C` -> `#DC2626` | **6.47:1 / 4.83:1** | PASS |
| Ambient | Active SOS CTA (`#991B1B`) | on `#FFFFFF` | **8.31:1** | PASS |

### 11.3 Arsitektur Shared Role Timeline (Granularitas Progresif & Anti-Bocor)

1. **Warga Belum Gabung:** Peta radius umum `<= 1 km` (tanpa bocor titik pos atau rumah kosong) + tombol Darurat Terdekat + 2 kartu aksi bersih `Gabung Wilayah` dan `Buat Wilayah Baru` (tanpa gembok abu-abu).
2. **Warga Aktif:** Hanya melihat status agregat ronde (`Ronde 01:00 Sedang Berlangsung`, `Ronde 00:00: 4/4 Aman`) tanpa pernah membocorkan jam pindai tiap pos yang sedang berjalan, ditambah laporan warga (opsi `Anonim`) dan status `Rumah Saya` sendiri saja.
3. **Petugas Aktif:** Tombol 1 ibu jari **`Pindai Pos Terdekat`** langsung di dalam Hero Widget (tanpa perlu menggulir di malam hari), daftar pos ronde aktif yang terbuka otomatis, kartu prioritas `Rumah Kosong` (foto tanpa QR), lencana antrean offline halus, dan kartu `Buku Mutasi`.
4. **Pengurus / Admin Aktif:** Lencana audit inline langsung di lini masa (`Pos 03: Perlu Tinjauan`), kartu persetujuan Anggota/Mudik, grafik batang kepatuhan ronde bergaya minimalis (`Crowd Rate`), serta pintasan 1 ketuk ke `Tabel Audit Lengkap`.

### 11.4 Tautan Langsung 5 Halaman Figma V3 (`fileKey: 3I5qfQoZaQdXxKrcr1hY4i`)

| Halaman | Nama Halaman Figma | Cakupan & Layar | Tautan Langsung |
| :--- | :--- | :--- | :--- |
| **V3.0** | `V3.0 Foundations - System B/W & Ambient Widgets` | Variabel Light/Dark, 3 Ambient Moods, Bento & Grafik Minimalis, Shared Timeline Anatomy, komponen `V3 / Floating Pill Dock` & `V3 / Status Pill` | [Buka V3.0 Foundations](https://www.figma.com/design/3I5qfQoZaQdXxKrcr1hY4i/RondaDigital---UI-Exploration--Option-A-vs-Option-B-?node-id=20-2) |
| **V3.1** | `V3.1 Shared Timeline Home - All Roles (Light #FFFFFF & Dark #000000)` | 8 layar berdampingan (`390x844` Light & Dark) untuk Warga Belum Gabung, Warga Aktif, Petugas Aktif, dan Admin Aktif | [Buka V3.1 Shared Timeline Home](https://www.figma.com/design/3I5qfQoZaQdXxKrcr1hY4i/RondaDigital---UI-Exploration--Option-A-vs-Option-B-?node-id=20-3) |
| **V3.2** | `V3.2 Auth, Peta Interaktif & Check-In Forensik (Light & Dark)` | 12 layar (`390x844`): Masuk/Lupa Sandi, Daftar, Gabung/Buat Wilayah, Tab `Peta` progresif (Warga, Petugas, Pengurus Hybrid + Poster QR), Check-In 3 langkah + Antrean Tanpa Sinyal (`01:59 -> 02:01`) | [Buka V3.2 Auth, Peta & Check-In](https://www.figma.com/design/3I5qfQoZaQdXxKrcr1hY4i/RondaDigital---UI-Exploration--Option-A-vs-Option-B-?node-id=20-4) |
| **V3.3** | `V3.3 Jadwal, Mutasi, SOS 2 Tingkat & Laporan/Mudik (Light & Dark)` | 12 layar (`390x844`): Tab `Jadwal` (Penyusun Otomatis, Tukar Jaga, Buku Mutasi 15-30m, Jadwal Warga), SOS 2 Tingkat (Light/Dark) + Pelacak Langsung, Buat Laporan 5 Kategori (`Sembunyikan Nama Saya`), Rumah Kosong & Check-In Tanpa QR | [Buka V3.3 Jadwal, SOS & Laporan](https://www.figma.com/design/3I5qfQoZaQdXxKrcr1hY4i/RondaDigital---UI-Exploration--Option-A-vs-Option-B-?node-id=20-5) |
| **V3.4** | `V3.4 Admin Tabel Audit Sortable (390px + 1024px), Ekspor & States` | Tabel Audit Mobile (`390x844`), Detail Forensik & Override, Panel Split Audit Tablet (`1024x768` Light & Dark), Ekspor CSV/PDF, Tab `Wilayah & Anggota` (Light & Dark), serta Kondisi Memuat/Kosong/Gangguan (Light & Dark) | [Buka V3.4 Audit, Ekspor & States](https://www.figma.com/design/3I5qfQoZaQdXxKrcr1hY4i/RondaDigital---UI-Exploration--Option-A-vs-Option-B-?node-id=20-6) |

### 11.5 Log Keputusan Desain V3 (Kepatuhan R-31)

| Keputusan Desain | Alasan Satu Baris |
| :--- | :--- |
| Warm Alabaster (`#F8F9FA`) & Warm Graphite (`#111315`) dengan Deep Pine-Slate (`#1E3A3A` / `#E8ECEF`) | Menjaga kenyamanan baca siang dan malam tanpa glare kontras ekstrem sekaligus memberi karakter sipil yang tenang dan berwibawa. |
| Hierarki radius proporsional (`10 / 12 / 16 / 18 / 24 / 999`) | Membedakan chip, tombol/input, ubin bento, kartu, dan bottom sheet secara konsisten sementara bentuk kapsul penuh dibatasi khusus untuk Dock dan tombol SOS bulat. |
| 3 Ambient Mood Hero Widgets (Pine-Slate `#1E3A3A/#264646`, Night Graphite `#161B22/#1B222C`, Crimson `#B91C1C/#DC2626`) | Menyampaikan urgensi jam patroli (2j normal, 1j jam rawan, SOS aktif) seketika tanpa mengorbankan kesederhanaan kanvas dasar. |
| Expanding Pill Dock 4 tab seragam (`Beranda | Peta | Jadwal | Profil`) | Menampilkan label penuh pada tab aktif tanpa pemotongan di layar `360 dp` sambil menjaga target sentuh `>= 48x48 dp`, `Tooltip`, dan `Semantics` pada ikon tab nonaktif. |
| Shared Role Timeline progresif dengan pembatasan agregat untuk Warga | Menjaga transparansi keamanan bagi warga tanpa membocorkan celah waktu pindai pos kepada pihak yang tidak berwenang. |
| `JetBrains Mono` dibatasi hanya pada HUD Kamera dan Panel Forensik Admin | Menjaga angka koordinat, jarak, dan checksum sejajar akurat saat audit sementara seluruh layar warga tetap hangat dan mudah dipindai. |



