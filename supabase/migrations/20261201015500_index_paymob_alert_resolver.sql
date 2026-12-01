-- Cover the resolver foreign key for efficient user-reference checks.
create index if not exists paymob_duplicate_charge_alerts_resolved_by_idx on public.paymob_duplicate_charge_alerts(resolved_by);