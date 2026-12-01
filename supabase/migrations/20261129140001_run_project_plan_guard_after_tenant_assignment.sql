begin;

drop trigger if exists enforce_project_plan_entitlements on public.projects;
drop trigger if exists zz_enforce_project_plan_entitlements on public.projects;
-- Run after trg_assign_organization_id so NEW.organization_id is populated from the active tenant context.
create trigger zz_enforce_project_plan_entitlements
before insert or update of organization_id, project_type on public.projects
for each row execute function private.enforce_project_plan_entitlements();

commit;
