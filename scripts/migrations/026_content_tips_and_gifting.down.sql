-- 026_content_tips_and_gifting.down.sql
DROP FUNCTION IF EXISTS public.send_content_tip(UUID, INTEGER, UUID, UUID);
DROP TABLE IF EXISTS public.content_tips;
