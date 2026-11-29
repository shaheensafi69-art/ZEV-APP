-- MIGRATION 028 DOWN
DROP FUNCTION IF EXISTS public.respond_live_stage_request(UUID, UUID, TEXT);
DROP FUNCTION IF EXISTS public.request_live_stage(UUID, TEXT, TEXT);
DROP TABLE IF EXISTS public.live_stage_requests CASCADE;
ALTER TABLE public.live_streams DROP COLUMN IF EXISTS total_coins;
