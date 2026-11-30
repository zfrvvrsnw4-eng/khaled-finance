-- Run ONLY against khaled-finance-commercial-dev. All fixture rows roll back.
-- Verifies the exact column-level updates used by the commercial UI and role boundaries.
BEGIN;
CREATE TEMP TABLE update_qa(test text primary key,passed boolean not null);
GRANT INSERT,SELECT ON update_qa TO authenticated;

INSERT INTO auth.users(id,aud,role,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,is_sso_user,is_anonymous)
VALUES
('56000000-0000-4000-8000-000000000001','authenticated','authenticated','update-owner@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('56000000-0000-4000-8000-000000000002','authenticated','authenticated','update-operator@kfinvalid.test',now(),'{}','{}',now(),now(),false,false),
('56000000-0000-4000-8000-000000000003','authenticated','authenticated','update-viewer@kfinvalid.test',now(),'{}','{}',now(),now(),false,false);

INSERT INTO public.organizations(id,legal_name,display_name)
VALUES ('66000000-0000-4000-8000-000000000041','Update QA Org','Update QA');
INSERT INTO public.subscriptions(organization_id,plan_id,status,current_period_start,current_period_end,provider)
SELECT '66000000-0000-4000-8000-000000000041',id,'active',now(),now()+interval '1 month','manual'
FROM public.subscription_plans WHERE code='professional_monthly';
INSERT INTO public.organization_members(organization_id,user_id,role,status) VALUES
('66000000-0000-4000-8000-000000000041','56000000-0000-4000-8000-000000000001','organization_owner','active'),
('66000000-0000-4000-8000-000000000041','56000000-0000-4000-8000-000000000002','operator','active'),
('66000000-0000-4000-8000-000000000041','56000000-0000-4000-8000-000000000003','viewer','active');
SELECT set_config('request.jwt.claim.sub','56000000-0000-4000-8000-000000000001',true);
SELECT set_config('request.jwt.claims','{"sub":"56000000-0000-4000-8000-000000000001","email":"update-owner@kfinvalid.test"}',true);
SELECT set_config('request.headers','{"x-organization-id":"66000000-0000-4000-8000-000000000041"}',true);

INSERT INTO public.projects(id,project_name,organization_id,project_type)
VALUES ('66000000-0000-4000-8000-000000000042','Update QA Project','66000000-0000-4000-8000-000000000041','real_estate');
INSERT INTO public.people(id,full_name,organization_id)
VALUES ('66000000-0000-4000-8000-000000000043','Update QA Person','66000000-0000-4000-8000-000000000041');
INSERT INTO public.accounts(id,account_name,account_type,organization_id)
VALUES ('66000000-0000-4000-8000-000000000044','Update QA Cash','cash','66000000-0000-4000-8000-000000000041');
INSERT INTO public.agreements(id,project_id,person_id,capital_amount,organization_id)
VALUES ('66000000-0000-4000-8000-000000000045','66000000-0000-4000-8000-000000000042','66000000-0000-4000-8000-000000000043',1000,'66000000-0000-4000-8000-000000000041');
INSERT INTO public.project_units(id,project_id,unit_code,organization_id)
VALUES ('66000000-0000-4000-8000-000000000046','66000000-0000-4000-8000-000000000042','U-1','66000000-0000-4000-8000-000000000041');
INSERT INTO public.unit_reservations(id,unit_id,customer_name,organization_id)
VALUES ('66000000-0000-4000-8000-000000000047','66000000-0000-4000-8000-000000000046','QA Customer','66000000-0000-4000-8000-000000000041');

SET LOCAL ROLE authenticated;
UPDATE public.accounts SET account_name='Owner Updated Cash',account_category='updated' WHERE id='66000000-0000-4000-8000-000000000044';
UPDATE public.agreements SET capital_amount=2000,notes='Owner updated' WHERE id='66000000-0000-4000-8000-000000000045';
UPDATE public.projects SET status='suspended' WHERE id='66000000-0000-4000-8000-000000000042';
UPDATE public.people SET full_name='Updated QA Person',phone='01000000000',notes='Profile updated',is_active=false WHERE id='66000000-0000-4000-8000-000000000043';
UPDATE public.unit_reservations SET status='cancelled',updated_at=now() WHERE id='66000000-0000-4000-8000-000000000047';
INSERT INTO update_qa SELECT 'owner_can_update_scoped_ui_fields',
 (SELECT account_name='Owner Updated Cash' FROM public.accounts WHERE id='66000000-0000-4000-8000-000000000044')
 AND (SELECT capital_amount=2000 FROM public.agreements WHERE id='66000000-0000-4000-8000-000000000045')
 AND (SELECT valid_to IS NULL AND NOT is_terminated FROM public.agreements WHERE id='66000000-0000-4000-8000-000000000045')
 AND (SELECT status='suspended' FROM public.projects WHERE id='66000000-0000-4000-8000-000000000042')
 AND (SELECT is_active=false AND full_name='Updated QA Person' AND phone='01000000000' AND notes='Profile updated' FROM public.people WHERE id='66000000-0000-4000-8000-000000000043')
 AND (SELECT status='cancelled' FROM public.unit_reservations WHERE id='66000000-0000-4000-8000-000000000047')
 AND (SELECT status='available' FROM public.project_units WHERE id='66000000-0000-4000-8000-000000000046');
DO $qa$ BEGIN
 BEGIN
  UPDATE public.agreements SET valid_to=current_date
  WHERE id='66000000-0000-4000-8000-000000000045' AND is_terminated=false;
  INSERT INTO update_qa VALUES('active_agreement_cannot_get_end_date',false);
 EXCEPTION WHEN insufficient_privilege THEN
  INSERT INTO update_qa VALUES('active_agreement_cannot_get_end_date',true);
 END;
END $qa$;
UPDATE public.agreements SET is_terminated=true,valid_to=current_date
WHERE id='66000000-0000-4000-8000-000000000045';
INSERT INTO update_qa
SELECT 'explicit_termination_can_set_end_date',
       is_terminated AND valid_to=current_date
FROM public.agreements WHERE id='66000000-0000-4000-8000-000000000045';

SELECT set_config('request.jwt.claim.sub','56000000-0000-4000-8000-000000000002',true);
SELECT set_config('request.jwt.claims','{"sub":"56000000-0000-4000-8000-000000000002","email":"update-operator@kfinvalid.test"}',true);
DO $qa$ DECLARE n integer; BEGIN
 UPDATE public.accounts SET account_name='Operator Must Not Update' WHERE id='66000000-0000-4000-8000-000000000044';
 GET DIAGNOSTICS n = ROW_COUNT;
 INSERT INTO update_qa VALUES('operator_account_update_blocked',n=0);
END $qa$;
DO $qa$ DECLARE n integer; BEGIN
 UPDATE public.agreements SET capital_amount=3000 WHERE id='66000000-0000-4000-8000-000000000045';
 GET DIAGNOSTICS n = ROW_COUNT;
 INSERT INTO update_qa VALUES('operator_agreement_update_blocked',n=0);
END $qa$;
UPDATE public.projects SET status='active' WHERE id='66000000-0000-4000-8000-000000000042';
UPDATE public.people SET full_name='Operator Updated Person',phone='01111111111',notes='Operator profile edit',is_active=true WHERE id='66000000-0000-4000-8000-000000000043';
INSERT INTO update_qa SELECT 'operator_can_update_operational_fields',
 (SELECT status='active' FROM public.projects WHERE id='66000000-0000-4000-8000-000000000042')
 AND (SELECT is_active=true AND full_name='Operator Updated Person' AND phone='01111111111' AND notes='Operator profile edit' FROM public.people WHERE id='66000000-0000-4000-8000-000000000043');

SELECT set_config('request.jwt.claim.sub','56000000-0000-4000-8000-000000000003',true);
SELECT set_config('request.jwt.claims','{"sub":"56000000-0000-4000-8000-000000000003","email":"update-viewer@kfinvalid.test"}',true);
UPDATE public.projects SET status='suspended' WHERE id='66000000-0000-4000-8000-000000000042';
INSERT INTO update_qa SELECT 'viewer_cannot_update_project',
 (SELECT status='active' FROM public.projects WHERE id='66000000-0000-4000-8000-000000000042');
UPDATE public.people SET full_name='Viewer Forbidden' WHERE id='66000000-0000-4000-8000-000000000043';
INSERT INTO update_qa SELECT 'viewer_cannot_update_people',
 (SELECT full_name='Operator Updated Person' FROM public.people WHERE id='66000000-0000-4000-8000-000000000043');

RESET ROLE;
DO $qa$ DECLARE failed text; BEGIN
 SELECT string_agg(test,', ') INTO failed FROM update_qa WHERE NOT passed;
 IF failed IS NOT NULL THEN RAISE EXCEPTION 'Scoped update QA failed: %',failed; END IF;
END $qa$;
SELECT test,passed,'PASS' status FROM update_qa ORDER BY test;
ROLLBACK;
