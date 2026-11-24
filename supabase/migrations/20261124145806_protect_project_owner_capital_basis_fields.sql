create or replace function public.guard_project_owner_capital_basis_fields()
returns trigger
language plpgsql
set search_path = pg_catalog, public, pg_temp
as $$
begin
  if current_user in ('postgres','service_role') then
    if TG_OP='DELETE' then return OLD; end if;
    return NEW;
  end if;

  if TG_OP='INSERT' then
    if coalesce(NEW.owner_capital_basis_confirmed,false)
       or coalesce(NEW.owner_capital_opening_amount,0) <> 0
       or NEW.owner_capital_basis_confirmed_at is not null
       or NEW.owner_capital_basis_confirmed_by is not null
       or NEW.owner_capital_basis_description is not null
       or NEW.owner_capital_basis_effective_date is not null
       or NEW.owner_capital_basis_request_id is not null then
      raise exception 'يجب إثبات أساس رأس مال المالك من خلال إجراء التأكيد المعتمد فقط';
    end if;
    return NEW;
  end if;

  if NEW.owner_capital_basis_confirmed is distinct from OLD.owner_capital_basis_confirmed
     or NEW.owner_capital_opening_amount is distinct from OLD.owner_capital_opening_amount
     or NEW.owner_capital_basis_confirmed_at is distinct from OLD.owner_capital_basis_confirmed_at
     or NEW.owner_capital_basis_confirmed_by is distinct from OLD.owner_capital_basis_confirmed_by
     or NEW.owner_capital_basis_description is distinct from OLD.owner_capital_basis_description
     or NEW.owner_capital_basis_effective_date is distinct from OLD.owner_capital_basis_effective_date
     or NEW.owner_capital_basis_request_id is distinct from OLD.owner_capital_basis_request_id then
    raise exception 'لا يمكن تعديل أساس رأس مال المالك مباشرة؛ استخدم إجراء رأس المال المعتمد';
  end if;
  return NEW;
end;
$$;

drop trigger if exists guard_project_owner_capital_basis_fields on public.projects;
create trigger guard_project_owner_capital_basis_fields
before insert or update on public.projects
for each row execute function public.guard_project_owner_capital_basis_fields();

revoke all on function public.guard_project_owner_capital_basis_fields() from public,anon,authenticated;
