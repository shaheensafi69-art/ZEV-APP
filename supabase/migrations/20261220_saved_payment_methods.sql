-- PCI-Compliant Saved Payment Methods (tokenized Stripe PaymentMethod IDs only; NEVER raw PAN/CVV)

ALTER TABLE IF EXISTS public.profiles
  ADD COLUMN IF NOT EXISTS stripe_customer_id text;

CREATE TABLE IF NOT EXISTS public.saved_payment_methods (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  stripe_customer_id text NOT NULL,
  stripe_payment_method_id text NOT NULL UNIQUE,
  brand text NOT NULL DEFAULT 'card',
  last4 text NOT NULL,
  exp_month integer NOT NULL,
  exp_year integer NOT NULL,
  is_default boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_saved_payment_methods_user
  ON public.saved_payment_methods (user_id, created_at DESC);

ALTER TABLE public.saved_payment_methods ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'saved_payment_methods' AND policyname = 'saved_pm_owner_select'
  ) THEN
    CREATE POLICY saved_pm_owner_select
      ON public.saved_payment_methods
      FOR SELECT
      USING (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'saved_payment_methods' AND policyname = 'saved_pm_owner_delete'
  ) THEN
    CREATE POLICY saved_pm_owner_delete
      ON public.saved_payment_methods
      FOR DELETE
      USING (auth.uid() = user_id);
  END IF;
END $$;
