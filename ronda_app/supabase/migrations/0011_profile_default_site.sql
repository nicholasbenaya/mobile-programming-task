-- 0011_profile_default_site.sql
-- Additive user default site preference column and validated SECURITY DEFINER setter RPC.

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS default_site_id uuid REFERENCES public.sites(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_profiles_default_site_id
  ON public.profiles (default_site_id)
  WHERE default_site_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.set_my_default_site(p_site_id uuid)
RETURNS public.profiles
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_profile public.profiles;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Sesi pengguna tidak valid.'
      USING ERRCODE = 'P0001';
  END IF;

  IF p_site_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.site_memberships sm
    WHERE sm.user_id = v_user_id
      AND sm.site_id = p_site_id
      AND sm.status = 'active'
  ) THEN
    RAISE EXCEPTION 'Anda bukan anggota aktif di wilayah tersebut.'
      USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.profiles
  SET default_site_id = p_site_id
  WHERE id = v_user_id
  RETURNING * INTO v_profile;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Profil pengguna tidak ditemukan.'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_profile;
END;
$$;

REVOKE ALL ON FUNCTION public.set_my_default_site(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.set_my_default_site(uuid) TO authenticated;
