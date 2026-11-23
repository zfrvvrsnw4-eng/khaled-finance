-- Run ONLY against khaled-finance-commercial-dev.
-- Exercises invitation authorization and membership creation; all fixtures roll back.
begin;
create temp table invitation_qa(test text primary key,result integer,expected integer);
create temp table invitation_fixture(id uuid);
grant insert,select on invitation_qa,invitation_fixture to authenticated;

insert into auth.users(id,aud,role,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,is_sso_user,is_anonymous)
values
('50000000-0000-4000-8000-000000000001','authenticated','authenticated','invite-owner@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('50000000-0000-4000-8000-000000000002','authenticated','authenticated','invitee@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('50000000-0000-4000-8000-000000000003','authenticated','authenticated','intruder@kfinvalid.test',now(),'{}','{}',now(),now(),false,false);

insert into public.organizations(id,legal_name,display_name)
values ('60000000-0000-4000-8000-000000000001','Invite QA Org','Invite QA');
insert into public.organization_members(organization_id,user_id,role,status)
values ('60000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','organization_owner','active');

set local role authenticated;
select set_config('request.jwt.claim.sub','50000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"50000000-0000-4000-8000-000000000001","email":"invite-owner@kfinvalid.test"}',true);
insert into invitation_fixture
select public.create_organization_invitation('60000000-0000-4000-8000-000000000001','INVITEE@KFINVALID.TEST','accountant');
insert into invitation_qa values ('owner_created_invitation',1,1);

do $$ begin
  begin
    insert into public.organization_members(organization_id,user_id,role,status)
    values ('60000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000003','organization_owner','active');
    insert into invitation_qa values ('direct_membership_insert_blocked',0,1);
  exception when insufficient_privilege then
    insert into invitation_qa values ('direct_membership_insert_blocked',1,1);
  end;
end $$;

select set_config('request.jwt.claim.sub','50000000-0000-4000-8000-000000000003',true);
select set_config('request.jwt.claims','{"sub":"50000000-0000-4000-8000-000000000003","email":"intruder@kfinvalid.test"}',true);
insert into invitation_qa
select 'unrelated_user_cannot_read_invitation',count(*)::int,0
from public.organization_invitations;

select set_config('request.jwt.claim.sub','50000000-0000-4000-8000-000000000002',true);
select set_config('request.jwt.claims','{"sub":"50000000-0000-4000-8000-000000000002","email":"invitee@kfinvalid.test"}',true);
insert into invitation_qa
select 'invited_email_can_read_invitation',count(*)::int,1
from public.organization_invitations;

select public.accept_organization_invitation((select id from invitation_fixture));
insert into invitation_qa
select 'invitee_added_as_accountant',count(*)::int,1
from public.organization_members
where organization_id='60000000-0000-4000-8000-000000000001'
  and user_id='50000000-0000-4000-8000-000000000002'
  and role='accountant' and status='active';

select set_config('request.jwt.claim.sub','50000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"sub":"50000000-0000-4000-8000-000000000001","email":"invite-owner@kfinvalid.test"}',true);
insert into invitation_qa
select 'invitation_marked_accepted',count(*)::int,1
from public.organization_invitations
where organization_id='60000000-0000-4000-8000-000000000001'
  and accepted_by='50000000-0000-4000-8000-000000000002';

reset role;
do $$ declare failures text; begin
  select string_agg(test||'='||result::text||' expected '||expected::text,', ' order by test)
  into failures from invitation_qa where result<>expected;
  if failures is not null then raise exception 'Invitation QA failed: %',failures; end if;
end $$;
select test,result,expected,'PASS' as status from invitation_qa order by test;
rollback;
