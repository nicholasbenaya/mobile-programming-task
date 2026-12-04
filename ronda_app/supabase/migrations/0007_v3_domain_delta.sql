-- 0007_v3_domain_delta.sql
-- Idempotent V3 schema additions, RLS refinements, updated check-in RPC, and V3 SECURITY DEFINER RPCs.

-- 1. Sites: collective patrol round configuration (2h normal / 1h peak night 00:00-04:59).
ALTER TABLE public.sites
  ADD COLUMN IF NOT EXISTS normal_round_minutes integer NOT NULL DEFAULT 120,
  ADD COLUMN IF NOT EXISTS peak_night_start_hour integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS peak_night_end_hour integer NOT NULL DEFAULT 5,
  ADD COLUMN IF NOT EXISTS peak_round_minutes integer NOT NULL DEFAULT 60;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'sites_normal_round_minutes_check'
      AND conrelid = 'public.sites'::regclass
  ) THEN
    ALTER TABLE public.sites
      ADD CONSTRAINT sites_normal_round_minutes_check
      CHECK (normal_round_minutes BETWEEN 30 AND 240);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'sites_peak_night_start_hour_check'
      AND conrelid = 'public.sites'::regclass
  ) THEN
    ALTER TABLE public.sites
      ADD CONSTRAINT sites_peak_night_start_hour_check
      CHECK (peak_night_start_hour BETWEEN 0 AND 23);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'sites_peak_night_end_hour_check'
      AND conrelid = 'public.sites'::regclass
  ) THEN
    ALTER TABLE public.sites
      ADD CONSTRAINT sites_peak_night_end_hour_check
      CHECK (peak_night_end_hour BETWEEN 0 AND 23);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'sites_peak_round_minutes_check'
      AND conrelid = 'public.sites'::regclass
  ) THEN
    ALTER TABLE public.sites
      ADD CONSTRAINT sites_peak_round_minutes_check
      CHECK (peak_round_minutes BETWEEN 30 AND 120);
  END IF;
END;
$$;

-- 2. Empty house watches: Admin approval workflow before becoming temporary patrol checkpoints.
ALTER TABLE public.empty_house_watches
  ADD COLUMN IF NOT EXISTS approved_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS approved_at timestamptz,
  ADD COLUMN IF NOT EXISTS review_note text NOT NULL DEFAULT '';

ALTER TABLE public.empty_house_watches
  DROP CONSTRAINT IF EXISTS empty_house_watches_status_check;

ALTER TABLE public.empty_house_watches
  ADD CONSTRAINT empty_house_watches_status_check
  CHECK (status IN ('pending_approval', 'active', 'returned', 'cancelled', 'rejected'));

ALTER TABLE public.empty_house_watches
  ALTER COLUMN status SET DEFAULT 'pending_approval';

DROP POLICY IF EXISTS empty_house_watches_insert_owner ON public.empty_house_watches;
CREATE POLICY empty_house_watches_insert_owner
  ON public.empty_house_watches
  FOR INSERT
  TO authenticated
  WITH CHECK (
    public.is_active_site_member(site_id)
    AND resident_id = auth.uid()
    AND (
      status = 'pending_approval'
      OR (status = 'active' AND public.is_site_admin(site_id))
    )
  );

-- Residents may mark returned or cancelled, while only site admins may approve or reject.
DROP POLICY IF EXISTS empty_house_watches_update_owner_or_admin ON public.empty_house_watches;
CREATE POLICY empty_house_watches_update_owner_or_admin
  ON public.empty_house_watches
  FOR UPDATE
  TO authenticated
  USING (
    public.is_site_admin(site_id)
    OR (
      public.is_active_site_member(site_id)
      AND resident_id = auth.uid()
    )
  )
  WITH CHECK (
    public.is_site_admin(site_id)
    OR (
      public.is_active_site_member(site_id)
      AND resident_id = auth.uid()
      AND status IN ('pending_approval', 'returned', 'cancelled')
    )
  );

-- 3. Patrol check-ins: nullable checkpoint_id for temporary empty-house check-ins + Dual-GPS/EXIF/monotonic columns.
ALTER TABLE public.patrol_checkins
  ALTER COLUMN checkpoint_id DROP NOT NULL;

ALTER TABLE public.patrol_checkins
  ADD COLUMN IF NOT EXISTS empty_house_watch_id uuid REFERENCES public.empty_house_watches(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS qr_scanned_lat double precision,
  ADD COLUMN IF NOT EXISTS qr_scanned_lng double precision,
  ADD COLUMN IF NOT EXISTS qr_scanned_at timestamptz,
  ADD COLUMN IF NOT EXISTS qr_to_photo_distance_m double precision,
  ADD COLUMN IF NOT EXISTS qr_to_photo_seconds integer,
  ADD COLUMN IF NOT EXISTS is_qr_damaged_bypass boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS monotonic_delta_ms bigint,
  ADD COLUMN IF NOT EXISTS device_rebooted boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS exif_captured_at timestamptz,
  ADD COLUMN IF NOT EXISTS exif_lat double precision,
  ADD COLUMN IF NOT EXISTS exif_lng double precision;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'patrol_checkins_target_present_check'
      AND conrelid = 'public.patrol_checkins'::regclass
  ) THEN
    ALTER TABLE public.patrol_checkins
      ADD CONSTRAINT patrol_checkins_target_present_check
      CHECK (checkpoint_id IS NOT NULL OR empty_house_watch_id IS NOT NULL);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'patrol_checkins_qr_scanned_lat_check'
      AND conrelid = 'public.patrol_checkins'::regclass
  ) THEN
    ALTER TABLE public.patrol_checkins
      ADD CONSTRAINT patrol_checkins_qr_scanned_lat_check
      CHECK (qr_scanned_lat IS NULL OR (qr_scanned_lat BETWEEN -90 AND 90));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'patrol_checkins_qr_scanned_lng_check'
      AND conrelid = 'public.patrol_checkins'::regclass
  ) THEN
    ALTER TABLE public.patrol_checkins
      ADD CONSTRAINT patrol_checkins_qr_scanned_lng_check
      CHECK (qr_scanned_lng IS NULL OR (qr_scanned_lng BETWEEN -180 AND 180));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'patrol_checkins_qr_to_photo_distance_check'
      AND conrelid = 'public.patrol_checkins'::regclass
  ) THEN
    ALTER TABLE public.patrol_checkins
      ADD CONSTRAINT patrol_checkins_qr_to_photo_distance_check
      CHECK (qr_to_photo_distance_m IS NULL OR qr_to_photo_distance_m >= 0);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'patrol_checkins_qr_to_photo_seconds_check'
      AND conrelid = 'public.patrol_checkins'::regclass
  ) THEN
    ALTER TABLE public.patrol_checkins
      ADD CONSTRAINT patrol_checkins_qr_to_photo_seconds_check
      CHECK (qr_to_photo_seconds IS NULL OR qr_to_photo_seconds >= 0);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'patrol_checkins_monotonic_delta_ms_check'
      AND conrelid = 'public.patrol_checkins'::regclass
  ) THEN
    ALTER TABLE public.patrol_checkins
      ADD CONSTRAINT patrol_checkins_monotonic_delta_ms_check
      CHECK (monotonic_delta_ms IS NULL OR monotonic_delta_ms >= 0);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'patrol_checkins_exif_lat_check'
      AND conrelid = 'public.patrol_checkins'::regclass
  ) THEN
    ALTER TABLE public.patrol_checkins
      ADD CONSTRAINT patrol_checkins_exif_lat_check
      CHECK (exif_lat IS NULL OR (exif_lat BETWEEN -90 AND 90));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'patrol_checkins_exif_lng_check'
      AND conrelid = 'public.patrol_checkins'::regclass
  ) THEN
    ALTER TABLE public.patrol_checkins
      ADD CONSTRAINT patrol_checkins_exif_lng_check
      CHECK (exif_lng IS NULL OR (exif_lng BETWEEN -180 AND 180));
  END IF;
END;
$$;

CREATE INDEX IF NOT EXISTS idx_patrol_checkins_site_empty_house
  ON public.patrol_checkins (site_id, empty_house_watch_id, captured_at_client DESC);

-- Site staff see all check-ins; residents see only patrol visits on their own empty house watch.
DROP POLICY IF EXISTS patrol_checkins_select_staff ON public.patrol_checkins;
CREATE POLICY patrol_checkins_select_staff
  ON public.patrol_checkins
  FOR SELECT
  TO authenticated
  USING (
    public.is_site_staff(site_id)
    OR (
      empty_house_watch_id IS NOT NULL
      AND public.is_active_site_member(site_id)
      AND EXISTS (
        SELECT 1
        FROM public.empty_house_watches ehw
        WHERE ehw.id = patrol_checkins.empty_house_watch_id
          AND ehw.site_id = patrol_checkins.site_id
          AND ehw.resident_id = auth.uid()
      )
    )
  );

-- 4. SOS events: 2-tier Option C (regu vs massal) and resident broadcast tracking.
ALTER TABLE public.sos_events
  ADD COLUMN IF NOT EXISTS tier text NOT NULL DEFAULT 'regu',
  ADD COLUMN IF NOT EXISTS broadcast_radius_m integer NOT NULL DEFAULT 200,
  ADD COLUMN IF NOT EXISTS broadcast_to_residents_at timestamptz;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'sos_events_tier_check'
      AND conrelid = 'public.sos_events'::regclass
  ) THEN
    ALTER TABLE public.sos_events
      ADD CONSTRAINT sos_events_tier_check
      CHECK (tier IN ('regu', 'massal'));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'sos_events_broadcast_radius_m_check'
      AND conrelid = 'public.sos_events'::regclass
  ) THEN
    ALTER TABLE public.sos_events
      ADD CONSTRAINT sos_events_broadcast_radius_m_check
      CHECK (broadcast_radius_m BETWEEN 50 AND 2000);
  END IF;
END;
$$;

DROP POLICY IF EXISTS sos_events_select_staff_or_reporter ON public.sos_events;
CREATE POLICY sos_events_select_staff_or_reporter
  ON public.sos_events
  FOR SELECT
  TO authenticated
  USING (
    public.is_site_staff(site_id)
    OR reporter_id = auth.uid()
    OR (
      public.is_active_site_member(site_id)
      AND (tier = 'massal' OR broadcast_to_residents_at IS NOT NULL)
    )
  );

-- Allow unregistered nearby SOS callers to cancel their own active SOS as false alarm.
DROP POLICY IF EXISTS sos_events_update_staff_or_self_cancel ON public.sos_events;
CREATE POLICY sos_events_update_staff_or_self_cancel
  ON public.sos_events
  FOR UPDATE
  TO authenticated
  USING (
    public.is_site_staff(site_id)
    OR (
      reporter_id = auth.uid()
      AND status IN ('open', 'acknowledged', 'on_scene')
    )
  )
  WITH CHECK (
    public.is_site_staff(site_id)
    OR (
      reporter_id = auth.uid()
      AND status = 'cancelled_false_alarm'
    )
  );

-- 5. Incident reports: expanded categories, site-wide feed visibility, and anonymous reporter masking.
ALTER TABLE public.incident_reports
  DROP CONSTRAINT IF EXISTS incident_reports_category_check;

ALTER TABLE public.incident_reports
  ADD CONSTRAINT incident_reports_category_check
  CHECK (
    category IN (
      'gangguan_ketertiban',
      'orang_mencurigakan',
      'utilitas',
      'infrastruktur_drainase',
      'kerusakan_fasilitas',
      'lampu_mati',
      'vandalisme',
      'kebersihan',
      'lainnya'
    )
  );

ALTER TABLE public.incident_reports
  ADD COLUMN IF NOT EXISTS is_anonymous boolean NOT NULL DEFAULT false;

DROP POLICY IF EXISTS incident_reports_select_staff_or_reporter ON public.incident_reports;
DROP POLICY IF EXISTS incident_reports_select_active_member ON public.incident_reports;
CREATE POLICY incident_reports_select_active_member
  ON public.incident_reports
  FOR SELECT
  TO authenticated
  USING (public.is_active_site_member(site_id));

CREATE OR REPLACE FUNCTION public.resolve_incident_reporter_name(
  p_site_id uuid,
  p_reporter_id uuid,
  p_is_anonymous boolean
)
RETURNS text
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_name text;
BEGIN
  IF NOT public.is_active_site_member(p_site_id) THEN
    RETURN NULL;
  END IF;

  IF coalesce(p_is_anonymous, false) AND NOT public.is_site_staff(p_site_id) THEN
    RETURN 'Warga (Anonim)';
  END IF;

  SELECT coalesce(nullif(trim(p.full_name), ''), 'Warga')
  INTO v_name
  FROM public.profiles p
  WHERE p.id = p_reporter_id;

  RETURN coalesce(v_name, 'Warga');
END;
$$;

CREATE OR REPLACE FUNCTION public.mask_incident_reporter_id(
  p_site_id uuid,
  p_reporter_id uuid,
  p_is_anonymous boolean
)
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
  SELECT CASE
    WHEN coalesce(p_is_anonymous, false)
         AND NOT public.is_site_staff(p_site_id)
         AND p_reporter_id <> auth.uid()
      THEN '00000000-0000-0000-0000-000000000000'::uuid
    ELSE p_reporter_id
  END;
$$;

CREATE OR REPLACE VIEW public.incident_reports_feed
WITH (security_invoker = true) AS
SELECT
  ir.id,
  ir.client_event_id,
  ir.site_id,
  public.mask_incident_reporter_id(ir.site_id, ir.reporter_id, ir.is_anonymous) AS reporter_id,
  ir.category,
  ir.title,
  ir.description,
  ir.photo_path,
  ir.latitude,
  ir.longitude,
  ir.status,
  ir.handled_by,
  ir.resolution_note,
  ir.is_anonymous,
  ir.created_at,
  ir.updated_at,
  public.resolve_incident_reporter_name(ir.site_id, ir.reporter_id, ir.is_anonymous) AS reporter_name,
  hp.full_name AS handled_by_name
FROM public.incident_reports ir
LEFT JOIN public.profiles hp
  ON hp.id = ir.handled_by;

GRANT SELECT ON public.incident_reports_feed TO authenticated;

-- Update evidence storage SELECT policy for site-wide incident photos and empty-house patrol logs.
DROP POLICY IF EXISTS patrol_evidence_select ON storage.objects;
CREATE POLICY patrol_evidence_select
  ON storage.objects
  FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'patrol-evidence'
    AND array_length(storage.foldername(name), 1) = 3
    AND public.try_parse_uuid((storage.foldername(name))[1]) IS NOT NULL
    AND (
      (
        (storage.foldername(name))[2] = 'handovers'
        AND public.is_site_staff(public.try_parse_uuid((storage.foldername(name))[1]))
      )
      OR (
        (storage.foldername(name))[2] = 'checkins'
        AND (
          public.is_site_staff(public.try_parse_uuid((storage.foldername(name))[1]))
          OR EXISTS (
            SELECT 1
            FROM public.patrol_checkins pc
            JOIN public.empty_house_watches ehw
              ON ehw.id = pc.empty_house_watch_id
            WHERE pc.photo_path = storage.objects.name
              AND pc.site_id = public.try_parse_uuid((storage.foldername(name))[1])
              AND ehw.resident_id = auth.uid()
          )
        )
      )
      OR (
        (storage.foldername(name))[2] = 'incidents'
        AND public.is_active_site_member(public.try_parse_uuid((storage.foldername(name))[1]))
      )
      OR (
        (storage.foldername(name))[2] = 'sos'
        AND (
          public.is_site_staff(public.try_parse_uuid((storage.foldername(name))[1]))
          OR public.try_parse_uuid((storage.foldername(name))[3]) = auth.uid()
          OR EXISTS (
            SELECT 1
            FROM public.sos_events se
            WHERE se.resolution_photo_path = storage.objects.name
              AND se.site_id = public.try_parse_uuid((storage.foldername(name))[1])
              AND public.is_active_site_member(se.site_id)
              AND (se.tier = 'massal' OR se.broadcast_to_residents_at IS NOT NULL)
          )
        )
      )
    )
  );

-- 6. Updated submit_patrol_checkin RPC supporting monotonic validation, Dual-GPS, QR damaged bypass, and empty-house watch check-ins.
CREATE OR REPLACE FUNCTION public.submit_patrol_checkin(p_payload jsonb)
RETURNS public.patrol_checkins
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_client_event_id uuid;
  v_site_id uuid;
  v_checkpoint_id uuid;
  v_empty_house_watch_id uuid;
  v_schedule_id uuid;
  v_qr_raw_payload text;
  v_is_qr_damaged_bypass boolean;
  v_qr_scanned_lat double precision;
  v_qr_scanned_lng double precision;
  v_qr_scanned_at timestamptz;
  v_qr_to_photo_distance_m double precision;
  v_qr_to_photo_seconds integer;
  v_monotonic_delta_ms bigint;
  v_device_rebooted boolean;
  v_exif_captured_at timestamptz;
  v_exif_lat double precision;
  v_exif_lng double precision;
  v_photo_path text;
  v_photo_sha256 text;
  v_captured_at timestamptz;
  v_lat double precision;
  v_lng double precision;
  v_accuracy_m double precision;
  v_is_mocked boolean;
  v_is_offline boolean;
  v_device_model text;
  v_officer_note text;
  v_role text;
  v_existing public.patrol_checkins;
  v_checkpoint public.checkpoints;
  v_watch public.empty_house_watches;
  v_qr_parts text[];
  v_qr_version integer := 0;
  v_expected_hmac text;
  v_qr_valid boolean := false;
  v_distance_m double precision;
  v_extreme_limit_m double precision;
  v_has_hard_fail boolean := false;
  v_has_soft_flag boolean := false;
  v_flag_reasons text[] := '{}';
  v_auto_status text;
  v_has_any_scheduled_shift boolean := false;
  v_authoritative_ts timestamptz;
  v_skew_seconds double precision;
  v_capture_wib_date date;
  v_result public.patrol_checkins;
  v_audit_note text;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Autentikasi diperlukan untuk mengirim check-in patroli.'
      USING ERRCODE = '42501';
  END IF;

  v_client_event_id := (p_payload ->> 'client_event_id')::uuid;
  v_site_id := (p_payload ->> 'site_id')::uuid;
  v_checkpoint_id := nullif(trim(coalesce(p_payload ->> 'checkpoint_id', '')), '')::uuid;
  v_empty_house_watch_id := nullif(trim(coalesce(p_payload ->> 'empty_house_watch_id', '')), '')::uuid;
  v_schedule_id := nullif(trim(coalesce(p_payload ->> 'schedule_id', '')), '')::uuid;
  v_qr_raw_payload := coalesce(trim(p_payload ->> 'qr_raw_payload'), '');
  v_is_qr_damaged_bypass := coalesce((p_payload ->> 'is_qr_damaged_bypass')::boolean, false);
  v_qr_scanned_lat := nullif(trim(coalesce(p_payload ->> 'qr_scanned_lat', '')), '')::double precision;
  v_qr_scanned_lng := nullif(trim(coalesce(p_payload ->> 'qr_scanned_lng', '')), '')::double precision;
  v_qr_scanned_at := nullif(trim(coalesce(p_payload ->> 'qr_scanned_at', '')), '')::timestamptz;
  v_qr_to_photo_distance_m := nullif(trim(coalesce(p_payload ->> 'qr_to_photo_distance_m', '')), '')::double precision;
  v_qr_to_photo_seconds := nullif(trim(coalesce(p_payload ->> 'qr_to_photo_seconds', '')), '')::integer;
  v_monotonic_delta_ms := nullif(trim(coalesce(p_payload ->> 'monotonic_delta_ms', '')), '')::bigint;
  v_device_rebooted := coalesce((p_payload ->> 'device_rebooted')::boolean, false);
  v_exif_captured_at := nullif(trim(coalesce(p_payload ->> 'exif_captured_at', '')), '')::timestamptz;
  v_exif_lat := nullif(trim(coalesce(p_payload ->> 'exif_lat', '')), '')::double precision;
  v_exif_lng := nullif(trim(coalesce(p_payload ->> 'exif_lng', '')), '')::double precision;
  v_photo_path := coalesce(trim(p_payload ->> 'photo_path'), '');
  v_photo_sha256 := lower(coalesce(trim(p_payload ->> 'photo_sha256'), ''));
  v_captured_at := (p_payload ->> 'captured_at_client')::timestamptz;
  v_lat := (p_payload ->> 'latitude')::double precision;
  v_lng := (p_payload ->> 'longitude')::double precision;
  v_accuracy_m := coalesce((p_payload ->> 'accuracy_m')::double precision, 999.0);
  v_is_mocked := coalesce((p_payload ->> 'is_mocked')::boolean, false);
  v_is_offline := coalesce((p_payload ->> 'is_offline_submission')::boolean, false);
  v_device_model := nullif(trim(coalesce(p_payload ->> 'device_model', '')), '');
  v_officer_note := coalesce(trim(p_payload ->> 'officer_note'), '');

  IF v_client_event_id IS NULL
     OR v_site_id IS NULL
     OR v_captured_at IS NULL
     OR v_lat IS NULL
     OR v_lng IS NULL
     OR ((v_checkpoint_id IS NULL) = (v_empty_house_watch_id IS NULL)) THEN
    RAISE EXCEPTION 'Payload check-in tidak lengkap atau target pos/rumah kosong tidak valid.'
      USING ERRCODE = '22023';
  END IF;

  -- Idempotency check for offline sync retries.
  SELECT *
  INTO v_existing
  FROM public.patrol_checkins
  WHERE client_event_id = v_client_event_id;

  IF FOUND THEN
    IF v_existing.officer_id <> v_user_id AND NOT public.is_site_admin(v_existing.site_id) THEN
      RAISE EXCEPTION 'Anda tidak memiliki izin mengakses check-in ini.'
        USING ERRCODE = '42501';
    END IF;
    RETURN v_existing;
  END IF;

  v_role := public.current_site_role(v_site_id);
  IF v_role IS NULL OR v_role NOT IN ('officer', 'admin') THEN
    RAISE EXCEPTION 'Hanya petugas patroli aktif di wilayah ini yang dapat melakukan check-in.'
      USING ERRCODE = '42501';
  END IF;

  IF v_role = 'admin' THEN
    SELECT EXISTS (
      SELECT 1
      FROM public.patrol_schedules ps
      WHERE ps.site_id = v_site_id
        AND ps.officer_id = v_user_id
        AND ps.status IN ('scheduled', 'completed')
    )
    INTO v_has_any_scheduled_shift;

    IF NOT v_has_any_scheduled_shift THEN
      RAISE EXCEPTION 'Admin hanya dapat melakukan check-in jika memiliki jadwal patroli di wilayah ini.'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  -- Target resolution: approved active empty house watch (no QR) vs regular checkpoint (QR or damaged bypass).
  IF v_empty_house_watch_id IS NOT NULL THEN
    SELECT *
    INTO v_watch
    FROM public.empty_house_watches
    WHERE id = v_empty_house_watch_id
      AND site_id = v_site_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Data rumah kosong tidak ditemukan pada wilayah aktif.'
        USING ERRCODE = 'P0002';
    END IF;

    v_capture_wib_date := (v_captured_at AT TIME ZONE 'Asia/Jakarta')::date;
    IF v_watch.status <> 'active'
       OR v_capture_wib_date < v_watch.start_date
       OR v_capture_wib_date > v_watch.end_date THEN
      RAISE EXCEPTION 'Rumah kosong belum disetujui aktif atau sudah di luar masa pantauan.'
        USING ERRCODE = '22023';
    END IF;

    v_qr_version := 0;
    v_is_qr_damaged_bypass := false;
    v_distance_m := public.compute_haversine_m(
      v_lat,
      v_lng,
      v_watch.latitude,
      v_watch.longitude
    );

    IF v_distance_m > 30.0 THEN
      v_has_hard_fail := true;
      v_flag_reasons := array_append(v_flag_reasons, 'OUTSIDE_GEOFENCE_EXTREME');
    END IF;
  ELSE
    SELECT *
    INTO v_checkpoint
    FROM public.checkpoints
    WHERE id = v_checkpoint_id
      AND site_id = v_site_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Pos patroli tidak ditemukan pada wilayah aktif.'
        USING ERRCODE = 'P0002';
    END IF;

    v_distance_m := public.compute_haversine_m(
      v_lat,
      v_lng,
      v_checkpoint.latitude,
      v_checkpoint.longitude
    );
    v_extreme_limit_m := greatest(v_checkpoint.radius_m * 3.0, 150.0);

    IF v_distance_m > v_extreme_limit_m THEN
      v_has_hard_fail := true;
      v_flag_reasons := array_append(v_flag_reasons, 'OUTSIDE_GEOFENCE_EXTREME');
    ELSIF v_distance_m > v_checkpoint.radius_m THEN
      v_has_soft_flag := true;
      v_flag_reasons := array_append(v_flag_reasons, 'OUTSIDE_GEOFENCE_BORDERLINE');
    END IF;

    IF v_is_qr_damaged_bypass THEN
      v_qr_version := 0;
      IF v_checkpoint.is_active AND v_distance_m <= v_checkpoint.radius_m THEN
        v_has_soft_flag := true;
        v_flag_reasons := array_append(v_flag_reasons, 'QR_BYPASSED_DAMAGED');
      ELSE
        v_has_hard_fail := true;
        v_flag_reasons := array_append(v_flag_reasons, 'QR_INVALID_OR_REVOKED');
      END IF;
    ELSE
      v_qr_parts := string_to_array(v_qr_raw_payload, '|');
      IF v_checkpoint.is_active
         AND array_length(v_qr_parts, 1) = 5
         AND v_qr_parts[1] = 'RD1'
         AND v_qr_parts[2] = v_site_id::text
         AND v_qr_parts[3] = v_checkpoint_id::text
         AND v_qr_parts[4] ~ '^[0-9]+$' THEN
        v_qr_version := v_qr_parts[4]::integer;
        IF v_qr_version = v_checkpoint.qr_token_version THEN
          v_expected_hmac := public.compute_checkpoint_qr_hmac(
            v_site_id,
            v_checkpoint_id,
            v_checkpoint.qr_token_version,
            v_checkpoint.qr_secret
          );
          IF lower(v_qr_parts[5]) = lower(v_expected_hmac) THEN
            v_qr_valid := true;
          END IF;
        END IF;
      ELSIF array_length(v_qr_parts, 1) >= 4 AND v_qr_parts[4] ~ '^[0-9]+$' THEN
        v_qr_version := v_qr_parts[4]::integer;
      END IF;

      IF NOT v_qr_valid THEN
        v_has_hard_fail := true;
        v_flag_reasons := array_append(v_flag_reasons, 'QR_INVALID_OR_REVOKED');
      END IF;

      -- Dual-GPS drift enforcement between QR scan and live photo capture.
      IF v_qr_scanned_lat IS NOT NULL AND v_qr_scanned_lng IS NOT NULL THEN
        v_qr_to_photo_distance_m := public.compute_haversine_m(
          v_qr_scanned_lat,
          v_qr_scanned_lng,
          v_lat,
          v_lng
        );
      END IF;

      IF v_qr_scanned_at IS NOT NULL THEN
        v_qr_to_photo_seconds := abs(extract(epoch FROM (v_captured_at - v_qr_scanned_at)))::integer;
      END IF;

      IF (v_qr_scanned_at IS NOT NULL AND v_captured_at < v_qr_scanned_at - interval '5 seconds')
         OR (v_qr_to_photo_distance_m IS NOT NULL AND v_qr_to_photo_distance_m > 30.0)
         OR (v_qr_to_photo_seconds IS NOT NULL AND v_qr_to_photo_seconds > 120) THEN
        v_has_hard_fail := true;
        v_flag_reasons := array_append(v_flag_reasons, 'QR_TO_PHOTO_DRIFT_EXCEEDED');
      END IF;
    END IF;
  END IF;

  IF v_is_mocked THEN
    v_has_hard_fail := true;
    v_flag_reasons := array_append(v_flag_reasons, 'MOCK_GPS_DETECTED');
  END IF;

  IF v_photo_path = ''
     OR left(v_photo_path, length(v_site_id::text || '/checkins/' || v_user_id::text || '/'))
        <> (v_site_id::text || '/checkins/' || v_user_id::text || '/')
     OR v_photo_sha256 !~ '^[0-9a-f]{64}$' THEN
    v_has_hard_fail := true;
    v_flag_reasons := array_append(v_flag_reasons, 'PHOTO_HASH_MISSING_OR_MISMATCH');
  END IF;

  IF v_accuracy_m > 35.0 THEN
    v_has_soft_flag := true;
    v_flag_reasons := array_append(v_flag_reasons, 'LOW_GPS_ACCURACY');
  END IF;

  -- Link matching schedule when present without emitting OUTSIDE_SHIFT_WINDOW.
  IF v_schedule_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1
      FROM public.patrol_schedules ps
      WHERE ps.id = v_schedule_id
        AND ps.site_id = v_site_id
        AND ps.officer_id = v_user_id
    ) THEN
      v_schedule_id := NULL;
    END IF;
  ELSE
    SELECT ps.id
    INTO v_schedule_id
    FROM public.patrol_schedules ps
    WHERE ps.site_id = v_site_id
      AND ps.officer_id = v_user_id
      AND ps.status IN ('scheduled', 'completed')
      AND v_captured_at BETWEEN ps.starts_at AND ps.ends_at
    ORDER BY ps.starts_at ASC
    LIMIT 1;
  END IF;

  -- Authoritative round clock check using monotonic_delta_ms and device_rebooted.
  IF v_device_rebooted THEN
    v_skew_seconds := extract(epoch FROM (now() - v_captured_at));
    IF v_skew_seconds < -300.0 THEN
      v_has_hard_fail := true;
      v_flag_reasons := array_append(v_flag_reasons, 'CLOCK_TAMPER_DETECTED');
    ELSIF v_skew_seconds > 1800.0 THEN
      v_has_soft_flag := true;
      v_flag_reasons := array_append(v_flag_reasons, 'OFFLINE_REBOOT_UNVERIFIED_CLOCK');
    END IF;
  ELSIF v_monotonic_delta_ms IS NOT NULL THEN
    IF v_monotonic_delta_ms < 0 THEN
      v_has_hard_fail := true;
      v_flag_reasons := array_append(v_flag_reasons, 'CLOCK_TAMPER_DETECTED');
    ELSE
      v_authoritative_ts := now() - (v_monotonic_delta_ms * interval '1 millisecond');
      IF abs(extract(epoch FROM (v_authoritative_ts - v_captured_at))) > 300.0 THEN
        v_has_hard_fail := true;
        v_flag_reasons := array_append(v_flag_reasons, 'CLOCK_TAMPER_DETECTED');
      END IF;
    END IF;
  ELSE
    -- Legacy fallback for older clients that do not report monotonic_delta_ms yet.
    v_skew_seconds := extract(epoch FROM (now() - v_captured_at));
    IF v_skew_seconds < -300.0
       OR (v_is_offline AND v_skew_seconds > 1800.0)
       OR (NOT v_is_offline AND v_skew_seconds > 300.0) THEN
      v_has_soft_flag := true;
      v_flag_reasons := array_append(v_flag_reasons, 'OFFLINE_DELAY_OR_CLOCK_SKEW');
    END IF;
  END IF;

  IF v_has_hard_fail THEN
    v_auto_status := 'auto_rejected';
  ELSIF v_has_soft_flag THEN
    v_auto_status := 'flagged_review';
  ELSE
    v_auto_status := 'auto_verified';
  END IF;

  INSERT INTO public.patrol_checkins (
    client_event_id,
    site_id,
    checkpoint_id,
    empty_house_watch_id,
    schedule_id,
    officer_id,
    qr_token_version_scanned,
    qr_scanned_lat,
    qr_scanned_lng,
    qr_scanned_at,
    qr_to_photo_distance_m,
    qr_to_photo_seconds,
    is_qr_damaged_bypass,
    monotonic_delta_ms,
    device_rebooted,
    exif_captured_at,
    exif_lat,
    exif_lng,
    photo_path,
    photo_sha256,
    captured_at_client,
    synced_at_server,
    latitude,
    longitude,
    accuracy_m,
    distance_m,
    is_mocked,
    is_offline_submission,
    device_model,
    officer_note,
    auto_status,
    flag_reasons
  )
  VALUES (
    v_client_event_id,
    v_site_id,
    v_checkpoint_id,
    v_empty_house_watch_id,
    v_schedule_id,
    v_user_id,
    v_qr_version,
    v_qr_scanned_lat,
    v_qr_scanned_lng,
    v_qr_scanned_at,
    v_qr_to_photo_distance_m,
    v_qr_to_photo_seconds,
    v_is_qr_damaged_bypass,
    v_monotonic_delta_ms,
    v_device_rebooted,
    v_exif_captured_at,
    v_exif_lat,
    v_exif_lng,
    v_photo_path,
    v_photo_sha256,
    v_captured_at,
    now(),
    v_lat,
    v_lng,
    v_accuracy_m,
    v_distance_m,
    v_is_mocked,
    v_is_offline,
    v_device_model,
    v_officer_note,
    v_auto_status,
    v_flag_reasons
  )
  ON CONFLICT (client_event_id) DO NOTHING
  RETURNING * INTO v_result;

  IF v_result.id IS NULL THEN
    SELECT *
    INTO v_result
    FROM public.patrol_checkins
    WHERE client_event_id = v_client_event_id;
    RETURN v_result;
  END IF;

  v_audit_note := CASE
    WHEN array_length(v_flag_reasons, 1) IS NULL THEN
      'Evaluasi otomatis lolos seluruh pemeriksaan integritas.'
    ELSE
      'Evaluasi otomatis menandai: ' || array_to_string(v_flag_reasons, ', ')
  END;

  INSERT INTO public.checkin_audit_logs (
    checkin_id,
    site_id,
    actor_id,
    action,
    previous_status,
    new_status,
    note
  )
  VALUES (
    v_result.id,
    v_site_id,
    NULL,
    'auto_evaluated',
    NULL,
    v_auto_status,
    v_audit_note
  );

  RETURN v_result;
END;
$$;

-- 7. New V3 SECURITY DEFINER RPCs.

-- Safe public nearby site lookup for unregistered residents (never exposes checkpoints, officers, or empty houses).
CREATE OR REPLACE FUNCTION public.find_nearby_public_sites(
  p_lat double precision,
  p_lng double precision,
  p_radius_m double precision DEFAULT 1000
)
RETURNS TABLE (
  id uuid,
  name text,
  site_type text,
  center_lat double precision,
  center_lng double precision,
  default_geofence_m integer,
  distance_m double precision
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_radius_m double precision;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Autentikasi diperlukan untuk melihat wilayah aktif terdekat.'
      USING ERRCODE = '42501';
  END IF;

  IF p_lat IS NULL OR p_lng IS NULL OR p_lat < -90 OR p_lat > 90 OR p_lng < -180 OR p_lng > 180 THEN
    RAISE EXCEPTION 'Koordinat lokasi tidak valid.'
      USING ERRCODE = '22023';
  END IF;

  v_radius_m := least(greatest(coalesce(p_radius_m, 1000.0), 50.0), 5000.0);

  RETURN QUERY
  SELECT
    s.id,
    s.name,
    s.site_type,
    s.center_lat,
    s.center_lng,
    s.default_geofence_m,
    public.compute_haversine_m(p_lat, p_lng, s.center_lat, s.center_lng) AS distance_m
  FROM public.sites s
  WHERE EXISTS (
    SELECT 1
    FROM public.site_memberships sm
    WHERE sm.site_id = s.id
      AND sm.status = 'active'
      AND sm.role IN ('admin', 'officer')
  )
    AND public.compute_haversine_m(p_lat, p_lng, s.center_lat, s.center_lng) <= v_radius_m
  ORDER BY distance_m ASC
  LIMIT 20;
END;
$$;

-- Routes an unregistered resident's SOS to the nearest active site <= 1000m or guides caller to 110/112.
CREATE OR REPLACE FUNCTION public.trigger_nearby_sos(
  p_lat double precision,
  p_lng double precision,
  p_category text DEFAULT 'darurat',
  p_tier text DEFAULT 'regu',
  p_address_note text DEFAULT '',
  p_note text DEFAULT ''
)
RETURNS public.sos_events
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_category text;
  v_tier text;
  v_target_site_id uuid;
  v_sos public.sos_events;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Autentikasi diperlukan untuk mengirim sinyal darurat SOS.'
      USING ERRCODE = '42501';
  END IF;

  IF p_lat IS NULL OR p_lng IS NULL OR p_lat < -90 OR p_lat > 90 OR p_lng < -180 OR p_lng > 180 THEN
    RAISE EXCEPTION 'Koordinat lokasi SOS tidak valid.'
      USING ERRCODE = '22023';
  END IF;

  v_category := coalesce(nullif(trim(p_category), ''), 'darurat');
  IF v_category NOT IN ('pencurian', 'kebakaran', 'medis', 'orang_mencurigakan', 'darurat') THEN
    RAISE EXCEPTION 'Kategori SOS tidak valid.'
      USING ERRCODE = '22023';
  END IF;

  v_tier := coalesce(nullif(trim(p_tier), ''), 'regu');
  IF v_tier NOT IN ('regu', 'massal') THEN
    RAISE EXCEPTION 'Tingkat darurat SOS harus regu atau massal.'
      USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.profiles (id, full_name, phone_whatsapp)
  VALUES (v_user_id, 'Warga Darurat', '')
  ON CONFLICT (id) DO NOTHING;

  SELECT s.id
  INTO v_target_site_id
  FROM public.sites s
  WHERE EXISTS (
    SELECT 1
    FROM public.site_memberships sm
    WHERE sm.site_id = s.id
      AND sm.status = 'active'
      AND sm.role IN ('admin', 'officer')
  )
    AND public.compute_haversine_m(p_lat, p_lng, s.center_lat, s.center_lng) <= 1000.0
  ORDER BY public.compute_haversine_m(p_lat, p_lng, s.center_lat, s.center_lng) ASC
  LIMIT 1;

  IF v_target_site_id IS NULL THEN
    RAISE EXCEPTION 'NO_NEARBY_SITE_110_112: Tidak ditemukan wilayah ronda aktif dalam radius 1 km. Segera hubungi darurat 110 atau 112.'
      USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.sos_events (
    site_id,
    reporter_id,
    category,
    tier,
    broadcast_radius_m,
    broadcast_to_residents_at,
    latitude,
    longitude,
    address_note,
    note,
    status
  )
  VALUES (
    v_target_site_id,
    v_user_id,
    v_category,
    v_tier,
    200,
    CASE WHEN v_tier = 'massal' THEN now() ELSE NULL END,
    p_lat,
    p_lng,
    coalesce(trim(p_address_note), ''),
    coalesce(trim(p_note), ''),
    'open'
  )
  RETURNING * INTO v_sos;

  RETURN v_sos;
END;
$$;

-- Staff-initiated resident broadcast escalation for an active SOS event.
CREATE OR REPLACE FUNCTION public.broadcast_sos_to_residents(
  p_sos_id uuid,
  p_radius_m integer DEFAULT 200
)
RETURNS public.sos_events
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_radius_m integer := coalesce(p_radius_m, 200);
  v_sos public.sos_events;
  v_updated public.sos_events;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Autentikasi diperlukan untuk menyiarkan SOS ke warga.'
      USING ERRCODE = '42501';
  END IF;

  IF v_radius_m < 50 OR v_radius_m > 2000 THEN
    RAISE EXCEPTION 'Radius siaran SOS warga harus antara 50 hingga 2000 meter.'
      USING ERRCODE = '22023';
  END IF;

  SELECT *
  INTO v_sos
  FROM public.sos_events
  WHERE id = p_sos_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Data kejadian SOS tidak ditemukan.'
      USING ERRCODE = 'P0002';
  END IF;

  IF NOT public.is_site_staff(v_sos.site_id) THEN
    RAISE EXCEPTION 'Hanya petugas atau admin wilayah yang dapat menyiarkan SOS ke warga.'
      USING ERRCODE = '42501';
  END IF;

  IF v_sos.status NOT IN ('open', 'acknowledged', 'on_scene') THEN
    RAISE EXCEPTION 'Hanya sinyal SOS aktif yang dapat disiarkan ke warga.'
      USING ERRCODE = '23505';
  END IF;

  UPDATE public.sos_events
  SET
    tier = 'massal',
    broadcast_radius_m = v_radius_m,
    broadcast_to_residents_at = coalesce(broadcast_to_residents_at, now()),
    escalated_at = coalesce(escalated_at, now())
  WHERE id = p_sos_id
  RETURNING * INTO v_updated;

  RETURN v_updated;
END;
$$;

-- Admin review RPC transitioning pending empty house watches to active temporary checkpoints or rejected.
CREATE OR REPLACE FUNCTION public.review_empty_house_watch(
  p_watch_id uuid,
  p_approve boolean,
  p_note text DEFAULT ''
)
RETURNS public.empty_house_watches
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_watch public.empty_house_watches;
  v_updated public.empty_house_watches;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Autentikasi diperlukan untuk meninjau pengajuan rumah kosong.'
      USING ERRCODE = '42501';
  END IF;

  SELECT *
  INTO v_watch
  FROM public.empty_house_watches
  WHERE id = p_watch_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pengajuan pantauan rumah kosong tidak ditemukan.'
      USING ERRCODE = 'P0002';
  END IF;

  IF NOT public.is_site_admin(v_watch.site_id) THEN
    RAISE EXCEPTION 'Hanya admin wilayah yang dapat menyetujui atau menolak pengajuan rumah kosong.'
      USING ERRCODE = '42501';
  END IF;

  IF v_watch.status IN ('returned', 'cancelled') THEN
    RAISE EXCEPTION 'Pengajuan rumah kosong sudah selesai atau dibatalkan oleh warga.'
      USING ERRCODE = '23505';
  END IF;

  UPDATE public.empty_house_watches
  SET
    status = CASE WHEN p_approve THEN 'active' ELSE 'rejected' END,
    approved_by = v_user_id,
    approved_at = now(),
    review_note = coalesce(trim(p_note), '')
  WHERE id = p_watch_id
  RETURNING * INTO v_updated;

  RETURN v_updated;
END;
$$;

-- Google Play Account Deletion compliance: cleans up all user-owned data and deletes auth.users atomically.
CREATE OR REPLACE FUNCTION public.delete_my_account()
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_site record;
  v_replacement_admin_id uuid;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Autentikasi diperlukan untuk menghapus akun.'
      USING ERRCODE = '42501';
  END IF;

  -- Reassign sites created by this user to another active member, or remove solo sites cleanly.
  FOR v_site IN
    SELECT id
    FROM public.sites
    WHERE created_by = v_user_id
    FOR UPDATE
  LOOP
    SELECT sm.user_id
    INTO v_replacement_admin_id
    FROM public.site_memberships sm
    WHERE sm.site_id = v_site.id
      AND sm.user_id <> v_user_id
      AND sm.status = 'active'
    ORDER BY
      CASE sm.role
        WHEN 'admin' THEN 0
        WHEN 'officer' THEN 1
        ELSE 2
      END,
      sm.joined_at ASC
    LIMIT 1;

    IF v_replacement_admin_id IS NOT NULL THEN
      UPDATE public.site_memberships
      SET role = 'admin', status = 'active'
      WHERE site_id = v_site.id
        AND user_id = v_replacement_admin_id;

      UPDATE public.sites
      SET created_by = v_replacement_admin_id
      WHERE id = v_site.id;
    ELSE
      DELETE FROM public.sites WHERE id = v_site.id;
    END IF;
  END LOOP;

  -- Clear nullable profile foreign keys before deleting user-owned records and auth user.
  UPDATE public.patrol_checkins SET reviewed_by = NULL WHERE reviewed_by = v_user_id;
  UPDATE public.checkin_audit_logs SET actor_id = NULL WHERE actor_id = v_user_id;
  UPDATE public.shift_handovers SET acknowledged_by = NULL WHERE acknowledged_by = v_user_id;
  UPDATE public.sos_events SET responder_id = NULL WHERE responder_id = v_user_id;
  UPDATE public.incident_reports SET handled_by = NULL WHERE handled_by = v_user_id;
  UPDATE public.empty_house_watches SET approved_by = NULL WHERE approved_by = v_user_id;

  DELETE FROM public.device_tokens WHERE user_id = v_user_id;
  DELETE FROM public.shift_swaps WHERE requester_id = v_user_id OR target_officer_id = v_user_id;
  DELETE FROM public.shift_handovers WHERE author_id = v_user_id;
  DELETE FROM public.sos_events WHERE reporter_id = v_user_id;
  DELETE FROM public.incident_reports WHERE reporter_id = v_user_id;
  DELETE FROM public.empty_house_watches WHERE resident_id = v_user_id;
  DELETE FROM public.patrol_checkins WHERE officer_id = v_user_id;
  DELETE FROM public.site_memberships WHERE user_id = v_user_id;

  DELETE FROM storage.objects
  WHERE bucket_id = 'patrol-evidence'
    AND (
      owner = v_user_id
      OR public.try_parse_uuid((storage.foldername(name))[3]) = v_user_id
    );

  DELETE FROM public.profiles WHERE id = v_user_id;
  DELETE FROM auth.users WHERE id = v_user_id;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.resolve_incident_reporter_name(uuid, uuid, boolean) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.mask_incident_reporter_id(uuid, uuid, boolean) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.submit_patrol_checkin(jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.find_nearby_public_sites(double precision, double precision, double precision) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.trigger_nearby_sos(double precision, double precision, text, text, text, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.broadcast_sos_to_residents(uuid, integer) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.review_empty_house_watch(uuid, boolean, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.delete_my_account() FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.resolve_incident_reporter_name(uuid, uuid, boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.mask_incident_reporter_id(uuid, uuid, boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.submit_patrol_checkin(jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.find_nearby_public_sites(double precision, double precision, double precision) TO authenticated;
GRANT EXECUTE ON FUNCTION public.trigger_nearby_sos(double precision, double precision, text, text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.broadcast_sos_to_residents(uuid, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.review_empty_house_watch(uuid, boolean, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_my_account() TO authenticated;
