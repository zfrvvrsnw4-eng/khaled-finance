begin;

create or replace function private.set_project_closure_cash_account(
  p_project_id uuid,
  p_account_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public, private, pg_temp
as $$
declare
  v_org_id uuid;
  v_project public.projects%rowtype;
  v_account public.accounts%rowtype;
begin
  if auth.uid() is null then
    raise exception 'يجب تسجيل الدخول أولاً' using errcode = '42501';
  end if;

  v_org_id := private.require_financial_record_org('projects', p_project_id);
  perform private.require_financial_record_org('accounts', p_account_id);

  if coalesce(public.current_user_role(), '') <> 'owner'
     and not private.has_financial_role(v_org_id, array['organization_owner']) then
    raise exception 'تحديد حساب خزينة الإقفال متاح للمالك فقط' using errcode = '42501';
  end if;

  select * into v_project
  from public.projects
  where id = p_project_id and organization_id = v_org_id
  for update;

  if not found or v_project.status <> 'active' then
    raise exception 'لا يمكن تغيير حساب الإقفال لمشروع غير نشط';
  end if;

  select * into v_account
  from public.accounts
  where id = p_account_id and organization_id = v_org_id
  for update;

  if not found
     or not v_account.is_active
     or v_account.account_type not in ('cash', 'bank')
     or v_account.project_id is distinct from p_project_id
     or v_account.currency <> 'EGP'
     or v_account.normal_balance <> 'debit'
     or v_account.account_name ilike '%test%'
     or v_account.account_name ilike '%تجريب%' then
    raise exception 'اختر حساب خزينة أو بنك نشطًا بالجنيه المصري ومخصصًا لهذا المشروع';
  end if;

  update public.projects
  set closure_cash_account_id = p_account_id
  where id = p_project_id and organization_id = v_org_id;

  return p_account_id;
end;
$$;

revoke all on function private.set_project_closure_cash_account(uuid, uuid) from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.set_project_closure_cash_account(uuid, uuid) to authenticated;

create or replace function public.set_project_closure_cash_account(
  p_project_id uuid,
  p_account_id uuid
)
returns uuid
language sql
security invoker
set search_path = pg_catalog, public, private, pg_temp
as $$
  select private.set_project_closure_cash_account(p_project_id, p_account_id);
$$;

revoke all on function public.set_project_closure_cash_account(uuid, uuid) from public, anon;
grant execute on function public.set_project_closure_cash_account(uuid, uuid) to authenticated;

commit;
