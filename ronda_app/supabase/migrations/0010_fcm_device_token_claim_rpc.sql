-- 0010_fcm_device_token_claim_rpc.sql
-- Idempotent SECURITY DEFINER RPCs for claiming and releasing FCM device tokens across account switches.

-- Transfers fcm_token ownership to the authenticated caller without tripping device_tokens_manage_own RLS 42501.
CREATE OR REPLACE FUNCTION public.register_my_device_token(
  p_fcm_token text,
  p_platform text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Autentikasi diperlukan untuk mendaftarkan token perangkat.'
      USING ERRCODE = '28000';
  END IF;

  IF trim(coalesce(p_fcm_token, '')) = '' THEN
    RAISE EXCEPTION 'Token FCM perangkat tidak boleh kosong.'
      USING ERRCODE = '22023';
  END IF;

  IF coalesce(p_platform, '') NOT IN ('android', 'ios') THEN
    RAISE EXCEPTION 'Platform perangkat harus android atau ios.'
      USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.device_tokens (
    user_id,
    fcm_token,
    platform,
    updated_at
  )
  VALUES (
    auth.uid(),
    trim(p_fcm_token),
    p_platform,
    now()
  )
  ON CONFLICT (fcm_token) DO UPDATE
  SET
    user_id = auth.uid(),
    platform = EXCLUDED.platform,
    updated_at = now();
END;
$$;

-- Removes the caller's own device token silently on sign-out without affecting another user who reclaimed it.
CREATE OR REPLACE FUNCTION public.unregister_my_device_token(
  p_fcm_token text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND trim(coalesce(p_fcm_token, '')) <> '' THEN
    DELETE FROM public.device_tokens
    WHERE user_id = auth.uid()
      AND fcm_token = trim(p_fcm_token);
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.register_my_device_token(text, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.unregister_my_device_token(text) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.register_my_device_token(text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.unregister_my_device_token(text) TO authenticated;
