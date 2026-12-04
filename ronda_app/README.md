# RondaDigital (`ronda_app/`)

Multi-tenant community patrol, forensic Dual-GPS check-in audit, collective patrol rounds (`2j Normal / 1j Rawan 00:00 - 04:59 WIB`), multi-officer shift scheduling, Buku Mutasi (`15 - 30m` handover), anonymous Laporan Lingkungan, Admin-approved Titip Rumah Kosong, and 2-Tier emergency SOS platform built with Flutter and Supabase.

## 1. V3 Architecture & Feature Overview

RondaDigital enforces strict multi-tenant isolation (`site_id`) in PostgreSQL Row-Level Security (RLS) across all 14 tables and private storage objects, paired with a layered V3 Flutter frontend:

- **Core (`lib/core/`)**: Compile-time environment validation (`Env` via `--dart-define`), sealed `AppFailure` error mapping, V3 System Black & White Material 3 Light (`#FFFFFF`) and OLED Dark (`#000000`) `ThemeExtension` (`CivicTokens`), and `go_router` role/membership/SOS deep-link guards (`app_router.dart`).
- **Domain (`lib/domain/`)**: Pure Dart entities, enums aligned 1:1 with PostgreSQL CHECK constraints, repository interfaces, `PatrolRoundEngine` (`2h` normal / `1h` peak night `00:00 - 04:59 WIB` collective round buckets), Haversine geofence calculator, QR payload verifier, automated dual-verification engine (Dual-GPS, QR-Damaged bypass, clock-tamper & offline reboot flags), shift collision rules (`>= 3h` swap window), and multi-officer `AutoSchedulerService`.
- **Data (`lib/data/`)**: Supabase repositories (`SupabaseAuthSiteRepository`, `SupabaseCheckpointRepository`, `OfflineCheckinRepository`, `SupabaseScheduleRepository`, `SupabaseReportRepository`, `SupabaseSosRepository`, `SupabaseComplianceRepository`), OS-backed SQLite v2 offline queue (`sqflite`), `SyncWorker` with `monotonic_ms` offline timestamp reconciliation, pure-Dart pre-compression JPEG EXIF extractor + SHA-256 `ForensicPhotoService`, `PushNotificationService` (`firebase_messaging` + `flutter_local_notifications`), and On-Demand / Monthly CSV & PDF report exporters.
- **State (`lib/providers/`)**: Riverpod 3 providers with safe unconfigured fallbacks for headless offline widget tests.
- **Presentation (`lib/presentation/`)**:
  - **V3 System B/W + Ambient Mood Hero Widgets**: Daytime Sky, Peak Night (`00:00 - 04:59 WIB`) Indigo + Amber, and Active SOS Crimson heroes paired with borderless soft-tinted cards (`#F4F6F9` Light / `#14161C` Dark).
  - **Uniform 4-Tab Floating Pill Dock**: `Beranda | Peta | Jadwal | Wilayah` (`NavigationRail` at `>= 600 dp`) with Shared Role Timeline progressive granularity (Unregistered `<= 1 km` nearby view -> Warga aggregate transparency -> Petugas 1-thumb Scan & checklist -> Admin inline audit flags & compliance bar chart + Sortable Audit Table).
  - **Field Operations & Safety**: 3-step Forensic Check-In with `Laporkan Stiker QR Rusak / Hilang`, `Antrean Tanpa Sinyal`, multi-officer 8h x 3 `Jadwal Regu` + `Buku Mutasi Regu`, 2-Tier SOS (`Darurat Petugas Jaga` vs `Darurat Massal Radius 200 m`, `Siarkan ke Warga 200 m`, and `110 / 112` fallback outside 1 km), Anonymous `Laporan Lingkungan` (`Sembunyikan Nama Saya`), Admin-approved `Titip Rumah Kosong` with no-QR `EmptyHouseCheckinScreen` (`<= 30 m`), Google Play Prominent Disclosure dialog (`PermissionDisclosureDialog`), and in-app Permanent Account Deletion (`delete_my_account`).
- **Backend (`supabase/`)**: Idempotent SQL migrations `0001..0007` and Deno Edge Functions (`dispatch-sos-alert`, `escalate-stale-sos`).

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

### A. Apply Migrations (`0001` through `0007`)

Apply all migrations under `ronda_app/supabase/migrations/` strictly in order:

1. `0001_core_multi_tenant.sql`: Core tenant tables, `checkpoints_public` view, and auth profile trigger.
2. `0002_rls_helpers.sql`: `SECURITY DEFINER` tenant helpers, Haversine/QR HMAC functions, core RLS, and site/QR RPCs.
3. `0003_patrol_checkins_audit.sql`: Forensic check-ins, immutable `checkin_audit_logs`, `submit_patrol_checkin`, `review_patrol_checkin`, and `get_site_patrol_summary`.
4. `0004_schedule_swap_handover.sql`: Shift templates, collision-checked schedules, peer swaps (`accept_shift_swap`), and Buku Mutasi handovers.
5. `0005_sos_reports_empty_house.sql`: SOS events (30s anti-spam), incident reports, privacy-scoped `empty_house_watches`, and `device_tokens`.
6. `0006_storage_and_realtime.sql`: Private `patrol-evidence` storage bucket (2 MB cap), path-scoped storage RLS, and `supabase_realtime` enrollment.
7. `0007_v3_domain_delta.sql`: Collective round settings (`2h / 1h`), Empty House Admin approval (`review_empty_house_watch`), Dual-GPS / EXIF / QR-Damaged / `monotonic_delta_ms` check-in fields, 2-Tier SOS (`find_nearby_public_sites`, `trigger_nearby_sos`, `broadcast_sos_to_residents`), anonymous reporting (`incident_reports_feed`), and permanent account deletion (`delete_my_account`).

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
flutter test --timeout=30s
```

Latest verified V3 QA gate results:
- `flutter analyze`: **0 issues**
- `flutter test --timeout=30s`: **170/170 tests passed**
- Antislop & Delivery Gate scan (`lib/**`, `test/**`, `README.md`, `supabase/README.md`): **0 em/en dashes, 0 decorative emojis, 0 hardcoded secrets, 0 developer jargon on user-facing screens, 0 `print()` calls**

## 6. Release Build & Measured V3 APK Sizes

Android release builds use `compileSdk = maxOf(flutter.compileSdkVersion, 37)` (required by `flutter_local_notifications` and `androidx.core`), R8 minification (`isMinifyEnabled = true`), resource shrinking (`isShrinkResources = true`), compressed JNI packaging (`useLegacyPackaging = true`), split ABIs, and icon tree-shaking (`98.6%` MaterialIcons size reduction: `1,645,184 -> 23,480` bytes).

Build command from `ronda_app/` (with local gitignored `android/app/google-services.json` in place):
```bash
flutter build apk --release --split-per-abi --tree-shake-icons --dart-define-from-file=.env.local
```

Measured V3 release APK sizes (`build/app/outputs/flutter-apk/`, target arm64-v8a `<= 25 MB`):

| Artifact | Bytes | Size (MB) | Budget Check |
| :--- | ---: | ---: | :--- |
| `app-arm64-v8a-release.apk` | 15,406,250 | **14.69 MB** | PASS (`<= 25 MB`) |
| `app-armeabi-v7a-release.apk` | 14,770,836 | **14.09 MB** | PASS |
| `app-x86_64-release.apk` | 15,956,013 | **15.22 MB** | PASS |

## 7. Google Play Store `.aab` Release & Policy Checklist

Before uploading to Google Play Console, verify every item below:

1. **Foreground-Only Android Manifest (`android/app/src/main/AndroidManifest.xml`)**:
   - Verified ZERO `ACCESS_BACKGROUND_LOCATION`, ZERO `READ_MEDIA_IMAGES`, ZERO `READ_MEDIA_VIDEO`, ZERO `READ_EXTERNAL_STORAGE`, ZERO `WRITE_EXTERNAL_STORAGE`, ZERO `USE_EXACT_ALARM`, and ZERO unused `RECEIVE_BOOT_COMPLETED` in the app manifest.
   - Merged release manifest (`build/app/intermediates/merged_manifest/release/`) audited clean with zero forbidden background-location or broad-media permissions.
2. **Prominent Disclosure Before OS Permission Prompts**:
   - `PermissionDisclosureDialog` (`lib/presentation/shared/permission_disclosure_dialog.dart`) explains foreground-only GPS verification (never background tracking) and live camera evidence capture before OS Location/Camera prompts on `PatrolMapScreen`, `QrScanScreen`, `ForensicCameraScreen`, and `EmptyHouseCheckinScreen`.
3. **In-App Permanent Account Deletion**:
   - Accessible under **Wilayah -> Pengaturan Akun -> Hapus Akun Permanen** (`delete_my_account` RPC in `0007_v3_domain_delta.sql`), with confirmation dialog explaining irreversible profile/membership removal.
4. **Play Console Data Safety & Privacy Policy**:
   - Declare precise foreground location (App Functionality & Fraud Prevention: patrol geofence verification, nearby active sites, SOS dispatch), photos (App Functionality: field patrol evidence and incident reports stored in private per-site Supabase Storage), and account identifiers (Name, Email, WhatsApp number).
   - Publish a public Privacy Policy URL and Account Deletion support URL matching the in-app `Hapus Akun Permanen` workflow.
5. **Release Keystore & Signed App Bundle (`.aab`)**:
   - Configure a local release signing keystore in `ronda_app/android/key.properties` (gitignored; never commit `.jks` or `.keystore` files) and place your real Firebase `ronda_app/android/app/google-services.json`.
   - Build the production Play Store bundle:
     ```bash
     cd ronda_app
     flutter build appbundle --release --tree-shake-icons --dart-define-from-file=.env.local
     ```
   - Upload `build/app/outputs/bundle/release/app-release.aab` to Play Console Internal Testing first to validate FCM delivery, QR scanning, camera capture, and account deletion on physical Android devices.
