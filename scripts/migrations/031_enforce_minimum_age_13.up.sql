-- 031_enforce_minimum_age_13.up.sql
-- Enforces minimum age of 13 years server-side across all registration and profile updates.

CREATE OR REPLACE FUNCTION public.enforce_minimum_age_13()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_dob date;
BEGIN
  IF NEW.date_of_birth IS NULL THEN
    RETURN NEW;
  END IF;

  v_dob := NEW.date_of_birth::date;
  IF v_dob > (CURRENT_DATE - INTERVAL '13 years')::date THEN
    RAISE EXCEPTION 'MINIMUM_AGE_REQUIRED: Users must be at least 13 years old to register or use ZEV.'
      USING ERRCODE = '22023';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_enforce_minimum_age_13 ON public.profiles;
CREATE TRIGGER trg_enforce_minimum_age_13
  BEFORE INSERT OR UPDATE OF date_of_birth ON public.profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_minimum_age_13();

-- Update auth.users signup trigger to validate date_of_birth metadata immediately on signup
CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_full text;
  v_fn text;
  v_ln text;
  v_email text;
  v_req_un text;
  v_un text;
  v_ref_code text;
  v_raw_dob text;
  v_dob date;
BEGIN
  v_raw_dob := nullif(btrim(NEW.raw_user_meta_data->>'date_of_birth'), '');
  IF v_raw_dob IS NOT NULL THEN
    v_dob := v_raw_dob::date;
    IF v_dob > (CURRENT_DATE - INTERVAL '13 years')::date THEN
      RAISE EXCEPTION 'MINIMUM_AGE_REQUIRED: Users must be at least 13 years old to register on ZEV.'
        USING ERRCODE = '22023';
    END IF;
  END IF;

  v_full := coalesce(
    nullif(btrim(NEW.raw_user_meta_data->>'full_name'), ''),
    nullif(btrim(NEW.raw_user_meta_data->>'name'), ''),
    ''
  );
  v_fn := coalesce(
    nullif(btrim(NEW.raw_user_meta_data->>'first_name'), ''),
    nullif(split_part(v_full, ' ', 1), ''),
    nullif(split_part(coalesce(NEW.email, ''), '@', 1), ''),
    'ZEV'
  );
  v_ln := coalesce(
    nullif(btrim(NEW.raw_user_meta_data->>'last_name'), ''),
    nullif(btrim(regexp_replace(v_full, '^\S+\s*', '')), ''),
    'User'
  );
  v_email := coalesce(nullif(btrim(NEW.email), ''), NEW.id::text || '@user.zevapp.com');

  v_req_un := lower(
    regexp_replace(btrim(replace(coalesce(NEW.raw_user_meta_data->>'username', ''), '@', '')), '[^a-z0-9_.]', '', 'g')
  );

  IF v_req_un ~ '^[a-z0-9_.]{3,30}$'
     AND NOT EXISTS (SELECT 1 FROM public.profiles WHERE lower(username) = v_req_un) THEN
    v_un := v_req_un;
  ELSE
    v_un := public.generate_unique_username(v_fn, v_ln, v_email);
  END IF;

  v_ref_code := v_un;
  IF EXISTS (SELECT 1 FROM public.profiles WHERE referral_code = v_ref_code) THEN
    v_ref_code := left(v_un, 24) || '_' || left(replace(NEW.id::text, '-', ''), 4);
  END IF;

  INSERT INTO public.profiles (
    id, first_name, last_name, email, username, referral_code, avatar_url, date_of_birth, created_at, updated_at
  ) VALUES (
    NEW.id,
    v_fn,
    v_ln,
    v_email,
    v_un,
    v_ref_code,
    nullif(btrim(NEW.raw_user_meta_data->>'avatar_url'), ''),
    v_dob,
    coalesce(NEW.created_at, now()),
    now()
  )
  ON CONFLICT (id) DO NOTHING;

  RETURN NEW;
END;
$$;
