-- 0009_realtime_replica_identity_and_strict_shift_checkin.sql
-- Idempotent migration for Realtime REPLICA IDENTITY FULL on sos_events and patrol_schedules,
-- patrol_schedules.updated_at tracking, and strict active shift enforcement in submit_patrol_checkin.

-- Ensure filtered Realtime UPDATE/DELETE payloads carry full row columns.
ALTER TABLE public.sos_events REPLICA IDENTITY FULL;
ALTER TABLE public.patrol_schedules REPLICA IDENTITY FULL;

DO $$
DECLARE
  v_table text;
  v_tables text[] := ARRAY['sos_events', 'patrol_schedules'];
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_publication
    WHERE pubname = 'supabase_realtime'
  ) THEN
    FOREACH v_table IN ARRAY v_tables LOOP
      IF NOT EXISTS (
        SELECT 1
        FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime'
          AND schemaname = 'public'
          AND tablename = v_table
      ) THEN
        EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', v_table);
      END IF;
    END LOOP;
  END IF;
END;
$$;

-- Track exact server timestamp whenever a shift status changes (for example marked completed).
ALTER TABLE public.patrol_schedules
  ADD COLUMN IF NOT EXISTS updated_at timestamptz;

UPDATE public.patrol_schedules
SET updated_at = coalesce(updated_at, created_at, now())
WHERE updated_at IS NULL;

ALTER TABLE public.patrol_schedules
  ALTER COLUMN updated_at SET DEFAULT now(),
  ALTER COLUMN updated_at SET NOT NULL;

CREATE OR REPLACE FUNCTION public.touch_patrol_schedules_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_touch_patrol_schedules_updated_at ON public.patrol_schedules;
CREATE TRIGGER trg_touch_patrol_schedules_updated_at
  BEFORE UPDATE
  ON public.patrol_schedules
  FOR EACH ROW
  EXECUTE FUNCTION public.touch_patrol_schedules_updated_at();

-- Enforce active shift schedules on online check-ins and pre-closure offline reconciliation.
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
  v_matched_schedule_id uuid;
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

  -- Idempotency check for offline sync retries before shift-window enforcement.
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

  -- Require an active shift online, or a valid pre-closure shift window for offline sync.
  IF NOT v_is_offline THEN
    SELECT ps.id
    INTO v_matched_schedule_id
    FROM public.patrol_schedules ps
    WHERE ps.site_id = v_site_id
      AND ps.officer_id = v_user_id
      AND (v_schedule_id IS NULL OR ps.id = v_schedule_id)
      AND ps.status = 'scheduled'
      AND now() BETWEEN (ps.starts_at - interval '30 minutes')
                    AND (ps.ends_at + interval '30 minutes')
    ORDER BY ps.starts_at ASC
    LIMIT 1;

    IF v_matched_schedule_id IS NULL THEN
      RAISE EXCEPTION 'Shift tugas Anda sudah diselesaikan atau belum memasuki jam jadwal aktif.'
        USING ERRCODE = '42501';
    END IF;

    v_schedule_id := v_matched_schedule_id;
  ELSE
    SELECT ps.id
    INTO v_matched_schedule_id
    FROM public.patrol_schedules ps
    WHERE ps.site_id = v_site_id
      AND ps.officer_id = v_user_id
      AND (v_schedule_id IS NULL OR ps.id = v_schedule_id)
      AND v_captured_at BETWEEN (ps.starts_at - interval '30 minutes')
                            AND (ps.ends_at + interval '30 minutes')
      AND (
        ps.status = 'scheduled'
        OR (ps.status = 'completed' AND v_captured_at <= ps.updated_at)
      )
    ORDER BY ps.starts_at ASC
    LIMIT 1;

    IF v_matched_schedule_id IS NULL THEN
      RAISE EXCEPTION 'Shift tugas Anda sudah diselesaikan atau belum memasuki jam jadwal aktif.'
        USING ERRCODE = '42501';
    END IF;

    v_schedule_id := v_matched_schedule_id;
  END IF;

  -- Target resolution: approved active empty house watch (no QR) vs regular checkpoint.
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

REVOKE ALL ON FUNCTION public.submit_patrol_checkin(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.submit_patrol_checkin(jsonb) TO authenticated;
