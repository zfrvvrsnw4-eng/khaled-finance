-- Grant only the tenant-scoped financial RPCs to authenticated users.
-- Each function body calls private.require_financial_record_org() or
-- private.require_current_organization() before reading or mutating financial records.
-- The internal reverse_transaction_journal helper intentionally remains uncallable by clients.
begin;
revoke all on function public.approve_project_settlement(uuid) from public, anon;
grant execute on function public.approve_project_settlement(uuid) to authenticated;
revoke all on function public.cancel_transaction(uuid, text) from public, anon;
grant execute on function public.cancel_transaction(uuid, text) to authenticated;
revoke all on function public.close_project_after_reconciliation(uuid, uuid, date, text) from public, anon;
grant execute on function public.close_project_after_reconciliation(uuid, uuid, date, text) to authenticated;
revoke all on function public.create_account_with_opening_balance(text, text, uuid, uuid, text, numeric, text) from public, anon;
grant execute on function public.create_account_with_opening_balance(text, text, uuid, uuid, text, numeric, text) to authenticated;
revoke all on function public.edit_transaction(uuid, text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid, text, uuid) from public, anon;
grant execute on function public.edit_transaction(uuid, text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid, text, uuid) to authenticated;
revoke all on function public.post_journal_entry(uuid) from public, anon;
grant execute on function public.post_journal_entry(uuid) to authenticated;
revoke all on function public.prepare_project_settlement_v2(uuid) from public, anon;
grant execute on function public.prepare_project_settlement_v2(uuid) to authenticated;
revoke all on function public.record_and_post_transaction(text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.record_and_post_transaction(text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid) to authenticated;
revoke all on function public.record_and_post_transaction(text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.record_and_post_transaction(text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid, uuid) to authenticated;
revoke all on function public.record_investor_settlement_payment(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) from public, anon;
grant execute on function public.record_investor_settlement_payment(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) to authenticated;
revoke all on function public.record_project_owner_closure_payment(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) from public, anon;
grant execute on function public.record_project_owner_closure_payment(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) to authenticated;
revoke all on function public.record_unit_reservation_deposit(uuid, uuid, numeric, timestamp with time zone, text, uuid) from public, anon;
grant execute on function public.record_unit_reservation_deposit(uuid, uuid, numeric, timestamp with time zone, text, uuid) to authenticated;
revoke all on function public.record_unit_reservation_deposit_refund(uuid, uuid, numeric, timestamp with time zone, text, uuid) from public, anon;
grant execute on function public.record_unit_reservation_deposit_refund(uuid, uuid, numeric, timestamp with time zone, text, uuid) to authenticated;
revoke all on function public.reverse_investor_settlement_payment(uuid, text) from public, anon;
grant execute on function public.reverse_investor_settlement_payment(uuid, text) to authenticated;
revoke all on function public.reverse_project_owner_closure_payment(uuid, text) from public, anon;
grant execute on function public.reverse_project_owner_closure_payment(uuid, text) to authenticated;
commit;