-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.convert_active_reservations_on_unit_sale()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_res public.unit_reservations%rowtype; v_unit public.project_units%rowtype; v_deposit public.unit_reservation_deposits%rowtype;
 v_liability public.accounts%rowtype; v_revenue public.accounts%rowtype;
 v_refunded numeric(18,2); v_apply numeric(18,2); v_total_applied numeric(18,2):=0;
 v_existing_receipts numeric(18,2):=0; v_liability_balance numeric(18,2);
 v_tx uuid; v_entry uuid; v_receipt uuid; v_request uuid; v_description text;
begin
 if new.status<>'active' or (tg_op<>'INSERT' and old.status is not distinct from new.status) then return new; end if;
 if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then raise exception 'غير مصرح بتحويل الحجز إلى عقد بيع'; end if;
 select * into v_res from public.unit_reservations where unit_id=new.unit_id and status='active' for update;
 if not found then return new; end if;
 select * into v_unit from public.project_units where id=new.unit_id;
 if not found then raise exception 'الوحدة المرتبطة بعقد البيع غير موجودة'; end if;
 select coalesce(sum(r.amount),0) into v_existing_receipts from public.unit_sale_receipts r where r.sale_id=new.id and r.status='completed';
 for v_deposit in select * from public.unit_reservation_deposits where reservation_id=v_res.id order by receipt_date,id for update loop
   select coalesce(sum(x.amount),0) into v_refunded from public.unit_reservation_deposit_refunds x where x.deposit_id=v_deposit.id;
   v_apply:=greatest(v_deposit.amount-v_refunded,0);
   if v_apply<=0 then continue; end if;
   v_total_applied:=v_total_applied+v_apply;
   if v_total_applied+v_existing_receipts>new.sale_price then raise exception 'صافي العربون بعد الاستردادات أكبر من قيمة عقد البيع. يجب رد الفرق قبل تسجيل البيع'; end if;
   select * into v_liability from public.accounts where id=v_deposit.liability_account_id and is_active for update;
   if not found or v_liability.account_type<>'liability' or v_liability.normal_balance<>'credit' or v_liability.project_id is distinct from v_unit.project_id or v_liability.currency<>'EGP' then raise exception 'حساب التزام العربون غير صالح أو غير نشط'; end if;
   select v_liability.opening_balance+coalesce(sum(jl.credit-jl.debit),0) into v_liability_balance from public.journal_lines jl join public.journal_entries je on je.id=jl.journal_entry_id where jl.account_id=v_liability.id and je.status='posted';
   if v_liability_balance<v_apply then raise exception 'رصيد التزام العربون غير كافٍ لترحيله إلى عقد البيع'; end if;
   select * into v_revenue from public.accounts where project_id=v_unit.project_id and account_type='revenue' and normal_balance='credit' and currency='EGP' and is_active and account_name not ilike '%test%' and account_name not ilike '%تجريب%' order by created_at limit 1 for update;
   if not found then raise exception 'أنشئ حساب إيرادات نشطًا للمشروع قبل تحويل العربون إلى دفعة بيع'; end if;
   v_description:='ترحيل عربون حجز إلى دفعة بيع الوحدة '||v_unit.unit_code||' - '||v_res.customer_name;
   v_request:=gen_random_uuid();
   insert into public.transactions(transaction_type,amount,transaction_date,description,project_id,person_id,from_account_id,to_account_id,request_id)
   values('transfer',v_apply,now(),v_description,v_unit.project_id,null,v_liability.id,v_revenue.id,v_request) returning id into v_tx;
   insert into public.journal_entries(entry_date,description,status,transaction_id) values(now(),v_description,'draft',v_tx) returning id into v_entry;
   insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description) values(v_entry,v_liability.id,v_apply,0,v_description),(v_entry,v_revenue.id,0,v_apply,v_description);
   update public.journal_entries set status='posted' where id=v_entry and status='draft';
   if not found then raise exception 'فشل ترحيل قيد تسوية العربون'; end if;
   insert into public.unit_sale_receipts(sale_id,account_id,amount,receipt_date,reference_number,notes,request_id,transaction_id,status)
   values(new.id,v_deposit.account_id,v_apply,now(),'RESERVATION-'||v_res.id::text,'دفعة محولة من عربون الحجز',gen_random_uuid(),v_tx,'completed') returning id into v_receipt;
   insert into public.unit_reservation_deposit_applications(deposit_id,sale_id,amount,receipt_id,transaction_id) values(v_deposit.id,new.id,v_apply,v_receipt,v_tx);
 end loop;
 update public.unit_reservations set status='converted',updated_at=now() where id=v_res.id and status='active';
 return new;
end;
$function$
;
