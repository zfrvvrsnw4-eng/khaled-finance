-- Allow the dedicated developer entitlement allocation while retaining historical owner rows.
begin;
alter table public.settlement_allocations
  drop constraint settlement_allocations_check;
alter table public.settlement_allocations
  add constraint settlement_allocations_check
  check (
    ((party_type = any (array['owner'::text,'developer'::text,'owner_capital'::text])) and person_id is null)
    or (party_type='investor'::text and person_id is not null)
  );

alter table public.settlement_allocations
  drop constraint settlement_allocations_party_type_check;
alter table public.settlement_allocations
  add constraint settlement_allocations_party_type_check
  check (party_type = any (array['owner'::text,'developer'::text,'owner_capital'::text,'investor'::text]));

alter table public.settlement_allocations
  rename constraint settlement_allocations_baba_profit_cut_check
  to settlement_allocations_developer_profit_share_check;
commit;
