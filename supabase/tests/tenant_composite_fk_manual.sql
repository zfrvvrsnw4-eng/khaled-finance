-- Run ONLY against khaled-finance-commercial-dev. All fixture rows roll back.
begin;
create temp table tenant_fk_qa(test text primary key, passed boolean not null);
insert into public.organizations(id,legal_name,display_name) values
('61000000-0000-4000-8000-000000000001','Tenant A QA','Tenant A'),
('61000000-0000-4000-8000-000000000002','Tenant B QA','Tenant B');
insert into public.projects(id,project_name,organization_id) values
('62000000-0000-4000-8000-000000000001','Project A','61000000-0000-4000-8000-000000000001'),
('62000000-0000-4000-8000-000000000002','Project B','61000000-0000-4000-8000-000000000002');
insert into public.people(id,full_name,organization_id) values
('63000000-0000-4000-8000-000000000001','Person A','61000000-0000-4000-8000-000000000001'),
('63000000-0000-4000-8000-000000000002','Person B','61000000-0000-4000-8000-000000000002');
insert into public.accounts(id,account_name,account_type,owner_person_id,organization_id)
values('63500000-0000-4000-8000-000000000001','Account A','cash','63000000-0000-4000-8000-000000000001','61000000-0000-4000-8000-000000000001');
insert into public.transactions(id,transaction_type,amount,project_id,person_id,from_account_id,organization_id)
values('63700000-0000-4000-8000-000000000001','investment',1000,'62000000-0000-4000-8000-000000000001','63000000-0000-4000-8000-000000000001','63500000-0000-4000-8000-000000000001','61000000-0000-4000-8000-000000000001');

do $$ begin
  begin
    insert into public.agreements(id,project_id,person_id,capital_amount,organization_id)
    values('64000000-0000-4000-8000-000000000001','62000000-0000-4000-8000-000000000001','63000000-0000-4000-8000-000000000002',1000,'61000000-0000-4000-8000-000000000001');
    insert into tenant_fk_qa values('agreement_cross_tenant_person_rejected',false);
  exception when foreign_key_violation then
    insert into tenant_fk_qa values('agreement_cross_tenant_person_rejected',true);
  end;
  begin
    insert into public.accounts(id,account_name,account_type,owner_person_id,organization_id)
    values('63500000-0000-4000-8000-000000000002','Invalid Account','cash','63000000-0000-4000-8000-000000000002','61000000-0000-4000-8000-000000000001');
    insert into tenant_fk_qa values('account_cross_tenant_owner_rejected',false);
  exception when foreign_key_violation then
    insert into tenant_fk_qa values('account_cross_tenant_owner_rejected',true);
  end;
  begin
    insert into public.journal_entries(id,description,transaction_id,organization_id)
    values('64500000-0000-4000-8000-000000000001','Invalid journal link','63700000-0000-4000-8000-000000000001','61000000-0000-4000-8000-000000000002');
    insert into tenant_fk_qa values('journal_cross_tenant_transaction_rejected',false);
  exception when foreign_key_violation then
    insert into tenant_fk_qa values('journal_cross_tenant_transaction_rejected',true);
  end;
end $$;
insert into tenant_fk_qa
select 'all_59_composite_constraints_present',
       count(*)=59
from pg_constraint
where contype='f' and conname like 'tenant\_%' escape '\';
do $$ declare failed text; begin
  select string_agg(test,', ') into failed from tenant_fk_qa where not passed;
  if failed is not null then raise exception 'Tenant FK tests failed: %',failed; end if;
end $$;
select test,passed,'PASS' status from tenant_fk_qa order by test;
rollback;
