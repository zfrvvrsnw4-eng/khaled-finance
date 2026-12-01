-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.record_unit_reservation_deposit(p_reservation_id uuid, p_account_id uuid, p_amount numeric, p_receipt_date timestamp with time zone, p_notes text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_res public.unit_reservations%rowtype; v_unit public.project_units%rowtype; v_cash public.accounts%rowtype;
 v_liability public.accounts%rowtype; v_existing public.unit_reservation_deposits%rowtype;
 v_tx_id uuid; v_entry_id uuid; v_deposit_id uuid; v_collected numeric(18,2); v_description text;
begin
 if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then raise exception 'غير مصرح بتسجيل عربون الحجز'; end if;
 if p_request_id is null or p_amount is null or p_amount<=0 then raise exception 'مبلغ العربون ورقم الطلب مطلوبان ويجب أن يكون المبلغ أكبر من صفر'; end if;
 perform pg_advisory_xact_lock(hashtextextended('unit-reservation-deposit:'||p_request_id::text,0));
 select * into v_existing from public.unit_reservation_deposits where request_id=p_request_id;
 if found then
  if v_existing.reservation_id is distinct from p_reservation_id or v_existing.account_id is distinct from p_account_id or v_existing.amount is distinct from p_amount then raise exception 'رقم الطلب مستخدم لعربون مختلف'; end if;
  return v_existing.id;
 end if;
 if exists(select 1 from public.transactions where request_id=p_request_id) then raise exception 'رقم الطلب مستخدم في حركة مالية أخرى'; end if;
 select * into v_res from public.unit_reservations where id=p_reservation_id for update;
 if not found or v_res.status<>'active' then raise exception 'الحجز غير موجود أو لم يعد نشطًا'; end if;
 select * into v_unit from public.project_units where id=v_res.unit_id;
 if not found then raise exception 'الوحدة المرتبطة بالحجز غير موجودة'; end if;
 select coalesce(sum(d.amount),0) into v_collected from public.unit_reservation_deposits d where d.reservation_id=p_reservation_id;
 if p_amount>greatest(v_res.deposit_agreed-v_collected,0) then raise exception 'مبلغ العربون يتجاوز المتبقي المتفق عليه: %',greatest(v_res.deposit_agreed-v_collected,0); end if;
 select * into v_cash from public.accounts where id=p_account_id for update;
 if not found or not v_cash.is_active or v_cash.account_type not in ('cash','bank') or v_cash.currency<>'EGP' or (v_cash.project_id is not null and v_cash.project_id<>v_unit.project_id) then raise exception 'اختر خزينة أو بنكًا نشطًا بالجنيه المصري وضمن نطاق المشروع'; end if;
 select * into v_liability from public.accounts where project_id=v_unit.project_id and account_type='liability' and normal_balance='credit' and account_category='unit_reservation_deposits' and currency='EGP' and is_active order by created_at limit 1 for update;
 if not found then raise exception 'أنشئ حساب التزامات مرتبطًا بالمشروع، وطبيعة الرصيد دائن، وفئة الحساب unit_reservation_deposits'; end if;
 v_description:='تحصيل عربون حجز وحدة '||v_unit.unit_code||' - '||v_res.customer_name;
 insert into public.transactions(transaction_type,amount,transaction_date,description,project_id,person_id,from_account_id,to_account_id,request_id)
 values('transfer',p_amount,coalesce(p_receipt_date,now()),v_description,v_unit.project_id,null,v_liability.id,v_cash.id,p_request_id) returning id into v_tx_id;
 insert into public.journal_entries(entry_date,description,status,transaction_id) values(coalesce(p_receipt_date,now()),v_description,'draft',v_tx_id) returning id into v_entry_id;
 insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description) values(v_entry_id,v_cash.id,p_amount,0,v_description),(v_entry_id,v_liability.id,0,p_amount,v_description);
 update public.journal_entries set status='posted' where id=v_entry_id and status='draft';
 if not found then raise exception 'فشل ترحيل قيد عربون الحجز'; end if;
 insert into public.unit_reservation_deposits(reservation_id,account_id,liability_account_id,amount,receipt_date,notes,request_id,transaction_id,created_by)
 values(p_reservation_id,v_cash.id,v_liability.id,p_amount,coalesce(p_receipt_date,now()),nullif(btrim(p_notes),''),p_request_id,v_tx_id,auth.uid()) returning id into v_deposit_id;
 return v_deposit_id;
end;
$function$
;
