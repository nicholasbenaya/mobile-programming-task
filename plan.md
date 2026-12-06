# RondaDigital (Multi-Tenant): Engineering Plan (JSM HQ)

> **Important for JSM HQ:** This root `plan.md` is the master planning brief for the PM/Lead agent. **Never** create or manually edit `docs/plan.md` (JSM HQ overwrites `docs/plan.md` automatically when plan export is enabled).
>
> **Required reading before creating boards or starting any task:**
> - `ROLE.md`: Global JSM HQ guardrails, FE/BE ownership, anti-bloat policy, and PR rules
> - `ronda_app/PRD.md`: Product scope, forensic photo check-in + dual verification rules, and acceptance criteria
> - `ronda_app/DESIGN.md`: Civic Operational design tokens (Light & Dark, WCAG AA verified) and screen map
> - `ronda_app/ARCHITECTURE.md`: Multi-tenant PostgreSQL schema, RLS, RPCs, FCM alarm contract, SQLite offline sync, and approved packages

---

## Project Overview & JSM HQ Team Setup

- **Active Directory:** `ronda_app/` (legacy `Tugas-1/` through `Tugas-5/` are read-only and must never be modified)
- **Stack:** Flutter (Android primary, iOS compatible) + Supabase (PostgreSQL, RLS, Auth, Storage, Realtime, Edge Functions) + Firebase Cloud Messaging (FCM) for high-priority SOS alarms + `sqflite` for offline persistence
- **Recommended 3-Agent Team in JSM HQ (Settings -> Team):**
  1. **PM / Lead (`lead`, `isLead: true`):** Product Manager & Lead Architect. Creates boards/tasks from this plan, assigns parallel BE/FE tasks, coordinates contract alignment, and decides PR merge order. Never writes app code.
  2. **Back End (`backend`):** Supabase SQL/RLS/RPCs, Edge Functions (FCM), Flutter `domain/`, `data/` (repositories, `sqflite` offline queue, forensic photo/GPS services), and `test/unit/`.
  3. **Front End (`frontend`):** Flutter `core/theme/`, `core/router/`, `providers/`, `presentation/` (all screens/widgets following `DESIGN.md`), `assets/`, and `test/widget/`.
- **Workflow Rules:**
  - **One task = one branch = one PR** titled `[TASK-ID] Short descriptive title`.
  - Workers may edit **only** the files listed under `Files` for their assigned task.
  - Every Flutter PR must pass `flutter analyze` (0 errors/warnings) and `flutter test` inside `ronda_app/`.

---

## Phase 1: Project Scaffold, Theme Foundation & Database Migrations (`P1`)

> **Goal:** Establish a clean Flutter workspace in `ronda_app/`, complete multi-tenant Supabase SQL migrations, and lock down the Light/Dark Material 3 theme before feature development fans out in parallel.

### `P1-T01` : Scaffold Clean Flutter App & Approved Dependencies
- **Role:** Back End
- **Needs:** none
- **Files:** `ronda_app/pubspec.yaml`, `ronda_app/analysis_options.yaml`, `ronda_app/.gitignore`, `ronda_app/.env.example`, `ronda_app/android/**`, `ronda_app/ios/**`, `ronda_app/lib/main.dart`, `ronda_app/lib/core/config/env.dart`, `ronda_app/lib/core/errors/app_failure.dart`
- **Description:** Initialize a fresh Flutter project inside `ronda_app/` (`flutter create --org id.rondadigital --project-name ronda_app .`). Configure `pubspec.yaml` strictly using the Approved Dependency Manifest in `ronda_app/ARCHITECTURE.md` (zero banned bloat packages). Add `.gitignore` excluding `.env*`, `google-services.json`, `GoogleService-Info.plist`, and keystores. Create `.env.example` (`SUPABASE_URL`, `SUPABASE_ANON_KEY`), `Env` reader using `String.fromEnvironment`, and typed `AppFailure` sealed error classes. Configure Android camera, fine location, and notification permissions.
- **Done when:** `flutter pub get` and `flutter analyze` succeed cleanly inside `ronda_app/` with zero warnings, and zero secrets are committed.

### `P1-T02` : Multi-Tenant Supabase SQL Migrations, RLS, Storage & RPCs
- **Role:** Back End
- **Needs:** `P1-T01`
- **Files:** `ronda_app/supabase/migrations/0001_core_multi_tenant.sql`, `ronda_app/supabase/migrations/0002_rls_helpers.sql`, `ronda_app/supabase/migrations/0003_patrol_checkins_audit.sql`, `ronda_app/supabase/migrations/0004_schedule_swap_handover.sql`, `ronda_app/supabase/migrations/0005_sos_reports_empty_house.sql`, `ronda_app/supabase/migrations/0006_storage_and_realtime.sql`, `ronda_app/supabase/README.md`
- **Description:** Write idempotent PostgreSQL migrations implementing all 14 tables, indexes, constraints, `SECURITY DEFINER` RLS helpers, strict `site_id` isolation (including Empty House privacy hiding resident pins from other residents), private `patrol-evidence` storage bucket RLS, `supabase_realtime` publication, and authoritative RPCs (`create_site_with_admin`, `join_site_by_code`, `get_checkpoint_qr_payload`, `submit_patrol_checkin` with Automated Integrity Engine, `review_patrol_checkin` with immutable `checkin_audit_logs`, and `accept_shift_swap`). Document step-by-step migration apply instructions in `ronda_app/supabase/README.md`. Call `ask_user` via PM/Lead when ready to apply migrations to the user's Supabase project.
- **Done when:** All 6 migration files are syntax-clean, idempotent, cover every table/RPC/RLS rule in `ronda_app/ARCHITECTURE.md`, and `supabase/README.md` documents deployment cleanly.

### `P1-T03` : Civic Operational Theme System, Fonts & Shared UI Primitives
- **Role:** Front End *(can run in parallel with `P1-T02`)*
- **Needs:** `P1-T01`
- **Files:** `ronda_app/pubspec.yaml` *(fonts section only, coordinate if needed)*, `ronda_app/assets/fonts/**`, `ronda_app/lib/app.dart`, `ronda_app/lib/core/theme/app_colors.dart`, `ronda_app/lib/core/theme/app_theme.dart`, `ronda_app/lib/core/theme/civic_tokens.dart`, `ronda_app/lib/presentation/shared/status_badge.dart`, `ronda_app/lib/presentation/shared/state_views.dart`, `ronda_app/lib/presentation/shared/forensic_strip.dart`, `ronda_app/test/widget/theme_and_shared_test.dart`
- **Description:** Bundle offline `Plus Jakarta Sans` (Regular/Medium/Bold) and `JetBrains Mono` (Regular) fonts. Implement exact Light Mode and Dark Mode `ColorScheme` and `CivicTokens` `ThemeExtension` matching every hex token in `ronda_app/DESIGN.md`. Build reusable non-color-only `StatusBadge` (icon + Indonesian label + verified/flagged/rejected/offline tint), actionable `StateViews` (Loading/Empty/Error), and `ForensicStrip` (monospaced coordinate/timestamp/hash display). Add widget tests verifying Light and Dark rendering without overflow.
- **Done when:** All hex tokens match `ronda_app/DESIGN.md`, `flutter analyze` and `flutter test test/widget/theme_and_shared_test.dart` pass with 0 warnings.

---

## Phase 2: Domain Contracts, Multi-Tenant Auth & Site Onboarding (`P2`)

> **Goal:** Lock down pure Dart domain contracts and repositories so Auth, Multi-Tenant Site creation/joining, and role-based shells work end-to-end.

### `P2-T01` : Domain Models, Integrity Rules Engine & Repository Interfaces
- **Role:** Back End
- **Needs:** `P1-T01`
- **Files:** `ronda_app/lib/domain/models/**`, `ronda_app/lib/domain/repositories/**`, `ronda_app/lib/domain/services/haversine_calculator.dart`, `ronda_app/lib/domain/services/qr_codec.dart`, `ronda_app/lib/domain/services/auto_verification_engine.dart`, `ronda_app/lib/domain/services/shift_collision_rules.dart`, `ronda_app/test/unit/domain/**`
- **Description:** Implement immutable domain entities for all 14 tables, `AutoVerificationEngine` (mirroring server rules for offline/pre-submit evaluation: geofence borderline vs extreme, low GPS accuracy, `isMocked`, shift window, clock skew), `QrCodec` (`RD1|<site_id>|<checkpoint_id>|<version>|<hmac>`), `HaversineCalculator`, `ShiftCollisionRules`, and all 7 abstract repository interfaces listed in `ronda_app/ARCHITECTURE.md` Section 8. Write comprehensive unit tests covering every edge case.
- **Done when:** All 7 repository contracts compile cleanly, unit tests pass 100% covering all automated verification rules and edge cases, and `flutter analyze` passes.

### `P2-T02` : Supabase Auth, Multi-Tenant Site & Checkpoint Repositories
- **Role:** Back End
- **Needs:** `P1-T02`, `P2-T01`
- **Files:** `ronda_app/lib/data/remote/supabase_client_provider.dart`, `ronda_app/lib/data/remote/dto_mappers.dart`, `ronda_app/lib/data/repositories/supabase_auth_site_repository.dart`, `ronda_app/lib/data/repositories/supabase_checkpoint_repository.dart`, `ronda_app/test/unit/data/auth_site_repository_test.dart`
- **Description:** Implement `AuthSiteRepository` (Email/Password auth, profile creation, `create_site_with_admin`, `join_site_by_code`, member approval/role management, site switching) and `CheckpointRepository` (Realtime stream, CRUD checkpoints, QR `token_version` regeneration, admin QR payload retrieval). Map all Supabase exceptions cleanly into `AppFailure`.
- **Done when:** Repositories satisfy domain contracts with typed error handling, unit tests pass, and `flutter analyze` exits 0.

### `P2-T03` : Routing, Auth/Onboarding Flows, Role Shells & Site Settings UI
- **Role:** Front End *(starts as soon as `P1-T03` and `P2-T01` merge)*
- **Needs:** `P1-T03`, `P2-T01`
- **Files:** `ronda_app/lib/core/router/app_router.dart`, `ronda_app/lib/providers/auth_site_providers.dart`, `ronda_app/lib/providers/theme_provider.dart`, `ronda_app/lib/presentation/shared/role_shell.dart`, `ronda_app/lib/presentation/auth/**`, `ronda_app/lib/presentation/admin/site_members_settings_screen.dart`, `ronda_app/test/widget/auth_onboarding_test.dart`
- **Description:** Implement `go_router` with auth, active-site, and role guards plus SOS deep-link route placeholder. Build Login/Register screens, Site Selector & Onboarding (`Buat Wilayah Baru` with map center picker, `Gabung Pakai Kode Undangan`), 4-tab role-scoped `NavigationBar` shells (`admin`, `officer`, `resident`) with responsive `NavigationRail` on >= 600 dp, Theme toggle (System/Light/Dark), and Admin Site Settings & Member Approval screen.
- **Done when:** Unauthenticated, no-site, pending-approval, and all 3 active role shells route cleanly with working Light/Dark modes and passing widget tests.

---

## Phase 3: Interactive Patrol Map, Forensic Check-In & Dual Verification Audit (`P3`)

> **Goal:** Deliver the flagship anti-fraud patrol workflow: interactive map, printable QR checkpoints, QR + mandatory live photo + forensic metadata check-in, SQLite offline persistence, and Admin manual audit override for false positives/negatives.

### `P3-T01` : Forensic Capture Services, SQLite Offline Queue & Check-In Repository
- **Role:** Back End
- **Needs:** `P1-T02`, `P2-T01`, `P2-T02`
- **Files:** `ronda_app/lib/data/services/location_service.dart`, `ronda_app/lib/data/services/forensic_photo_service.dart`, `ronda_app/lib/data/local/offline_database.dart`, `ronda_app/lib/data/local/offline_queue_dao.dart`, `ronda_app/lib/data/services/sync_worker.dart`, `ronda_app/lib/data/repositories/offline_checkin_repository.dart`, `ronda_app/test/unit/data/offline_checkin_queue_test.dart`
- **Description:** Build `LocationService` (high-accuracy GPS + `isMocked` detection), `ForensicPhotoService` (compress JPEG <= 1600px/q78 + compute SHA-256 hash + capture forensic metadata), `sqflite` persistent `OfflineDatabase` (`offline_checkin_queue`, `offline_report_queue`, `offline_handover_queue`), `SyncWorker` (connectivity listener + idempotent upload to `patrol-evidence` + `submit_patrol_checkin` RPC + exponential retry), and `CheckinRepository` (including Admin audit filter queries, signed evidence URL caching, `review_patrol_checkin` RPC, and `checkin_audit_logs` fetch).
- **Done when:** Offline queue persistence, idempotent sync, SHA-256 hashing, and manual review RPC calls are verified by unit tests with `flutter analyze` clean.

### `P3-T02` : Interactive Patrol Map, Admin Checkpoint CRUD & Printable QR Poster
- **Role:** Front End
- **Needs:** `P2-T03`, `P2-T02`
- **Files:** `ronda_app/lib/providers/map_checkpoint_providers.dart`, `ronda_app/lib/presentation/map/**`, `ronda_app/test/widget/patrol_map_test.dart`
- **Description:** Build the interactive `flutter_map` screen displaying site checkpoints (icon + status color + geofence circle), live GPS dot + recenter control, Checkpoint Detail bottom sheet with live distance & shift status, Admin tap-on-map Checkpoint Create/Edit sheet, QR token regeneration confirmation, and Printable QR Poster screen (renders site name, checkpoint code, location, and `qr_flutter` QR code, exportable as PNG/PDF via `share_plus`).
- **Done when:** Officers, Admins, and Residents see role-appropriate map views with working checkpoint sheets, Admin can CRUD checkpoints & export QR posters, and tests/analyze pass.

### `P3-T03` : Officer Dual-Step Forensic Check-In Flow & Offline Sync Indicator
- **Role:** Front End
- **Needs:** `P3-T01`, `P3-T02`
- **Files:** `ronda_app/lib/providers/checkin_providers.dart`, `ronda_app/lib/presentation/checkin/qr_scan_screen.dart`, `ronda_app/lib/presentation/checkin/forensic_camera_screen.dart`, `ronda_app/lib/presentation/checkin/checkin_confirm_sheet.dart`, `ronda_app/lib/presentation/checkin/offline_queue_sheet.dart`, `ronda_app/test/widget/forensic_checkin_flow_test.dart`
- **Description:** Implement the 3-step patrol check-in flow: (1) `mobile_scanner` QR viewfinder with torch toggle, (2) mandatory live camera capture (`ImageSource.camera`, no gallery picker) with live GPS accuracy & distance strip, (3) Forensic Confirmation Sheet showing photo thumbnail, monospaced metadata strip, automated pre-check verdict badge, optional note, and submit CTA (automatic online upload or offline SQLite queue). Add persistent pending-sync pill in Officer header opening `OfflineQueueSheet` with manual retry button.
- **Done when:** Officer cannot bypass live photo capture, forensic metadata renders cleanly in Light/Dark mode, offline fallback shows pending count, and widget tests/analyze pass.

### `P3-T04` : Admin Manual Audit Queue & Evidence Inspection Override UI
- **Role:** Front End *(can run in parallel with `P3-T03`)*
- **Needs:** `P3-T01`, `P2-T03`
- **Files:** `ronda_app/lib/providers/audit_providers.dart`, `ronda_app/lib/presentation/checkin/admin_audit_list_screen.dart`, `ronda_app/lib/presentation/checkin/admin_audit_detail_screen.dart`, `ronda_app/lib/presentation/checkin/manual_review_dialog.dart`, `ronda_app/test/widget/admin_audit_test.dart`
- **Description:** Build the Admin **Rekap & Audit Check-In** screen with filter chips (`Perlu Tinjauan`, `Ditolak Otomatis`, `Terverifikasi`, `Semua`) and date/officer filters. Build `AdminAuditDetailScreen` with zoomable evidence photo (`InteractiveViewer` + readable scrim), `flutter_map` mini-map comparing checkpoint radius vs officer GPS accuracy circle, complete forensic metadata table, automated `flag_reasons` list, immutable `checkin_audit_logs` timeline, and sticky **Tolak Manual** / **Setujui Manual (Override)** buttons requiring a mandatory audit note (min 5 chars).
- **Done when:** Admin can inspect full photo + spatial + forensic metadata and override false positives/negatives with audit trail reflection; responsive 2-column layout works on >= 600 dp; tests and `flutter analyze` pass.

---

## Phase 4: Interactive Schedule, Peer Shift Swaps & Buku Mutasi (`P4`)

> **Goal:** Replace manual chat coordination with a `table_calendar` roster, collision-safe auto-scheduler, peer-to-peer shift swaps, and structured shift handover notes.

### `P4-T01` : Schedule, Auto-Scheduler, Shift Swap & Handover Repository
- **Role:** Back End
- **Needs:** `P1-T02`, `P2-T01`, `P3-T01`
- **Files:** `ronda_app/lib/data/repositories/supabase_schedule_repository.dart`, `ronda_app/lib/domain/services/auto_scheduler_service.dart`, `ronda_app/test/unit/data/schedule_repository_test.dart`
- **Description:** Implement `AutoSchedulerService` (configurable active/rest cycle, fair officer rotation, zero same-officer overlap) and `ScheduleRepository` (shift templates CRUD, Realtime roster stream, manual shift assign, peer swap creation + `accept_shift_swap` RPC, 3-hour pre-shift expiration handling, and offline-capable `shift_handovers` / Buku Mutasi CRUD + acknowledge).
- **Done when:** Unit tests verify fair rotation, collision rejection, swap expiration, and handover acknowledgement; `flutter analyze` exits 0.

### `P4-T02` : Interactive Calendar UI, Swap Inbox & Buku Mutasi Tab
- **Role:** Front End
- **Needs:** `P2-T03`, `P4-T01`
- **Files:** `ronda_app/lib/providers/schedule_providers.dart`, `ronda_app/lib/presentation/schedule/**`, `ronda_app/test/widget/schedule_and_handover_test.dart`
- **Description:** Build interactive schedule UI using `table_calendar` (monthly/weekly roster view for all 3 roles), Admin Auto-Scheduler & Manual Assignment sheets, Officer Peer Shift Swap request sheet & Incoming/Outgoing Swap cards, and the **Buku Mutasi (Serah Terima Shift)** view with unread handover banner, photo-capable handover composer, and **Konfirmasi Terima Shift** CTA.
- **Done when:** Calendar uses `table_calendar` (no custom calendar reinvented), swap and handover flows work in Light/Dark mode with Empty/Loading/Error states, and widget tests/analyze pass.

---

## Phase 5: Emergency SOS (FCM Background Alarm), Incident Reports & Lapor Mudik (`P5`)

> **Goal:** Deliver high-reliability background SOS alarms with auto-escalation, non-SOS reporting with status triage, and privacy-protected Empty House watches.

### `P5-T01` : FCM SOS Edge Functions, SOS Repository & Reports/Empty House Repository
- **Role:** Back End
- **Needs:** `P1-T02`, `P2-T01`, `P3-T01`
- **Files:** `ronda_app/supabase/functions/dispatch-sos-alert/index.ts`, `ronda_app/supabase/functions/escalate-stale-sos/index.ts`, `ronda_app/lib/data/repositories/supabase_sos_repository.dart`, `ronda_app/lib/data/repositories/supabase_report_repository.dart`, `ronda_app/test/unit/data/sos_and_report_repository_test.dart`
- **Description:** Author Deno Edge Functions for FCM HTTP v1 high-priority SOS dispatch (`rondadigital_sos_alarm` channel) and SLA auto-escalation. Implement `SosRepository` (trigger with 30s anti-spam debounce, Realtime active SOS stream, acknowledge/on-scene/resolve/cancel-false-alarm mutations, `device_tokens` upsert) and `ReportRepository` (offline-capable non-SOS incident reports + status updates + privacy-scoped `empty_house_watches`). Call `ask_user` via PM/Lead for Firebase project setup (`google-services.json`, `FIREBASE_SERVICE_ACCOUNT_JSON` secret) when deploying Edge Functions.
- **Done when:** Edge Functions pass Deno syntax checks, Dart repositories & unit tests pass, and `flutter analyze` exits 0.

### `P5-T02` : FCM Alarm Setup, 3-Second Hold SOS UI & Live Response Tracker
- **Role:** Front End
- **Needs:** `P2-T03`, `P3-T02`, `P5-T01`
- **Files:** `ronda_app/assets/audio/**`, `ronda_app/lib/data/services/push_notification_service.dart`, `ronda_app/lib/providers/sos_providers.dart`, `ronda_app/lib/presentation/sos/**`, `ronda_app/lib/presentation/map/patrol_map_screen.dart` *(add SOS & Empty House pin layers)*, `ronda_app/test/widget/sos_flow_test.dart`
- **Description:** Configure `firebase_messaging` + `flutter_local_notifications` high-importance Android alarm channel and deep-link navigation to `SosDetailTrackerScreen`. Build the tactile 3-second hold-to-activate SOS button (deterministic ring progress + haptic feedback + quick optional category), Active SOS Banner pinned across Staff/Admin screens, Live Response Tracker (`Menuju Lokasi`, `Di Lokasi`, `Selesai`, `Batal False Alarm`), and wire active SOS markers onto the Patrol Map.
- **Done when:** Short taps (< 3s) never trigger SOS, active SOS states render clearly in Light/Dark mode, FCM deep-link route opens tracker cleanly, and widget tests/analyze pass.

### `P5-T03` : Non-SOS Incident Reporting & Lapor Rumah Kosong (Mudik) UI
- **Role:** Front End *(can run in parallel with `P5-T02`)*
- **Needs:** `P2-T03`, `P5-T01`
- **Files:** `ronda_app/lib/providers/report_providers.dart`, `ronda_app/lib/presentation/reports/**`, `ronda_app/test/widget/reports_and_empty_house_test.dart`
- **Description:** Build Non-SOS Incident & Facility Reporting list (filterable by status/category), Report Creation form (category, description, photo capture/gallery, map pin adjustment, offline fallback), Admin/Officer status triage sheet (`Diproses`, `Selesai`, `Ditolak`), and Resident **Lapor Rumah Kosong / Mudik** screen (create/cancel/mark returned own watches, plus Staff-only view of active watches).
- **Done when:** Residents see only their own Empty House requests while Staff see active site watches; incident reports triage cleanly with Loading/Empty/Error states; tests and `flutter analyze` pass.

---

## Phase 6: Compliance Dashboard, CSV/PDF Export, QA & Release Gate (`P6`)

> **Goal:** Deliver real compliance reporting, monthly CSV/PDF export, full antislop/responsive verification, and APK size check.

### `P6-T01` : Compliance Metrics & Monthly CSV/PDF Export Service
- **Role:** Back End
- **Needs:** `P3-T01`, `P4-T01`, `P5-T01`
- **Files:** `ronda_app/lib/core/utils/csv_exporter.dart`, `ronda_app/lib/data/services/pdf_report_generator.dart`, `ronda_app/lib/data/repositories/supabase_compliance_repository.dart`, `ronda_app/test/unit/data/compliance_export_test.dart`
- **Description:** Implement `ComplianceRepository` aggregating real shift completion rate, on-time vs late vs manual-overridden check-ins, open/resolved reports, and median SOS response time from Supabase. Build pure-Dart CSV generator and lightweight `pdf` monthly summary report generator shareable via `share_plus`.
- **Done when:** Unit tests verify accurate metric calculation (zero hardcoded/fake numbers) and valid CSV/PDF byte generation; `flutter analyze` exits 0.

### `P6-T02` : Admin Compliance Dashboard & Export Sheet UI
- **Role:** Front End
- **Needs:** `P3-T04`, `P6-T01`
- **Files:** `ronda_app/lib/providers/compliance_providers.dart`, `ronda_app/lib/presentation/admin/compliance_dashboard_screen.dart`, `ronda_app/lib/presentation/admin/export_report_sheet.dart`, `ronda_app/test/widget/compliance_dashboard_test.dart`
- **Description:** Wire Admin Monitor/Compliance view strictly to real `ComplianceRepository` data (displaying honest empty states when a new site has no shifts yet), direct jump link to pending Manual Audit queue, and Monthly Export Sheet (month picker + Export CSV / Export PDF via native share sheet).
- **Done when:** Zero fabricated stats, Light/Dark & narrow-phone layouts hold up cleanly, export triggers share sheet, and widget tests/analyze pass.

### `P6-T03` : Full QA Pass, Antislop Delivery Gate, APK Size Check & Handover Docs
- **Role:** Front End & Back End (coordinated by PM/Lead)
- **Needs:** `P5-T02`, `P5-T03`, `P6-T02`
- **Files:** `ronda_app/README.md`, `ronda_app/lib/**` *(scoped only to verified QA fixes)*
- **Description:** Run full `flutter analyze`, `flutter test`, build `flutter build apk --release --split-per-abi --tree-shake-icons` and verify `arm64-v8a` APK size <= 25 MB. Verify Light/Dark contrast, 360 dp + tablet responsiveness, Empty/Loading/Error states, zero em dashes/decorative emojis, and zero dead controls per `ronda_app/DESIGN.md` Section 8. Write concise setup & operational guide in `ronda_app/README.md`.
- **Done when:** All unit & widget tests pass, `flutter analyze` has 0 issues, APK size is documented and <= 25 MB, Antislop Delivery Gate passes cleanly, and `ronda_app/README.md` is complete.

---

## Phase 7: V2 Figma UI Exploration & Design Approval Gate (`P7` - No App Code Until ACC)

> **Goal:** Explore two distinct, high-craft UI visual directions (**Option A: Tactical Command & Map-First** vs **Option B: Warm Civic Modern + Night Watch**) in Figma (`5024241050's team`) based strictly on the finalized 10 Use Cases in `ronda_app/FLOWCHART.md`. **Zero application code (`ronda_app/lib/**`, `ronda_app/supabase/**`) may be modified until the user reviews and approves (ACC) the complete Figma UI.**

### `P7-T01` : Figma UI Exploration (Option A vs Option B on 3 Flagship Screens)
- **Role:** Front End (`Dwight`)
- **Needs:** None
- **Files:** `ronda_app/DESIGN.md` *(documentation of Figma exploration links & tokens ONLY; zero edits to `lib/`, `test/`, or `supabase/`)*
- **Description:** Create a new Figma Design file in `5024241050's team` (`planKey: "team::1509757244198428619"`) aligned with `ronda_app/FLOWCHART.md` (UC-01..UC-10). Build 3 structured Figma pages: `00 Foundations & Direction Comparison`, `01 Option A - Tactical Command & Map-First`, and `02 Option B - Warm Civic Modern + Night Watch`, covering the 3 flagship views in each option: (1) Base UI Beranda Warga (Unregistered Guest mode + Active Wilayah mode), (2) Petugas Collective Patrol Map (2h normal / 1h peak night `00:00-04:59` round radar, Temporary Empty House Pos pin, QR Rusak fallback, offline `monotonic_ms` sync pill), and (3) Admin Monitor, Visual Compliance Charts & Sortable Level-2 Audit Table (`390px` mobile + `1024px` wide/tablet + On-Demand/Monthly export).
- **Done when:** Figma file is built as editable layers/auto-layout, visually verified via screenshots (zero overlap/clipping, WCAG AA contrast, zero em dashes, zero decorative emojis), documented in `ronda_app/DESIGN.md`, and PR is opened for user visual review.

### `P7-T02` : User Direction Gate & Full 10-Use-Case Figma Screen Suite (Wait for User ACC)
- **Role:** Front End (`Dwight`)
- **Needs:** `P7-T01`
- **Files:** `ronda_app/DESIGN.md` *(no app code until user ACC)*
- **Description:** Pause for user review of Option A vs Option B from `P7-T01`. Apply any user-requested revisions and expand the chosen visual direction across all remaining screens of UC-01..UC-10 in Figma (Auth/Forgot Password, Create/Join Wilayah, Dual-GPS Forensic Check-In & QR Damaged flow, Admin Checkpoint Hybrid CRUD & QR Reprint, Multi-Officer 8h Schedule/Swap & 15-30m Buku Mutasi, 2-Tier Option C SOS & Live Tracker, Expanded Non-SOS Report + Anonymous mode, Admin-Approved Temporary Empty House Check-In). Wait for final user ACC before creating any Flutter/Supabase implementation tasks.
- **Done when:** User explicitly approves (ACC) the complete 10-Use-Case Figma UI design and `ronda_app/DESIGN.md` is locked as the V2 source of truth.

### `P7-T03` : V3 Figma Redesign (System Black/White + Ambient Mood Widgets + Shared Role Timeline)
- **Role:** Front End (`Dwight`)
- **Needs:** `P7-T02`
- **Files:** `ronda_app/DESIGN.md` *(documentation & V3 Figma links ONLY; strictly zero edits to `lib/`, `test/`, or `supabase/`)*
- **Description:** Rebuild the Figma UI in `3I5qfQoZaQdXxKrcr1hY4i` grounded in Page `17:2` (`Inspirations`): pure system Light (`#FFFFFF`) and Dark (`#000000` / `#09090B`) base canvases for all roles, borderless soft-tinted surfaces with generous whitespace (eliminating box-in-box 1px borders and internal developer jargon), Ambient Mood Hero Widgets (Daytime Sky 2h round, Peak Night `00:00-04:59` Indigo+Amber 1h round, Active SOS Crimson), uniform 4-tab Floating Pill Bottom Dock (`Beranda | Peta | Jadwal | Wilayah`), and a Shared Role Timeline with progressive role granularity (Warga aggregate transparency -> Petugas 1-thumb Scan + per-checkpoint checklist + Rumah Kosong -> Admin inline audit flags + minimalist compliance bar chart + dedicated Sortable Level-2 Audit Table `390px` & `1024px`). Build 5 V3 pages (`V3.0`..`V3.4`) verified via screenshots and wait for user feedback/ACC before any coding starts.
- **Done when:** All 5 V3 Figma pages (`V3.0`..`V3.4`) are built in System Light & Dark, visually verified via screenshots (zero overlap/clipping, WCAG AA contrast, zero developer jargon, zero em dashes, zero decorative emojis), documented in `ronda_app/DESIGN.md` only, and PR is opened for user review.

---

## Phase 8: V3 Implementation, Shared Timeline Slicing & Play Store Gate (`P8`)

> **Goal:** Implement the user-approved V3 Figma Design System (`DESIGN.md` Section 11, `V3.0`..`V3.4`) and all 10 finalized V3 Use Cases (`FLOWCHART.md`, `PRD.md` Section 7, `ARCHITECTURE.md` Section 10) plus Google Play Store compliance (Account Deletion, foreground-only permissions, `<= 25 MB` release APK).

### `P8-T01` : V3 Domain Contracts, Patrol Round Engine (`2h / 1h Night`) & SQL Migration `0007`
- **Role:** Back End (`Jim`)
- **Needs:** None
- **Files:** `ronda_app/supabase/migrations/0007_v3_domain_delta.sql`, `ronda_app/supabase/seed/demo_seed.sql`, `ronda_app/lib/domain/**`, `ronda_app/lib/data/repositories/**` *(compile-safe stubs only for newly added interface methods)*, `ronda_app/test/unit/domain/**`
- **Description:** Author idempotent `0007_v3_domain_delta.sql`, add `PatrolRoundEngine` (`2h` normal / `1h` peak night `00:00-04:59` collective round buckets + `captured_at_client`/`monotonic_ms` reconciliation), extend models/enums/repositories backward-compatibly (`QR_BYPASSED_DAMAGED`, `QR_TO_PHOTO_DRIFT_EXCEEDED`, `CLOCK_TAMPER_DETECTED`, `OFFLINE_REBOOT_UNVERIFIED_CLOCK`, `SosTier`, `isAnonymous`, `EmptyHouseStatus.pendingApproval`, `CompliancePeriodRange`, `deleteMyAccount`, `findNearbyActiveSites`), and add full unit tests.

### `P8-T02` : V3 System B/W Theme Tokens, Ambient Mood Hero Widgets & Uniform 4-Tab Floating Pill Dock
- **Role:** Front End (`Dwight`)
- **Needs:** None *(runs in parallel with `P8-T01`)*
- **Files:** `ronda_app/lib/core/theme/**`, `ronda_app/lib/providers/theme_provider.dart`, `ronda_app/lib/presentation/shared/v3_*.dart`, `ronda_app/lib/presentation/shared/status_badge.dart`, `ronda_app/lib/presentation/shared/state_views.dart`, `ronda_app/lib/presentation/shared/forensic_strip.dart`, `ronda_app/test/widget/theme_and_shared_test.dart`
- **Description:** Implement `V3.0` foundations: `#FFFFFF` Light / `#000000` OLED Dark system canvas, borderless `#F4F6F9` / `#14161C` cards, `V3AmbientHeroCard` (Daytime Sky, Peak Night Indigo+Amber, Active SOS Crimson), `V3FloatingPillDock` (4 uniform tabs), `V3BentoMetricTile`, and `V3RoundBarChart` (`CustomPainter`).

### `P8-T03` : V3 Check-In Data Pipeline (Dual-GPS, EXIF, QR Damaged, Empty House Pos, `monotonic_ms` Sync) & Auth RPCs
- **Role:** Back End (`Jim`)
- **Needs:** `P8-T01`
- **Files:** `ronda_app/lib/data/local/**`, `ronda_app/lib/data/remote/dto_mappers.dart`, `ronda_app/lib/data/services/forensic_photo_service.dart`, `ronda_app/lib/data/services/sync_worker.dart`, `ronda_app/lib/data/repositories/offline_checkin_repository.dart`, `ronda_app/lib/data/repositories/supabase_auth_site_repository.dart`, `ronda_app/test/unit/data/offline_checkin_queue_test.dart`, `ronda_app/test/unit/data/auth_site_repository_test.dart`
- **Description:** Implement pure-Dart pre-compression JPEG EXIF reader, Dual-GPS capture, `QR_BYPASSED_DAMAGED`, no-QR `emptyHouseWatchId` check-in, SQLite v2 migration + `SyncWorker` `monotonic_ms` delta reconciliation (`01:59 -> 02:01`), and Auth RPCs (`sendPasswordResetEmail`, `deleteMyAccount`, `findNearbyActiveSites`).

### `P8-T04` : V3 Slicing Part 1: Auth, Base Warga Unregistered/Active, Wilayah/Delete Account & Shared Role Timeline Home (`V3.1`)
- **Role:** Front End (`Dwight`)
- **Needs:** `P8-T01`, `P8-T02` *(runs in parallel with `P8-T03`)*
- **Files:** `ronda_app/lib/core/router/app_router.dart`, `ronda_app/lib/providers/auth_site_providers.dart`, `ronda_app/lib/presentation/shared/role_shell.dart`, `ronda_app/lib/presentation/home/**`, `ronda_app/lib/presentation/auth/**`, `ronda_app/lib/presentation/admin/site_members_settings_screen.dart`, `ronda_app/test/widget/auth_onboarding_test.dart`
- **Description:** Slice `V3.1` Shared Timeline Home (Unregistered, Warga Aktif aggregate-only, Petugas 1-thumb Scan + checklist, Admin inline audit + bar chart) inside the unified 4-tab `RoleShell` (`Beranda | Peta | Jadwal | Wilayah`), borderless Auth/Forgot Password/Join/Create Site, and Google Play **Hapus Akun Permanen** dialog.

### `P8-T05` : V3 2-Tier Option C SOS Edge Functions, Anonymous Reports, Empty House Approval & On-Demand CSV/PDF Export
- **Role:** Back End (`Jim`)
- **Needs:** `P8-T03`
- **Files:** `ronda_app/supabase/functions/dispatch-sos-alert/index.ts`, `ronda_app/supabase/functions/escalate-stale-sos/index.ts`, `ronda_app/lib/data/repositories/supabase_sos_repository.dart`, `ronda_app/lib/data/repositories/supabase_report_repository.dart`, `ronda_app/lib/data/repositories/supabase_schedule_repository.dart`, `ronda_app/lib/data/repositories/supabase_compliance_repository.dart`, `ronda_app/lib/core/utils/csv_exporter.dart`, `ronda_app/lib/data/services/pdf_report_generator.dart`, `ronda_app/test/unit/data/sos_and_report_repository_test.dart`, `ronda_app/test/unit/data/compliance_export_test.dart`, `ronda_app/test/unit/data/schedule_repository_test.dart`
- **Description:** Update FCM Edge Functions & repositories for 2-tier Option C SOS (`regu` vs `massal` 200m + `broadcastSosToResidents` + `triggerNearbySos`), anonymous report masking, Admin approval for Empty House temporary checkpoints, multi-officer Auto-Scheduler, and On-Demand + Monthly CSV/PDF export with round compliance buckets.

### `P8-T06` : V3 Slicing Part 2: Progressive Peta Tab, 3-Step Forensic/QR-Damaged Check-In & Sortable Admin Audit Table (`V3.2` & `V3.4`)
- **Role:** Front End (`Dwight`)
- **Needs:** `P8-T03`, `P8-T04` *(runs in parallel with `P8-T05`)*
- **Files:** `ronda_app/lib/providers/map_checkpoint_providers.dart`, `ronda_app/lib/providers/checkin_providers.dart`, `ronda_app/lib/providers/audit_providers.dart`, `ronda_app/lib/providers/compliance_providers.dart`, `ronda_app/lib/presentation/map/**`, `ronda_app/lib/presentation/checkin/**`, `ronda_app/lib/presentation/admin/compliance_dashboard_screen.dart`, `ronda_app/lib/presentation/admin/export_report_sheet.dart`, `ronda_app/test/widget/patrol_map_test.dart`, `ronda_app/test/widget/forensic_checkin_flow_test.dart`, `ronda_app/test/widget/admin_audit_test.dart`, `ronda_app/test/widget/compliance_dashboard_test.dart`
- **Description:** Slice `V3.2` progressive Peta (Unregistered `<= 1km` -> Warga -> Petugas + Rumah Kosong -> Admin Hybrid Pos CRUD without target scan hour + static QR poster), 3-step Check-In + `Laporkan Stiker QR Rusak / Hilang` + `Antrean Tanpa Sinyal` (`01:59 -> 02:01`), and `V3.4` Sortable Level-2 Audit Table (`390px` & `1024px` split view) + On-Demand/Monthly export sheet.

### `P8-T07` : V3 Slicing Part 3: Jadwal Regu, Buku Mutasi 15-30m, 2-Tier SOS & Laporan Anonim / Rumah Kosong (`V3.3`)
- **Role:** Front End (`Dwight`)
- **Needs:** `P8-T05`, `P8-T06`
- **Files:** `ronda_app/lib/providers/schedule_providers.dart`, `ronda_app/lib/providers/sos_providers.dart`, `ronda_app/lib/providers/report_providers.dart`, `ronda_app/lib/presentation/schedule/**`, `ronda_app/lib/presentation/sos/**`, `ronda_app/lib/presentation/reports/**`, `ronda_app/test/widget/schedule_and_handover_test.dart`, `ronda_app/test/widget/sos_flow_test.dart`, `ronda_app/test/widget/reports_and_empty_house_test.dart`
- **Description:** Slice `V3.3`: Jadwal Regu 8h x 3 + `2j/1j` indicator + multi-officer Auto-Scheduler + peer swap + 15-30m Buku Mutasi; 2-Tier SOS (`Darurat Petugas Jaga` vs `Darurat Massal 200m` + 3s hold + `110/112` fallback + `Siarkan ke Warga 200m`); 5-category Laporan Lingkungan + `Sembunyikan Nama Saya`; Titip Rumah Kosong (Admin approval, patrol photo log, `Saya Sudah Kembali`, and Petugas no-QR camera check-in).

### `P8-T08` : V3 Final QA, Play Store Manifest/Disclosure Gate & Release APK/AAB Size Check
- **Role:** Front End (`Dwight`)
- **Needs:** `P8-T07`
- **Files:** `ronda_app/android/app/src/main/AndroidManifest.xml`, `ronda_app/README.md`, `ronda_app/supabase/README.md`, `ronda_app/lib/presentation/**`
- **Description:** Verify Google Play Manifest compliance (no `ACCESS_BACKGROUND_LOCATION`, no `READ_MEDIA_IMAGES`), Prominent Disclosure dialog before Location/Camera OS prompts, `0007_v3_domain_delta.sql` documented in `supabase/README.md`, zero em dashes/jargon/emojis, full `flutter analyze` (0 issues), all unit & widget tests passing, and `arm64-v8a` release APK `<= 25 MB`.

---

## Phase 9: Android Emulator QA UI & Widget Hotfixes (`P9`)

> **Goal:** Fix 4 critical UI/widget bugs discovered during live Android Emulator QA (Android 12+ overscroll stretch, `_dependents.isEmpty` red-screen crash in schedule/swap sheets, white-on-white `"Buka Pelacak"` & borderless `OutlinedButton` contrast, and missing Officer SOS UI) with full widget regression test coverage.

### `P9-T01` : Fix Schedule & Shift Swap `_dependents.isEmpty` Red-Screen Crash (Bug #2)
- **Role:** Front End (`Dwight`)
- **Needs:** None
- **Files:** `ronda_app/lib/presentation/shared/controlled_dropdown_field.dart`, `ronda_app/lib/presentation/schedule/manual_shift_sheet.dart`, `ronda_app/lib/presentation/schedule/auto_schedule_sheet.dart`, `ronda_app/lib/presentation/schedule/shift_swap_widgets.dart`, `ronda_app/test/widget/schedule_and_handover_test.dart`
- **Description:** Replace `DropdownButtonFormField(initialValue: ...)` and `build()` state mutations across `ManualShiftSheet`, `AutoScheduleSheet`, and `ShiftSwapRequestSheet` with a controlled dropdown widget (`ControlledDropdownField<T>`), extract `_QuickShiftTemplateDialog` as a dedicated `StatefulWidget` with proper `State.dispose()`, guard `setState` in `_submit()` `finally` blocks with `didPop`, and add widget regression tests.

### `P9-T02` : Fix Overscroll Stretch, `ActiveSosBanner`/`OutlinedButton` Contrast & Missing Officer SOS UI (Bugs #1, #3, #4)
- **Role:** Front End (`Dwight`)
- **Needs:** `P9-T01`
- **Files:** `ronda_app/lib/app.dart`, `ronda_app/lib/core/theme/app_theme.dart`, `ronda_app/lib/presentation/shared/role_shell.dart`, `ronda_app/lib/presentation/home/shared_timeline_home_screen.dart`, `ronda_app/lib/presentation/home/timeline_role_sections.dart`, `ronda_app/lib/presentation/sos/active_sos_banner.dart`, `ronda_app/lib/presentation/sos/officer_sos_profile_tab.dart`, `ronda_app/lib/presentation/sos/sos_detail_tracker_screen.dart`, `ronda_app/test/widget/theme_and_shared_test.dart`, `ronda_app/test/widget/sos_flow_test.dart`
- **Description:** Add `CivicScrollBehavior` (`ClampingScrollPhysics` + disabled `StretchingOverscrollIndicator`) across all `RondaApp` `MaterialApp` constructors, fix `ActiveSosBanner` `"Buka Pelacak"` contrast (`#991B1B` on `#FFFFFF` pill) and `AppTheme.outlinedButtonTheme` (`1 dp` `tokens.borderInteractive` + transparent background), restore `OfficerSosProfileTab` on Tab 4 (`Wilayah`) for `SiteRole.officer`, add Officer `Darurat SOS` quick pill + Crimson hero `"Tanggapi Darurat SOS"` keeping patrol checklist below, promote `"Selesaikan SOS"` to `FilledButton.icon` when `onScene`, and add widget regression tests.

---

## Phase 10: Physical-Device QA Follow-Up - Bagian A (Shift Cleanup, SOS History & Evidence Photos)

> **Goal:** Deliver physical-device QA improvements for Bagian A (Poin 1: Shift template cleanup, `HH:mm - HH:mm` formatting & deactivate/delete; Poin 2: SOS resolution history log & resolution photo; Poin 3: Incident report reporter photo + staff resolution photo upload/display). After passing `flutter analyze`, `flutter test`, and applying migration `0008` to Supabase project `mycdwryuxtapcaxpvxas`, Bagian A PRs may be merged directly into `main`.
>
> **Follow-Up Policy for Bagian B (Poin 4):** Role escalation base Warga & SOS for all roles will be scheduled in a dedicated follow-up phase on branch `feat/role-escalation-base-warga-sos` created from the latest `main` AFTER Bagian A merges. Its PR must pass all tests and **must NOT be merged to `main`** until manual user testing is completed.

### `P10-T01` : Migration 0008, Shift Cleanup & Evidence Photo Repo Contracts
- **Role:** Back End (`Jim`)
- **Needs:** None
- **Files:** `ronda_app/supabase/migrations/0008_incident_resolution_photo_and_shift_cleanup.sql`, `ronda_app/supabase/seed/demo_seed.sql`, `ronda_app/supabase/README.md`, `ronda_app/lib/domain/models/report.dart`, `ronda_app/lib/domain/models/schedule.dart`, `ronda_app/lib/domain/repositories/schedule_repository.dart`, `ronda_app/lib/domain/repositories/report_repository.dart`, `ronda_app/lib/domain/repositories/sos_repository.dart`, `ronda_app/lib/data/remote/dto_mappers.dart`, `ronda_app/lib/data/repositories/supabase_schedule_repository.dart`, `ronda_app/lib/data/repositories/supabase_report_repository.dart`, `ronda_app/lib/data/repositories/supabase_sos_repository.dart`, `ronda_app/lib/providers/schedule_providers.dart`, `ronda_app/lib/providers/report_providers.dart`, `ronda_app/lib/providers/sos_providers.dart`, `ronda_app/test/unit/domain/domain_models_test.dart`, `ronda_app/test/unit/data/schedule_repository_test.dart`, `ronda_app/test/unit/data/sos_and_report_repository_test.dart`, `ronda_app/test/widget/schedule_and_handover_test.dart`, `ronda_app/test/widget/reports_and_empty_house_test.dart`, `ronda_app/test/widget/sos_flow_test.dart`
- **Description:** Author idempotent SQL migration `0008_incident_resolution_photo_and_shift_cleanup.sql` (clean/deactivate duplicate or erroneous `Regu *` shift templates safely against `patrol_schedules`, add `resolution_photo_path` & `resolved_at` + auto-timestamp trigger on `incident_reports`, update `incident_reports_feed` `security_invoker = true` view, and update `patrol_evidence_select` storage RLS for site-wide `incidents` and reporter/broadcast `sos` resolution photos), update `demo_seed.sql` & `supabase/README.md`, add `IncidentReport.resolutionPhotoPath`/`resolvedAt`, `ShiftTemplate` `HH:mm` formatting, `ScheduleRepository.deactivateShiftTemplate` + active template deduplication, `ReportRepository`/`SosRepository.createEvidenceSignedUrl`, `ReportRepository.updateReportStatus` resolution photo upload, `SosRepository.resolveSos` `{site_id}/sos/{auth.uid()}/resolved_{sosId}.jpg` path, minimal compile-safe stubs in `Unconfigured*Repository` & `_Fake*Repository`, and unit tests.

### `P10-T02` : Shift Template Cleanup/Delete UI & Incident Report Evidence Photos
- **Role:** Front End (`Dwight`)
- **Needs:** `P10-T01`
- **Files:** `ronda_app/lib/providers/schedule_providers.dart`, `ronda_app/lib/providers/report_providers.dart`, `ronda_app/lib/presentation/schedule/auto_schedule_sheet.dart`, `ronda_app/lib/presentation/schedule/manual_shift_sheet.dart`, `ronda_app/lib/presentation/shared/evidence_photo_viewer.dart`, `ronda_app/lib/presentation/reports/incident_triage_sheet.dart`, `ronda_app/lib/presentation/reports/incident_report_list_view.dart`, `ronda_app/lib/presentation/reports/incident_report_card.dart`, `ronda_app/test/widget/schedule_and_handover_test.dart`, `ronda_app/test/widget/reports_and_empty_house_test.dart`
- **Description:** Standardize 8h presets (`Shift Pagi`/`Shift Sore`/`Shift Malam`) with deduplication, remove hardcoded `Regu Malam` default in `_QuickShiftTemplateDialog` with auto-overnight when `endTime <= startTime`, add Admin template delete/deactivate confirmation UI, format template times as `HH:mm - HH:mm` without `:00`, add cached `reportEvidenceSignedUrlProvider`, reusable `EvidencePhotoPreview` (`InteractiveViewer` zoom), Camera/Gallery resolution photo picker with `Selesai` validation in `IncidentTriageSheet`, and reporter + resolution photo rendering in `IncidentReportListView`/`IncidentReportCard` (`<= 350` lines per file) with widget tests.

### `P10-T03` : SOS Resolution History Hub, SOS Evidence Photo & Admin Audit SOS Switch
- **Role:** Front End (`Dwight`)
- **Needs:** `P10-T02`
- **Files:** `ronda_app/lib/providers/sos_providers.dart`, `ronda_app/lib/presentation/reports/reports_hub_screen.dart`, `ronda_app/lib/presentation/sos/sos_history_list_view.dart`, `ronda_app/lib/presentation/sos/sos_resolve_dialog.dart`, `ronda_app/lib/presentation/sos/sos_detail_tracker_screen.dart`, `ronda_app/lib/presentation/checkin/admin_audit_list_screen.dart`, `ronda_app/test/widget/sos_flow_test.dart`, `ronda_app/test/widget/admin_audit_test.dart`
- **Description:** Add cached `sosEvidenceSignedUrlProvider`, expand `ReportsHubScreen` to 3 compact tabs (`Laporan`, `Riwayat SOS`, `Rumah Kosong`) fitting cleanly on 360 dp, create `SosHistoryListView` with status filters (`Semua`, `Aktif`, `Selesai`, `Alarm Palsu`), WIB chronology + response duration + resolution photo thumbnails and tap-to-open `SosDetailTrackerScreen`, add resolution photo attachment on `Selesaikan SOS` via `SosResolveDialog` and resolved photo rendering on `SosDetailTrackerScreen` (with `canPop()` back navigation), add `Log Patroli Pos | Log SOS` switch on `AdminAuditListScreen` (`<= 350` lines per file), and add widget tests.

---

## Phase 11: Bagian B - Role Escalation Base Warga & SOS for All Roles (DO NOT MERGE)

> **Goal:** Treat `Warga` as the universal baseline role for `Petugas` and `Admin` so every active member has 2-Tier 3-second hold SOS (`Darurat Regu` vs `Darurat Massal 200 m`), `+ Buat Laporan`, and `Titip Rumah` on top of their operational escalation panels, with clean self-reported SOS UX in `SosDetailTrackerScreen`.
>
> **Mandatory Branch & Merge Policy:**
> - **Exact Branch Name:** `feat/role-escalation-base-warga-sos` branched from latest `main` **ONLY AFTER** all Bagian A PRs (`PBA-T01`, `PBA-T02`, `PBA-T03`) are merged to `main` and migration `0008` is applied to Supabase project `mycdwryuxtapcaxpvxas`.
> - **DO NOT MERGE TO `main`:** Open a PR against `main`, ensure `flutter analyze` (0 issues) and `flutter test` pass 100%, and leave the PR **OPEN** for manual user verification.

### `P11-T01` : Base Warga Capabilities & 2-Tier SOS for Officer & Admin (`feat/role-escalation-base-warga-sos` - NO MERGE)
- **Role:** Front End (`Dwight`)
- **Needs:** `P10-T03` *(after Bagian A merges to `main` and `0008` is applied on `mycdwryuxtapcaxpvxas`)*
- **Files:** `ronda_app/lib/presentation/home/shared_timeline_home_screen.dart`, `ronda_app/lib/presentation/home/base_warga_emergency_section.dart`, `ronda_app/lib/presentation/home/timeline_role_sections.dart`, `ronda_app/lib/presentation/reports/empty_house_list_view.dart`, `ronda_app/lib/presentation/sos/sos_detail_tracker_screen.dart`, `ronda_app/test/widget/shared_timeline_role_escalation_test.dart`, `ronda_app/test/widget/sos_flow_test.dart`
- **Description:** Extract `BaseWargaEmergencySection` (2-Tier 3-second hold `SosHoldButton` wired to `triggerSos(..., tier: _sosTier)` + `+ Buat Laporan` & `Titip Rumah` actions) and mount it ergonomically below the contextual operational panels on `SharedTimelineHomeScreen` for `Admin` and `Petugas` (and alongside `ResidentAggregateTimelineSection` for `Warga`), expose `Ajukan Titip Rumah` for staff in `EmptyHouseListView`, separate self-reported staff SOS caller controls (`Batalkan Panggilan Darurat` + broadcast notice) from fellow staff responder controls on `SosDetailTrackerScreen`, verify compatibility with existing RLS (`is_active_site_member` on `sos_events`, `incident_reports`, `empty_house_watches`), and add dedicated widget tests covering `resident`, `officer`, and `admin` on branch `feat/role-escalation-base-warga-sos` (PR kept OPEN, never merged).

---

## Phase 12: Physical-Device Android QA Hotfixes (`P12`)

> **Goal:** Resolve 4 issues verified during live physical Android device testing inside `ronda_app/`: (1) Firebase-independent local SOS alarm notifications via Supabase Realtime + Android 13+ runtime permission, (2) reliable SOS status auto-refresh without force close (`REPLICA IDENTITY FULL`, unique Realtime channel names, resume invalidation, and 5-second active fallback polling), (3) accurate self vs peer checkpoint completion label (`Selesai` vs `Selesai oleh rekan`), and (4) strict Officer active-shift check-in access lock (`scheduled` within `starts_at - 30m .. ends_at + 30m`, closed immediately when Admin marks shift `completed`).
>
> **Merge & Branch Policy:**
> - `P12-T01`, `P12-T02`, and `P12-T03` go through PRs to `main` and may be merged directly into `main` once `flutter analyze` (0 issues), `flutter test`, and `supabase db push` to `mycdwryuxtapcaxpvxas` pass.
> - After `P12-T01..P12-T03` merge to `main`, `P12-T04` syncs (merge/rebase) latest `main` into `feat/role-escalation-base-warga-sos` (PR #54) with all tests passing, keeping PR #54 **OPEN** (never merged to `main`).
> - Legacy `Tugas-1/`..`Tugas-5/` remain strictly read-only. Zero em dashes (`U+2014`) or decorative emojis in UI copy, docs, or code comments.

### `P12-T01` : Migration 0009 (Realtime Replica Identity & Strict Shift Check-In), Unique Realtime Channels & Round Officer Tracking
- **Role:** Back End (`Jim`)
- **Needs:** None
- **Files:** `ronda_app/supabase/migrations/0009_realtime_replica_identity_and_strict_shift_checkin.sql`, `ronda_app/supabase/README.md`, `ronda_app/lib/domain/models/schedule.dart`, `ronda_app/lib/domain/services/patrol_round_engine.dart`, `ronda_app/lib/data/remote/dto_mappers.dart`, `ronda_app/lib/data/repositories/supabase_sos_repository.dart`, `ronda_app/lib/data/repositories/supabase_schedule_repository.dart`, `ronda_app/lib/data/repositories/offline_checkin_repository.dart`, `ronda_app/lib/data/repositories/supabase_checkpoint_repository.dart`, `ronda_app/lib/data/repositories/supabase_report_repository.dart`, `ronda_app/test/unit/domain/patrol_round_engine_test.dart`, `ronda_app/test/unit/data/sos_and_report_repository_test.dart`, `ronda_app/test/unit/data/schedule_repository_test.dart`
- **Description:** Author idempotent migration `0009_realtime_replica_identity_and_strict_shift_checkin.sql` (`REPLICA IDENTITY FULL` + `supabase_realtime` check on `sos_events` and `patrol_schedules`, `patrol_schedules.updated_at` column + `BEFORE UPDATE` trigger, strict online/offline shift validation in `submit_patrol_checkin` rejecting closed/inactive shifts with `42501`), push to Supabase project `mycdwryuxtapcaxpvxas`, update `supabase/README.md`, add `PatrolSchedule.updatedAt` + DTO mapping, add unique `:${++_channelCounter}` Realtime channel names across repositories + 5-second active SOS fallback polling in `watchSosRows`, add `verifiedCheckpointOfficerIds`/`verifiedEmptyHouseOfficerIds` + `isCheckpointVerifiedBy`/`isEmptyHouseVerifiedBy` to `PatrolRoundEvaluation`, and add unit tests.
- **Done when:** `0009` is pushed cleanly to `mycdwryuxtapcaxpvxas`, `flutter analyze` exits 0 with 0 issues, all `flutter test` suites pass, and PR is opened against `main`.

### `P12-T02` : Firebase-Independent Local SOS Alarm Notifications, Android 13 Permission & Resume/Tracker Auto-Refresh
- **Role:** Front End (`Dwight`) *(runs in parallel with `P12-T01`)*
- **Needs:** None
- **Files:** `ronda_app/lib/data/services/push_notification_service.dart`, `ronda_app/lib/providers/sos_providers.dart`, `ronda_app/lib/presentation/sos/sos_realtime_notification_watcher.dart`, `ronda_app/lib/presentation/shared/role_shell.dart`, `ronda_app/lib/presentation/sos/sos_detail_tracker_screen.dart`, `ronda_app/test/widget/sos_flow_test.dart`
- **Description:** Fix `PushNotificationService.initialize()` to complete `flutter_local_notifications` setup, Android `rondadigital_sos_alarm` channel (`Importance.max`, `Priority.max`, sound `sos_alarm`, vibration), Android 13+ `requestNotificationsPermission()`, and Android 11-15 safe heads-up `AndroidNotificationDetails` (`fullScreenIntent: false`) even when Firebase is absent. Add Realtime SOS notification watcher with initial-snapshot spam prevention and `(sosId, status, isEscalated)` deduplication for new `open` SOS (excluding self-reporter), escalation/200m broadcast, `acknowledged`/`on_scene` responder updates, and `resolved`/`cancelled_false_alarm` closure alerts navigating to `/sos/<sosId>`. Add `AppLifecycleListener` (`resumed` invalidation) in `RoleShell` and 5-second active SOS fallback refresh + lifecycle listener in `SosDetailTrackerScreen` (`<= 350` lines per file), plus full widget tests.
- **Done when:** `flutter analyze` exits 0 with 0 issues, all `flutter test` suites pass with zero leaked timers, UI files remain `<= 350` lines, and PR is opened against `main`.

### `P12-T03` : Fix Self vs Peer Checkpoint Label & Enforce Strict Officer Active-Shift Check-In Gate
- **Role:** Front End (`Dwight`)
- **Needs:** `P12-T01`, `P12-T02`
- **Files:** `ronda_app/lib/providers/map_checkpoint_providers.dart`, `ronda_app/lib/providers/schedule_providers.dart`, `ronda_app/lib/presentation/home/officer_shift_status_card.dart`, `ronda_app/lib/presentation/home/shared_timeline_home_screen.dart`, `ronda_app/lib/presentation/home/timeline_role_sections.dart`, `ronda_app/lib/presentation/shared/role_shell.dart`, `ronda_app/lib/presentation/map/patrol_map_screen.dart`, `ronda_app/lib/presentation/map/patrol_map_widgets.dart`, `ronda_app/lib/presentation/map/checkpoint_detail_sheet.dart`, `ronda_app/lib/presentation/reports/empty_house_list_view.dart`, `ronda_app/lib/presentation/checkin/qr_scan_screen.dart`, `ronda_app/lib/presentation/checkin/forensic_camera_screen.dart`, `ronda_app/lib/presentation/checkin/checkin_confirm_sheet.dart`, `ronda_app/test/unit/map_checkpoint_providers_test.dart`, `ronda_app/test/widget/patrol_map_test.dart`, `ronda_app/test/widget/auth_onboarding_test.dart`, `ronda_app/test/widget/forensic_checkin_flow_test.dart`, `ronda_app/test/widget/schedule_and_handover_test.dart`, `ronda_app/test/widget/reports_and_empty_house_test.dart`
- **Description:** Update `collectiveCheckpointStatusLabel` (`verifiedByCurrentUser` -> `'Selesai'` for self vs `'Selesai oleh rekan'` for peer only, `'Selesai'` for Admin/Resident) across Map, Detail Sheet, and Officer Home checklist. Build `officerShiftGateProvider(siteId)` (`activeShift`, `recentlyCompletedShift`, `nextUpcomingShift`, 30-second ticker + resume refresh). Lock Officer check-in UI on `SharedTimelineHomeScreen` (render `OfficerOffDutyStatusCard` while preserving `pendingOfflineCount > 0` banner), `PatrolMapScreen`, `CheckpointDetailSheet`, `EmptyHousePrioritySheet`, and `EmptyHouseListView`, plus mid-flow guards in scan/submit flows and `scheduleId` propagation. Add `map_checkpoint_providers_test.dart`, update on-duty officer test fixtures, and add off-duty/completed shift regression tests.
- **Done when:** `flutter analyze` exits 0 with 0 issues, all unit & widget tests pass, UI files remain `<= 350` lines with zero em dashes, and PR is opened against `main`.

### `P12-T04` : Sync Branch `feat/role-escalation-base-warga-sos` with Latest `main` (DO NOT MERGE PR #54)
- **Role:** Front End (`Dwight`)
- **Needs:** `P12-T03`
- **Files:** `ronda_app/lib/presentation/home/shared_timeline_home_screen.dart`, `ronda_app/lib/presentation/home/base_warga_emergency_section.dart`, `ronda_app/lib/presentation/reports/empty_house_list_view.dart`, `ronda_app/lib/presentation/sos/sos_detail_tracker_screen.dart`, `ronda_app/lib/presentation/sos/sos_tracker_action_panel.dart`, `ronda_app/test/widget/shared_timeline_role_escalation_test.dart`, `ronda_app/test/widget/sos_flow_test.dart`
- **Description:** Sync (merge or rebase) `feat/role-escalation-base-warga-sos` onto latest `main`, resolve conflicts cleanly preserving all Phase 11 Base Warga role escalation features alongside all 4 Phase 12 physical-device fixes, update `shared_timeline_role_escalation_test.dart` for `officerShiftGateProvider`, verify `flutter analyze` (0 issues) and `flutter test` pass 100%, push to `origin/feat/role-escalation-base-warga-sos`, and keep PR #54 **OPEN** (never merge to `main`).
- **Done when:** `origin/main` is an ancestor of `origin/feat/role-escalation-base-warga-sos`, `flutter analyze` and `flutter test` pass 100%, and PR #54 remains `OPEN`.

---

## Phase 13: Firebase FCM Push Reliability & Multi-Account Token Ownership (`P13`)

> **Goal:** Fix all 4 root causes preventing live Firebase Cloud Messaging (FCM) server push notifications from arriving on physical Android devices (including when the app is terminated/killed): (1) replace `messaging.onRegistered` (22-char Firebase Installation ID) with real FCM Registration Token retrieval (`getToken()` + `onTokenRefresh`), (2) automatically sync the device FCM token after logging in from Unregistered Guest mode and on app resume, (3) resolve `device_tokens` RLS collision when switching accounts on 1 physical phone via `SECURITY DEFINER` claim/unregister RPCs (`0010`) plus pre-logout cleanup, and (4) register `@pragma('vm:entry-point')` background isolate handler and extend `dispatch-sos-alert` Edge Function to push SOS response status transitions (`acknowledged`, `on_scene`, `resolved`, `cancelled_false_alarm`) while excluding self-reporter alarms.
>
> **Merge & Branch Policy:**
> - `P13-T01` and `P13-T02` have non-overlapping `files` lists, run in parallel, and merge into `main` once `flutter analyze` (0 issues), `flutter test`, `supabase db push`, and `supabase functions deploy` pass.
> - `P13-T03` syncs latest `main` into `feat/role-escalation-base-warga-sos` (PR #54) with all tests passing while strictly keeping PR #54 **OPEN** (never merge to `main`).

### `P13-T01` : Migration 0010 (Device Token Claim RPC), Status-Transition FCM Edge Function & Repo Wiring
- **Role:** Back End (`Jim`)
- **Needs:** None
- **Files:** `ronda_app/supabase/migrations/0010_fcm_device_token_claim_rpc.sql`, `ronda_app/supabase/functions/dispatch-sos-alert/index.ts`, `ronda_app/supabase/README.md`, `ronda_app/lib/data/repositories/supabase_sos_repository.dart`, `ronda_app/test/unit/data/sos_and_report_repository_test.dart`
- **Description:** Author idempotent migration `0010_fcm_device_token_claim_rpc.sql` (`register_my_device_token` and `unregister_my_device_token` `SECURITY DEFINER` RPCs) and push to `mycdwryuxtapcaxpvxas`. Update and deploy `dispatch-sos-alert` Edge Function to `mycdwryuxtapcaxpvxas` supporting all SOS statuses (`open` excluding self-reporter, `is_escalation`, `acknowledged`, `on_scene`, `resolved`, `cancelled_false_alarm` excluding caller). Wire `SupabaseSosRepository` to call the claim/unregister RPCs and best-effort `invokeDispatchSosAlert` on status mutations, with unit tests.
- **Done when:** Migration `0010` pushed and `dispatch-sos-alert` deployed on `mycdwryuxtapcaxpvxas`, `flutter analyze` (0 issues) and `flutter test` pass, and PR is opened against `main`.

### `P13-T02` : Real FCM Registration Token (`getToken`/`onTokenRefresh`), Post-Login & Logout Sync & Background Handler
- **Role:** Front End (`Dwight`) *(runs in parallel with `P13-T01`)*
- **Needs:** None
- **Files:** `ronda_app/lib/main.dart`, `ronda_app/lib/data/services/push_notification_service.dart`, `ronda_app/lib/providers/auth_site_providers.dart`, `ronda_app/lib/presentation/shared/role_shell.dart`, `ronda_app/test/widget/sos_flow_test.dart`, `ronda_app/test/widget/auth_onboarding_test.dart`
- **Description:** Export top-level `@pragma('vm:entry-point')` `firebaseMessagingBackgroundHandler` and register it in `main.dart`. Switch `PushNotificationService` from `onRegistered`/`register` to `getToken()` + `onTokenRefresh` (with targeted `// ignore: deprecated_member_use`), cache device token, add `syncTokenForCurrentUser`, wire post-login (`authSessionProvider`) & `onResume` token sync in `RoleShell`, call `unregisterCurrentToken` before `signOut()` and `deleteMyAccount()` in `AuthSiteController`, and add regression tests for Guest -> Login sync and Account A -> Logout -> Account B re-claim.
- **Done when:** `flutter analyze` exits 0 with 0 warnings, `flutter test` passes 100% with 0 leaked timers, UI files stay `<= 350` lines, and PR is opened against `main`.

### `P13-T03` : Sync Branch `feat/role-escalation-base-warga-sos` with Phase 13 FCM Fixes (DO NOT MERGE PR #54)
- **Role:** Front End (`Dwight`)
- **Needs:** `P13-T01`, `P13-T02`
- **Files:** `ronda_app/lib/main.dart`, `ronda_app/lib/data/services/push_notification_service.dart`, `ronda_app/lib/providers/auth_site_providers.dart`, `ronda_app/lib/presentation/shared/role_shell.dart`, `ronda_app/lib/data/repositories/supabase_sos_repository.dart`, `ronda_app/test/unit/data/sos_and_report_repository_test.dart`, `ronda_app/test/widget/sos_flow_test.dart`, `ronda_app/test/widget/auth_onboarding_test.dart`
- **Description:** Merge latest `origin/main` into `feat/role-escalation-base-warga-sos` (PR #54), verify `flutter analyze` (0 issues) and `flutter test` pass 100%, push to `origin/feat/role-escalation-base-warga-sos`, and keep PR #54 strictly **OPEN** (never merge to `main`).
- **Done when:** `origin/main` is an ancestor of `origin/feat/role-escalation-base-warga-sos`, `flutter analyze` and `flutter test` pass 100%, and PR #54 remains `OPEN`.

---

## Phase 14: Physical-Device SOS Accurate GPS & Alarm Stream v2 Hotfixes (`P14`)

> **Goal:** Resolve two critical physical-device field QA bugs between Resident and Officer Android phones: (1) SOS alarm fails to ring on physical Officer phones due to immutable v1 channel without `USAGE_ALARM`, missing native in-app siren, and stopped polling on idle `watchSosRows`; (2) SOS triggered from `SharedTimelineHomeScreen` falls back to default city/site center (`-7.25747, 112.75209`) after `liveLocationProvider` auto-disposes when leaving `PatrolMapScreen`.
>
> **Merge & Branch Policy:**
> - `P14-T01` and `P14-T02` have strictly non-overlapping `files` lists and run in parallel against `main`. Once each passes review (`flutter analyze` = 0 issues, `flutter test` = 100% pass, and `dispatch-sos-alert` deployed to `mycdwryuxtapcaxpvxas`), merge to `main`.
> - `P14-T03` runs after both `P14-T01` and `P14-T02` merge to `main`, wiring reliable SOS GPS across all SOS triggers and `CreateSiteScreen`, then merges to `main`.
> - `P14-T04` syncs latest `main` into `feat/role-escalation-base-warga-sos` (PR #54) and wires `resolveReliableSosCoordinates` into `BaseWargaEmergencySection`, leaving PR #54 strictly **OPEN** (never merge to `main`).

### `P14-T01` : SOS Channel v2 Edge Deploy, Idle SOS Poll & Reliable `LocationService`
- **Role:** Back End (`Jim`)
- **Needs:** None
- **Files:** `ronda_app/lib/core/config/env.dart`, `ronda_app/supabase/functions/dispatch-sos-alert/index.ts`, `ronda_app/supabase/README.md`, `ronda_app/lib/data/services/location_service.dart`, `ronda_app/lib/data/repositories/supabase_sos_repository.dart`, `ronda_app/test/unit/core_config_test.dart`, `ronda_app/test/unit/data/offline_checkin_queue_test.dart`, `ronda_app/test/unit/data/sos_and_report_repository_test.dart`
- **Description:** Bump `Env.sosNotificationChannelId` and `dispatch-sos-alert` `SOS_ANDROID_CHANNEL_ID` to `rondadigital_sos_alarm_v2` and redeploy `dispatch-sos-alert` to Supabase project `mycdwryuxtapcaxpvxas`. Update `watchSosRows` in `SupabaseSosRepository` to keep a 10-second idle watchdog poll when `activeOnly == true` and 4-second poll when active SOS rows exist (with clean teardown on `onCancel`). Add `getLastKnownPosition()` to `LocationAdapter`, session `_lastKnownReading` caching, `warmUpIfPermitted()`, `resolveReliableSosCoordinates(...)` (fresh <= 15s -> active 6s fix -> session/OS last known -> site center fallback with status flag), `formatSosAddressNoteWithGpsStatus`, and full unit tests.
- **Done when:** `dispatch-sos-alert` deployed to `mycdwryuxtapcaxpvxas`, `flutter analyze` = 0 issues, `flutter test` = 100% pass, zero em dashes, and PR opened against `main`.

### `P14-T02` : Android `USAGE_ALARM` Channel v2, Native In-App Siren & SOS Tracker Map
- **Role:** Front End (`Dwight`) *(runs in parallel with `P14-T01`)*
- **Needs:** None
- **Files:** `ronda_app/android/app/src/main/AndroidManifest.xml`, `ronda_app/android/app/src/main/kotlin/id/rondadigital/ronda_app/MainActivity.kt`, `ronda_app/lib/data/services/push_notification_service.dart`, `ronda_app/lib/presentation/sos/sos_realtime_notification_watcher.dart`, `ronda_app/lib/presentation/sos/active_sos_banner.dart`, `ronda_app/lib/presentation/sos/sos_detail_tracker_screen.dart`, `ronda_app/lib/presentation/sos/sos_tracker_map_card.dart`, `ronda_app/README.md`, `ronda_app/test/widget/sos_flow_test.dart`
- **Description:** Update `AndroidManifest.xml` default FCM channel to `rondadigital_sos_alarm_v2` and delete legacy `rondadigital_sos_alarm` on init in `PushNotificationService`. Set `AudioAttributesUsage.alarm` on both Android channel and notification details. Add native `MethodChannel("id.rondadigital.ronda_app/sos_alarm")` (`playSosAlarm` / `stopSosAlarm`) in `MainActivity.kt` using `MediaPlayer()` with `AudioAttributes.USAGE_ALARM` on `R.raw.sos_alarm`, `Vibrator`, and 9-second auto-stop. Trigger native siren on critical SOS alerts (`open`, `escalated`, `massal`/broadcast) and stop it when opening tracker, responding, or closing SOS. Extract `SosTrackerMapCard` with `MapController` auto-move on coordinate updates and distinct SOS + responder markers, plus widget tests.
- **Done when:** `flutter analyze` = 0 issues, `flutter test` = 100% pass with 0 leaked timers, all UI files `<= 350` lines, zero em dashes, and PR opened against `main`.

### `P14-T03` : Wire Reliable SOS GPS Across All Screens & Auto-Init `CreateSiteScreen` Map
- **Role:** Front End (`Dwight`)
- **Needs:** `P14-T01`, `P14-T02`
- **Files:** `ronda_app/lib/providers/map_checkpoint_providers.dart`, `ronda_app/lib/providers/sos_providers.dart`, `ronda_app/lib/presentation/home/shared_timeline_home_screen.dart`, `ronda_app/lib/presentation/home/unregistered_home_view.dart`, `ronda_app/lib/presentation/sos/officer_sos_profile_tab.dart`, `ronda_app/lib/presentation/sos/resident_home_sos_screen.dart`, `ronda_app/lib/presentation/sos/sos_detail_tracker_screen.dart`, `ronda_app/lib/presentation/auth/create_site_screen.dart`, `ronda_app/test/unit/map_checkpoint_providers_test.dart`, `ronda_app/test/widget/sos_flow_test.dart`, `ronda_app/test/widget/auth_onboarding_test.dart`
- **Description:** Add non-autoDispose `lastKnownLocationProvider` fed by `liveLocationProvider` so tab switches never drop valid GPS fixes. Add centralized `resolveReliableSosCoordinates(WidgetRef, ...)` in `sos_providers.dart` and wire it across `SharedTimelineHomeScreen._triggerResidentSos`, `OfficerSosProfileTab._triggerBackupSos`, `ResidentHomeSosScreen._triggerSos`, and `UnregisteredHomeView._triggerNearbySos`, plus passive GPS warm-up on `SharedTimelineHomeScreen` and `SosDetailTrackerScreen` responder marker fallback. Auto-initialize `CreateSiteScreen` map center from user GPS (preserving manual pin taps) with `_isMapReady` guard. Add unit & widget regression tests proving SOS from `SharedTimelineHomeScreen` without prior `liveLocationProvider` watch invokes `LocationService.getCurrentReading()` and sends true GPS coordinates.
- **Done when:** `flutter analyze` = 0 issues, `flutter test` = 100% pass with 0 leaked timers, all UI files `<= 350` lines, zero em dashes, and PR opened against `main`.

### `P14-T04` : Sync `main` to `feat/role-escalation-base-warga-sos` & Wire Cross-Role SOS GPS (DO NOT MERGE PR #54)
- **Role:** Front End (`Dwight`)
- **Needs:** `P14-T03`
- **Files:** `ronda_app/lib/presentation/home/base_warga_emergency_section.dart`, `ronda_app/lib/presentation/home/shared_timeline_home_screen.dart`, `ronda_app/lib/presentation/sos/sos_detail_tracker_screen.dart`, `ronda_app/lib/presentation/sos/sos_tracker_action_panel.dart`, `ronda_app/test/widget/shared_timeline_role_escalation_test.dart`, `ronda_app/test/widget/sos_flow_test.dart`
- **Description:** Merge latest `origin/main` into `feat/role-escalation-base-warga-sos` (PR #54) cleanly preserving Phase 11 role escalation + all Phase 14 fixes. Update `BaseWargaEmergencySection._triggerSos()` to call `resolveReliableSosCoordinates` and `LocationService.formatSosAddressNoteWithGpsStatus` for Resident, Officer, and Admin SOS triggers. Add regression test in `shared_timeline_role_escalation_test.dart`, verify `flutter analyze` and `flutter test` pass 100%, push to `origin/feat/role-escalation-base-warga-sos`, and leave PR #54 strictly **OPEN** (never merge to `main`).
- **Done when:** `origin/main` is an ancestor of `origin/feat/role-escalation-base-warga-sos`, `BaseWargaEmergencySection` uses `resolveReliableSosCoordinates`, `flutter analyze` and `flutter test` pass 100%, and PR #54 remains `OPEN`.

---

## Phase 15: Natural UX Navigation, Default Site (2-Layer), Proportional Role Escalation & Warm Graphite / Deep Pine-Slate Styling (`P15`)

> **Goal:** Overhaul `ronda_app/` UX across 4 pillars: (1) 2-layer Default Site (`default_site_id` in Supabase + 0 ms SQLite `user_site_preferences`) with startup resolution and AppBar `SiteQuickSwitcherSheet`; (2) uniform 4-tab navigation (`Beranda | Peta | Jadwal | Profil`), real `GoRouter` routes replacing `_HomeSubView`, unified `Profil` tab for all roles, and `PopScope` inter-tab back; (3) proportional Role Escalation on Home (inline 2-Tier SOS for Resident, compact 1-row SOS bar opening 2-Tier SOS Modal Bottom Sheet for Officer & Admin, staff Empty House & caller-aware SOS tracker); (4) Warm Graphite & Deep Pine-Slate theme tokens, proportional radius hierarchy (`10/12/16/18/24/999`), and Expanding Pill Dock.
>
> **Merge & Branch Policy (STRICT NO-MERGE):**
> - All tasks (`P15-T01` -> `P15-T02` -> `P15-T03` -> `P15-T04`) run sequentially on a single feature branch created from latest `origin/main`: **`feat/ux-natural-nav-and-warm-slate`**.
> - Supabase migration `0011_profile_default_site.sql` must be 100% additive (`ADD COLUMN IF NOT EXISTS`) and pushed live to Supabase project `mycdwryuxtapcaxpvxas` without breaking `main`.
> - Open ONE Pull Request from `feat/ux-natural-nav-and-warm-slate` against `main` and keep it strictly **OPEN (DO NOT MERGE TO `main`)** until physical-device QA is complete.
> - Zero em dashes (`U+2014`) and zero decorative emojis in UI copy, docs, and code comments. Legacy `Tugas-1/` through `Tugas-5/` remain strictly read-only.

### `P15-T01` : Additive Default Site Migration (`0011`), Profile/Repo Sync & SQLite `user_site_preferences`
- **Role:** Back End (`Jim`)
- **Needs:** None
- **Files:** `ronda_app/supabase/migrations/0011_profile_default_site.sql`, `ronda_app/supabase/README.md`, `ronda_app/lib/domain/models/profile.dart`, `ronda_app/lib/data/remote/dto_mappers.dart`, `ronda_app/lib/domain/repositories/auth_site_repository.dart`, `ronda_app/lib/data/repositories/supabase_auth_site_repository.dart`, `ronda_app/lib/data/local/offline_database.dart`, `ronda_app/lib/data/local/user_site_preferences_dao.dart`, `ronda_app/test/unit/data/auth_site_repository_test.dart`, `ronda_app/test/unit/data/offline_checkin_queue_test.dart`, `ronda_app/test/widget/auth_onboarding_test.dart`, `ronda_app/test/widget/sos_flow_test.dart`
- **Description:** Create branch `feat/ux-natural-nav-and-warm-slate` from latest `origin/main`. Author and push additive migration `0011_profile_default_site.sql` (`profiles.default_site_id` + `set_my_default_site(p_site_id uuid)` `SECURITY DEFINER` RPC) to `mycdwryuxtapcaxpvxas`, documenting it in `ronda_app/supabase/README.md`. Update `UserProfile`, `DtoMappers`, `AuthSiteRepository`, `SupabaseAuthSiteRepository`, `UnconfiguredAuthSiteRepository`, and widget test fake stubs with `defaultSiteId` and `setMyDefaultSite`. Upgrade `OfflineDatabase` to schema v3 with `user_site_preferences` and add `UserSitePreferencesDao` plus unit tests. Push to `origin/feat/ux-natural-nav-and-warm-slate` and open PR against `main` (DO NOT MERGE).
- **Done when:** Migration `0011` is live on `mycdwryuxtapcaxpvxas`, `flutter analyze` = 0 issues, `flutter test` = 100% pass, zero em dashes, and PR is opened against `main` without merging.

### `P15-T02` : Pilar 4 Styling Overhaul (Warm Graphite & Deep Pine-Slate, Radius Hierarchy & Expanding Pill Dock)
- **Role:** Front End (`Dwight`)
- **Needs:** `P15-T01`
- **Files:** `ronda_app/lib/core/theme/app_colors.dart`, `ronda_app/lib/core/theme/civic_tokens.dart`, `ronda_app/lib/core/theme/app_theme.dart`, `ronda_app/lib/presentation/shared/v3_floating_pill_dock.dart`, `ronda_app/lib/presentation/shared/v3_ambient_hero_card.dart`, `ronda_app/lib/presentation/shared/v3_bento_metric_tile.dart`, `ronda_app/lib/presentation/shared/status_badge.dart`, `ronda_app/DESIGN.md`, `ronda_app/test/widget/theme_and_shared_test.dart`, `ronda_app/test/widget/auth_onboarding_test.dart`, `ronda_app/test/widget/sos_flow_test.dart`, `ronda_app/test/widget/schedule_and_handover_test.dart`
- **Description:** Check out `origin/feat/ux-natural-nav-and-warm-slate`. Apply Warm Graphite & Deep Pine-Slate Light and Dark color tokens, Ambient Hero gradients, and proportional radius hierarchy (`radiusChip = 10`, `radiusControl = 12`, `radiusBento = 16`, `radiusCard = 18`, `radiusSheet = 24`, `radiusFull = 999`), replacing `StadiumBorder` on standard buttons, chips, and segmented controls. Convert `V3FloatingPillDock` to an Expanding Pill Dock (`200 ms`, `Curves.easeOutCubic`, active tab shows icon + full label, inactive tabs show icon only with >= 48x48 dp hit target and semantics) and rename tab 4 to `Profil`. Update `ronda_app/DESIGN.md` and widget tests, then push to `origin/feat/ux-natural-nav-and-warm-slate`.
- **Done when:** All UI files `<= 350` lines, WCAG AA contrast tests pass, `flutter analyze` = 0 issues, `flutter test` = 100% pass, zero em dashes, and pushed to `origin/feat/ux-natural-nav-and-warm-slate`.

### `P15-T03` : Pilar 1 Default Site UX + Quick Switcher & Pilar 2 Real Routes, Unified `Profil` Tab & `PopScope`
- **Role:** Front End (`Dwight`)
- **Needs:** `P15-T02`
- **Files:** `ronda_app/lib/providers/auth_site_providers.dart`, `ronda_app/lib/core/router/app_router.dart`, `ronda_app/lib/presentation/shared/role_shell.dart`, `ronda_app/lib/presentation/shared/site_quick_switcher_sheet.dart`, `ronda_app/lib/presentation/auth/site_onboarding_screen.dart`, `ronda_app/lib/presentation/auth/site_onboarding_cards.dart`, `ronda_app/lib/presentation/profile/unified_profile_tab.dart`, `ronda_app/lib/presentation/profile/profile_sections.dart`, `ronda_app/lib/presentation/admin/site_members_settings_screen.dart`, `ronda_app/lib/presentation/admin/site_operational_settings_sheet.dart`, `ronda_app/lib/presentation/reports/reports_hub_screen.dart`, `ronda_app/lib/presentation/checkin/admin_audit_list_screen.dart`, `ronda_app/lib/presentation/admin/compliance_dashboard_screen.dart`, `ronda_app/test/unit/startup_site_resolution_test.dart`, `ronda_app/test/widget/auth_onboarding_test.dart`
- **Description:** Wire 0 ms SQLite `user_site_preferences` + Supabase `default_site_id` sync and pure `resolveStartupSite` (`0` -> `/resident`, `1` -> auto-enter, `>= 2` -> `default_site_id` -> `last_active_site_id` -> `/onboarding`). Build `SiteQuickSwitcherSheet` launched from tappable `RoleShell` AppBar header (`Icons.keyboard_arrow_down_rounded`) and wrap `RoleShell` in `PopScope` so Back on non-Beranda tabs returns to Beranda. Overhaul `SiteOnboardingScreen` (Wilayah Anda on top, default-checked "Jadikan sebagai wilayah utama saya", back navigation when pushed, logout at bottom). Add real `GoRouter` routes `/reports` (`?tab=incidents|sos|empty-house`), `/admin/audit`, `/admin/audit/:checkinId`, `/admin/compliance`, and `/admin/site-management` (separating operational settings into a sheet). Build unified 4-section `Profil` tab for Warga, Petugas, and Admin, plus unit and widget tests.
- **Done when:** All UI files `<= 350` lines, `flutter analyze` = 0 issues, `flutter test` = 100% pass, zero em dashes, and pushed to `origin/feat/ux-natural-nav-and-warm-slate`.

### `P15-T04` : Pilar 3 Proportional Role Escalation Home, 2-Tier SOS Sheet, Zero `_HomeSubView` & Full Regression Suite
- **Role:** Front End (`Dwight`)
- **Needs:** `P15-T03`
- **Files:** `ronda_app/lib/presentation/home/shared_timeline_home_screen.dart`, `ronda_app/lib/presentation/home/timeline_role_sections.dart`, `ronda_app/lib/presentation/home/sos_emergency_trigger_card.dart`, `ronda_app/lib/presentation/reports/empty_house_list_view.dart`, `ronda_app/lib/presentation/sos/sos_detail_tracker_screen.dart`, `ronda_app/lib/presentation/sos/sos_tracker_action_panel.dart`, `ronda_app/lib/presentation/schedule/schedule_hub_screen.dart`, `ronda_app/test/widget/auth_onboarding_test.dart`, `ronda_app/test/widget/sos_flow_test.dart`, `ronda_app/test/widget/admin_audit_test.dart`, `ronda_app/test/widget/compliance_dashboard_test.dart`, `ronda_app/test/widget/reports_and_empty_house_test.dart`, `ronda_app/test/widget/ux_natural_nav_and_role_escalation_test.dart`
- **Description:** Delete `_HomeSubView`, `"Kembali ke Beranda"`, and duplicate `"Peta & Jadwal"` sub-view from `SharedTimelineHomeScreen`. Build proportional role-escalated Home sections: Resident inline 2-Tier 3s-hold SOS + tappable Laporan & Titip Rumah tiles + tappable recent reports; Officer & Admin compact 1-row `"Panggilan Darurat SOS"` bar opening a Modal Bottom Sheet with full 2-Tier 3s-hold SOS (wired to `resolveReliableSosCoordinates` + `LocationService.formatSosAddressNoteWithGpsStatus`), role entry tiles, and Admin fast-approval banner. Enable staff `Ajukan Titip Rumah` in `EmptyHouseListView`, separate self-SOS caller UX from responder UX in `SosDetailTrackerScreen` + `SosTrackerActionPanel`, align card radii on `ScheduleHubScreen`, and pass full regression tests. Keep PR OPEN (DO NOT MERGE).
- **Done when:** All presentation files `<= 350` lines, zero em dashes/decorative emojis, `flutter analyze` = 0 issues, `flutter test --timeout=30s` = 100% pass with 0 leaked timers, pushed to `origin/feat/ux-natural-nav-and-warm-slate`, and PR remains OPEN.

### `P15-T05` : Dual Markdown Project Reports (`main` & Pre-Merge `feat/ux-natural-nav-and-warm-slate`) with Screenshot & Video Placeholders
- **Role:** Front End (`Dwight`)
- **Needs:** `P15-T04`
- **Files:** `ronda_app/LAPORAN.md`, `ronda_app/LAPORAN_UX_WARM_SLATE.md`, `ronda_app/docs/media/README.md`
- **Description:** Create branch `docs/pun-t05-project-reports` from latest `origin/main` and author two identically structured 7-chapter Indonesian Markdown reports: (1) `ronda_app/LAPORAN.md` documenting the current `main` branch (System Black & White V3, 4 tabs `Beranda | Peta | Jadwal | Wilayah`, migrations `0001..0010`, SQLite v2, `223/223` tests); (2) `ronda_app/LAPORAN_UX_WARM_SLATE.md` documenting pre-merge branch `feat/ux-natural-nav-and-warm-slate` (PR #63: Warm Graphite & Deep Pine-Slate, Expanding Pill Dock `Beranda | Peta | Jadwal | Profil`, 2-layer Default Site with migration `0011` + SQLite v3 + `SiteQuickSwitcherSheet`, real `GoRouter` routes + `PopScope`, unified `Profil` tab, proportional Role Escalation + 2-Tier SOS Modal Bottom Sheet, `240/240` tests), designed for 1-command replacement of `LAPORAN.md` after PR #63 merges; plus `ronda_app/docs/media/README.md` listing every screenshot and video placeholder filename. Open docs-only PR against `main`.
- **Done when:** Only the 3 markdown files are modified, zero em dashes (`U+2014`) or decorative emojis, valid Mermaid syntax, accurate facts and comprehensive screenshot + video placeholders in both reports, and docs-only PR is opened against `main`.

### `P15-T06` : Sync Dual Markdown Reports from `main` into `feat/ux-natural-nav-and-warm-slate` (Keep PR #63 OPEN)
- **Role:** Front End (`Dwight`)
- **Needs:** `P15-T05`
- **Files:** `ronda_app/LAPORAN.md`, `ronda_app/LAPORAN_UX_WARM_SLATE.md`, `ronda_app/docs/media/README.md`
- **Description:** After the docs PR from `P15-T05` merges to `main`, fetch `origin`, check out `feat/ux-natural-nav-and-warm-slate`, merge `origin/main` cleanly so both Markdown reports and media placeholder checklist also live on `origin/feat/ux-natural-nav-and-warm-slate` with zero conflicts, and push to `origin/feat/ux-natural-nav-and-warm-slate` while keeping PR #63 strictly **OPEN (DO NOT MERGE)**.
- **Done when:** `origin/main` is merged cleanly into `origin/feat/ux-natural-nav-and-warm-slate`, both branches contain all 3 report files, PR #63 remains `OPEN` and `MERGEABLE`, and `flutter analyze` exits 0.

---

## External Human Action Items (Expected via JSM HQ `ask_user`)

The PM/Lead or Back End agent should call `ask_user` (never hardcode secrets!) at these exact milestones:
1. **After `P1-T02`:** Apply `ronda_app/supabase/migrations/0001..0006` to the chosen Supabase project and configure `SUPABASE_URL` & `SUPABASE_ANON_KEY` in local `.env.local` (or JSM HQ App Variables).
2. **During `P5-T01`/`P5-T02`:** Create/select Firebase project, enable FCM HTTP v1, download `google-services.json` (Android) / `GoogleService-Info.plist` (iOS) locally (gitignored), and set `FIREBASE_PROJECT_ID` + `FIREBASE_SERVICE_ACCOUNT_JSON` secrets on Supabase Edge Functions.

---

## Suggested PM / Lead Agent Kickoff Message (Inside JSM HQ)

Once your 3-agent team (**PM/Lead**, **Back End**, **Front End**) is running in JSM HQ, send this prompt to the **PM / Lead** agent:

> Read `ROLE.md`, `ronda_app/PRD.md`, `ronda_app/DESIGN.md`, `ronda_app/ARCHITECTURE.md`, and `plan.md`. Never edit `docs/plan.md` manually and never touch legacy `Tugas-*` folders. Create JSM HQ boards for `P1: Foundation` (active), `P2: Auth & Multi-Tenant` (planned), `P3: Map & Forensic Check-In` (planned), `P4: Schedule & Handover` (planned), `P5: SOS & Reports` (planned), and `P6: Compliance & QA` (planned). Populate the `P1` tasks (`P1-T01`, `P1-T02`, `P1-T03`) and `P2-T01` with their exact `Files`, `Needs`, and `Done when` criteria from `plan.md`. Assign `P1-T01` to the Back End agent first; once `P1-T01` merges on `main`, dispatch `P1-T02` (Back End) and `P1-T03` (Front End) in parallel. Enforce strict file boundaries, approved dependency budget, and `flutter analyze` + `flutter test` on every PR.
