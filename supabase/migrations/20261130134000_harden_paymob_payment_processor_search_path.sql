begin;
alter function public.process_paymob_subscription_payment(
  uuid, text, text, text, bigint, text, boolean, text
) set search_path = pg_catalog, public, pg_temp;
commit;
