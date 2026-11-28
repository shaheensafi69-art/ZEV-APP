-- 025_secure_payout_cancellation_and_rls.down.sql
DROP FUNCTION IF EXISTS public.cancel_payout_request(UUID);
DROP POLICY IF EXISTS "Users can update own pending payout requests" ON public.payout_requests;
