-- 027_leaderboard_and_sounds_library.down.sql
DROP FUNCTION IF EXISTS public.register_community_sound(TEXT, TEXT, TEXT, TEXT, INTEGER, TEXT, UUID);
DROP FUNCTION IF EXISTS public.increment_sound_usage(UUID);
DROP FUNCTION IF EXISTS public.get_leaderboard(TEXT, TEXT, INT);
DROP TABLE IF EXISTS public.sounds_library CASCADE;
