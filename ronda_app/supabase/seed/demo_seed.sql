-- demo_seed.sql
-- DEV / TESTING ONLY: Idempotent Supabase demo setup for RondaDigital.
-- Run this in Supabase Dashboard -> SQL Editor AFTER migrations 0001..0008.
-- Safe to re-run multiple times. Remove all demo records with demo_cleanup.sql before production.
--
-- Provisioned RFC 2606 .test accounts (shared dev/testing password: RondaDemo123!):
--   1. admin.demo@rondadigital.test    (role: admin, active)
--   2. petugas.demo@rondadigital.test  (role: officer, active)
--   3. petugas2.demo@rondadigital.test (role: officer, active)
--   4. petugas3.demo@rondadigital.test (role: officer, active)
--   5. petugas4.demo@rondadigital.test (role: officer, active)
--   6. warga.demo@rondadigital.test    (role: resident, active)
--
-- Note: This script intentionally does NOT seed fake patrol check-ins, fake photos,
-- fake incident reports, fake SOS events, or fake compliance metrics.

BEGIN;

SET LOCAL search_path = public, auth, extensions;

DO $$
DECLARE
  v_demo_password constant text := 'RondaDemo123!';
  v_instance_id constant uuid := '00000000-0000-0000-0000-000000000000'::uuid;

  v_admin_email constant text := 'admin.demo@rondadigital.test';
  v_officer_email constant text := 'petugas.demo@rondadigital.test';
  v_officer2_email constant text := 'petugas2.demo@rondadigital.test';
  v_officer3_email constant text := 'petugas3.demo@rondadigital.test';
  v_officer4_email constant text := 'petugas4.demo@rondadigital.test';
  v_resident_email constant text := 'warga.demo@rondadigital.test';

  v_default_admin_id constant uuid := '11111111-1111-4111-8111-000000000001'::uuid;
  v_default_officer_id constant uuid := '11111111-1111-4111-8111-000000000002'::uuid;
  v_default_resident_id constant uuid := '11111111-1111-4111-8111-000000000003'::uuid;
  v_default_officer2_id constant uuid := '11111111-1111-4111-8111-000000000004'::uuid;
  v_default_officer3_id constant uuid := '11111111-1111-4111-8111-000000000005'::uuid;
  v_default_officer4_id constant uuid := '11111111-1111-4111-8111-000000000006'::uuid;
  v_default_site_id constant uuid := '22222222-2222-4222-8222-000000000001'::uuid;
  v_handover_event_id constant uuid := '33333333-3333-4333-8333-000000000001'::uuid;

  v_admin_id uuid;
  v_officer_id uuid;
  v_officer2_id uuid;
  v_officer3_id uuid;
  v_officer4_id uuid;
  v_resident_id uuid;
  v_site_id uuid;
  v_template_pagi_id uuid;
  v_template_sore_id uuid;
  v_template_malam_id uuid;
  v_identity_id uuid;

  v_today date;
  v_tomorrow date;
  v_today_malam_start timestamptz;
  v_today_malam_end timestamptz;
  v_tomorrow_sore_start timestamptz;
  v_tomorrow_sore_end timestamptz;
  v_tomorrow_malam_start timestamptz;
  v_tomorrow_malam_end timestamptz;

  v_user_spec record;
  v_sched_spec record;
  v_user_id uuid;
BEGIN
  -- 1. Provision or refresh the 6 RFC 2606 .test accounts in auth.users, auth.identities, and public.profiles.
  FOR v_user_spec IN
    SELECT *
    FROM (
      VALUES
        (v_default_admin_id, v_admin_email, 'Admin Demo', '081200000001'),
        (v_default_officer_id, v_officer_email, 'Petugas Demo', '081200000002'),
        (v_default_officer2_id, v_officer2_email, 'Petugas Demo 2', '081200000004'),
        (v_default_officer3_id, v_officer3_email, 'Petugas Demo 3', '081200000005'),
        (v_default_officer4_id, v_officer4_email, 'Petugas Demo 4', '081200000006'),
        (v_default_resident_id, v_resident_email, 'Warga Demo', '081200000003')
    ) AS specs(default_id, email, full_name, phone_whatsapp)
  LOOP
    SELECT u.id
    INTO v_user_id
    FROM auth.users u
    WHERE lower(u.email) = lower(v_user_spec.email)
    LIMIT 1;

    IF v_user_id IS NULL THEN
      v_user_id := v_user_spec.default_id;

      INSERT INTO auth.users (
        instance_id,
        id,
        aud,
        role,
        email,
        encrypted_password,
        email_confirmed_at,
        raw_app_meta_data,
        raw_user_meta_data,
        created_at,
        updated_at,
        confirmation_token,
        recovery_token,
        email_change,
        email_change_token_new,
        email_change_token_current,
        reauthentication_token,
        phone_change,
        phone_change_token
      )
      VALUES (
        v_instance_id,
        v_user_id,
        'authenticated',
        'authenticated',
        v_user_spec.email,
        crypt(v_demo_password, gen_salt('bf')),
        now(),
        '{"provider":"email","providers":["email"]}'::jsonb,
        jsonb_build_object(
          'full_name', v_user_spec.full_name,
          'phone_whatsapp', v_user_spec.phone_whatsapp
        ),
        now(),
        now(),
        '',
        '',
        '',
        '',
        '',
        '',
        '',
        ''
      );
    ELSE
      -- Keep GoTrue token columns as empty strings (never NULL) so password sign-in never fails with 500.
      UPDATE auth.users
      SET
        aud = 'authenticated',
        role = 'authenticated',
        encrypted_password = crypt(v_demo_password, gen_salt('bf')),
        email_confirmed_at = coalesce(email_confirmed_at, now()),
        raw_app_meta_data = '{"provider":"email","providers":["email"]}'::jsonb,
        raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb) || jsonb_build_object(
          'full_name', v_user_spec.full_name,
          'phone_whatsapp', v_user_spec.phone_whatsapp
        ),
        confirmation_token = '',
        recovery_token = '',
        email_change = '',
        email_change_token_new = '',
        email_change_token_current = '',
        reauthentication_token = '',
        phone_change = '',
        phone_change_token = '',
        updated_at = now()
      WHERE id = v_user_id;
    END IF;

    -- Ensure matching GoTrue email identity exists.
    SELECT i.id
    INTO v_identity_id
    FROM auth.identities i
    WHERE i.user_id = v_user_id
      AND i.provider = 'email'
    LIMIT 1;

    IF v_identity_id IS NULL THEN
      INSERT INTO auth.identities (
        id,
        user_id,
        provider_id,
        identity_data,
        provider,
        last_sign_in_at,
        created_at,
        updated_at
      )
      VALUES (
        gen_random_uuid(),
        v_user_id,
        v_user_id::text,
        jsonb_build_object(
          'sub', v_user_id::text,
          'email', v_user_spec.email,
          'email_verified', true,
          'phone_verified', false
        ),
        'email',
        now(),
        now(),
        now()
      );
    ELSE
      UPDATE auth.identities
      SET
        provider_id = v_user_id::text,
        identity_data = jsonb_build_object(
          'sub', v_user_id::text,
          'email', v_user_spec.email,
          'email_verified', true,
          'phone_verified', false
        ),
        updated_at = now()
      WHERE id = v_identity_id;
    END IF;

    -- Ensure public.profiles row is populated with expected demo display name and phone.
    INSERT INTO public.profiles (id, full_name, phone_whatsapp)
    VALUES (v_user_id, v_user_spec.full_name, v_user_spec.phone_whatsapp)
    ON CONFLICT (id) DO UPDATE
    SET
      full_name = EXCLUDED.full_name,
      phone_whatsapp = EXCLUDED.phone_whatsapp;

    IF v_user_spec.email = v_admin_email THEN
      v_admin_id := v_user_id;
    ELSIF v_user_spec.email = v_officer_email THEN
      v_officer_id := v_user_id;
    ELSIF v_user_spec.email = v_officer2_email THEN
      v_officer2_id := v_user_id;
    ELSIF v_user_spec.email = v_officer3_email THEN
      v_officer3_id := v_user_id;
    ELSIF v_user_spec.email = v_officer4_email THEN
      v_officer4_id := v_user_id;
    ELSIF v_user_spec.email = v_resident_email THEN
      v_resident_id := v_user_id;
    END IF;
  END LOOP;

  -- 2. Provision the demo site (invite_code = DEMO2026).
  SELECT s.id
  INTO v_site_id
  FROM public.sites s
  WHERE s.invite_code = 'DEMO2026'
     OR s.id = v_default_site_id
  LIMIT 1;

  IF v_site_id IS NULL THEN
    INSERT INTO public.sites (
      id,
      name,
      site_type,
      address_summary,
      invite_code,
      require_join_approval,
      center_lat,
      center_lng,
      default_geofence_m,
      sos_escalation_minutes,
      normal_round_minutes,
      peak_night_start_hour,
      peak_night_end_hour,
      peak_round_minutes,
      created_by
    )
    VALUES (
      v_default_site_id,
      'Wilayah Uji Coba RT 01 (Demo)',
      'rt_rw',
      'Jl. Merdeka RT 01 / RW 02, Kelurahan Contoh (Data Uji)',
      'DEMO2026',
      true,
      -6.208800,
      106.845600,
      30,
      3,
      120,
      0,
      5,
      60,
      v_admin_id
    )
    RETURNING id INTO v_site_id;
  ELSE
    UPDATE public.sites
    SET
      name = 'Wilayah Uji Coba RT 01 (Demo)',
      site_type = 'rt_rw',
      address_summary = 'Jl. Merdeka RT 01 / RW 02, Kelurahan Contoh (Data Uji)',
      invite_code = 'DEMO2026',
      center_lat = -6.208800,
      center_lng = 106.845600,
      default_geofence_m = 30,
      sos_escalation_minutes = 3,
      normal_round_minutes = 120,
      peak_night_start_hour = 0,
      peak_night_end_hour = 5,
      peak_round_minutes = 60,
      created_by = v_admin_id
    WHERE id = v_site_id;
  END IF;

  -- 3. Provision active site_memberships for all 6 demo accounts (1 admin, 4 officers, 1 resident).
  INSERT INTO public.site_memberships (site_id, user_id, role, status, unit_address)
  VALUES
    (v_site_id, v_admin_id, 'admin', 'active', 'Sekretariat RT 01'),
    (v_site_id, v_officer_id, 'officer', 'active', 'Pos Kamling Utama'),
    (v_site_id, v_officer2_id, 'officer', 'active', 'Pos Gerbang Utama'),
    (v_site_id, v_officer3_id, 'officer', 'active', 'Pos Simpang Blok B'),
    (v_site_id, v_officer4_id, 'officer', 'active', 'Pos Taman Belakang'),
    (v_site_id, v_resident_id, 'resident', 'active', 'Blok A No. 12')
  ON CONFLICT (site_id, user_id) DO UPDATE
  SET
    role = EXCLUDED.role,
    status = 'active',
    unit_address = EXCLUDED.unit_address;

  -- 4. Provision 3 patrol checkpoints (preserving qr_secret on re-run so printed test QR codes remain valid).
  INSERT INTO public.checkpoints (
    site_id,
    code,
    name,
    description,
    latitude,
    longitude,
    radius_m,
    sort_order,
    target_time_local,
    is_active
  )
  VALUES
    (
      v_site_id,
      'POS-01',
      'Gerbang Utama RT 01',
      'Akses keluar-masuk utama kendaraan dan tamu.',
      -6.208650,
      106.845450,
      30,
      1,
      NULL,
      true
    ),
    (
      v_site_id,
      'POS-02',
      'Simpang Tengah Blok B',
      'Persimpangan jalan utama area perumahan.',
      -6.208920,
      106.845820,
      30,
      2,
      NULL,
      true
    ),
    (
      v_site_id,
      'POS-03',
      'Taman & Pos Belakang',
      'Area taman warga dan gerbang belakang.',
      -6.209180,
      106.845380,
      30,
      3,
      NULL,
      true
    )
  ON CONFLICT (site_id, code) DO UPDATE
  SET
    name = EXCLUDED.name,
    description = EXCLUDED.description,
    latitude = EXCLUDED.latitude,
    longitude = EXCLUDED.longitude,
    radius_m = EXCLUDED.radius_m,
    sort_order = EXCLUDED.sort_order,
    target_time_local = EXCLUDED.target_time_local,
    is_active = true;

  -- 5. Provision 3 continuous 8-hour shift templates (Shift Pagi, Shift Sore, Shift Malam).
  SELECT id
  INTO v_template_pagi_id
  FROM public.shift_templates
  WHERE site_id = v_site_id
    AND name = 'Shift Pagi'
  ORDER BY is_active DESC, id ASC
  LIMIT 1;

  IF v_template_pagi_id IS NULL THEN
    INSERT INTO public.shift_templates (
      site_id,
      name,
      start_time,
      end_time,
      is_overnight,
      is_active
    )
    VALUES (
      v_site_id,
      'Shift Pagi',
      time '06:00:00',
      time '14:00:00',
      false,
      true
    )
    RETURNING id INTO v_template_pagi_id;
  ELSE
    UPDATE public.shift_templates
    SET
      start_time = time '06:00:00',
      end_time = time '14:00:00',
      is_overnight = false,
      is_active = true
    WHERE id = v_template_pagi_id;
  END IF;

  SELECT id
  INTO v_template_sore_id
  FROM public.shift_templates
  WHERE site_id = v_site_id
    AND name = 'Shift Sore'
  ORDER BY is_active DESC, id ASC
  LIMIT 1;

  IF v_template_sore_id IS NULL THEN
    INSERT INTO public.shift_templates (
      site_id,
      name,
      start_time,
      end_time,
      is_overnight,
      is_active
    )
    VALUES (
      v_site_id,
      'Shift Sore',
      time '14:00:00',
      time '22:00:00',
      false,
      true
    )
    RETURNING id INTO v_template_sore_id;
  ELSE
    UPDATE public.shift_templates
    SET
      start_time = time '14:00:00',
      end_time = time '22:00:00',
      is_overnight = false,
      is_active = true
    WHERE id = v_template_sore_id;
  END IF;

  SELECT id
  INTO v_template_malam_id
  FROM public.shift_templates
  WHERE site_id = v_site_id
    AND name = 'Shift Malam'
  ORDER BY is_active DESC, id ASC
  LIMIT 1;

  IF v_template_malam_id IS NULL THEN
    INSERT INTO public.shift_templates (
      site_id,
      name,
      start_time,
      end_time,
      is_overnight,
      is_active
    )
    VALUES (
      v_site_id,
      'Shift Malam',
      time '22:00:00',
      time '06:00:00',
      true,
      true
    )
    RETURNING id INTO v_template_malam_id;
  ELSE
    UPDATE public.shift_templates
    SET
      start_time = time '22:00:00',
      end_time = time '06:00:00',
      is_overnight = true,
      is_active = true
    WHERE id = v_template_malam_id;
  END IF;

  -- Clean up or deactivate stray Regu * and duplicate shift templates inside DEMO2026.
  UPDATE public.patrol_schedules ps
  SET template_id = CASE
    WHEN st.start_time = time '06:00:00' AND st.end_time = time '14:00:00' AND st.is_overnight = false
      THEN v_template_pagi_id
    WHEN st.start_time = time '14:00:00' AND st.end_time = time '22:00:00' AND st.is_overnight = false
      THEN v_template_sore_id
    WHEN st.start_time = time '22:00:00' AND st.end_time = time '06:00:00' AND st.is_overnight = true
      THEN v_template_malam_id
    ELSE ps.template_id
  END
  FROM public.shift_templates st
  WHERE ps.site_id = v_site_id
    AND ps.template_id = st.id
    AND st.site_id = v_site_id
    AND st.id NOT IN (v_template_pagi_id, v_template_sore_id, v_template_malam_id);

  DELETE FROM public.shift_templates st
  WHERE st.site_id = v_site_id
    AND st.id NOT IN (v_template_pagi_id, v_template_sore_id, v_template_malam_id)
    AND (
      lower(trim(st.name)) LIKE 'regu %'
      OR lower(trim(st.name)) IN ('shift pagi', 'shift sore', 'shift malam')
    )
    AND NOT EXISTS (
      SELECT 1
      FROM public.patrol_schedules ps
      WHERE ps.template_id = st.id
    );

  UPDATE public.shift_templates st
  SET is_active = false
  WHERE st.site_id = v_site_id
    AND st.id NOT IN (v_template_pagi_id, v_template_sore_id, v_template_malam_id)
    AND lower(trim(st.name)) LIKE 'regu %'
    AND st.is_active = true;

  -- 6. Provision 2-officer crew patrol_schedules (WIB / Asia/Jakarta) for multi-officer and Tukar Jaga QA.
  v_today := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_tomorrow := v_today + 1;

  v_today_malam_start := ((v_today + time '22:00:00') AT TIME ZONE 'Asia/Jakarta');
  v_today_malam_end := (((v_today + 1) + time '06:00:00') AT TIME ZONE 'Asia/Jakarta');

  v_tomorrow_sore_start := ((v_tomorrow + time '14:00:00') AT TIME ZONE 'Asia/Jakarta');
  v_tomorrow_sore_end := ((v_tomorrow + time '22:00:00') AT TIME ZONE 'Asia/Jakarta');

  v_tomorrow_malam_start := ((v_tomorrow + time '22:00:00') AT TIME ZONE 'Asia/Jakarta');
  v_tomorrow_malam_end := (((v_tomorrow + 1) + time '06:00:00') AT TIME ZONE 'Asia/Jakarta');

  FOR v_sched_spec IN
    SELECT *
    FROM (
      VALUES
        (v_officer_id, v_template_malam_id, 'Shift Malam', v_today, v_today_malam_start, v_today_malam_end),
        (v_officer2_id, v_template_malam_id, 'Shift Malam', v_today, v_today_malam_start, v_today_malam_end),
        (v_officer3_id, v_template_sore_id, 'Shift Sore', v_tomorrow, v_tomorrow_sore_start, v_tomorrow_sore_end),
        (v_officer4_id, v_template_sore_id, 'Shift Sore', v_tomorrow, v_tomorrow_sore_start, v_tomorrow_sore_end),
        (v_officer_id, v_template_malam_id, 'Shift Malam', v_tomorrow, v_tomorrow_malam_start, v_tomorrow_malam_end),
        (v_officer2_id, v_template_malam_id, 'Shift Malam', v_tomorrow, v_tomorrow_malam_start, v_tomorrow_malam_end)
    ) AS scheds(officer_id, template_id, shift_name, shift_date, starts_at, ends_at)
  LOOP
    IF NOT EXISTS (
      SELECT 1
      FROM public.patrol_schedules ps
      WHERE ps.site_id = v_site_id
        AND ps.officer_id = v_sched_spec.officer_id
        AND ps.status IN ('scheduled', 'completed')
        AND v_sched_spec.starts_at < ps.ends_at
        AND v_sched_spec.ends_at > ps.starts_at
    ) THEN
      INSERT INTO public.patrol_schedules (
        site_id,
        officer_id,
        template_id,
        shift_name,
        shift_date,
        starts_at,
        ends_at,
        status
      )
      VALUES (
        v_site_id,
        v_sched_spec.officer_id,
        v_sched_spec.template_id,
        v_sched_spec.shift_name,
        v_sched_spec.shift_date,
        v_sched_spec.starts_at,
        v_sched_spec.ends_at,
        'scheduled'
      );
    END IF;
  END LOOP;

  -- 7. Provision 1 unread shift_handovers entry for testing Buku Mutasi acknowledgement.
  INSERT INTO public.shift_handovers (
    site_id,
    from_schedule_id,
    author_id,
    summary,
    asset_status,
    photo_path,
    acknowledged_by,
    acknowledged_at,
    client_event_id
  )
  VALUES (
    v_site_id,
    NULL,
    v_admin_id,
    'Serah terima uji coba: gerbang utama dan lampu jalan Blok A-B dalam kondisi baik. Mohon cek rutin Pos 01 hingga Pos 03 pada shift malam ini.',
    'Kunci gerbang utama: lengkap; Senter patroli: terisi penuh; HT kanal 2: aktif.',
    NULL,
    NULL,
    NULL,
    v_handover_event_id
  )
  ON CONFLICT (client_event_id) DO UPDATE
  SET
    site_id = EXCLUDED.site_id,
    author_id = EXCLUDED.author_id,
    summary = EXCLUDED.summary,
    asset_status = EXCLUDED.asset_status,
    acknowledged_by = NULL,
    acknowledged_at = NULL;

  RAISE NOTICE 'RondaDigital demo seed ready for site % (invite_code: DEMO2026).', v_site_id;
END;
$$;

COMMIT;
