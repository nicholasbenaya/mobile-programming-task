# RondaDigital (`ronda_app/`)

Multi-tenant community patrol, forensic check-in audit, scheduling, Buku Mutasi, non-SOS incident reporting, Lapor Rumah Kosong (Mudik), and emergency SOS platform built with Flutter and Supabase.

## 1. Architecture Overview

RondaDigital enforces strict multi-tenant isolation (`site_id`) in PostgreSQL Row-Level Security (RLS) across all 14 tables and private storage objects, paired with a layered Flutter frontend:

- **Core (`lib/core/`)**: Compile-time environment validation (`Env` via `--dart-define`), sealed `AppFailure` error mapping, Civic Operational Material 3 Light & Dark `ThemeExtension` (`CivicTokens`), and `go_router` role/membership/SOS deep-link guards (`app_router.dart`).
- **Domain (`lib/domain/`)**: Pure Dart entities, enums aligned 1:1 with PostgreSQL CHECK constraints, repository interfaces, Haversine geofence calculator, QR payload verifier, automated dual-verification engine, shift collision rules, and fair `AutoSchedulerService`.
- **Data (`lib/data/`)**: Supabase repositories (`SupabaseAuthSiteRepository`, `SupabaseCheckpointRepository`, `OfflineCheckinRepository`, `SupabaseScheduleRepository`, `SupabaseReportRepository`, `SupabaseSosRepository`, `SupabaseComplianceRepository`), OS-backed SQLite offline queue (`sqflite`), `SyncWorker`, `ForensicPhotoService` (compression + SHA-256), `PushNotificationService` (`firebase_messaging` + `flutter_local_notifications`), and CSV/PDF export generators.
- **State (`lib/providers/`)**: Riverpod 3 providers with safe unconfigured fallbacks for headless offline widget tests.
- **Presentation (`lib/presentation/`)**: Role-scoped 4-tab responsive shells (`NavigationBar` on mobile, `NavigationRail` at `>= 600 dp`) for **Admin Wilayah** (`admin`), **Petugas Patroli** (`officer`), and **Warga** (`resident`).
- **Backend (`supabase/`)**: Idempotent SQL migrations `0001..0006` and Deno Edge Functions (`dispatch-sos-alert`, `escalate-stale-sos`).

## 2. Local Setup

Never commit `.env`, `.env.local`, `google-services.json`, `GoogleService-Info.plist`, service role keys, or release keystores.

1. Copy the environment template inside `ronda_app/`:
   ```bash
   cp .env.example .env.local
   ```
2. Populate `.env.local` from Supabase Dashboard (**Project Settings -> API**):
   ```dotenv
   SUPABASE_URL=https://<your-project-ref>.supabase.co
   SUPABASE_ANON_KEY=<your-supabase-anon-key>
   ```
3. Install Dart dependencies and launch with `--dart-define-from-file`:
   ```bash
   cd ronda_app
   flutter pub get
   flutter run --dart-define-from-file=.env.local
   ```

## 3. Supabase Database Migrations & Edge Functions

### A. Apply Migrations (`0001` through `0006`)

Apply all migrations under `ronda_app/supabase/migrations/` strictly in order:

1. `0001_core_multi_tenant.sql`: Core tenant tables, `checkpoints_public` view, and auth profile trigger.
2. `0002_rls_helpers.sql`: `SECURITY DEFINER` tenant helpers, Haversine/QR HMAC functions, core RLS, and site/QR RPCs.
3. `0003_patrol_checkins_audit.sql`: Forensic check-ins, immutable `checkin_audit_logs`, `submit_patrol_checkin`, `review_patrol_checkin`, and `get_site_patrol_summary`.
4. `0004_schedule_swap_handover.sql`: Shift templates, collision-checked schedules, peer swaps (`accept_shift_swap`), and Buku Mutasi handovers.
5. `0005_sos_reports_empty_house.sql`: SOS events (30s anti-spam), incident reports, privacy-scoped `empty_house_watches`, and `device_tokens`.
6. `0006_storage_and_realtime.sql`: Private `patrol-evidence` storage bucket (2 MB cap), path-scoped storage RLS, and `supabase_realtime` enrollment.

Using the Supabase CLI from `ronda_app/`:
```bash
supabase login
supabase link --project-ref <your-project-ref>
supabase db push
```
See `ronda_app/supabase/README.md` for SQL Editor instructions and post-migration verification queries.

### B. Deploy Edge Functions & Configure FCM Secrets

Set server-only Firebase credentials in Supabase Secrets (never place these in Flutter client code):
```bash
supabase secrets set FIREBASE_PROJECT_ID=<your-firebase-project-id>
supabase secrets set FIREBASE_SERVICE_ACCOUNT_JSON='<service-account-json>'
```

Deploy both SOS Edge Functions from `ronda_app/`:
```bash
supabase functions deploy dispatch-sos-alert
supabase functions deploy escalate-stale-sos
```
Schedule `escalate-stale-sos` via Supabase Cron (every 1 minute) to escalate unacknowledged SOS events past each site's `sos_escalation_minutes` SLA.

## 4. Firebase FCM Client Configuration

Place platform Firebase config files locally before building with live push alarms (both paths are gitignored in `ronda_app/.gitignore`):

- **Android**: `ronda_app/android/app/google-services.json`
- **iOS**: `ronda_app/ios/Runner/GoogleService-Info.plist`

SOS alarm channel details:
- **Android Channel ID**: `rondadigital_sos_alarm` (`Importance.max`, alarm category, full-screen intent, vibration pattern).
- **Alarm Audio Asset**: Bundled at `ronda_app/assets/audio/sos_alarm.wav` and `ronda_app/android/app/src/main/res/raw/sos_alarm.wav` (28.8 KB).
- **Deep Link Route**: Incoming FCM notifications carrying `data.sos_id` navigate directly to `/sos/:sosId` (`SosDetailTrackerScreen`).
- When Firebase config files are absent (such as local headless widget tests), `PushNotificationService.initialize` safely no-ops without crashing.

## 5. Quality Verification Commands

Run from `ronda_app/`:
```bash
# Static analysis (must exit 0 with 0 issues)
flutter analyze

# Full unit and widget test suite
flutter test
```

Latest verified QA gate results:
- `flutter analyze`: **0 issues**
- `flutter test`: **127/127 tests passed**
- Antislop & Delivery Gate scan (`lib/**`, `test/**`, `README.md`): **0 em dashes, 0 decorative emojis, 0 hardcoded secrets, 0 dead handlers, 0 `print()` calls**

## 6. Release Build & Measured APK Size

Android release builds use `compileSdk = maxOf(flutter.compileSdkVersion, 37)` (required by `flutter_local_notifications` and `androidx.core`), R8 minification (`isMinifyEnabled = true`), resource shrinking (`isShrinkResources = true`), compressed JNI packaging (`useLegacyPackaging = true`), split ABIs, and icon tree-shaking (`98.7%` MaterialIcons size reduction).

Build command from `ronda_app/`:
```bash
flutter build apk --release --split-per-abi --tree-shake-icons --dart-define-from-file=.env.local
```

Measured release APK sizes (`build/app/outputs/flutter-apk/`, target arm64-v8a `<= 25 MB`):

| Artifact | Bytes | Size (MB) | Budget Check |
| :--- | ---: | ---: | :--- |
| `app-arm64-v8a-release.apk` | 14,861,257 | **14.17 MB** | PASS (`<= 25 MB`) |
| `app-armeabi-v7a-release.apk` | 14,214,599 | 13.56 MB | PASS |
| `app-x86_64-release.apk` | 15,411,356 | 14.70 MB | PASS |

For Google Play Store distribution, configure a local release keystore via `android/key.properties` (gitignored) and build an App Bundle with `flutter build appbundle --release --tree-shake-icons --dart-define-from-file=.env.local`.
