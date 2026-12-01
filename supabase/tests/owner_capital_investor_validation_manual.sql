-- Settlement must reject negative investor balances and invested capital without an active agreement.
-- Development only; all test fixtures are rolled back.

begin;
do $test$
declare
  v_user uuid;
  v_org uuid;
  v_project uuid;
  v_person uuid;
  v_funds uuid;
  v_investor_funds uuid;
  v_transaction uuid;
  v_entry uuid;
  v_settlement uuid;
  v_error text;
begin
  select om.user_id,om.organization_id into v_user,v_org
  from public.organization_members om
  where om.status='active' and om.role='organization_owner'
  order by om.created_at limit 1;
  if v_user is null or v_org is null then
    raise exception 'Test requires an active organization owner membership';
  end if;
  perform set_config('request.jwt.claim.sub',v_user::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',v_user,'role','authenticated')::text,true);
  perform set_config('request.headers',jsonb_build_object('x-organization-id',v_org)::text,true);

  -- Positive actual capital without an agreement must not be silently excluded.
  v_project := gen_random_uuid();
  v_person := gen_random_uuid();
  v_settlement := gen_random_uuid();
  insert into public.projects(project_name,organization_id)
  values('QA unassigned investor capital - rollback',v_org) returning id into v_project;
  insert into public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,organization_id)
  values('QA unassigned project funds','project_funds',v_project,'EGP',0,true,v_org) returning id into v_funds;
  insert into public.people(id,full_name,organization_id)
  values(v_person,'QA unassigned investor',v_org);
  insert into public.accounts(account_name,account_type,owner_person_id,currency,opening_balance,is_active,organization_id)
  values('QA unassigned investor funds','investor_funds',v_person,'EGP',0,true,v_org) returning id into v_investor_funds;
  perform public.confirm_project_owner_capital_basis(v_project,1,current_date,'QA owner capital',gen_random_uuid());

  v_transaction := gen_random_uuid();
  insert into public.transactions(id,transaction_type,amount,transaction_date,description,project_id,person_id,from_account_id,to_account_id,status,request_id,organization_id)
  values(v_transaction,'investment',10,current_date::timestamptz,'QA unassigned investment',v_project,v_person,v_investor_funds,v_funds,'active',gen_random_uuid(),v_org);
  insert into public.journal_entries(entry_date,description,status,transaction_id,organization_id)
  values(current_date,'QA unassigned investment journal','draft',v_transaction,v_org) returning id into v_entry;
  insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description,organization_id)
  values(v_entry,v_funds,10,0,'QA project capital',v_org),(v_entry,v_investor_funds,0,10,'QA investor capital',v_org);
  perform public.post_journal_entry(v_entry);

  insert into public.project_settlements(id,project_id,period_start,period_end,status,organization_id)
  values(v_settlement,v_project,current_date,current_date,'draft',v_org);

  begin
    perform public.prepare_project_settlement_v2(v_settlement);
    raise exception 'Expected settlement to reject invested capital without an active agreement';
  exception when others then
    get stacked diagnostics v_error = message_text;
    if v_error not like '%دون اتفاق سارٍ%' then raise; end if;
  end;

  -- A negative investor balance must block preparation even when an agreement exists.
  v_project := gen_random_uuid();
  v_person := gen_random_uuid();
  v_settlement := gen_random_uuid();
  insert into public.projects(project_name,organization_id)
  values('QA negative investor capital - rollback',v_org) returning id into v_project;
  insert into public.accounts(account_name,account_type,project_id,currency,opening_balance,is_active,organization_id)
  values('QA negative project funds','project_funds',v_project,'EGP',0,true,v_org) returning id into v_funds;
  insert into public.people(id,full_name,organization_id)
  values(v_person,'QA negative investor',v_org);
  insert into public.accounts(account_name,account_type,owner_person_id,currency,opening_balance,is_active,organization_id)
  values('QA negative investor funds','investor_funds',v_person,'EGP',0,true,v_org) returning id into v_investor_funds;
  perform public.confirm_project_owner_capital_basis(v_project,1,current_date,'QA owner capital',gen_random_uuid());
  insert into public.agreements(project_id,person_id,capital_amount,investor_profit_allocation_pct,investor_loss_allocation_pct,developer_profit_share_pct,agreement_date,valid_from,valid_to,organization_id)
  values(v_project,v_person,10,100,100,0,current_date,current_date,null,v_org);

  v_transaction := gen_random_uuid();
  insert into public.transactions(id,transaction_type,amount,transaction_date,description,project_id,person_id,from_account_id,to_account_id,status,request_id,organization_id)
  values(v_transaction,'investment',10,current_date::timestamptz,'QA negative investment',v_project,v_person,v_investor_funds,v_funds,'active',gen_random_uuid(),v_org);
  insert into public.journal_entries(entry_date,description,status,transaction_id,organization_id)
  values(current_date,'QA negative investment journal','draft',v_transaction,v_org) returning id into v_entry;
  insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description,organization_id)
  values(v_entry,v_funds,10,0,'QA project capital',v_org),(v_entry,v_investor_funds,0,10,'QA investor capital',v_org);
  perform public.post_journal_entry(v_entry);

  v_transaction := gen_random_uuid();
  insert into public.transactions(id,transaction_type,amount,transaction_date,description,project_id,person_id,from_account_id,to_account_id,status,request_id,organization_id)
  values(v_transaction,'withdrawal',12,current_date::timestamptz,'QA invalid over-withdrawal',v_project,v_person,v_funds,v_investor_funds,'active',gen_random_uuid(),v_org);
  insert into public.journal_entries(entry_date,description,status,transaction_id,organization_id)
  values(current_date,'QA over-withdrawal journal','draft',v_transaction,v_org) returning id into v_entry;
  insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description,organization_id)
  values(v_entry,v_investor_funds,12,0,'QA investor withdrawal',v_org),(v_entry,v_funds,0,12,'QA project funds out',v_org);
  perform public.post_journal_entry(v_entry);

  insert into public.project_settlements(id,project_id,period_start,period_end,status,organization_id)
  values(v_settlement,v_project,current_date,current_date,'draft',v_org);
  begin
    perform public.prepare_project_settlement_v2(v_settlement);
    raise exception 'Expected settlement to reject negative investor capital';
  exception when others then
    get stacked diagnostics v_error = message_text;
    if v_error not like '%سالب عند تاريخ التسوية%' then raise; end if;
  end;
end
$test$;
rollback;
