-- =========================================================================
-- MIGRATION 028: LIVE STAGE REQUESTS, CO-HOST BROADCASTING & STREAM COINS
-- =========================================================================

-- 1. Add total_coins tracking to public.live_streams
ALTER TABLE public.live_streams
  ADD COLUMN IF NOT EXISTS total_coins BIGINT NOT NULL DEFAULT 0;

CREATE INDEX IF NOT EXISTS idx_live_streams_total_coins ON public.live_streams(total_coins DESC);

-- 2. Create public.live_stage_requests table for reliable stage join requests
CREATE TABLE IF NOT EXISTS public.live_stage_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  stream_id UUID NOT NULL REFERENCES public.live_streams(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  username TEXT NOT NULL DEFAULT '',
  avatar_url TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'rejected', 'kicked', 'left')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
  CONSTRAINT uq_stream_user_stage UNIQUE (stream_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_live_stage_req_stream ON public.live_stage_requests(stream_id, status);
CREATE INDEX IF NOT EXISTS idx_live_stage_req_user ON public.live_stage_requests(user_id);

ALTER TABLE public.live_stage_requests ENABLE ROW LEVEL SECURITY;

-- RLS Policies
DROP POLICY IF EXISTS "Public can view live stage requests" ON public.live_stage_requests;
CREATE POLICY "Public can view live stage requests"
  ON public.live_stage_requests FOR SELECT
  USING (true);

DROP POLICY IF EXISTS "Authenticated users can insert own stage request" ON public.live_stage_requests;
CREATE POLICY "Authenticated users can insert own stage request"
  ON public.live_stage_requests FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users or host can update stage request" ON public.live_stage_requests;
CREATE POLICY "Users or host can update stage request"
  ON public.live_stage_requests FOR UPDATE
  TO authenticated
  USING (
    auth.uid() = user_id OR
    EXISTS (
      SELECT 1 FROM public.live_streams ls
      WHERE ls.id = live_stage_requests.stream_id AND ls.host_id = auth.uid()
    )
  )
  WITH CHECK (
    auth.uid() = user_id OR
    EXISTS (
      SELECT 1 FROM public.live_streams ls
      WHERE ls.id = live_stage_requests.stream_id AND ls.host_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "Users or host can delete stage request" ON public.live_stage_requests;
CREATE POLICY "Users or host can delete stage request"
  ON public.live_stage_requests FOR DELETE
  TO authenticated
  USING (
    auth.uid() = user_id OR
    EXISTS (
      SELECT 1 FROM public.live_streams ls
      WHERE ls.id = live_stage_requests.stream_id AND ls.host_id = auth.uid()
    )
  );

-- Enable Supabase Realtime publication
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND tablename = 'live_stage_requests'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.live_stage_requests;
  END IF;
END $$;

-- 3. Atomic RPC: send_live_gift with stream room total_coins increment
CREATE OR REPLACE FUNCTION public.send_live_gift(
  p_receiver_id UUID,
  p_gift_name TEXT,
  p_gift_emoji TEXT,
  p_coins INTEGER,
  p_room_id TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_sender_id UUID;
  v_sender_coins BIGINT;
  v_gross_usd NUMERIC(10, 4);
  v_creator_usd NUMERIC(10, 4);
  v_platform_usd NUMERIC(10, 4);
  v_creator_coins BIGINT;
  v_tx_id UUID;
  v_new_sender_balance BIGINT;
  v_new_receiver_earnings NUMERIC(12, 4);
  v_new_receiver_coins BIGINT;
  v_stream_total_coins BIGINT := 0;
BEGIN
  -- Authenticate caller
  v_sender_id := auth.uid();
  IF v_sender_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED: User must be signed in.';
  END IF;

  IF v_sender_id = p_receiver_id THEN
    RAISE EXCEPTION 'SELF_GIFT_PROHIBITED: Cannot send gifts to yourself.';
  END IF;

  IF p_coins <= 0 THEN
    RAISE EXCEPTION 'INVALID_COIN_AMOUNT: Coins must be greater than zero.';
  END IF;

  -- Verify sender has enough coins (lock sender row)
  SELECT coins_balance INTO v_sender_coins
  FROM public.profiles
  WHERE id = v_sender_id
  FOR UPDATE;

  IF v_sender_coins IS NULL OR v_sender_coins < p_coins THEN
    RAISE EXCEPTION 'INSUFFICIENT_COINS: Balance is %, required %.', COALESCE(v_sender_coins, 0), p_coins;
  END IF;

  -- 40% / 60% Accounting Model (Exact TikTok math):
  -- Base rate: 70 coins = $0.99 USD => 1 coin = $0.0141428 USD
  v_gross_usd := ROUND((p_coins::NUMERIC * 0.0141428), 4);
  v_creator_usd := ROUND((v_gross_usd * 0.40), 4); -- 40% TO CREATOR USD
  v_platform_usd := v_gross_usd - v_creator_usd;     -- 60% TO PLATFORM USD
  v_creator_coins := FLOOR(p_coins::NUMERIC * 0.40)::BIGINT; -- 40% COINS TO CREATOR WALLET

  -- Deduct from sender
  UPDATE public.profiles
  SET
    coins_balance = coins_balance - p_coins,
    total_coins_spent = total_coins_spent + p_coins,
    updated_at = NOW()
  WHERE id = v_sender_id
  RETURNING coins_balance INTO v_new_sender_balance;

  -- Credit to receiver:
  UPDATE public.profiles
  SET
    coins_balance = coins_balance + v_creator_coins,
    earnings_usd = earnings_usd + v_creator_usd,
    earnings_coins = earnings_coins + v_creator_coins,
    updated_at = NOW()
  WHERE id = p_receiver_id
  RETURNING earnings_usd, coins_balance INTO v_new_receiver_earnings, v_new_receiver_coins;

  -- Insert immutable ledger record
  INSERT INTO public.gift_transactions (
    sender_id,
    receiver_id,
    room_id,
    gift_name,
    gift_emoji,
    coins_amount,
    gross_usd,
    creator_usd,
    platform_usd,
    status
  )
  VALUES (
    v_sender_id,
    p_receiver_id,
    p_room_id,
    p_gift_name,
    p_gift_emoji,
    p_coins,
    v_gross_usd,
    v_creator_usd,
    v_platform_usd,
    'completed'
  )
  RETURNING id INTO v_tx_id;

  -- Atomically increment live stream total_coins if room_id is valid UUID
  IF p_room_id IS NOT NULL AND p_room_id ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
    UPDATE public.live_streams
    SET total_coins = COALESCE(total_coins, 0) + p_coins
    WHERE id = p_room_id::UUID
    RETURNING total_coins INTO v_stream_total_coins;
  END IF;

  RETURN jsonb_build_object(
    'success', true,
    'transaction_id', v_tx_id,
    'coins_deducted', p_coins,
    'sender_coins_balance', v_new_sender_balance,
    'creator_coins_credited', v_creator_coins,
    'creator_usd_earned', v_creator_usd,
    'stream_total_coins', v_stream_total_coins
  );
END;
$$;

-- 4. Atomic RPC: request_live_stage
CREATE OR REPLACE FUNCTION public.request_live_stage(
  p_stream_id UUID,
  p_username TEXT DEFAULT '',
  p_avatar_url TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id UUID;
  v_req_id UUID;
  v_host_id UUID;
BEGIN
  v_user_id := auth.uid();
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED: Must be signed in.';
  END IF;

  SELECT host_id INTO v_host_id
  FROM public.live_streams
  WHERE id = p_stream_id AND status = 'live';

  IF v_host_id IS NULL THEN
    RAISE EXCEPTION 'STREAM_NOT_LIVE: Stream is not currently live.';
  END IF;

  IF v_host_id = v_user_id THEN
    RAISE EXCEPTION 'HOST_CANNOT_REQUEST: You are the host of this stream.';
  END IF;

  INSERT INTO public.live_stage_requests (
    stream_id,
    user_id,
    username,
    avatar_url,
    status,
    created_at,
    updated_at
  )
  VALUES (
    p_stream_id,
    v_user_id,
    COALESCE(NULLIF(p_username, ''), 'Viewer'),
    COALESCE(p_avatar_url, ''),
    'pending',
    NOW(),
    NOW()
  )
  ON CONFLICT (stream_id, user_id)
  DO UPDATE SET
    status = 'pending',
    username = EXCLUDED.username,
    avatar_url = EXCLUDED.avatar_url,
    updated_at = NOW()
  RETURNING id INTO v_req_id;

  RETURN jsonb_build_object(
    'success', true,
    'request_id', v_req_id,
    'status', 'pending'
  );
END;
$$;

-- 5. Atomic RPC: respond_live_stage_request (by Host)
CREATE OR REPLACE FUNCTION public.respond_live_stage_request(
  p_stream_id UUID,
  p_target_user_id UUID,
  p_action TEXT -- 'accept', 'reject', 'kick'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_host_id UUID;
  v_new_status TEXT;
BEGIN
  v_host_id := auth.uid();
  IF v_host_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED: Must be signed in.';
  END IF;

  -- Ensure caller is the host of this stream
  IF NOT EXISTS (
    SELECT 1 FROM public.live_streams
    WHERE id = p_stream_id AND host_id = v_host_id
  ) THEN
    RAISE EXCEPTION 'FORBIDDEN: Only the host can manage stage requests.';
  END IF;

  IF p_action = 'accept' THEN
    v_new_status := 'accepted';
  ELSIF p_action = 'reject' THEN
    v_new_status := 'rejected';
  ELSIF p_action = 'kick' THEN
    v_new_status := 'kicked';
  ELSE
    RAISE EXCEPTION 'INVALID_ACTION: Must be accept, reject, or kick.';
  END IF;

  UPDATE public.live_stage_requests
  SET status = v_new_status, updated_at = NOW()
  WHERE stream_id = p_stream_id AND user_id = p_target_user_id;

  RETURN jsonb_build_object(
    'success', true,
    'target_user_id', p_target_user_id,
    'status', v_new_status
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.send_live_gift(UUID, TEXT, TEXT, INTEGER, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_live_stage(UUID, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.respond_live_stage_request(UUID, UUID, TEXT) TO authenticated;
