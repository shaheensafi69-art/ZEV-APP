-- Migration 030: Chat Customizations - Wallpaper Sync, Archives, and Server-Side Scheduled Message Dispatch
-- Created for synchronized chat wallpapers, archive conversations, and reliable scheduled message delivery.

-- 1. Synchronized Chat Wallpaper per conversation
ALTER TABLE public.conversations ADD COLUMN IF NOT EXISTS wallpaper_url text;

-- 2. Conversation Archives per user
CREATE TABLE IF NOT EXISTS public.conversation_archives (
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    conversation_id UUID NOT NULL REFERENCES public.conversations(id) ON DELETE CASCADE,
    archived_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, conversation_id)
);

CREATE INDEX IF NOT EXISTS idx_conversation_archives_user ON public.conversation_archives(user_id);

ALTER TABLE public.conversation_archives ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'conversation_archives' AND policyname = 'Users can view their own archives') THEN
        CREATE POLICY "Users can view their own archives" ON public.conversation_archives
            FOR SELECT USING (auth.uid() = user_id);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'conversation_archives' AND policyname = 'Users can insert their own archives') THEN
        CREATE POLICY "Users can insert their own archives" ON public.conversation_archives
            FOR INSERT WITH CHECK (auth.uid() = user_id);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'conversation_archives' AND policyname = 'Users can delete their own archives') THEN
        CREATE POLICY "Users can delete their own archives" ON public.conversation_archives
            FOR DELETE USING (auth.uid() = user_id);
    END IF;
END
$$;

-- 3. Scheduled Messages for automated background dispatch
CREATE TABLE IF NOT EXISTS public.scheduled_messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    conversation_id UUID NOT NULL REFERENCES public.conversations(id) ON DELETE CASCADE,
    sender_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    receiver_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    is_group BOOLEAN NOT NULL DEFAULT false,
    message_text TEXT NOT NULL DEFAULT '',
    message_type TEXT NOT NULL DEFAULT 'text',
    attachment_url TEXT,
    attachment_type TEXT,
    file_name TEXT,
    file_size BIGINT,
    mime_type TEXT,
    reply_to_message_id UUID,
    scheduled_at TIMESTAMPTZ NOT NULL,
    is_dispatched BOOLEAN NOT NULL DEFAULT false,
    dispatched_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_scheduled_messages_due
    ON public.scheduled_messages(scheduled_at, is_dispatched);

ALTER TABLE public.scheduled_messages ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'scheduled_messages' AND policyname = 'Users can view their own scheduled messages') THEN
        CREATE POLICY "Users can view their own scheduled messages" ON public.scheduled_messages
            FOR SELECT USING (auth.uid() = sender_id);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'scheduled_messages' AND policyname = 'Users can insert their own scheduled messages') THEN
        CREATE POLICY "Users can insert their own scheduled messages" ON public.scheduled_messages
            FOR INSERT WITH CHECK (auth.uid() = sender_id);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'scheduled_messages' AND policyname = 'Users can update their own scheduled messages') THEN
        CREATE POLICY "Users can update their own scheduled messages" ON public.scheduled_messages
            FOR UPDATE USING (auth.uid() = sender_id) WITH CHECK (auth.uid() = sender_id);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'scheduled_messages' AND policyname = 'Users can delete their own scheduled messages') THEN
        CREATE POLICY "Users can delete their own scheduled messages" ON public.scheduled_messages
            FOR DELETE USING (auth.uid() = sender_id);
    END IF;
END
$$;

-- 4. Server-Side Dispatch Function
CREATE OR REPLACE FUNCTION public.dispatch_due_scheduled_messages()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_count INTEGER := 0;
    r RECORD;
BEGIN
    FOR r IN
        SELECT * FROM public.scheduled_messages
        WHERE is_dispatched = false
          AND scheduled_at <= NOW()
        ORDER BY scheduled_at ASC
        LIMIT 50
        FOR UPDATE SKIP LOCKED
    LOOP
        INSERT INTO public.direct_messages (
            conversation_id,
            sender_id,
            receiver_id,
            message_text,
            message_type,
            attachment_url,
            attachment_type,
            file_name,
            file_size,
            mime_type,
            reply_to_message_id,
            is_delivered,
            is_read,
            created_at
        ) VALUES (
            r.conversation_id,
            r.sender_id,
            r.receiver_id,
            r.message_text,
            r.message_type,
            r.attachment_url,
            r.attachment_type,
            r.file_name,
            r.file_size,
            r.mime_type,
            r.reply_to_message_id,
            r.is_group,
            false,
            NOW()
        );

        UPDATE public.conversations
        SET last_message_text = r.message_text,
            last_message_type = r.message_type,
            last_sender_id = r.sender_id,
            last_message_at = NOW(),
            updated_at = NOW()
        WHERE id = r.conversation_id;

        UPDATE public.scheduled_messages
        SET is_dispatched = true,
            dispatched_at = NOW()
        WHERE id = r.id;

        v_count := v_count + 1;
    END LOOP;

    RETURN v_count;
END;
$$;

-- 5. Enable pg_cron periodic dispatch if extension is active
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
        PERFORM cron.schedule(
            'dispatch_scheduled_chat_messages',
            '* * * * *',
            'SELECT public.dispatch_due_scheduled_messages();'
        );
    END IF;
EXCEPTION WHEN OTHERS THEN
    NULL;
END
$$;
