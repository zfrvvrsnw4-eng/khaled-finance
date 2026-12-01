-- Explicitly document fail-closed access for private reversal records.
drop policy if exists project_cash_opening_balance_reversals_deny_client_access on private.project_cash_opening_balance_reversals;
create policy project_cash_opening_balance_reversals_deny_client_access
on private.project_cash_opening_balance_reversals
for all to anon, authenticated
using (false) with check (false);