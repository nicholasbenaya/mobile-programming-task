-- A completed shift must no longer accept new patrol check-ins, including
-- offline submissions synchronized after an administrator closes the shift.
CREATE OR REPLACE FUNCTION public.reject_checkin_for_closed_shift()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.schedule_id IS NOT NULL AND EXISTS (
    SELECT 1
    FROM public.patrol_schedules ps
    WHERE ps.id = NEW.schedule_id
      AND ps.status = 'completed'
  ) THEN
    RAISE EXCEPTION 'SHIFT_CLOSED: this patrol shift has been completed.'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_reject_checkin_for_closed_shift
  ON public.patrol_checkins;
CREATE TRIGGER trg_reject_checkin_for_closed_shift
  BEFORE INSERT OR UPDATE OF schedule_id ON public.patrol_checkins
  FOR EACH ROW
  EXECUTE FUNCTION public.reject_checkin_for_closed_shift();
