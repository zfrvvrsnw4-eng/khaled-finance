begin;

alter table public.people
  add column if not exists party_type text not null default 'general',
  add column if not exists email text,
  add column if not exists address text,
  add column if not exists tax_number text;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.people'::regclass
      and conname = 'people_party_type_check'
  ) then
    alter table public.people
      add constraint people_party_type_check
      check (party_type in ('general','customer','supplier','both'));
  end if;
end $$;

create index if not exists people_org_party_active_idx
  on public.people (organization_id, party_type, is_active, full_name);

commit;
