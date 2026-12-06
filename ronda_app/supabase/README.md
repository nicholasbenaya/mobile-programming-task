# Supabase Backend Setup & Migrations (`ronda_app/supabase/`)

This folder holds the idempotent PostgreSQL schema migrations (`0001..0011`), Row-Level Security (RLS) policies, private Storage rules, Realtime publication setup, and Deno Edge Functions for **RondaDigital V3**.

Never commit `.env`, `.env.local`, service role keys, `google-services.json`, or `GoogleService-Info.plist` to Git.

## 1. Migration Inventory (Run Strictly in Order)

1. `migrations/0001_core_multi_tenant.sql`: `pgcrypto` setup, `profiles`, `sites`, `site_memberships`, `checkpoints` (with column-level `qr_secret` protection and `checkpoints_public` view), and auth profile provisioning trigger.
2. `migrations/0002_rls_helpers.sql`: `SECURITY DEFINER` tenant helpers (`is_active_site_member`, `current_site_role`, `is_site_admin`, `is_site_staff`), Haversine/QR HMAC helpers, core table RLS, and RPCs (`create_site_with_admin`, `join_site_by_code`, `regenerate_site_invite_code`, `update_my_unit_address`, `get_checkpoint_qr_payload`, `regenerate_checkpoint_qr`).
3. `migrations/0003_patrol_checkins_audit.sql`: `patrol_checkins`, immutable `checkin_audit_logs`, `submit_patrol_checkin` (Automated Integrity Engine), `review_patrol_checkin` (Manual Admin Audit Override), and resident transparency summary RPC (`get_site_patrol_summary`).
4. `migrations/0004_schedule_swap_handover.sql`: `shift_templates`, `patrol_schedules` (with overlap collision trigger and FK back-link from `patrol_checkins`), `shift_swaps` (single-pending unique index + 3-hour expiry trigger), `shift_handovers` (Buku Mutasi), and atomic `accept_shift_swap` RPC.
5. `migrations/0005_sos_reports_empty_house.sql`: `sos_events` (with 30-second anti-spam trigger), `incident_reports`, privacy-scoped `empty_house_watches` (other residents always see 0 rows), and `device_tokens`.
6. `migrations/0006_storage_and_realtime.sql`: Private `patrol-evidence` storage bucket (2 MB limit), path-scoped storage RLS (`<site_id>/<folder>/<auth.uid()>/<uuid>.jpg`), and `supabase_realtime` publication enrollment.
7. `migrations/0007_v3_domain_delta.sql`: V3 domain delta adding:
   - Collective patrol round settings on `sites` (`normal_round_minutes` default `120`, `peak_night_start_hour` default `0`, `peak_night_end_hour` default `5` representing `00:00 - 04:59 WIB`, `peak_round_minutes` default `60`).
   - Admin approval workflow on `empty_house_watches` (`pending_approval`, `active`, `returned`, `cancelled`, `rejected`, `approved_by`, `approved_at`, `review_note`) plus `review_empty_house_watch` RPC.
   - Nullable `checkpoint_id` + `empty_house_watch_id` on `patrol_checkins` for temporary no-QR Empty House check-ins, plus Dual-GPS (`qr_scanned_lat`, `qr_scanned_lng`, `qr_scanned_at`, `qr_to_photo_distance_m`, `qr_to_photo_seconds`), `is_qr_damaged_bypass`, `monotonic_delta_ms`, `device_rebooted`, and pre-compression EXIF columns (`exif_captured_at`, `exif_lat`, `exif_lng`).
   - 2-Tier SOS columns on `sos_events` (`tier`: `regu` / `massal`, `broadcast_radius_m` default `200`, `broadcast_to_residents_at`) plus `find_nearby_public_sites`, `trigger_nearby_sos`, and `broadcast_sos_to_residents` RPCs.
   - Anonymous reporting on `incident_reports` (`is_anonymous`, `incident_reports_feed` view, `resolve_incident_reporter_name`, `mask_incident_reporter_id`) so residents see `Warga (Anonim)` while Admin/Officer retain reporter identity for verification.
   - Updated `submit_patrol_checkin` RPC and Google Play compliant permanent account deletion RPC (`delete_my_account`).
8. `migrations/0008_incident_resolution_photo_and_shift_cleanup.sql`:
   - Idempotent `shift_templates` cleanup that consolidates duplicate canonical shifts, deletes unreferenced erroneous/duplicate `Regu *` templates, and soft-deactivates (`is_active = false`) still-referenced erroneous `Regu *` rows so `patrol_schedules` history stays intact.
   - Adds `resolution_photo_path` and `resolved_at` columns to `incident_reports`, backfills existing resolved rows from `updated_at`, adds the `BEFORE INSERT OR UPDATE` trigger `sync_incident_report_resolved_at`, and appends `resolution_photo_path, resolved_at` to `public.incident_reports_feed` (`WITH (security_invoker = true)`).
   - Updates `patrol_evidence_select` on `storage.objects` (`patrol-evidence`) so Tier-1 and nearby SOS reporters (`se.reporter_id = auth.uid()`) can generate signed URLs for officer-uploaded SOS resolution photos alongside existing `handovers`, `checkins`, and `incidents` rules.
9. `migrations/0009_realtime_replica_identity_and_strict_shift_checkin.sql`:
   - Sets `REPLICA IDENTITY FULL` on `public.sos_events` and `public.patrol_schedules`, and idempotently confirms both tables are enrolled in `supabase_realtime`.
   - Adds `updated_at timestamptz NOT NULL DEFAULT now()` on `public.patrol_schedules`, backfills historical rows from `created_at`, and attaches `BEFORE UPDATE` trigger `trg_touch_patrol_schedules_updated_at` so shift closures record an exact server timestamp.
   - Replaces `public.submit_patrol_checkin(p_payload jsonb)` to enforce strict active shift schedules (`status = 'scheduled'` within `starts_at - 30 minutes` to `ends_at + 30 minutes` online, and pre-closure `v_captured_at <= ps.updated_at` reconciliation for offline sync), rejecting inactive or closed shifts with `ERRCODE = '42501'`.
10. `migrations/0010_fcm_device_token_claim_rpc.sql`:
   - Creates `public.register_my_device_token(p_fcm_token text, p_platform text)` (`SECURITY DEFINER`, `SET search_path = public, extensions`) so switching accounts on the same physical phone cleanly transfers `fcm_token` ownership to `auth.uid()` without hitting `device_tokens_manage_own` RLS `42501`.
   - Creates `public.unregister_my_device_token(p_fcm_token text)` (`SECURITY DEFINER`, `SET search_path = public, extensions`) to delete the caller's own token cleanly on sign-out without disturbing tokens already reclaimed by another account.
   - Revokes public execution and grants `EXECUTE` on both RPCs strictly to `authenticated`.
11. `migrations/0011_profile_default_site.sql`:
   - Adds nullable `default_site_id uuid REFERENCES public.sites(id) ON DELETE SET NULL` to `public.profiles` plus partial index `idx_profiles_default_site_id` (additive and backward-compatible with existing clients).
   - Creates `public.set_my_default_site(p_site_id uuid)` (`SECURITY DEFINER`, `SET search_path = public, extensions`) verifying active membership when `p_site_id IS NOT NULL`, updating `public.profiles.default_site_id`, and granting `EXECUTE` strictly to `authenticated`.

## 2. Applying Migrations to Your Supabase Project

### Option A: Supabase CLI (Recommended)

From `ronda_app/`:

```bash
supabase login
supabase link --project-ref <YOUR_PROJECT_REF>
supabase db push
```

### Option B: Supabase Dashboard SQL Editor

1. Open your Supabase project Dashboard and go to **SQL Editor**.
2. Execute each file in `ronda_app/supabase/migrations/` strictly in order from `0001_core_multi_tenant.sql` through `0011_profile_default_site.sql`.
3. All migrations are idempotent and safe to re-run if interrupted.

## 3. Post-Migration Verification Queries

Run these checks in the Supabase SQL Editor after applying `0001..0011`:

```sql
-- 1. Confirm all 14 application tables exist with RLS enabled.
SELECT tablename, rowsecurity
FROM pg_tables
WHERE schemaname = 'public'
  AND tablename IN (
    'profiles', 'sites', 'site_memberships', 'checkpoints',
    'shift_templates', 'patrol_schedules', 'shift_swaps', 'shift_handovers',
    'patrol_checkins', 'checkin_audit_logs', 'sos_events',
    'incident_reports', 'empty_house_watches', 'device_tokens'
  )
ORDER BY tablename;

-- 2. Confirm public/anonymized views exist.
SELECT table_name
FROM information_schema.views
WHERE table_schema = 'public'
  AND table_name IN ('checkpoints_public', 'incident_reports_feed')
ORDER BY table_name;

-- 3. Confirm private patrol-evidence bucket exists (public = false).
SELECT id, public, file_size_limit FROM storage.buckets WHERE id = 'patrol-evidence';

-- 4. Confirm operational tables are enrolled in supabase_realtime.
SELECT tablename
FROM pg_publication_tables
WHERE pubname = 'supabase_realtime' AND schemaname = 'public'
ORDER BY tablename;

-- 5. Confirm authoritative core + V3 RPCs exist.
SELECT routine_name
FROM information_schema.routines
WHERE routine_schema = 'public'
  AND routine_name IN (
    'create_site_with_admin',
    'join_site_by_code',
    'get_checkpoint_qr_payload',
    'regenerate_checkpoint_qr',
    'submit_patrol_checkin',
    'review_patrol_checkin',
    'accept_shift_swap',
    'resolve_incident_reporter_name',
    'mask_incident_reporter_id',
    'find_nearby_public_sites',
    'trigger_nearby_sos',
    'broadcast_sos_to_residents',
    'review_empty_house_watch',
    'delete_my_account',
    'register_my_device_token',
    'unregister_my_device_token',
    'set_my_default_site'
  )
ORDER BY routine_name;

-- 6. Confirm 0008 incident_reports resolution columns, feed view, and trigger exist.
SELECT column_name
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name IN ('incident_reports', 'incident_reports_feed')
  AND column_name IN ('resolution_photo_path', 'resolved_at')
ORDER BY table_name, column_name;

SELECT tgname
FROM pg_trigger
WHERE tgrelid = 'public.incident_reports'::regclass
  AND tgname = 'sync_incident_report_resolved_at';

-- 7. Confirm 0009 REPLICA IDENTITY FULL and patrol_schedules.updated_at trigger.
SELECT c.relname, c.relreplident
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relname IN ('sos_events', 'patrol_schedules')
ORDER BY c.relname;

SELECT column_name, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'patrol_schedules'
  AND column_name = 'updated_at';

SELECT tgname
FROM pg_trigger
WHERE tgrelid = 'public.patrol_schedules'::regclass
  AND tgname = 'trg_touch_patrol_schedules_updated_at';

-- 8. Confirm 0011 profiles.default_site_id column and partial index exist.
SELECT column_name, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'profiles'
  AND column_name = 'default_site_id';

SELECT indexname
FROM pg_indexes
WHERE schemaname = 'public'
  AND tablename = 'profiles'
  AND indexname = 'idx_profiles_default_site_id';
```

## 4. Flutter Client Runtime Configuration

1. Copy `ronda_app/.env.example` to `ronda_app/.env.local` (gitignored).
2. Fill in your project values from Supabase Dashboard (**Project Settings -> API**):
   - `SUPABASE_URL`
   - `SUPABASE_ANON_KEY` (publishable/anon key)
3. Run Flutter using `--dart-define-from-file=.env.local`:

```bash
cd ronda_app
flutter run --dart-define-from-file=.env.local
```

When running inside JSM HQ, add `SUPABASE_URL` and `SUPABASE_ANON_KEY` under **Settings -> Sandbox -> App variables**.

## 5. Edge Functions & Redeploy Steps (V3 2-Tier SOS)

Both SOS Edge Functions (`functions/dispatch-sos-alert/` and `functions/escalate-stale-sos/`) support V3 2-Tier SOS (`regu` to active officers + admins, `massal` and `broadcast_sos_to_residents` adding resident FCM push within the configured 200 m radius) plus full SOS lifecycle status-transition push notifications (`open` excluding self-reporter, `is_escalation`, `acknowledged`, `on_scene`, `resolved`, and `cancelled_false_alarm` excluding the acting caller).

`dispatch-sos-alert` sends Android FCM payloads on notification channel v2 (`rondadigital_sos_alarm_v2`), replacing the legacy v1 channel (`rondadigital_sos_alarm`) so Android OEM devices apply fresh `PRIORITY_MAX` and custom `sos_alarm` audio settings on existing installs.

Set server-only Firebase credentials in Supabase Secrets (never place these in Flutter client code):

```bash
supabase secrets set FIREBASE_PROJECT_ID=<YOUR_FIREBASE_PROJECT_ID>
supabase secrets set FIREBASE_SERVICE_ACCOUNT_JSON='<SERVICE_ACCOUNT_JSON>'
```

Redeploy both Edge Functions from `ronda_app/` after applying `0010_fcm_device_token_claim_rpc.sql` or updating channel v2 settings:

```bash
cd ronda_app
npx supabase functions deploy dispatch-sos-alert --project-ref <YOUR_PROJECT_REF> --no-verify-jwt
npx supabase functions deploy escalate-stale-sos --project-ref <YOUR_PROJECT_REF> --no-verify-jwt
```

Ensure `escalate-stale-sos` remains scheduled every 1 minute via Supabase Cron so unacknowledged SOS events escalate past each site's `sos_escalation_minutes` SLA.

## 6. Demo / Testing Seed (Dev & QA Only)

To test all 3 roles (`admin`, `officer`, `resident`) right after applying migrations `0001..0011` without manual registration, run the idempotent demo scripts in Supabase Dashboard (**SQL Editor**):

1. Open `ronda_app/supabase/seed/demo_seed.sql` and run it in **SQL Editor**.
   - Safe to re-run multiple times.
   - Creates 1 demo site (`Wilayah Uji Coba RT 01 (Demo)`, invite code `DEMO2026`), 6 active demo accounts across all 3 roles (1 `admin`, 4 `officer` accounts ready for multi-officer crew scheduling and peer `Tukar Jaga`, and 1 `resident`), 3 checkpoints (`POS-01`, `POS-02`, `POS-03`), 3 continuous 8-hour shift templates (`Shift Pagi`, `Shift Sore`, `Shift Malam`), 2-officer crew schedules (today `Shift Malam` for `Petugas Demo` + `Petugas Demo 2`, tomorrow `Shift Sore` for `Petugas Demo 3` + `Petugas Demo 4`, and tomorrow `Shift Malam` for `Petugas Demo` + `Petugas Demo 2`), and 1 unread Buku Mutasi handover note.
   - Intentionally does **not** seed fake patrol check-ins, fake photos, fake incident reports, fake SOS events, or fake compliance metrics.

### Testing-Only Logins (RFC 2606 `.test`)

| Role | Email | Password | Display Name | Unit / Pos |
| :--- | :--- | :--- | :--- | :--- |
| `admin` | `admin.demo@rondadigital.test` | `RondaDemo123!` | Admin Demo | Sekretariat RT 01 |
| `officer` | `petugas.demo@rondadigital.test` | `RondaDemo123!` | Petugas Demo | Pos Kamling Utama |
| `officer` | `petugas2.demo@rondadigital.test` | `RondaDemo123!` | Petugas Demo 2 | Pos Gerbang Utama |
| `officer` | `petugas3.demo@rondadigital.test` | `RondaDemo123!` | Petugas Demo 3 | Pos Simpang Blok B |
| `officer` | `petugas4.demo@rondadigital.test` | `RondaDemo123!` | Petugas Demo 4 | Pos Taman Belakang |
| `resident` | `warga.demo@rondadigital.test` | `RondaDemo123!` | Warga Demo | Blok A No. 12 |

### Removing Demo Data Before Production

Run `ronda_app/supabase/seed/demo_cleanup.sql` in Supabase Dashboard (**SQL Editor**). It is idempotent and deletes only the `DEMO2026` demo site (cascading its scoped records) and all 6 `@rondadigital.test` demo accounts/profiles. If you uploaded test evidence photos during QA, clear the demo site folder inside the private `patrol-evidence` Storage bucket from the Supabase Dashboard.
