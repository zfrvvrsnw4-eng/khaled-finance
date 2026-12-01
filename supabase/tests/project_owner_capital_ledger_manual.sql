-- Owner capital ledger regression test (Development only).
-- All fixtures are created inside one transaction and rolled back.

begin;

do $test$
declare
  v_user uuid;
  v_org uuid;
  v_project uuid := gen_random_uuid();
  v_zero_request uuid := gen_random_uuid();
  v_contribution_request uuid := gen_random_uuid();
  v_withdrawal_request uuid := gen_random_uuid();
  v_reverse_withdrawal_request uuid := gen_random_uuid();
  v_reverse_contribution_request uuid := gen_random_uuid();
  v_movement_id uuid;
  v_retry_id uuid;
  v_withdrawal_id uuid;
  v_reversal_id uuid;
  v_balance numeric;
  v_unbalanced_count integer;
  v_visible_count integer;
begin
  select om.user_id, om.organization_id
  into v_user, v_org
  from public.organization_members om
  where om.status = 'active'
    and om.role = 'organization_owner'
  order by om.created_at
  limit 1;

  if v_user is null or v_org is null then
    raise exception 'Test requires an active organization owner membership';
  end if;

  perform set_config('request.jwt.claim.sub', v_user::text, true);
  perform set_config('request.jwt.claims', jsonb_build_object('sub',v_user,'role','authenticated')::text, true);
  perform set_config('request.headers', jsonb_build_object('x-organization-id',v_org)::text, true);

  insert into public.projects(project_name, organization_id)
  values ('QA owner capital ledger - rollback', v_org)
  returning id into v_project;

  insert into public.accounts(
    account_name, account_type, project_id, currency,
    opening_balance, is_active, account_category, organization_id
  )
  values (
    'QA project funds - rollback', 'project_funds', v_project, 'EGP',
    0, true, 'qa', v_org
  );

  set local role authenticated;

  begin
    insert into public.projects(project_name,organization_id,owner_capital_basis_confirmed)
    values('QA direct basis insert must fail',v_org,true);
    raise exception 'Expected direct owner-basis insert to be denied';
  exception when others then
    if sqlerrm = 'Expected direct owner-basis insert to be denied' then raise; end if;
  end;

  begin
    update public.projects
    set owner_capital_basis_confirmed = true
    where id = v_project;
    raise exception 'Expected direct owner-basis update to be denied';
  exception when others then
    if sqlerrm = 'Expected direct owner-basis update to be denied' then raise; end if;
  end;

  perform public.confirm_project_owner_capital_basis(
    v_project, 0, current_date, 'QA zero opening balance', v_zero_request
  );
  perform public.confirm_project_owner_capital_basis(
    v_project, 0, current_date, 'QA zero opening balance', v_zero_request
  );

  v_movement_id := public.record_project_owner_capital_movement(
    v_project, 'contribution', 1000, current_date, 'QA owner contribution', v_contribution_request
  );
  v_retry_id := public.record_project_owner_capital_movement(
    v_project, 'contribution', 1000, current_date, 'QA owner contribution', v_contribution_request
  );
  assert v_movement_id = v_retry_id, 'Idempotent retry must return the original movement';

  begin
    perform public.record_project_owner_capital_movement(
      v_project, 'contribution', 1000, current_date, 'Different memo', v_contribution_request
    );
    raise exception 'Expected idempotency payload mismatch to fail';
  exception when others then
    if sqlerrm = 'Expected idempotency payload mismatch to fail' then raise; end if;
  end;

  v_withdrawal_id := public.record_project_owner_capital_movement(
    v_project, 'withdrawal', 250, current_date, 'QA owner withdrawal', v_withdrawal_request
  );
  v_reversal_id := public.reverse_project_owner_capital_movement(
    v_withdrawal_id, current_date, 'QA reverse owner withdrawal', v_reverse_withdrawal_request
  );

  select coalesce(sum(signed_amount),0)
  into v_balance
  from public.project_owner_capital_movements
  where organization_id = v_org and project_id = v_project;
  assert v_balance = 1000, 'Contribution plus withdrawal reversal must leave EGP 1000';

  perform public.reverse_project_owner_capital_movement(
    v_movement_id, current_date, 'QA reverse owner contribution', v_reverse_contribution_request
  );

  select coalesce(sum(signed_amount),0)
  into v_balance
  from public.project_owner_capital_movements
  where organization_id = v_org and project_id = v_project;
  assert v_balance = 0, 'Reversing all movements must leave zero owner capital';

  select count(*) into v_unbalanced_count
  from (
    select je.id
    from public.journal_entries je
    join public.journal_lines jl
      on jl.organization_id = je.organization_id
     and jl.journal_entry_id = je.id
    where je.organization_id = v_org
      and je.status = 'posted'
      and je.id in (
        select journal_entry_id
        from public.project_owner_capital_movements
        where organization_id = v_org and project_id = v_project
      )
    group by je.id
    having sum(jl.debit) <> sum(jl.credit)
  ) unbalanced;
  assert v_unbalanced_count = 0, 'Every owner capital journal entry must balance';

  select count(*) into v_visible_count
  from public.project_owner_capital_movements
  where project_id = v_project;
  assert v_visible_count = 4, 'Tenant owner must read all four movements for this project';

  begin
    perform public.record_project_owner_capital_movement(
      v_project, 'withdrawal', 1, current_date, 'QA overdraw', gen_random_uuid()
    );
    raise exception 'Expected overdraw rejection';
  exception when others then
    if sqlerrm = 'Expected overdraw rejection' then raise; end if;
  end;

  begin
    update public.project_owner_capital_movements
    set description = 'tamper'
    where id = v_movement_id;
    raise exception 'Expected direct update to be denied';
  exception when insufficient_privilege then
    null;
  end;
end
$test$;

rollback;
