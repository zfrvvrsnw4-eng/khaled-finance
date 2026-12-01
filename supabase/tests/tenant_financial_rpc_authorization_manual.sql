-- Run ONLY against khaled-finance-commercial-dev. All test data rolls back.
begin;
create temp table rpc_qa(key text primary key,id uuid);
create temp table rpc_results(test text primary key,passed boolean not null);
grant insert,select on rpc_qa,rpc_results to authenticated,service_role;
insert into auth.users(id,aud,role,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,is_sso_user,is_anonymous)
values
('54000000-0000-4000-8000-000000000001','authenticated','authenticated','rpc-a@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('54000000-0000-4000-8000-000000000002','authenticated','authenticated','rpc-b@kfinvalid.test',now(),'{}','{}',now(),now(),false,false);
insert into public.organizations(id,legal_name,display_name) values
('64000000-0000-4000-8000-000000000021','RPC Org A','RPC A'),
('64000000-0000-4000-8000-000000000022','RPC Org B','RPC B');
insert into public.subscriptions(organization_id,plan_id,status,trial_started_at,trial_ends_at)
select o.id,sp.id,'trialing',now(),now()+interval '14 days'
from public.organizations o cross join public.subscription_plans sp
where o.id in ('64000000-0000-4000-8000-000000000021','64000000-0000-4000-8000-000000000022')
  and sp.code='trial';
insert into public.organization_members(organization_id,user_id,role,status) values
('64000000-0000-4000-8000-000000000021','54000000-0000-4000-8000-000000000001','organization_owner','active'),
('64000000-0000-4000-8000-000000000022','54000000-0000-4000-8000-000000000002','organization_owner','active');
set local role authenticated;
select set_config('request.jwt.claim.sub','54000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"54000000-0000-4000-8000-000000000001","email":"rpc-a@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"64000000-0000-4000-8000-000000000021"}',true);
do $qa$ begin
  begin
    perform public.record_and_post_transaction('transfer',100,now(),'Legacy overload must be denied',null,null,null,null);
    insert into rpc_results values('legacy_non_idempotent_overload_denied',false);
  exception when insufficient_privilege then
    insert into rpc_results values('legacy_non_idempotent_overload_denied',true);
  end;
end $qa$;
insert into rpc_results
select 'idempotent_overload_available',
       has_function_privilege('authenticated',
         'public.record_and_post_transaction(text,numeric,timestamptz,text,uuid,uuid,uuid,uuid,uuid)'::regprocedure,
         'EXECUTE');
insert into rpc_qa values('a_cash',public.create_account_with_opening_balance('RPC A Cash','cash',null,null,'EGP',1000,null));
insert into rpc_qa values('a_bank',public.create_account_with_opening_balance('RPC A Bank','bank',null,null,'EGP',0,null));
select set_config('request.jwt.claim.sub','54000000-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"sub":"54000000-0000-4000-8000-000000000002","email":"rpc-b@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"64000000-0000-4000-8000-000000000022"}',true);
insert into rpc_qa values('b_cash',public.create_account_with_opening_balance('RPC B Cash','cash',null,null,'EGP',1000,null));
select set_config('request.jwt.claim.sub','54000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"54000000-0000-4000-8000-000000000001","email":"rpc-a@kfinvalid.test"}',true);
select set_config('request.headers','{"x-organization-id":"64000000-0000-4000-8000-000000000021"}',true);
do $$ begin
  begin
    perform public.record_and_post_transaction('transfer',100,now(),'Cross tenant attempt',null,null,(select id from rpc_qa where key='a_cash'),(select id from rpc_qa where key='b_cash'),gen_random_uuid());
    insert into rpc_results values('cross_tenant_financial_rpc_rejected',false);
  exception when insufficient_privilege then
    insert into rpc_results values('cross_tenant_financial_rpc_rejected',true);
  end;
end $$;
insert into rpc_qa values('valid_transfer',public.record_and_post_transaction('transfer',100,now(),'Valid tenant transfer',null,null,(select id from rpc_qa where key='a_cash'),(select id from rpc_qa where key='a_bank'),'74000000-0000-4000-8000-000000000001'));
insert into rpc_qa values('valid_transfer_retry',public.record_and_post_transaction('transfer',100,now(),'Valid tenant transfer',null,null,(select id from rpc_qa where key='a_cash'),(select id from rpc_qa where key='a_bank'),'74000000-0000-4000-8000-000000000001'));
insert into rpc_results select 'duplicate_request_reuses_transaction',
 (select id from rpc_qa where key='valid_transfer')=(select id from rpc_qa where key='valid_transfer_retry');
insert into rpc_results select 'duplicate_request_posts_once',
 (select count(*) from public.transactions where id=(select id from rpc_qa where key='valid_transfer'))=1
 and (select count(*) from public.journal_entries where transaction_id=(select id from rpc_qa where key='valid_transfer') and status='posted')=1;
insert into rpc_results
select 'valid_transfer_posted_balanced',
       (select count(*) from public.transactions t join public.journal_entries je on je.transaction_id=t.id
         where t.id=(select id from rpc_qa where key='valid_transfer')
           and t.organization_id='64000000-0000-4000-8000-000000000021'
           and je.organization_id=t.organization_id and je.status='posted'
           and (select sum(jl.debit) from public.journal_lines jl where jl.journal_entry_id=je.id)
             = (select sum(jl.credit) from public.journal_lines jl where jl.journal_entry_id=je.id))=1;
reset role;
do $$ declare failed text; begin
 select string_agg(test,', ') into failed from rpc_results where not passed;
 if failed is not null then raise exception 'Tenant financial RPC QA failed: %',failed; end if;
end $$;
select test,passed,'PASS' status from rpc_results order by test;
rollback;
