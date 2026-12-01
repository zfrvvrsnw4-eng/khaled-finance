begin;
grant usage on schema private to authenticated;
alter function public.approve_project_settlement(uuid) set schema private;
revoke all on function private.approve_project_settlement(uuid) from public,anon;
grant execute on function private.approve_project_settlement(uuid) to authenticated;
create or replace function public.approve_project_settlement(p_settlement_id uuid) returns void
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.approve_project_settlement(p_settlement_id); $$;
revoke all on function public.approve_project_settlement(uuid) from public,anon;
grant execute on function public.approve_project_settlement(uuid) to authenticated;

alter function public.cancel_transaction(uuid, text) set schema private;
revoke all on function private.cancel_transaction(uuid, text) from public,anon;
grant execute on function private.cancel_transaction(uuid, text) to authenticated;
create or replace function public.cancel_transaction(p_transaction_id uuid, p_reason text) returns uuid
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.cancel_transaction(p_transaction_id, p_reason); $$;
revoke all on function public.cancel_transaction(uuid, text) from public,anon;
grant execute on function public.cancel_transaction(uuid, text) to authenticated;

alter function public.close_project_after_reconciliation(uuid, uuid, date, text) set schema private;
revoke all on function private.close_project_after_reconciliation(uuid, uuid, date, text) from public,anon;
grant execute on function private.close_project_after_reconciliation(uuid, uuid, date, text) to authenticated;
create or replace function public.close_project_after_reconciliation(p_project_id uuid, p_final_settlement_id uuid, p_closing_date date, p_notes text DEFAULT NULL::text) returns uuid
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.close_project_after_reconciliation(p_project_id, p_final_settlement_id, p_closing_date, p_notes); $$;
revoke all on function public.close_project_after_reconciliation(uuid, uuid, date, text) from public,anon;
grant execute on function public.close_project_after_reconciliation(uuid, uuid, date, text) to authenticated;

alter function public.create_account_with_opening_balance(text, text, uuid, uuid, text, numeric, text) set schema private;
revoke all on function private.create_account_with_opening_balance(text, text, uuid, uuid, text, numeric, text) from public,anon;
grant execute on function private.create_account_with_opening_balance(text, text, uuid, uuid, text, numeric, text) to authenticated;
create or replace function public.create_account_with_opening_balance(p_account_name text, p_account_type text, p_project_id uuid, p_owner_person_id uuid, p_currency text, p_opening_amount numeric, p_account_category text) returns uuid
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.create_account_with_opening_balance(p_account_name, p_account_type, p_project_id, p_owner_person_id, p_currency, p_opening_amount, p_account_category); $$;
revoke all on function public.create_account_with_opening_balance(text, text, uuid, uuid, text, numeric, text) from public,anon;
grant execute on function public.create_account_with_opening_balance(text, text, uuid, uuid, text, numeric, text) to authenticated;

alter function public.create_unit_installment_schedule(uuid, integer, date) set schema private;
revoke all on function private.create_unit_installment_schedule(uuid, integer, date) from public,anon;
grant execute on function private.create_unit_installment_schedule(uuid, integer, date) to authenticated;
create or replace function public.create_unit_installment_schedule(p_sale_id uuid, p_installment_count integer, p_first_due_date date) returns integer
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.create_unit_installment_schedule(p_sale_id, p_installment_count, p_first_due_date); $$;
revoke all on function public.create_unit_installment_schedule(uuid, integer, date) from public,anon;
grant execute on function public.create_unit_installment_schedule(uuid, integer, date) to authenticated;

alter function public.edit_transaction(uuid, text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid, text, uuid) set schema private;
revoke all on function private.edit_transaction(uuid, text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid, text, uuid) from public,anon;
grant execute on function private.edit_transaction(uuid, text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid, text, uuid) to authenticated;
create or replace function public.edit_transaction(p_transaction_id uuid, p_transaction_type text, p_amount numeric, p_transaction_date timestamp with time zone, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid, p_reason text, p_request_id uuid) returns uuid
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.edit_transaction(p_transaction_id, p_transaction_type, p_amount, p_transaction_date, p_description, p_project_id, p_person_id, p_from_account_id, p_to_account_id, p_reason, p_request_id); $$;
revoke all on function public.edit_transaction(uuid, text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid, text, uuid) from public,anon;
grant execute on function public.edit_transaction(uuid, text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid, text, uuid) to authenticated;

alter function public.post_journal_entry(uuid) set schema private;
revoke all on function private.post_journal_entry(uuid) from public,anon;
grant execute on function private.post_journal_entry(uuid) to authenticated;
create or replace function public.post_journal_entry(p_entry_id uuid) returns text
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.post_journal_entry(p_entry_id); $$;
revoke all on function public.post_journal_entry(uuid) from public,anon;
grant execute on function public.post_journal_entry(uuid) to authenticated;

alter function public.prepare_project_settlement_v2(uuid) set schema private;
revoke all on function private.prepare_project_settlement_v2(uuid) from public,anon;
grant execute on function private.prepare_project_settlement_v2(uuid) to authenticated;
create or replace function public.prepare_project_settlement_v2(p_settlement_id uuid) returns void
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.prepare_project_settlement_v2(p_settlement_id); $$;
revoke all on function public.prepare_project_settlement_v2(uuid) from public,anon;
grant execute on function public.prepare_project_settlement_v2(uuid) to authenticated;

alter function public.record_and_post_transaction(text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid) set schema private;
revoke all on function private.record_and_post_transaction(text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid) from public,anon;
grant execute on function private.record_and_post_transaction(text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid) to authenticated;
create or replace function public.record_and_post_transaction(p_transaction_type text, p_amount numeric, p_transaction_date timestamp with time zone, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid) returns uuid
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.record_and_post_transaction(p_transaction_type, p_amount, p_transaction_date, p_description, p_project_id, p_person_id, p_from_account_id, p_to_account_id); $$;
revoke all on function public.record_and_post_transaction(text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid) from public,anon;
grant execute on function public.record_and_post_transaction(text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid) to authenticated;

alter function public.record_and_post_transaction(text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid, uuid) set schema private;
revoke all on function private.record_and_post_transaction(text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid, uuid) from public,anon;
grant execute on function private.record_and_post_transaction(text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid, uuid) to authenticated;
create or replace function public.record_and_post_transaction(p_transaction_type text, p_amount numeric, p_transaction_date timestamp with time zone, p_description text, p_project_id uuid, p_person_id uuid, p_from_account_id uuid, p_to_account_id uuid, p_request_id uuid) returns uuid
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.record_and_post_transaction(p_transaction_type, p_amount, p_transaction_date, p_description, p_project_id, p_person_id, p_from_account_id, p_to_account_id, p_request_id); $$;
revoke all on function public.record_and_post_transaction(text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid, uuid) from public,anon;
grant execute on function public.record_and_post_transaction(text, numeric, timestamp with time zone, text, uuid, uuid, uuid, uuid, uuid) to authenticated;

alter function public.record_investor_settlement_payment(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) set schema private;
revoke all on function private.record_investor_settlement_payment(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) from public,anon;
grant execute on function private.record_investor_settlement_payment(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) to authenticated;
create or replace function public.record_investor_settlement_payment(p_allocation_id uuid, p_account_id uuid, p_amount numeric, p_payment_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid) returns uuid
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.record_investor_settlement_payment(p_allocation_id, p_account_id, p_amount, p_payment_date, p_reference_number, p_notes, p_request_id); $$;
revoke all on function public.record_investor_settlement_payment(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) from public,anon;
grant execute on function public.record_investor_settlement_payment(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) to authenticated;

alter function public.record_project_cost(uuid, text, numeric, timestamp with time zone, text, uuid, uuid) set schema private;
revoke all on function private.record_project_cost(uuid, text, numeric, timestamp with time zone, text, uuid, uuid) from public,anon;
grant execute on function private.record_project_cost(uuid, text, numeric, timestamp with time zone, text, uuid, uuid) to authenticated;
create or replace function public.record_project_cost(p_project_id uuid, p_cost_type text, p_amount numeric, p_cost_date timestamp with time zone, p_description text, p_account_id uuid, p_request_id uuid) returns uuid
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.record_project_cost(p_project_id, p_cost_type, p_amount, p_cost_date, p_description, p_account_id, p_request_id); $$;
revoke all on function public.record_project_cost(uuid, text, numeric, timestamp with time zone, text, uuid, uuid) from public,anon;
grant execute on function public.record_project_cost(uuid, text, numeric, timestamp with time zone, text, uuid, uuid) to authenticated;

alter function public.record_project_owner_closure_payment(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) set schema private;
revoke all on function private.record_project_owner_closure_payment(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) from public,anon;
grant execute on function private.record_project_owner_closure_payment(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) to authenticated;
create or replace function public.record_project_owner_closure_payment(p_closure_id uuid, p_account_id uuid, p_amount numeric, p_payment_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid) returns uuid
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.record_project_owner_closure_payment(p_closure_id, p_account_id, p_amount, p_payment_date, p_reference_number, p_notes, p_request_id); $$;
revoke all on function public.record_project_owner_closure_payment(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) from public,anon;
grant execute on function public.record_project_owner_closure_payment(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) to authenticated;

alter function public.record_unit_reservation_deposit(uuid, uuid, numeric, timestamp with time zone, text, uuid) set schema private;
revoke all on function private.record_unit_reservation_deposit(uuid, uuid, numeric, timestamp with time zone, text, uuid) from public,anon;
grant execute on function private.record_unit_reservation_deposit(uuid, uuid, numeric, timestamp with time zone, text, uuid) to authenticated;
create or replace function public.record_unit_reservation_deposit(p_reservation_id uuid, p_account_id uuid, p_amount numeric, p_receipt_date timestamp with time zone, p_notes text, p_request_id uuid) returns uuid
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.record_unit_reservation_deposit(p_reservation_id, p_account_id, p_amount, p_receipt_date, p_notes, p_request_id); $$;
revoke all on function public.record_unit_reservation_deposit(uuid, uuid, numeric, timestamp with time zone, text, uuid) from public,anon;
grant execute on function public.record_unit_reservation_deposit(uuid, uuid, numeric, timestamp with time zone, text, uuid) to authenticated;

alter function public.record_unit_reservation_deposit_refund(uuid, uuid, numeric, timestamp with time zone, text, uuid) set schema private;
revoke all on function private.record_unit_reservation_deposit_refund(uuid, uuid, numeric, timestamp with time zone, text, uuid) from public,anon;
grant execute on function private.record_unit_reservation_deposit_refund(uuid, uuid, numeric, timestamp with time zone, text, uuid) to authenticated;
create or replace function public.record_unit_reservation_deposit_refund(p_deposit_id uuid, p_account_id uuid, p_amount numeric, p_refund_date timestamp with time zone, p_notes text, p_request_id uuid) returns uuid
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.record_unit_reservation_deposit_refund(p_deposit_id, p_account_id, p_amount, p_refund_date, p_notes, p_request_id); $$;
revoke all on function public.record_unit_reservation_deposit_refund(uuid, uuid, numeric, timestamp with time zone, text, uuid) from public,anon;
grant execute on function public.record_unit_reservation_deposit_refund(uuid, uuid, numeric, timestamp with time zone, text, uuid) to authenticated;

alter function public.record_unit_sale_receipt(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) set schema private;
revoke all on function private.record_unit_sale_receipt(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) from public,anon;
grant execute on function private.record_unit_sale_receipt(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) to authenticated;
create or replace function public.record_unit_sale_receipt(p_sale_id uuid, p_account_id uuid, p_amount numeric, p_receipt_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid) returns uuid
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.record_unit_sale_receipt(p_sale_id, p_account_id, p_amount, p_receipt_date, p_reference_number, p_notes, p_request_id); $$;
revoke all on function public.record_unit_sale_receipt(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) from public,anon;
grant execute on function public.record_unit_sale_receipt(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) to authenticated;

alter function public.reverse_investor_settlement_payment(uuid, text) set schema private;
revoke all on function private.reverse_investor_settlement_payment(uuid, text) from public,anon;
grant execute on function private.reverse_investor_settlement_payment(uuid, text) to authenticated;
create or replace function public.reverse_investor_settlement_payment(p_payment_id uuid, p_reason text) returns uuid
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.reverse_investor_settlement_payment(p_payment_id, p_reason); $$;
revoke all on function public.reverse_investor_settlement_payment(uuid, text) from public,anon;
grant execute on function public.reverse_investor_settlement_payment(uuid, text) to authenticated;

alter function public.reverse_project_owner_closure_payment(uuid, text) set schema private;
revoke all on function private.reverse_project_owner_closure_payment(uuid, text) from public,anon;
grant execute on function private.reverse_project_owner_closure_payment(uuid, text) to authenticated;
create or replace function public.reverse_project_owner_closure_payment(p_payment_id uuid, p_reason text) returns uuid
language sql security invoker set search_path = public, private, pg_temp
as $$ select private.reverse_project_owner_closure_payment(p_payment_id, p_reason); $$;
revoke all on function public.reverse_project_owner_closure_payment(uuid, text) from public,anon;
grant execute on function public.reverse_project_owner_closure_payment(uuid, text) to authenticated;

commit;
