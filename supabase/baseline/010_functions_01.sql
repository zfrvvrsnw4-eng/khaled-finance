-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.allocate_unit_receipt_to_installments()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare v_remaining numeric(18,2); v_inst record; v_alloc numeric(18,2);
begin
 if new.status <> 'completed' then return new; end if;
 v_remaining := new.amount;
 for v_inst in
  select i.id, i.amount - coalesce((
    select sum(a.amount) from public.unit_installment_allocations a where a.installment_id=i.id
  ),0) as balance
  from public.unit_installments i
  where i.sale_id=new.sale_id
    and i.amount > coalesce((select sum(a.amount) from public.unit_installment_allocations a where a.installment_id=i.id),0)
  order by i.due_date,i.installment_no
  for update of i
 loop
  exit when v_remaining <= 0;
  v_alloc := least(v_remaining,v_inst.balance);
  insert into public.unit_installment_allocations(installment_id,receipt_id,amount)
  values(v_inst.id,new.id,v_alloc);
  v_remaining := v_remaining-v_alloc;
 end loop;
 return new;
end;
$function$
;
