-- 031_enforce_minimum_age_13.down.sql
DROP TRIGGER IF EXISTS trg_enforce_minimum_age_13 ON public.profiles;
DROP FUNCTION IF EXISTS public.enforce_minimum_age_13();
