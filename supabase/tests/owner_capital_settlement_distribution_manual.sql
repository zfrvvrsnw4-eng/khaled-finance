-- Owner capital profit/loss allocation and loss-recovery regression.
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
  v_revenue uuid;
  v_expense uuid;
  v_entry uuid;
  v_s1 uuid := gen_random_uuid();
  v_s2 uuid := gen_random_uuid();
  v_s3 uuid := gen_random_uuid();
  v_day1 date := current_date - 3;
  v_day2 date := current_date - 2;
  v_day3 date := current_date - 1;
  v_snapshot record;
  v_owner record;
  v_investor record;
  v_developer record;
  v_snapshot_count integer;
  v_owner_only_project uuid := gen_random_uuid();
  v_owner_only_funds uuid;
  v_owner_only_revenue uuid;
  v_owner_only_entry uuid;
  v_owner_only_settlement uuid := gen_random_uuid();
  v_owner_only_snapshot record;
  v_owner_only_allocation record;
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
  values('QA owner capital settlement - rollback',v_org,'capital','capital')
  returning id into v_project;

  insert into public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,account_category,organization_id)
  values('QA settlement funds','project_funds',v_project,'EGP',0,true,'qa',v_org)
  returning id into v_funds;
  insert into public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,organization_id)
  values('QA settlement revenue','revenue',v_project,'EGP',0,true,v_org)
  returning id into v_revenue;
  insert into public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,organization_id)
  values('QA settlement expense','expense',v_project,'EGP',0,true,v_org)
  returning id into v_expense;

  perform public.confirm_project_owner_capital_basis(v_project,1,v_day1,'QA owner capital 1',gen_random_uuid());

  insert into public.people(full_name,organization_id)
  values('QA settlement investor',v_org) returning id into v_person;

  insert into public.agreements(
    project_id,person_id,capital_amount,investor_profit_allocation_pct,
    investor_loss_allocation_pct,developer_profit_share_pct,agreement_date,
    valid_from,valid_to,organization_id
  ) values(v_project,v_person,230,100,100,10,v_day1,v_day1,null,v_org);

  insert into public.accounts(account_name,account_type,owner_person_id,currency,opening_balance,is_active,organization_id)
  values('QA investor funds','investor_funds',v_person,'EGP',0,true,v_org)
  returning id into v_investor_funds;
  perform public.record_and_post_transaction(
    'investment',23,(v_day1::timestamp at time zone 'Africa/Cairo'),
    'QA actual investor contribution',v_project,v_person,v_investor_funds,v_funds,gen_random_uuid()
  );

  insert into public.journal_entries(entry_date,description,status,transaction_id,organization_id)
  values(v_day1,'QA profit 24','draft',null,v_org) returning id into v_entry;
  insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description,organization_id)
  values(v_entry,v_funds,24,0,'QA cash',v_org),(v_entry,v_revenue,0,24,'QA revenue',v_org);
  perform public.post_journal_entry(v_entry);

  insert into public.project_settlements(id,project_id,period_start,period_end,status,organization_id)
  values(v_s1,v_project,v_day1,v_day1,'draft',v_org);
  perform public.prepare_project_settlement_v2(v_s1);

  select * into v_snapshot from public.settlement_owner_capital_snapshots where settlement_id=v_s1;
  assert v_snapshot.investor_capital_total=23, 'Investor capital snapshot must use posted investment transactions';
  assert abs(v_snapshot.owner_participation_pct-(100.0/24.0))<0.000001,
    'Owner capital participation must be 1/24 (4.1667%)';
  select * into v_owner from public.settlement_allocations where settlement_id=v_s1 and party_type='owner_capital';
  assert v_owner.profit_base_share=1 and v_owner.current_loss_share=0,
    'Owner profit share must be EGP 1';
  select * into v_investor from public.settlement_allocations where settlement_id=v_s1 and party_type='investor';
  assert (select capital_amount from public.settlement_agreement_snapshots where settlement_id=v_s1)=230
    and (select actual_capital_amount from public.settlement_agreement_snapshots where settlement_id=v_s1)=23,
    'Agreement snapshot must preserve contractual capital separately from actual contributed capital';
  assert v_investor.profit_base_share=23 and v_investor.developer_profit_share=2.3,
    'Investor pool must receive EGP 23 and developer cut must be calculated after loss recovery';
  select * into v_developer from public.settlement_allocations where settlement_id=v_s1 and party_type='developer';
  assert v_developer.net_payable=2.3 and v_developer.current_loss_share=0,
    'Developer entitlement must remain separate from owner capital and bear no project loss';

  insert into public.journal_entries(entry_date,description,status,transaction_id,organization_id)
  values(v_day2,'QA loss 24','draft',null,v_org) returning id into v_entry;
  insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description,organization_id)
  values(v_entry,v_expense,24,0,'QA expense',v_org),(v_entry,v_funds,0,24,'QA cash out',v_org);
  perform public.post_journal_entry(v_entry);

  insert into public.project_settlements(id,project_id,period_start,period_end,status,organization_id)
  values(v_s2,v_project,v_day2,v_day2,'draft',v_org);
  perform public.prepare_project_settlement_v2(v_s2);

  select * into v_owner from public.settlement_allocations where settlement_id=v_s2 and party_type='owner_capital';
  assert v_owner.current_loss_share=1,
    'Owner loss share must use the same 1/24 participation percentage';
  select * into v_investor from public.settlement_allocations where settlement_id=v_s2 and party_type='investor';
  assert v_investor.current_loss_share=23,
    'Investor pool must absorb the remaining EGP 23 loss';
  assert not exists(select 1 from public.settlement_allocations where settlement_id=v_s2 and party_type='developer'),
    'Developer entitlement must not absorb project losses';

  perform public.approve_project_settlement(v_s2);

  insert into public.journal_entries(entry_date,description,status,transaction_id,organization_id)
  values(v_day3,'QA next period profit 24','draft',null,v_org) returning id into v_entry;
  insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description,organization_id)
  values(v_entry,v_funds,24,0,'QA cash',v_org),(v_entry,v_revenue,0,24,'QA revenue',v_org);
  perform public.post_journal_entry(v_entry);

  insert into public.project_settlements(id,project_id,period_start,period_end,status,organization_id)
  values(v_s3,v_project,v_day3,v_day3,'draft',v_org);
  perform public.prepare_project_settlement_v2(v_s3);

  select * into v_owner from public.settlement_allocations where settlement_id=v_s3 and party_type='owner_capital';
  assert v_owner.opening_loss_balance=1 and v_owner.loss_recovered_from_profit=1 and v_owner.net_payable=0,
    'Owner loss must carry forward and recover from the next owner profit share';
  select * into v_investor from public.settlement_allocations where settlement_id=v_s3 and party_type='investor';
  assert v_investor.opening_loss_balance=23 and v_investor.loss_recovered_from_profit=23 and v_investor.developer_profit_share=0,
    'Investor losses must recover before any developer profit cut';
  assert not exists(select 1 from public.settlement_allocations where settlement_id=v_s3 and party_type='developer'),
    'Developer entitlement must remain zero until investor loss recovery is complete';

  insert into public.projects(project_name,organization_id,profit_distribution_method,loss_distribution_method)
  values('QA owner-only settlement - rollback',v_org,'capital','capital')
  returning id into v_owner_only_project;
  insert into public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,account_category,organization_id)
  values('QA owner-only funds','project_funds',v_owner_only_project,'EGP',0,true,'qa',v_org)
  returning id into v_owner_only_funds;
  insert into public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,organization_id)
  values('QA owner-only revenue','revenue',v_owner_only_project,'EGP',0,true,v_org)
  returning id into v_owner_only_revenue;
  perform public.confirm_project_owner_capital_basis(v_owner_only_project,100,v_day3,'QA owner-only capital',gen_random_uuid());
  insert into public.journal_entries(entry_date,description,status,transaction_id,organization_id)
  values(v_day3,'QA owner-only profit 100','draft',null,v_org) returning id into v_owner_only_entry;
  insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description,organization_id)
  values(v_owner_only_entry,v_owner_only_funds,100,0,'QA owner-only funds',v_org),
        (v_owner_only_entry,v_owner_only_revenue,0,100,'QA owner-only revenue',v_org);
  perform public.post_journal_entry(v_owner_only_entry);
  insert into public.project_settlements(id,project_id,period_start,period_end,status,organization_id)
  values(v_owner_only_settlement,v_owner_only_project,v_day3,v_day3,'draft',v_org);
  perform public.prepare_project_settlement_v2(v_owner_only_settlement);
  select * into v_owner_only_snapshot from public.settlement_owner_capital_snapshots where settlement_id=v_owner_only_settlement;
  assert v_owner_only_snapshot.owner_participation_pct=100 and v_owner_only_snapshot.investor_capital_total=0,
    'An owner-only project must allocate 100% participation to the owner';
  select * into v_owner_only_allocation from public.settlement_allocations where settlement_id=v_owner_only_settlement and party_type='owner_capital';
  assert v_owner_only_allocation.profit_base_share=100,
    'An owner-only project must allocate all profit to owner capital';
  assert not exists(select 1 from public.settlement_allocations where settlement_id=v_owner_only_settlement and party_type='investor'),
    'An owner-only project must not create empty investor allocations';

  begin
    update public.settlement_owner_capital_snapshots
    set owner_participation_pct=0
    where settlement_id=v_s2;
    raise exception 'Expected approved owner capital snapshot to be immutable';
  exception when others then
    if sqlerrm='Expected approved owner capital snapshot to be immutable' then raise; end if;
  end;

  set local role authenticated;
  select count(*) into v_snapshot_count
  from public.settlement_owner_capital_snapshots
  where project_id=v_project;
  assert v_snapshot_count=3, 'Tenant owner must be able to read all settlement capital snapshots';

  begin
    update public.settlement_owner_capital_snapshots
    set owner_capital_amount=999
    where settlement_id=v_s3;
    raise exception 'Expected direct snapshot update to be denied';
  exception when insufficient_privilege then
    null;
  end;
end
$test$;
rollback;
