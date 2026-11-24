-- Owner capital and developer closure entitlements remain separate.
-- Exercises closure, independent payouts, reversal, and cash reconciliation.
-- Development only: all fixtures are rolled back.

begin;
do $test$
declare
  v_user uuid;
  v_org uuid;
  v_project uuid := gen_random_uuid();
  v_person uuid := gen_random_uuid();
  v_funds uuid;
  v_investor_funds uuid;
  v_cash uuid;
  v_revenue uuid;
  v_entry uuid;
  v_settlement uuid := gen_random_uuid();
  v_closure uuid;
  v_investor_allocation uuid;
  v_owner_payment uuid;
  v_owner_payment_retry uuid;
  v_owner_request_id uuid := gen_random_uuid();
  v_owner_payment_date timestamptz := now();
  v_developer_payment uuid;
  v_due numeric;
  v_cash_balance numeric;
  v_owner_balance numeric;
begin
  select om.user_id, om.organization_id into v_user, v_org
  from public.organization_members om
  where om.status='active' and om.role='organization_owner'
  order by om.created_at limit 1;
  if v_user is null or v_org is null then
    raise exception 'Test requires an active organization owner membership';
  end if;

  perform set_config('request.jwt.claim.sub',v_user::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',v_user,'role','authenticated')::text,true);
  perform set_config('request.headers',jsonb_build_object('x-organization-id',v_org)::text,true);

  insert into public.projects(project_name,organization_id,profit_distribution_method,loss_distribution_method)
  values('QA owner capital closure - rollback',v_org,'capital','capital')
  returning id into v_project;

  insert into public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,account_category,organization_id)
  values('QA project funds closure','project_funds',v_project,'EGP',0,true,'qa',v_org)
  returning id into v_funds;
  insert into public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,organization_id)
  values('QA cash closure','cash',v_project,'EGP',0,true,v_org)
  returning id into v_cash;
  insert into public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,organization_id)
  values('QA revenue closure','revenue',v_project,'EGP',0,true,v_org)
  returning id into v_revenue;

  perform public.confirm_project_owner_capital_basis(v_project,1,current_date-2,'QA owner capital opening',gen_random_uuid());

  insert into public.people(full_name,organization_id)
  values('QA investor closure',v_org) returning id into v_person;

  insert into public.agreements(
    project_id,person_id,capital_amount,investor_profit_allocation_pct,
    investor_loss_allocation_pct,developer_profit_share_pct,agreement_date,
    valid_from,valid_to,is_terminated,organization_id
  ) values(
    v_project,v_person,23,100,100,10,current_date-2,
    current_date-2,current_date,true,v_org
  );

  insert into public.accounts(account_name,account_type,owner_person_id,currency,opening_balance,is_active,organization_id)
  values('QA investor funds closure','investor_funds',v_person,'EGP',0,true,v_org)
  returning id into v_investor_funds;
  perform public.record_and_post_transaction(
    'investment',23,((current_date-2)::timestamp at time zone 'Africa/Cairo'),
    'QA actual investor contribution',v_project,v_person,v_investor_funds,v_funds,gen_random_uuid()
  );

  insert into public.journal_entries(entry_date,description,status,transaction_id,organization_id)
  values(current_date,'QA project revenue','draft',null,v_org) returning id into v_entry;
  insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description,organization_id)
  values(v_entry,v_cash,24,0,'QA cash received',v_org),(v_entry,v_revenue,0,24,'QA project revenue',v_org);
  perform public.post_journal_entry(v_entry);

  insert into public.project_settlements(id,project_id,period_start,period_end,status,organization_id)
  values(v_settlement,v_project,current_date,current_date,'draft',v_org);
  perform public.prepare_project_settlement_v2(v_settlement);
  select id into v_investor_allocation from public.settlement_allocations
  where settlement_id=v_settlement and party_type='investor';
  perform public.approve_project_settlement(v_settlement);

  perform public.record_investor_settlement_payment(
    v_investor_allocation,v_cash,20.7,current_date::timestamptz,
    'QA-INV-1','QA investor profit payout',gen_random_uuid()
  );
  perform public.record_and_post_transaction(
    'withdrawal',23,current_date::timestamptz,
    'QA return investor principal',v_project,v_person,v_funds,v_investor_funds,gen_random_uuid()
  );
  perform public.record_project_owner_capital_movement(
    v_project,'withdrawal',1,current_date,'Return owner principal',gen_random_uuid()
  );

  v_closure := public.close_project_after_reconciliation(v_project,v_settlement,current_date,'QA closure');

  select developer_profit_due+owner_capital_profit_due into v_due
  from public.project_closures where id=v_closure;
  assert v_due=3.3, 'Closure must preserve developer 2.3 and owner capital profit 1.0 as separate due amounts';

  v_developer_payment := public.record_project_owner_closure_payment(
    v_closure,v_cash,2.3,now(),'QA-FAM-1','QA developer profit',gen_random_uuid()
  );
  v_owner_payment := public.record_project_owner_capital_closure_payment(
    v_closure,v_cash,1,v_owner_payment_date,'QA-OWN-1','QA owner capital profit',v_owner_request_id
  );
  v_owner_payment_retry := public.record_project_owner_capital_closure_payment(
    v_closure,v_cash,1,v_owner_payment_date,'QA-OWN-1','QA owner capital profit',v_owner_request_id
  );
  assert v_owner_payment_retry=v_owner_payment, 'A retry with the same request id and payload must be idempotent';

  begin
    perform public.record_project_owner_capital_closure_payment(
      v_closure,v_cash,0.5,v_owner_payment_date,'QA-OWN-1','Mismatched retry',v_owner_request_id
    );
    raise exception 'Expected mismatched closure payout retry to fail';
  exception when others then
    if sqlerrm='Expected mismatched closure payout retry to fail' then raise; end if;
  end;

  perform public.reverse_project_owner_capital_closure_payment(v_owner_payment,'QA reverse owner capital payment');
  v_owner_payment_retry := public.record_project_owner_capital_closure_payment(
    v_closure,v_cash,1,now(),'QA-OWN-2','QA owner capital profit re-payment',gen_random_uuid()
  );
  assert v_owner_payment_retry is not null, 'Owner capital payout must be available again after reversal';

  select a.opening_balance+coalesce(sum(jl.debit-jl.credit),0)
  into v_cash_balance
  from public.accounts a
  left join public.journal_lines jl on jl.organization_id=a.organization_id and jl.account_id=a.id
  left join public.journal_entries je on je.organization_id=jl.organization_id and je.id=jl.journal_entry_id and je.status='posted'
  where a.id=v_cash and a.organization_id=v_org
  group by a.opening_balance;
  assert abs(v_cash_balance)<0.01, 'Cash must reconcile to zero after all closeout payouts';

  set local role authenticated;
  begin
    update public.project_owner_capital_closure_payments
    set notes='tamper'
    where id=v_owner_payment_retry;
    raise exception 'Expected direct closure payment update to be denied';
  exception when insufficient_privilege then
    null;
  end;

  select coalesce(sum(signed_amount),0) into v_owner_balance
  from public.project_owner_capital_movements where project_id=v_project;
  assert v_owner_balance=0, 'Owner principal must be fully returned before closure';
end
$test$;
rollback;
