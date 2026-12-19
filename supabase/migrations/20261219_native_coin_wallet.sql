-- ZEV Native Coin Wallet & Intelligent Payment Ecosystem
-- Backward-compatible migration: safely extends existing tables, enforces strict triggers,
-- and locks down all coin mutation functions to service_role only.

-- 1. Extend coin_packages with EUR base price, bonus, currency, and store product mappings
ALTER TABLE IF EXISTS public.coin_packages
  ADD COLUMN IF NOT EXISTS eur_price numeric(10, 2),
  ADD COLUMN IF NOT EXISTS bonus_coins integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS currency text NOT NULL DEFAULT 'USD',
  ADD COLUMN IF NOT EXISTS apple_product_id text,
  ADD COLUMN IF NOT EXISTS google_product_id text,
  ADD COLUMN IF NOT EXISTS platform_availability text[] NOT NULL DEFAULT ARRAY['ios', 'android', 'web'];

-- Backfill eur_price from usd_price if not set
UPDATE public.coin_packages
SET eur_price = ROUND((usd_price / 1.085)::numeric, 2)
WHERE eur_price IS NULL AND usd_price IS NOT NULL;

-- 2. Extend profiles with detected region/currency & pending/reserved creator earnings visibility
ALTER TABLE IF EXISTS public.profiles
  ADD COLUMN IF NOT EXISTS country_code text,
  ADD COLUMN IF NOT EXISTS preferred_currency text DEFAULT 'EUR',
  ADD COLUMN IF NOT EXISTS pending_earnings_usd numeric(12, 2) NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS reserved_payout_usd numeric(12, 2) NOT NULL DEFAULT 0;

-- 3. STRICT FINANCIAL GUARD TRIGGER on public.profiles:
-- Prevents any authenticated client from modifying coins_balance or earnings columns directly!
CREATE OR REPLACE FUNCTION public.protect_profile_financial_columns()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_jwt_role text := coalesce(nullif(current_setting('request.jwt.claim.role', true), ''), '');
BEGIN
  -- Allow superuser / postgres / SECURITY DEFINER / service_role
  IF current_user IN ('postgres', 'supabase_admin', 'service_role') OR v_jwt_role = 'service_role' THEN
    RETURN NEW;
  END IF;

  -- Block direct client tampering with financial columns
  IF NEW.coins_balance IS DISTINCT FROM OLD.coins_balance
     OR NEW.earnings_usd IS DISTINCT FROM OLD.earnings_usd
     OR NEW.earnings_coins IS DISTINCT FROM OLD.earnings_coins
     OR NEW.pending_earnings_usd IS DISTINCT FROM OLD.pending_earnings_usd
     OR NEW.reserved_payout_usd IS DISTINCT FROM OLD.reserved_payout_usd THEN
    RAISE EXCEPTION 'Direct modification of financial wallet balances is strictly prohibited.';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_profile_financial_columns ON public.profiles;
CREATE TRIGGER trg_protect_profile_financial_columns
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.protect_profile_financial_columns();

-- 4. Extend coin_purchases with package tracking, currency, and unique completed order index
ALTER TABLE IF EXISTS public.coin_purchases
  ADD COLUMN IF NOT EXISTS package_id text,
  ADD COLUMN IF NOT EXISTS currency text NOT NULL DEFAULT 'USD',
  ADD COLUMN IF NOT EXISTS provider_tx_id text;

-- Prevent duplicate completed credits for the same order_id or provider_tx_id
CREATE UNIQUE INDEX IF NOT EXISTS idx_coin_purchases_unique_completed_order
  ON public.coin_purchases (order_id)
  WHERE payment_status = 'completed' AND order_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_coin_purchases_unique_completed_provider_tx
  ON public.coin_purchases (provider_tx_id)
  WHERE payment_status = 'completed' AND provider_tx_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_coin_purchases_user_created
  ON public.coin_purchases (user_id, created_at DESC);

-- 5. RLS Policies (Read-only for clients; mutations strictly via service_role)
ALTER TABLE IF EXISTS public.coin_packages ENABLE ROW LEVEL SECURITY;
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'coin_packages' AND policyname = 'coin_packages_public_read'
  ) THEN
    CREATE POLICY coin_packages_public_read
      ON public.coin_packages
      FOR SELECT
      USING (is_active = true);
  END IF;
END $$;

ALTER TABLE IF EXISTS public.coin_purchases ENABLE ROW LEVEL SECURITY;
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'coin_purchases' AND policyname = 'coin_purchases_owner_read'
  ) THEN
    CREATE POLICY coin_purchases_owner_read
      ON public.coin_purchases
      FOR SELECT
      USING (auth.uid() = user_id OR auth.uid() = buyer_user_id);
  END IF;
END $$;

-- 6. Server-Only Idempotent Store IAP Credit Function (ONLY service_role can execute!)
CREATE OR REPLACE FUNCTION public.credit_store_iap_coins(
  p_user_id uuid,
  p_transaction_id text,
  p_product_id text,
  p_package_key text,
  p_gateway text DEFAULT 'Google Play',
  p_metadata jsonb DEFAULT '{}'::jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_pkg record;
  v_total_coins integer := 0;
  v_new_balance integer := 0;
  v_existing_id uuid;
BEGIN
  IF p_user_id IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'User ID is required');
  END IF;

  IF p_transaction_id IS NULL OR length(trim(p_transaction_id)) = 0 THEN
    RETURN jsonb_build_object('success', false, 'error', 'Transaction ID is required');
  END IF;

  -- Idempotency check (checks both order_id and provider_tx_id)
  SELECT id INTO v_existing_id
  FROM public.coin_purchases
  WHERE payment_status = 'completed'
    AND (order_id = p_transaction_id OR provider_tx_id = p_transaction_id)
  LIMIT 1;

  IF v_existing_id IS NOT NULL THEN
    RETURN jsonb_build_object('success', true, 'already_processed', true);
  END IF;

  -- Resolve authoritative active package from DB
  SELECT id, coins, COALESCE(bonus_coins, 0) AS bonus_coins, usd_price, COALESCE(currency, 'USD') AS currency
  INTO v_pkg
  FROM public.coin_packages
  WHERE is_active = true
    AND (
      id = p_package_key
      OR apple_product_id = p_product_id
      OR google_product_id = p_product_id
      OR ('com.zevapp.coins.' || id) = p_product_id
    )
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'error', 'Matching active coin package not found');
  END IF;

  v_total_coins := v_pkg.coins + v_pkg.bonus_coins;

  UPDATE public.profiles
  SET coins_balance = COALESCE(coins_balance, 0) + v_total_coins
  WHERE id = p_user_id
  RETURNING coins_balance INTO v_new_balance;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'error', 'User profile not found');
  END IF;

  INSERT INTO public.coin_purchases (
    user_id, buyer_user_id, package_id, coins_amount, usd_amount, currency,
    payment_gateway, payment_status, order_id, provider_tx_id, metadata
  ) VALUES (
    p_user_id, p_user_id, v_pkg.id, v_total_coins, v_pkg.usd_price, v_pkg.currency,
    p_gateway, 'completed', p_transaction_id, p_transaction_id,
    coalesce(p_metadata, '{}'::jsonb) || jsonb_build_object('product_id', p_product_id, 'package_key', p_package_key)
  );

  RETURN jsonb_build_object(
    'success', true,
    'coins_credited', v_total_coins,
    'new_balance', v_new_balance
  );
END;
$$;

-- Strictly revoke public/client execution so nobody can mint free coins from the client!
REVOKE ALL ON FUNCTION public.credit_store_iap_coins(uuid, text, text, text, text, jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.credit_store_iap_coins(uuid, text, text, text, text, jsonb) TO service_role;
