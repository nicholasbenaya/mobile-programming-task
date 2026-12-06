-- demo_cleanup.sql
-- DEV / TESTING ONLY: Idempotent teardown script for RondaDigital demo data.
-- Removes ONLY the demo site (invite_code = 'DEMO2026') and the 6 @rondadigital.test demo accounts.
-- Safe to run multiple times in Supabase Dashboard -> SQL Editor before production launch.

BEGIN;

SET LOCAL search_path = public, auth, extensions;

DO $$
DECLARE
  v_demo_emails constant text[] := ARRAY[
    'admin.demo@rondadigital.test',
    'petugas.demo@rondadigital.test',
    'petugas2.demo@rondadigital.test',
    'petugas3.demo@rondadigital.test',
    'petugas4.demo@rondadigital.test',
    'warga.demo@rondadigital.test'
  ];
  v_demo_user_ids uuid[];
  v_deleted_sites integer := 0;
  v_deleted_users integer := 0;
  v_remaining_owned_sites integer := 0;
BEGIN
  -- 1. Collect IDs of the 6 demo auth accounts (if present).
  SELECT coalesce(array_agg(u.id), ARRAY[]::uuid[])
  INTO v_demo_user_ids
  FROM auth.users u
  WHERE lower(u.email) = ANY(v_demo_emails);

  -- 2. Delete ONLY the demo site (invite_code = 'DEMO2026' or fixed demo site UUID if invite code was rotated during testing).
  -- ON DELETE CASCADE automatically removes site_memberships, checkpoints, shift_templates,
  -- patrol_schedules, shift_swaps, shift_handovers, patrol_checkins, checkin_audit_logs,
  -- sos_events, incident_reports, and empty_house_watches scoped to this demo site.
  DELETE FROM public.sites
  WHERE invite_code = 'DEMO2026'
     OR id = '22222222-2222-4222-8222-000000000001'::uuid;
  GET DIAGNOSTICS v_deleted_sites = ROW_COUNT;

  -- 3. Remove the 6 @rondadigital.test demo accounts and profiles cleanly.
  IF array_length(v_demo_user_ids, 1) IS NOT NULL THEN
    -- Guard: never silently delete non-demo sites created by a demo account during manual testing.
    SELECT count(*)
    INTO v_remaining_owned_sites
    FROM public.sites s
    WHERE s.created_by = ANY(v_demo_user_ids);

    IF v_remaining_owned_sites > 0 THEN
      RAISE EXCEPTION
        'Cleanup aborted: % non-DEMO2026 site(s) still reference a @rondadigital.test demo user in sites.created_by. Remove or reassign those sites first.',
        v_remaining_owned_sites;
    END IF;

    -- Clear any optional references left on other test sites before deleting profiles/users.
    UPDATE public.patrol_checkins
    SET reviewed_by = NULL
    WHERE reviewed_by = ANY(v_demo_user_ids);

    UPDATE public.checkin_audit_logs
    SET actor_id = NULL
    WHERE actor_id = ANY(v_demo_user_ids);

    UPDATE public.shift_handovers
    SET acknowledged_by = NULL
    WHERE acknowledged_by = ANY(v_demo_user_ids);

    UPDATE public.sos_events
    SET responder_id = NULL
    WHERE responder_id = ANY(v_demo_user_ids);

    UPDATE public.incident_reports
    SET handled_by = NULL
    WHERE handled_by = ANY(v_demo_user_ids);

    UPDATE public.empty_house_watches
    SET approved_by = NULL
    WHERE approved_by = ANY(v_demo_user_ids);

    -- Remove any remaining rows strictly owned by the 6 demo users (if they joined another test site).
    DELETE FROM public.shift_swaps
    WHERE requester_id = ANY(v_demo_user_ids)
       OR target_officer_id = ANY(v_demo_user_ids);

    DELETE FROM public.shift_handovers
    WHERE author_id = ANY(v_demo_user_ids);

    DELETE FROM public.patrol_checkins
    WHERE officer_id = ANY(v_demo_user_ids);

    DELETE FROM public.sos_events
    WHERE reporter_id = ANY(v_demo_user_ids);

    DELETE FROM public.incident_reports
    WHERE reporter_id = ANY(v_demo_user_ids);

    DELETE FROM public.empty_house_watches
    WHERE resident_id = ANY(v_demo_user_ids);

    -- Remove auth identities, profiles (cascades memberships, schedules, device_tokens), and auth users.
    DELETE FROM auth.identities
    WHERE user_id = ANY(v_demo_user_ids);

    DELETE FROM public.profiles
    WHERE id = ANY(v_demo_user_ids);

    DELETE FROM auth.users
    WHERE id = ANY(v_demo_user_ids);
    GET DIAGNOSTICS v_deleted_users = ROW_COUNT;
  END IF;

  RAISE NOTICE 'RondaDigital demo cleanup complete: removed % demo site(s) and % demo auth user(s).',
    v_deleted_sites,
    v_deleted_users;
END;
$$;

COMMIT;
