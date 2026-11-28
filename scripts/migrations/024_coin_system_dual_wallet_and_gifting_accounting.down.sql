-- 024_coin_system_dual_wallet_and_gifting_accounting.down.sql
DROP FUNCTION IF EXISTS public.send_live_gift(UUID, TEXT, TEXT, INTEGER, TEXT);
DROP TABLE IF EXISTS public.payout_requests;
DROP TABLE IF EXISTS public.gift_transactions;
DROP TABLE IF EXISTS public.coin_purchases;
DROP TABLE IF EXISTS public.coin_packages;
