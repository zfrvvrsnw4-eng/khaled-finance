-- Khaled Finance Production cutover preflight
-- READ-ONLY ONLY. Run against a RESTORED Production clone first.
-- This file intentionally contains no DDL, DML, sequence changes, or transaction writes.

-- 1) Confirm environment identity and migration history.
select current_database() as database_name,
       current_user as sql_role,
       current_setting('server_version') as postgres_version;
select version, name
from supabase_migrations.schema_migrations
order by version;

-- 2) Inventory public tables and tenant coverage.
select c.relname as table_name,
       exists (
         select 1 from information_schema.columns col
         where col.table_schema='public'
           and col.table_name=c.relname
           and col.column_name='organization_id'
       ) as has_organization_id,
       c.relrowsecurity as rls_enabled,
       c.relforcerowsecurity as force_rls
from pg_class c
join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relkind='r'
order by c.relname;

-- 3) Existing identity and organization-related state.
select role, count(*) as profile_count
from public.user_profiles
group by role
order by role;

-- 4) Core ledger counts. Keep this snapshot to compare after each migration phase.
select 'projects' as table_name, count(*) as row_count from public.projects
union all select 'accounts', count(*) from public.accounts
union all select 'people', count(*) from public.people
union all select 'agreements', count(*) from public.agreements
union all select 'transactions', count(*) from public.transactions
union all select 'journal_entries', count(*) from public.journal_entries
union all select 'journal_lines', count(*) from public.journal_lines
union all select 'project_settlements', count(*) from public.project_settlements
union all select 'settlement_allocations', count(*) from public.settlement_allocations
union all select 'settlement_payments', count(*) from public.settlement_payments
order by table_name;

-- 5) Journal integrity. Every result below must be zero.
select count(*) as unbalanced_posted_entries
from (
  select je.id
  from public.journal_entries je
  join public.journal_lines jl on jl.journal_entry_id=je.id
  where je.status='posted'
  group by je.id
  having abs(coalesce(sum(jl.debit),0)-coalesce(sum(jl.credit),0)) > 0.01
) q;

select count(*) as posted_entries_without_lines
from public.journal_entries je
where je.status='posted'
  and not exists (
    select 1 from public.journal_lines jl
    where jl.journal_entry_id=je.id
  );

select count(*) as active_transactions_without_posted_journal
from public.transactions t
where t.status='active'
  and not exists (
    select 1 from public.journal_entries je
    where je.transaction_id=t.id and je.status='posted'
  );

select count(*) as journal_lines_missing_account
from public.journal_lines jl
left join public.accounts a on a.id=jl.account_id
where a.id is null;

select count(*) as journal_lines_missing_entry
from public.journal_lines jl
left join public.journal_entries je on je.id=jl.journal_entry_id
where je.id is null;

-- 6) Legacy fields whose values must survive the commercial rename.
select count(*) as agreement_rows,
       count(*) filter(where baba_profit_cut_pct is not null) as populated_share_rows,
       count(*) filter(where baba_profit_cut_pct < 0 or baba_profit_cut_pct > 100) as invalid_share_rows
from public.agreements;

select count(*) as snapshot_rows,
       count(*) filter(where baba_profit_cut_pct is not null) as populated_share_rows,
       count(*) filter(where baba_profit_cut_pct < 0 or baba_profit_cut_pct > 100) as invalid_share_rows
from public.settlement_agreement_snapshots;

select party_type, count(*) as allocation_rows,
       count(*) filter(where baba_profit_cut is not null) as populated_legacy_share_rows
from public.settlement_allocations
group by party_type
order by party_type;

select count(*) as project_rows,
       count(*) filter(where baba_loss_share_pct is not null) as populated_legacy_loss_rows,
       count(*) filter(where baba_loss_share_pct < 0 or baba_loss_share_pct > 100) as invalid_loss_rows
from public.projects;

-- 7) Current financial account balances for a before/after comparison.
select a.id, a.account_name, a.account_type, a.currency, a.is_active,
       coalesce(sum(jl.debit-jl.credit) filter (where je.status='posted'),0) as debit_minus_credit_balance
from public.accounts a
left join public.journal_lines jl on jl.account_id=a.id
left join public.journal_entries je on je.id=jl.journal_entry_id and je.status='posted'
group by a.id,a.account_name,a.account_type,a.currency,a.is_active
order by a.account_name,a.id;

-- 8) SECURITY DEFINER exposure inventory. Review function bodies before changing grants.
select p.oid::regprocedure as signature,
       p.prosecdef as security_definer,
       coalesce(array_to_string(p.proconfig, ', '),'') as function_settings,
       has_function_privilege('anon',p.oid,'EXECUTE') as anon_can_execute,
       has_function_privilege('authenticated',p.oid,'EXECUTE') as authenticated_can_execute
from pg_proc p
join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prosecdef
order by 1;

-- 9) Foreign-key inventory for tenant-scope review.
select tc.table_name, tc.constraint_name,
       kcu.column_name, ccu.table_name as referenced_table,
       ccu.column_name as referenced_column
from information_schema.table_constraints tc
join information_schema.key_column_usage kcu
  on tc.constraint_name=kcu.constraint_name
 and tc.table_schema=kcu.table_schema
join information_schema.constraint_column_usage ccu
  on ccu.constraint_name=tc.constraint_name
 and ccu.table_schema=tc.table_schema
where tc.table_schema='public' and tc.constraint_type='FOREIGN KEY'
order by tc.table_name,tc.constraint_name,kcu.ordinal_position;

-- 10) Policies and grants on core financial tables.
select schemaname, tablename, policyname, roles, cmd, qual, with_check
from pg_policies
where schemaname='public'
order by tablename,policyname;
