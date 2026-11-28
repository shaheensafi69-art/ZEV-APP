-- 025_secure_payout_cancellation_and_rls.up.sql
-- Fix payout request RLS update permissions and add atomic cancellation RPC

-- 1. Add RLS UPDATE policy so authenticated users can cancel their own pending/processing requests
DROP POLICY IF EXISTS "Users can update own pending payout requests" ON public.payout_requests;
CREATE POLICY "Users can update own pending payout requests"
  ON public.payout_requests
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id AND status IN ('pending', 'processing'))
  WITH CHECK (auth.uid() = user_id);

-- 2. Create atomic stored procedure for user-initiated payout cancellation and coin refund
CREATE OR REPLACE FUNCTION public.cancel_payout_request(p_request_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id UUID;
  v_req RECORD;
  v_coins_to_refund BIGINT;
  v_amount_usd NUMERIC(10, 2);
  v_new_coins BIGINT;
  v_new_usd NUMERIC(10, 2);
BEGIN
  -- Verify authentication
  v_user_id := auth.uid();
  IF v_user_id IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'UNAUTHORIZED: User must be signed in.');
  END IF;

  -- Lock payout request row to prevent race conditions and double refunds
  SELECT id, user_id, status, coins_deducted, amount_usd
  INTO v_req
  FROM public.payout_requests
  WHERE id = p_request_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'error', 'PAYOUT_NOT_FOUND: Payout request not found.');
  END IF;

  -- Verify ownership
  IF v_req.user_id <> v_user_id THEN
    RETURN jsonb_build_object('success', false, 'error', 'FORBIDDEN: You do not own this payout request.');
  END IF;

  -- Verify request is still in cancellable state
  IF v_req.status NOT IN ('pending', 'processing') THEN
    RETURN jsonb_build_object(
      'success', false, 
      'error', 'CANNOT_CANCEL: Request is already ' || v_req.status || ' and cannot be cancelled or refunded again.'
    );
  END IF;

  v_coins_to_refund := COALESCE(v_req.coins_deducted, ROUND((v_req.amount_usd / 0.014142857)::NUMERIC));
  v_amount_usd := COALESCE(v_req.amount_usd, 0.00);

  -- 1. Mark request as rejected with cancellation note
  UPDATE public.payout_requests
  SET
    status = 'rejected',
    admin_notes = COALESCE(admin_notes || E'\n', '') || 'Cancelled by user at ' || NOW()::TEXT,
    processed_at = NOW()
  WHERE id = p_request_id;

  -- 2. Atomically refund coins and USD back to profiles
  UPDATE public.profiles
  SET
    coins_balance = COALESCE(coins_balance, 0) + v_coins_to_refund,
    earnings_usd = COALESCE(earnings_usd, 0.00) + v_amount_usd,
    updated_at = NOW()
  WHERE id = v_user_id
  RETURNING coins_balance, earnings_usd INTO v_new_coins, v_new_usd;

  -- 3. Return updated balances
  RETURN jsonb_build_object(
    'success', true,
    'message', 'Payout request cancelled and refunded successfully.',
    'refunded_coins', v_coins_to_refund,
    'refunded_usd', v_amount_usd,
    'new_coins_balance', v_new_coins,
    'new_earnings_usd', v_new_usd
  );
END;
$$;
