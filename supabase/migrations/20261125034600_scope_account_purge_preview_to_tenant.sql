-- Tenant-scope all account reference counts in the destructive-action preview.
-- Read-only: no financial rows are modified.
create or replace function private.preview_account_purge(p_account_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, private, pg_temp
as $function$
declare
  v_account public.accounts%rowtype;
  v_org uuid;
  v_refs jsonb := '[]'::jsonb;
  v_row record;
  v_count bigint;
  v_predicate text;
  v_ledger_debit numeric := 0;
  v_ledger_credit numeric := 0;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if coalesce(public.current_user_role(), '') <> 'owner' then
    raise exception 'Only the organization owner can preview destructive account deletion' using errcode = '42501';
  end if;

  v_org := private.require_financial_record_org('accounts', p_account_id);
  select * into v_account
  from public.accounts
  where id = p_account_id and organization_id = v_org
  for share;

  if not found then
    raise exception 'Account not found in current organization' using errcode = 'P0002';
  end if;

  execute 'select coalesce(sum(debit),0), coalesce(sum(credit),0) from public.journal_lines where account_id = $1 and organization_id = $2'
    into v_ledger_debit, v_ledger_credit using p_account_id, v_org;

  for v_row in
    select distinct
      child_ns.nspname as child_schema,
      child.relname as child_table,
      child_att.attname as child_column
    from pg_constraint fk
    join pg_class parent on parent.oid = fk.confrelid
    join pg_namespace parent_ns on parent_ns.oid = parent.relnamespace
    join pg_class child on child.oid = fk.conrelid
    join pg_namespace child_ns on child_ns.oid = child.relnamespace
    join lateral unnest(fk.conkey) with ordinality ck(attnum, ord) on true
    join lateral unnest(fk.confkey) with ordinality pk(attnum, ord) using (ord)
    join pg_attribute parent_att on parent_att.attrelid = parent.oid and parent_att.attnum = pk.attnum
    join pg_attribute child_att on child_att.attrelid = child.oid and child_att.attnum = ck.attnum
    where fk.contype = 'f'
      and parent_ns.nspname = 'public'
      and parent.relname = 'accounts'
      and parent_att.attname = 'id'
      and child_ns.nspname = 'public'
      and child.relname <> 'accounts'
    order by child_ns.nspname, child.relname, child_att.attname
  loop
    if exists (
      select 1 from information_schema.columns
      where table_schema = v_row.child_schema
        and table_name = v_row.child_table
        and column_name = 'organization_id'
    ) then
      v_predicate := format('%I = $1 and organization_id = $2', v_row.child_column);
      execute format('select count(*) from %I.%I where %s', v_row.child_schema, v_row.child_table, v_predicate)
        into v_count using p_account_id, v_org;
    else
      execute format('select count(*) from %I.%I where %I = $1', v_row.child_schema, v_row.child_table, v_row.child_column)
        into v_count using p_account_id;
    end if;

    if v_count > 0 then
      v_refs := v_refs || jsonb_build_array(jsonb_build_object(
        'table', v_row.child_table,
        'column', v_row.child_column,
        'count', v_count
      ));
    end if;
  end loop;

  return jsonb_build_object(
    'account', jsonb_build_object(
      'id', v_account.id,
      'name', v_account.account_name,
      'type', v_account.account_type,
      'currency', v_account.currency,
      'is_active', v_account.is_active,
      'opening_balance', v_account.opening_balance,
      'ledger_debit', v_ledger_debit,
      'ledger_credit', v_ledger_credit,
      'ledger_net_debit', v_ledger_debit - v_ledger_credit
    ),
    'references', v_refs,
    'has_references', jsonb_array_length(v_refs) > 0,
    'deletion_enabled', false,
    'message', 'Tenant-scoped read-only preview. No financial data was changed.'
  );
end;
$function$;

revoke all on function private.preview_account_purge(uuid) from public, anon;
grant execute on function private.preview_account_purge(uuid) to authenticated;

create or replace function public.preview_account_purge(p_account_id uuid)
returns jsonb
language sql
security invoker
set search_path = public, private, pg_temp
as $function$
  select private.preview_account_purge(p_account_id);
$function$;

revoke all on function public.preview_account_purge(uuid) from public, anon;
grant execute on function public.preview_account_purge(uuid) to authenticated;