ALTER FUNCTION public.protect_posted_journal_entry() SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.protect_posted_journal_lines() SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.validate_party_loss_recovery_link() SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.validate_recovery_total() SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.protect_approved_loss_recovery_link() SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.protect_linked_loss_ledger() SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.get_party_loss_balance(uuid, text, uuid) SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.set_account_normal_balance() SET search_path = pg_catalog, public, pg_temp;

REVOKE ALL ON FUNCTION public.protect_user_profile_role() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.rls_auto_enable() FROM PUBLIC, anon, authenticated;
