-- 0008_incident_resolution_photo_and_shift_cleanup.sql
-- Idempotent migration for shift template cleanup, incident report resolution photos/timestamps,
-- updated incident_reports_feed view, and SOS/incident Storage RLS alignment.

-- 1. Clean up duplicate or erroneous shift_templates while preserving patrol_schedules history.
DO $$
DECLARE
  v_group record;
  v_keeper_id uuid;
  v_dup record;
BEGIN
  -- Consolidate duplicate templates sharing identical (site_id, start_time, end_time, is_overnight)
  -- into one canonical active template per window (preferring Shift Pagi/Sore/Malam).
  FOR v_group IN
    SELECT DISTINCT
      st.site_id,
      st.start_time,
      st.end_time,
      st.is_overnight
    FROM public.shift_templates st
    WHERE st.is_active = true
  LOOP
    SELECT st.id
    INTO v_keeper_id
    FROM public.shift_templates st
    WHERE st.site_id = v_group.site_id
      AND st.start_time = v_group.start_time
      AND st.end_time = v_group.end_time
      AND st.is_overnight = v_group.is_overnight
      AND st.is_active = true
    ORDER BY
      CASE
        WHEN lower(trim(st.name)) IN ('shift pagi', 'shift sore', 'shift malam') THEN 0
        ELSE 1
      END ASC,
      st.id::text ASC
    LIMIT 1;

    IF v_keeper_id IS NOT NULL THEN
      FOR v_dup IN
        SELECT st.id
        FROM public.shift_templates st
        WHERE st.site_id = v_group.site_id
          AND st.start_time = v_group.start_time
          AND st.end_time = v_group.end_time
          AND st.is_overnight = v_group.is_overnight
          AND st.id <> v_keeper_id
      LOOP
        UPDATE public.patrol_schedules ps
        SET template_id = v_keeper_id
        WHERE ps.site_id = v_group.site_id
          AND ps.template_id = v_dup.id;

        IF NOT EXISTS (
          SELECT 1
          FROM public.patrol_schedules ps
          WHERE ps.template_id = v_dup.id
        ) THEN
          DELETE FROM public.shift_templates
          WHERE id = v_dup.id;
        ELSE
          UPDATE public.shift_templates
          SET is_active = false
          WHERE id = v_dup.id;
        END IF;
      END LOOP;
    END IF;
  END LOOP;

  -- Remove unreferenced erroneous Regu Malam (e.g. 08:00-12:00 / non-overnight) and redundant Regu * rows.
  DELETE FROM public.shift_templates st
  WHERE (
    (
      lower(trim(st.name)) = 'regu malam'
      AND (st.is_overnight = false OR st.start_time < time '18:00:00')
    )
    OR (
      lower(trim(st.name)) IN ('regu pagi', 'regu sore', 'regu malam')
      AND EXISTS (
        SELECT 1
        FROM public.shift_templates canonical
        WHERE canonical.site_id = st.site_id
          AND canonical.is_active = true
          AND canonical.id <> st.id
          AND lower(trim(canonical.name)) IN ('shift pagi', 'shift sore', 'shift malam')
      )
    )
  )
  AND NOT EXISTS (
    SELECT 1
    FROM public.patrol_schedules ps
    WHERE ps.template_id = st.id
  );

  -- Preserve historical patrol_schedules by soft-deactivating still-referenced erroneous Regu * rows.
  UPDATE public.shift_templates st
  SET is_active = false
  WHERE st.is_active = true
    AND (
      (
        lower(trim(st.name)) = 'regu malam'
        AND (st.is_overnight = false OR st.start_time < time '18:00:00')
      )
      OR (
        lower(trim(st.name)) IN ('regu pagi', 'regu sore', 'regu malam')
        AND EXISTS (
          SELECT 1
          FROM public.shift_templates canonical
          WHERE canonical.site_id = st.site_id
            AND canonical.is_active = true
            AND canonical.id <> st.id
            AND lower(trim(canonical.name)) IN ('shift pagi', 'shift sore', 'shift malam')
        )
      )
    )
    AND EXISTS (
      SELECT 1
      FROM public.patrol_schedules ps
      WHERE ps.template_id = st.id
    );
END;
$$;

-- 2. Incident report resolution photo path, resolved_at timestamp, trigger, backfill, and view.
ALTER TABLE public.incident_reports
  ADD COLUMN IF NOT EXISTS resolution_photo_path text,
  ADD COLUMN IF NOT EXISTS resolved_at timestamptz;

UPDATE public.incident_reports
SET resolved_at = coalesce(updated_at, created_at, now())
WHERE status = 'resolved'
  AND resolved_at IS NULL;

CREATE OR REPLACE FUNCTION public.sync_incident_report_resolved_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
BEGIN
  IF NEW.status = 'resolved' THEN
    IF NEW.resolved_at IS NULL THEN
      NEW.resolved_at := now();
    END IF;
  ELSE
    NEW.resolved_at := NULL;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_incident_report_resolved_at ON public.incident_reports;
DROP TRIGGER IF EXISTS sync_incident_report_resolved_at ON public.incident_reports;
CREATE TRIGGER sync_incident_report_resolved_at
  BEFORE INSERT OR UPDATE
  ON public.incident_reports
  FOR EACH ROW
  EXECUTE FUNCTION public.sync_incident_report_resolved_at();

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
  hp.full_name AS handled_by_name,
  ir.resolution_photo_path,
  ir.resolved_at
FROM public.incident_reports ir
LEFT JOIN public.profiles hp
  ON hp.id = ir.handled_by;

GRANT SELECT ON public.incident_reports_feed TO authenticated;

-- 3. Storage RLS on patrol-evidence: preserve 0007 rules and allow Tier-1/nearby SOS reporters
--    to generate signed URLs for officer-uploaded SOS resolution photos.
DROP POLICY IF EXISTS patrol_evidence_insert ON storage.objects;
CREATE POLICY patrol_evidence_insert
  ON storage.objects
  FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'patrol-evidence'
    AND array_length(storage.foldername(name), 1) = 3
    AND public.try_parse_uuid((storage.foldername(name))[1]) IS NOT NULL
    AND public.try_parse_uuid((storage.foldername(name))[3]) = auth.uid()
    AND (
      (
        (storage.foldername(name))[2] IN ('checkins', 'handovers')
        AND public.is_site_staff(public.try_parse_uuid((storage.foldername(name))[1]))
      )
      OR (
        (storage.foldername(name))[2] IN ('incidents', 'sos')
        AND (
          public.is_active_site_member(public.try_parse_uuid((storage.foldername(name))[1]))
          OR public.is_site_staff(public.try_parse_uuid((storage.foldername(name))[1]))
        )
      )
    )
  );

DROP POLICY IF EXISTS patrol_evidence_update ON storage.objects;
CREATE POLICY patrol_evidence_update
  ON storage.objects
  FOR UPDATE
  TO authenticated
  USING (
    bucket_id = 'patrol-evidence'
    AND array_length(storage.foldername(name), 1) = 3
    AND public.try_parse_uuid((storage.foldername(name))[1]) IS NOT NULL
    AND public.try_parse_uuid((storage.foldername(name))[3]) = auth.uid()
    AND (
      (
        (storage.foldername(name))[2] IN ('checkins', 'handovers')
        AND public.is_site_staff(public.try_parse_uuid((storage.foldername(name))[1]))
      )
      OR (
        (storage.foldername(name))[2] IN ('incidents', 'sos')
        AND (
          public.is_active_site_member(public.try_parse_uuid((storage.foldername(name))[1]))
          OR public.is_site_staff(public.try_parse_uuid((storage.foldername(name))[1]))
        )
      )
    )
  )
  WITH CHECK (
    bucket_id = 'patrol-evidence'
    AND array_length(storage.foldername(name), 1) = 3
    AND public.try_parse_uuid((storage.foldername(name))[1]) IS NOT NULL
    AND public.try_parse_uuid((storage.foldername(name))[3]) = auth.uid()
    AND (
      (
        (storage.foldername(name))[2] IN ('checkins', 'handovers')
        AND public.is_site_staff(public.try_parse_uuid((storage.foldername(name))[1]))
      )
      OR (
        (storage.foldername(name))[2] IN ('incidents', 'sos')
        AND (
          public.is_active_site_member(public.try_parse_uuid((storage.foldername(name))[1]))
          OR public.is_site_staff(public.try_parse_uuid((storage.foldername(name))[1]))
        )
      )
    )
  );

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
              AND (
                se.reporter_id = auth.uid()
                OR (
                  public.is_active_site_member(se.site_id)
                  AND (se.tier = 'massal' OR se.broadcast_to_residents_at IS NOT NULL)
                )
              )
          )
        )
      )
    )
  );
