-- 032_apple_iap_transactions.down.sql
DROP FUNCTION IF EXISTS public.credit_apple_iap_coins(TEXT, TEXT, TEXT, TEXT);
DROP TABLE IF EXISTS public.apple_iap_transactions;
