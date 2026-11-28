-- 026_content_tips_and_gifting.up.sql
-- Create content_tips table for Posts & Reels Tipping with atomic transaction RPC

CREATE TABLE IF NOT EXISTS public.content_tips (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  sender_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  receiver_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  coins INTEGER NOT NULL CHECK (coins > 0),
  creator_coins INTEGER NOT NULL CHECK (creator_coins > 0),
  gross_usd NUMERIC(10, 4) NOT NULL,
  creator_usd NUMERIC(10, 4) NOT NULL,
  platform_usd NUMERIC(10, 4) NOT NULL,
  post_id UUID,
  reel_id UUID,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Indexes for lightning-fast queries by post, reel, and receiver
CREATE INDEX IF NOT EXISTS idx_content_tips_post_id ON public.content_tips(post_id);
CREATE INDEX IF NOT EXISTS idx_content_tips_reel_id ON public.content_tips(reel_id);
CREATE INDEX IF NOT EXISTS idx_content_tips_receiver ON public.content_tips(receiver_id);
CREATE INDEX IF NOT EXISTS idx_content_tips_sender ON public.content_tips(sender_id);
CREATE INDEX IF NOT EXISTS idx_content_tips_created_at ON public.content_tips(created_at DESC);

-- Enable RLS
ALTER TABLE public.content_tips ENABLE ROW LEVEL SECURITY;

-- Everyone can view tips on posts and reels (transparent supporters leaderboard like comments)
DROP POLICY IF EXISTS "Public can view content tips" ON public.content_tips;
CREATE POLICY "Public can view content tips"
  ON public.content_tips
  FOR SELECT
  TO authenticated
  USING (true);

-- Authenticated users can insert their own tip records
DROP POLICY IF EXISTS "Users can insert own content tips" ON public.content_tips;
CREATE POLICY "Users can insert own content tips"
  ON public.content_tips
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = sender_id);

-- Atomic RPC: send_content_tip
-- Automatically enforces TikTok 40/60 split, deducts sender, credits creator, logs tip, and creates notification
CREATE OR REPLACE FUNCTION public.send_content_tip(
  p_receiver_id UUID,
  p_coins INTEGER,
  p_post_id UUID DEFAULT NULL,
  p_reel_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_sender_id UUID;
  v_sender_coins BIGINT;
  v_creator_coins INTEGER;
  v_gross_usd NUMERIC(10, 4);
  v_creator_usd NUMERIC(10, 4);
  v_platform_usd NUMERIC(10, 4);
  v_tip_id UUID;
  v_new_sender_balance BIGINT;
BEGIN
  -- Authenticate caller
  v_sender_id := auth.uid();
  IF v_sender_id IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'UNAUTHORIZED: Please sign in to tip.');
  END IF;

  IF v_sender_id = p_receiver_id THEN
    RETURN jsonb_build_object('success', false, 'error', 'SELF_TIP_PROHIBITED: You cannot tip your own content.');
  END IF;

  IF p_coins <= 0 THEN
    RETURN jsonb_build_object('success', false, 'error', 'INVALID_AMOUNT: Tip amount must be greater than zero.');
  END IF;

  -- Verify sender has enough coins (lock sender row)
  SELECT coins_balance INTO v_sender_coins
  FROM public.profiles
  WHERE id = v_sender_id
  FOR UPDATE;

  IF v_sender_coins IS NULL OR v_sender_coins < p_coins THEN
    RETURN jsonb_build_object(
      'success', false, 
      'error', 'INSUFFICIENT_COINS', 
      'current_balance', COALESCE(v_sender_coins, 0),
      'required', p_coins
    );
  END IF;

  -- 40% Creator / 60% Platform revenue accounting (1 coin = $0.014142857 USD)
  v_gross_usd := ROUND((p_coins::NUMERIC * 0.014142857), 4);
  v_creator_usd := ROUND((v_gross_usd * 0.40), 4);
  v_platform_usd := v_gross_usd - v_creator_usd;
  v_creator_coins := GREATEST(1, FLOOR(p_coins::NUMERIC * 0.40)::INTEGER);

  -- 1. Deduct from sender
  UPDATE public.profiles
  SET
    coins_balance = coins_balance - p_coins,
    total_coins_spent = COALESCE(total_coins_spent, 0) + p_coins,
    updated_at = NOW()
  WHERE id = v_sender_id
  RETURNING coins_balance INTO v_new_sender_balance;

  -- 2. Credit to creator: 40% coins & USD earnings
  UPDATE public.profiles
  SET
    coins_balance = COALESCE(coins_balance, 0) + v_creator_coins,
    earnings_usd = COALESCE(earnings_usd, 0.00) + v_creator_usd,
    earnings_coins = COALESCE(earnings_coins, 0) + v_creator_coins,
    updated_at = NOW()
  WHERE id = p_receiver_id;

  -- 3. Log to content_tips table
  INSERT INTO public.content_tips (
    sender_id,
    receiver_id,
    coins,
    creator_coins,
    gross_usd,
    creator_usd,
    platform_usd,
    post_id,
    reel_id
  ) VALUES (
    v_sender_id,
    p_receiver_id,
    p_coins,
    v_creator_coins,
    v_gross_usd,
    v_creator_usd,
    v_platform_usd,
    p_post_id,
    p_reel_id
  ) RETURNING id INTO v_tip_id;

  -- 4. Send notification to creator
  BEGIN
    INSERT INTO public.user_notifications (
      user_id,
      sender_id,
      title,
      message,
      notification_type,
      link_url
    ) VALUES (
      p_receiver_id,
      v_sender_id,
      '🪙 New Tip Received!',
      'Sent you a tip of ' || p_coins || ' Coins! (+' || v_creator_coins || ' Coins added to your balance)',
      'coin_tip',
      COALESCE('/reel/' || p_reel_id::TEXT, '/post/' || p_post_id::TEXT)
    );
  EXCEPTION WHEN OTHERS THEN
    -- Fallback silently if user_notifications has different constraints
  END;

  RETURN jsonb_build_object(
    'success', true,
    'tip_id', v_tip_id,
    'coins_sent', p_coins,
    'creator_received_coins', v_creator_coins,
    'new_sender_balance', v_new_sender_balance
  );
END;
$$;
