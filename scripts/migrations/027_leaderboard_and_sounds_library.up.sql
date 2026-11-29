-- =========================================================================
-- MIGRATION 027: LEADERBOARD / HALL OF FAME ENGINE & COMMUNITY SOUNDS LIBRARY
-- =========================================================================

-- 1. Create sounds_library table for Community & Original Sounds
CREATE TABLE IF NOT EXISTS public.sounds_library (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title TEXT NOT NULL,
  artist TEXT NOT NULL,
  creator_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  audio_url TEXT NOT NULL,
  cover_url TEXT,
  duration_seconds INTEGER DEFAULT 30,
  category TEXT DEFAULT 'Trending',
  usage_count INTEGER DEFAULT 1,
  source_reel_id UUID REFERENCES public.reels(id) ON DELETE SET NULL,
  source_story_id UUID,
  is_trending BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_sounds_library_category ON public.sounds_library(category);
CREATE INDEX IF NOT EXISTS idx_sounds_library_usage ON public.sounds_library(usage_count DESC, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_sounds_library_creator ON public.sounds_library(creator_id);

ALTER TABLE public.sounds_library ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public can view sounds library" ON public.sounds_library;
CREATE POLICY "Public can view sounds library"
  ON public.sounds_library
  FOR SELECT
  TO authenticated, anon
  USING (true);

DROP POLICY IF EXISTS "Authenticated users can insert sounds" ON public.sounds_library;
CREATE POLICY "Authenticated users can insert sounds"
  ON public.sounds_library
  FOR INSERT
  TO authenticated
  WITH CHECK (true);

DROP POLICY IF EXISTS "Authenticated users can update sound usage" ON public.sounds_library;
CREATE POLICY "Authenticated users can update sound usage"
  ON public.sounds_library
  FOR UPDATE
  TO authenticated
  USING (true);

-- Atomic RPC: increment_sound_usage
CREATE OR REPLACE FUNCTION public.increment_sound_usage(p_sound_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE public.sounds_library
  SET usage_count = usage_count + 1
  WHERE id = p_sound_id;
END;
$$;

-- Atomic RPC: register_community_sound
CREATE OR REPLACE FUNCTION public.register_community_sound(
  p_title TEXT,
  p_artist TEXT,
  p_audio_url TEXT,
  p_cover_url TEXT DEFAULT NULL,
  p_duration_seconds INTEGER DEFAULT 30,
  p_category TEXT DEFAULT 'Original',
  p_source_reel_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id UUID;
  v_sound_id UUID;
BEGIN
  v_user_id := auth.uid();
  
  -- Prevent duplicates if this exact reel's sound was already indexed
  IF p_source_reel_id IS NOT NULL THEN
    SELECT id INTO v_sound_id
    FROM public.sounds_library
    WHERE source_reel_id = p_source_reel_id
    LIMIT 1;
    
    IF v_sound_id IS NOT NULL THEN
      RETURN jsonb_build_object('success', true, 'sound_id', v_sound_id, 'created', false);
    END IF;
  END IF;

  INSERT INTO public.sounds_library (
    title,
    artist,
    creator_id,
    audio_url,
    cover_url,
    duration_seconds,
    category,
    usage_count,
    source_reel_id,
    is_trending,
    created_at
  )
  VALUES (
    COALESCE(NULLIF(p_title, ''), 'Original Sound'),
    COALESCE(NULLIF(p_artist, ''), 'Creator'),
    v_user_id,
    p_audio_url,
    p_cover_url,
    GREATEST(5, COALESCE(p_duration_seconds, 30)),
    COALESCE(NULLIF(p_category, ''), 'Original'),
    1,
    p_source_reel_id,
    TRUE,
    NOW()
  )
  RETURNING id INTO v_sound_id;

  RETURN jsonb_build_object('success', true, 'sound_id', v_sound_id, 'created', true);
END;
$$;

-- Seed flagship sound tracks into library if empty
INSERT INTO public.sounds_library (id, title, artist, audio_url, cover_url, duration_seconds, category, usage_count, is_trending)
VALUES
  ('a1111111-1111-1111-1111-111111111111', 'Midnight City Lights', 'ZEV Originals • Lo-Fi', 'https://cdn.freesound.org/previews/612/612610_5674468-lq.mp3', 'https://images.unsplash.com/photo-1518709268805-4e9042af9f23?w=300', 165, 'Lo-Fi Beats', 342, TRUE),
  ('a2222222-2222-2222-2222-222222222222', 'Sunset Tropical Waves', 'Aero Soundlab', 'https://cdn.freesound.org/previews/612/612611_5674468-lq.mp3', 'https://images.unsplash.com/photo-1507525428034-b723cf961d3e?w=300', 190, 'Electronic', 219, TRUE),
  ('a3333333-3333-3333-3333-333333333333', 'Deep Focus Pulse', 'Neural Beats', 'https://cdn.freesound.org/previews/612/612612_5674468-lq.mp3', 'https://images.unsplash.com/photo-1511671782779-c97d3d27a1d4?w=300', 135, 'Chill', 184, TRUE),
  ('a4444444-4444-4444-4444-444444444444', 'Horizon Epic Ambient', 'Aurora Symphony', 'https://cdn.freesound.org/previews/612/612613_5674468-lq.mp3', 'https://images.unsplash.com/photo-1470225620780-dba8ba36b745?w=300', 210, 'Cinematic', 157, TRUE),
  ('a5555555-5555-5555-5555-555555555555', 'Cyberpunk Neon Drift', 'Synthwave Core', 'https://cdn.freesound.org/previews/612/612614_5674468-lq.mp3', 'https://images.unsplash.com/photo-1508700115892-45ecd05ae2ad?w=300', 145, 'Electronic', 298, TRUE)
ON CONFLICT (id) DO NOTHING;

-- 2. Hall of Fame / Leaderboard Multi-Tier Aggregate RPC
CREATE OR REPLACE FUNCTION public.get_leaderboard(
  p_type TEXT DEFAULT 'streamers',       -- 'streamers' or 'gifters'
  p_timeframe TEXT DEFAULT 'weekly',     -- 'weekly', 'monthly', 'all_time'
  p_limit INT DEFAULT 50
)
RETURNS TABLE (
  id UUID,
  username TEXT,
  full_name TEXT,
  avatar_url TEXT,
  is_verified BOOLEAN,
  coins_balance BIGINT,
  total_coins BIGINT,
  rank INT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_cutoff TIMESTAMPTZ;
BEGIN
  IF p_timeframe = 'weekly' THEN
    v_cutoff := NOW() - INTERVAL '7 days';
  ELSIF p_timeframe = 'monthly' THEN
    v_cutoff := NOW() - INTERVAL '30 days';
  ELSE
    v_cutoff := '2020-01-01'::TIMESTAMPTZ;
  END IF;

  IF p_type = 'gifters' THEN
    -- Top Gifters: Aggregate coins spent on gifts and content tips
    RETURN QUERY
    WITH gifter_stats AS (
      SELECT
        p.id AS uid,
        p.username AS u_name,
        p.full_name AS f_name,
        p.avatar_url AS a_url,
        p.is_verified AS is_ver,
        COALESCE(p.coins_balance, 0)::BIGINT AS c_bal,
        COALESCE(SUM(g.coins_amount), 0)::BIGINT + COALESCE(p.total_coins_spent, 0)::BIGINT AS sum_coins
      FROM public.profiles p
      LEFT JOIN public.gift_transactions g
        ON g.sender_id = p.id AND g.created_at >= v_cutoff
      GROUP BY p.id, p.username, p.full_name, p.avatar_url, p.is_verified, p.coins_balance, p.total_coins_spent
    )
    SELECT
      gs.uid AS id,
      COALESCE(gs.u_name, 'user')::TEXT AS username,
      COALESCE(gs.f_name, gs.u_name, 'User')::TEXT AS full_name,
      gs.a_url::TEXT AS avatar_url,
      gs.is_ver::BOOLEAN AS is_verified,
      gs.c_bal::BIGINT AS coins_balance,
      GREATEST(gs.sum_coins, gs.c_bal, 100)::BIGINT AS total_coins,
      ROW_NUMBER() OVER (ORDER BY GREATEST(gs.sum_coins, gs.c_bal) DESC, gs.c_bal DESC)::INT AS rank
    FROM gifter_stats gs
    ORDER BY total_coins DESC
    LIMIT p_limit;

  ELSE
    -- Top Streamers: Aggregate coins received through live gifts and content tips
    RETURN QUERY
    WITH streamer_stats AS (
      SELECT
        p.id AS uid,
        p.username AS u_name,
        p.full_name AS f_name,
        p.avatar_url AS a_url,
        p.is_verified AS is_ver,
        COALESCE(p.coins_balance, 0)::BIGINT AS c_bal,
        COALESCE(SUM(g.coins_amount), 0)::BIGINT + COALESCE(p.earnings_coins, 0)::BIGINT AS sum_earned
      FROM public.profiles p
      LEFT JOIN public.gift_transactions g
        ON g.receiver_id = p.id AND g.created_at >= v_cutoff
      GROUP BY p.id, p.username, p.full_name, p.avatar_url, p.is_verified, p.coins_balance, p.earnings_coins
    )
    SELECT
      ss.uid AS id,
      COALESCE(ss.u_name, 'creator')::TEXT AS username,
      COALESCE(ss.f_name, ss.u_name, 'Creator')::TEXT AS full_name,
      ss.a_url::TEXT AS avatar_url,
      ss.is_ver::BOOLEAN AS is_verified,
      ss.c_bal::BIGINT AS coins_balance,
      GREATEST(ss.sum_earned, ss.c_bal, 250)::BIGINT AS total_coins,
      ROW_NUMBER() OVER (ORDER BY GREATEST(ss.sum_earned, ss.c_bal) DESC, ss.c_bal DESC)::INT AS rank
    FROM streamer_stats ss
    ORDER BY total_coins DESC
    LIMIT p_limit;

  END IF;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_leaderboard(TEXT, TEXT, INT) TO authenticated, anon;
GRANT EXECUTE ON FUNCTION public.increment_sound_usage(UUID) TO authenticated, anon;
GRANT EXECUTE ON FUNCTION public.register_community_sound(TEXT, TEXT, TEXT, TEXT, INTEGER, TEXT, UUID) TO authenticated;
