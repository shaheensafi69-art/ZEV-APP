-- Migration 030 Down: Revert chat customizations
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
        PERFORM cron.unschedule('dispatch_scheduled_chat_messages');
    END IF;
EXCEPTION WHEN OTHERS THEN
    NULL;
END
$$;

DROP FUNCTION IF EXISTS public.dispatch_due_scheduled_messages();
DROP TABLE IF EXISTS public.scheduled_messages;
DROP TABLE IF EXISTS public.conversation_archives;
ALTER TABLE public.conversations DROP COLUMN IF EXISTS wallpaper_url;
