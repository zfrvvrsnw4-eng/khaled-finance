-- Mizan Doc — Production legacy test-data reset draft
-- STATUS: NOT EXECUTED. Review and run ONLY during an approved maintenance window.
-- User confirmed that all current Production financial/business records are fictitious
-- test data and may be discarded.
--
-- Intentionally preserved:
--   * auth.users (login identities)
--   * public.user_profiles (legacy owner/operator identity bridge)
--   * Supabase-managed schemas and authentication state
--
-- This script has no CASCADE. If any unlisted table references these tables,
-- TRUNCATE fails safely and the transaction must be rolled back.
-- Take and verify a restorable backup first, even though the rows are disposable.

begin;
set local lock_timeout = '10s';
set local statement_timeout = '5min';

do $guard$
declare
  v_missing text;
begin
  select string_agg(x.table_name, ', ' order by x.table_name)
    into v_missing
  from (values
    ('accounts'),
    ('agreements'),
    ('audit_logs'),
    ('journal_entries'),
    ('journal_lines'),
    ('party_loss_ledger'),
    ('party_loss_recovery_links'),
    ('people'),
    ('project_closure_payments'),
    ('project_closures'),
    ('project_cost_entries'),
    ('project_settlements'),
    ('project_units'),
    ('projects'),
    ('settlement_agreement_snapshots'),
    ('settlement_allocations'),
    ('settlement_payments'),
    ('transaction_audit_log'),
    ('transactions'),
    ('unit_installment_allocations'),
    ('unit_installments'),
    ('unit_reservation_deposit_applications'),
    ('unit_reservation_deposit_refunds'),
    ('unit_reservation_deposits'),
    ('unit_reservations'),
    ('unit_sale_receipts'),
    ('unit_sales')
  ) as x(table_name)
  where to_regclass('public.' || x.table_name) is null;

  if v_missing is not null then
    raise exception 'Reset aborted; expected Production tables missing: %', v_missing;
  end if;

  if to_regclass('public.user_profiles') is null then
    raise exception 'Reset aborted; identity bridge public.user_profiles is missing';
  end if;
  if to_regclass('public.journal_entries_entry_number_seq') is null then
    raise exception 'Reset aborted; expected journal entry numbering sequence is missing';
  end if;
end;
$guard$;

-- Single statement: all known legacy financial/business tables are included,
-- so internal foreign keys are respected without CASCADE.
truncate table
  public.journal_lines,
  public.journal_entries,
  public.settlement_allocations,
  public.settlement_payments,
  public.settlement_agreement_snapshots,
  public.project_settlements,
  public.party_loss_recovery_links,
  public.party_loss_ledger,
  public.transaction_audit_log,
  public.audit_logs,
  public.project_closure_payments,
  public.project_closures,
  public.project_cost_entries,
  public.unit_installment_allocations,
  public.unit_installments,
  public.unit_reservation_deposit_applications,
  public.unit_reservation_deposit_refunds,
  public.unit_reservation_deposits,
  public.unit_reservations,
  public.unit_sale_receipts,
  public.unit_sales,
  public.project_units,
  public.transactions,
  public.agreements,
  public.people,
  public.accounts,
  public.projects
restart identity;

-- The legacy entry_number uses a standalone sequence, not an IDENTITY column.
-- RESTART IDENTITY above does not reset standalone sequences, so reset it explicitly.
alter sequence public.journal_entries_entry_number_seq restart with 1;

-- This draft deliberately does NOT truncate user_profiles or auth.users.
-- Review the affected table list and backup/restore proof before COMMIT.
commit;
