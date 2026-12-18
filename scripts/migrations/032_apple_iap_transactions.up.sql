-- 032_apple_iap_transactions.up.sql
-- Stores verified Apple StoreKit In-App Purchase transactions idempotently and credits user coins_balance.

CREATE TABLE IF NOT EXISTS public.apple_iap_transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  transaction_id TEXT NOT NULL UNIQUE,
  product_id TEXT NOT NULL,
  package_id TEXT REFERENCES public.coin_packages(id),
  coins_credited INTEGER NOT NULL CHECK (coins_credited > 0),
  receipt_data TEXT,
  status TEXT NOT NULL DEFAULT 'completed',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_apple_iap_user
  ON public.apple_iap_transactions(user_id, created_at DESC);

ALTER TABLE public.apple_iap_transactions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own Apple IAP transactions" ON public.apple_iap_transactions;
CREATE POLICY "Users can view own Apple IAP transactions"
  ON public.apple_iap_transactions
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

CREATE OR REPLACE FUNCTION public.credit_apple_iap_coins(
  p_transaction_id TEXT,
  p_product_id TEXT,
  p_package_key TEXT DEFAULT NULL,
  p_receipt_data TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id UUID;
  v_pkg_id TEXT;
  v_coins INTEGER;
  v_new_balance BIGINT;
BEGIN
  v_user_id := auth.uid();
  IF v_user_id IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'UNAUTHORIZED');
  END IF;

  IF p_transaction_id IS NULL OR btrim(p_transaction_id) = '' THEN
    RETURN jsonb_build_object('success', false, 'error', 'INVALID_TRANSACTION_ID');
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.apple_iap_transactions
    WHERE transaction_id = btrim(p_transaction_id)
  ) THEN
    SELECT coins_balance INTO v_new_balance FROM public.profiles WHERE id = v_user_id;
    RETURN jsonb_build_object(
      'success', true,
      'already_processed', true,
      'coins_balance', COALESCE(v_new_balance, 0)
    );
  END IF;

  v_pkg_id := COALESCE(
    nullif(btrim(p_package_key), ''),
    regexp_replace(COALESCE(p_product_id, ''), '^com\.zevapp\.coins\.', '')
  );

  SELECT id, coins INTO v_pkg_id, v_coins
  FROM public.coin_packages
  WHERE id = v_pkg_id AND is_active = TRUE
  LIMIT 1;

  IF v_coins IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'UNKNOWN_PRODUCT');
  END IF;

  INSERT INTO public.apple_iap_transactions (
    user_id,
    transaction_id,
    product_id,
    package_id,
    coins_credited,
    receipt_data,
    status
  ) VALUES (
    v_user_id,
    btrim(p_transaction_id),
    btrim(p_product_id),
    v_pkg_id,
    v_coins,
    p_receipt_data,
    'completed'
  );

  UPDATE public.profiles
  SET
    coins_balance = COALESCE(coins_balance, 0) + v_coins,
    total_coins_purchased = COALESCE(total_coins_purchased, 0) + v_coins,
    updated_at = NOW()
  WHERE id = v_user_id
  RETURNING coins_balance INTO v_new_balance;

  RETURN jsonb_build_object(
    'success', true,
    'coins_credited', v_coins,
    'coins_balance', COALESCE(v_new_balance, 0)
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.credit_apple_iap_coins(TEXT, TEXT, TEXT, TEXT) TO authenticated;
