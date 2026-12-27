-- ZEV Roadmap Migration: Live Support Chat, Message Idempotency, and Ledger Hardening
-- Backward-compatible, idempotent migration.

-- 1. Live Support Chat tables (zev-app, zev-pay, zev_admin + Telegram Support Bot)
CREATE TABLE IF NOT EXISTS public.support_conversations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  guest_name text,
  guest_email text,
  source text NOT NULL DEFAULT 'app', -- 'app' | 'pay' | 'web'
  status text NOT NULL DEFAULT 'open', -- 'open' | 'pending' | 'resolved' | 'closed'
  subject text NOT NULL DEFAULT 'Live Support',
  last_message_preview text,
  last_sender_type text DEFAULT 'user', -- 'user' | 'admin' | 'system'
  unread_admin_count integer NOT NULL DEFAULT 0,
  unread_user_count integer NOT NULL DEFAULT 0,
  assigned_admin text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_support_conversations_user
  ON public.support_conversations (user_id, updated_at DESC);

CREATE INDEX IF NOT EXISTS idx_support_conversations_status_updated
  ON public.support_conversations (status, updated_at DESC);

CREATE TABLE IF NOT EXISTS public.support_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  conversation_id uuid NOT NULL REFERENCES public.support_conversations(id) ON DELETE CASCADE,
  sender_type text NOT NULL DEFAULT 'user', -- 'user' | 'admin' | 'system'
  sender_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  sender_name text,
  content text NOT NULL,
  client_message_id text,
  is_read boolean NOT NULL DEFAULT false,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_support_messages_conv_created
  ON public.support_messages (conversation_id, created_at ASC);

CREATE UNIQUE INDEX IF NOT EXISTS idx_support_messages_client_id
  ON public.support_messages (conversation_id, sender_type, client_message_id)
  WHERE client_message_id IS NOT NULL;

ALTER TABLE public.support_conversations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.support_messages ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='support_conversations' AND policyname='support_conv_owner_select'
  ) THEN
    CREATE POLICY support_conv_owner_select ON public.support_conversations
      FOR SELECT USING (auth.uid() = user_id);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='support_conversations' AND policyname='support_conv_owner_insert'
  ) THEN
    CREATE POLICY support_conv_owner_insert ON public.support_conversations
      FOR INSERT WITH CHECK (auth.uid() = user_id);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='support_conversations' AND policyname='support_conv_owner_update'
  ) THEN
    CREATE POLICY support_conv_owner_update ON public.support_conversations
      FOR UPDATE USING (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='support_messages' AND policyname='support_msg_owner_select'
  ) THEN
    CREATE POLICY support_msg_owner_select ON public.support_messages
      FOR SELECT USING (
        EXISTS (
          SELECT 1 FROM public.support_conversations sc
          WHERE sc.id = conversation_id AND sc.user_id = auth.uid()
        )
      );
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='support_messages' AND policyname='support_msg_owner_insert'
  ) THEN
    CREATE POLICY support_msg_owner_insert ON public.support_messages
      FOR INSERT WITH CHECK (
        sender_type = 'user' AND
        EXISTS (
          SELECT 1 FROM public.support_conversations sc
          WHERE sc.id = conversation_id AND sc.user_id = auth.uid()
        )
      );
  END IF;
END $$;

-- Enable Realtime for support chat
DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.support_conversations;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.support_messages;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- 2. Chat Message Idempotency for direct_messages
ALTER TABLE IF EXISTS public.direct_messages
  ADD COLUMN IF NOT EXISTS client_message_id text;

CREATE UNIQUE INDEX IF NOT EXISTS idx_direct_messages_idempotency
  ON public.direct_messages (conversation_id, sender_id, client_message_id)
  WHERE client_message_id IS NOT NULL;

-- 3. Coin Purchases environment & global provider+tx uniqueness
ALTER TABLE IF EXISTS public.coin_purchases
  ADD COLUMN IF NOT EXISTS environment text NOT NULL DEFAULT 'production';

CREATE UNIQUE INDEX IF NOT EXISTS idx_coin_purchases_env_provider_tx
  ON public.coin_purchases (environment, payment_gateway, provider_tx_id)
  WHERE payment_status = 'completed' AND provider_tx_id IS NOT NULL;
