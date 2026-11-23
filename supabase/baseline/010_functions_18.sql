-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.record_unit_reservation_deposit_refund(p_deposit_id uuid, p_account_id uuid, p_amount numeric, p_refund_date timestamp with time zone, p_notes text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_deposit public.unit_reservation_deposits%rowtype;
 v_res public.unit_reservations%rowtype;
 v_unit public.project_units%rowtype;
 v_cash public.accounts%rowtype;
 v_liability public.accounts%rowtype;
 v_existing public.unit_reservation_deposit_refunds%rowtype;
 v_refunded numeric(18,2);
 v_liability_balance numeric(18,2);
 v_cash_balance numeric(18,2);
 v_tx_id uuid;
 v_entry_id uuid;
 v_refund_id uuid;
 v_description text;
 v_reservation_id uuid;
begin
 if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then raise exception 'غير مصرح برد عربون الحجز'; end if;
 if p_request_id is null or p_amount is null or p_amount<=0 or p_deposit_id is null or p_account_id is null then raise exception 'بيانات رد العربون غير مكتملة'; end if;
 perform pg_advisory_xact_lock(hashtextextended('unit-reservation-deposit-refund:'||p_request_id::text,0));
 select * into v_existing from public.unit_reservation_deposit_refunds where request_id=p_request_id;
 if found then
  if v_existing.deposit_id is distinct from p_deposit_id or v_existing.account_id is distinct from p_account_id or v_existing.amount is distinct from p_amount then raise exception 'رقم الطلب مستخدم لعملية رد مختلفة'; end if;
  return v_existing.id;
 end if;
 if exists(select 1 from public.transactions where request_id=p_request_id) then raise exception 'رقم الطلب مستخدم في حركة مالية أخرى'; end if;
 select reservation_id into v_reservation_id from public.unit_reservation_deposits where id=p_deposit_id;
 if not found then raise exception 'إيصال العربون غير موجود'; end if;
 select * into v_res from public.unit_reservations where id=v_reservation_id for update;
 if not found or v_res.status='converted' then raise exception 'لا يمكن رد عربون حجز تم تحويله إلى عقد بيع'; end if;
 select * into v_deposit from public.unit_reservation_deposits where id=p_deposit_id for update;
 if not found then raise exception 'إيصال العربون غير موجود'; end if;
 select * into v_unit from public.project_units where id=v_res.unit_id;
 if not found then raise exception 'الوحدة غير موجودة'; end if;
 select coalesce(sum(r.amount),0) into v_refunded from public.unit_reservation_deposit_refunds r where r.deposit_id=p_deposit_id;
 if p_amount>greatest(v_deposit.amount-v_refunded,0) then raise exception 'مبلغ الرد يتجاوز المتبقي من هذا العربون: %',greatest(v_deposit.amount-v_refunded,0); end if;
 select * into v_cash from public.accounts where id=p_account_id for update;
 if not found or not v_cash.is_active or v_cash.account_type not in ('cash','bank') or v_cash.currency<>'EGP' or (v_cash.project_id is not null and v_cash.project_id<>v_unit.project_id) then raise exception 'اختر خزينة أو بنكًا نشطًا بالجنيه المصري وضمن نطاق المشروع'; end if;
 select * into v_liability from public.accounts where id=v_deposit.liability_account_id and is_active for update;
 if not found or v_liability.account_type<>'liability' or v_liability.normal_balance<>'credit' or v_liability.project_id is distinct from v_unit.project_id or v_liability.currency<>'EGP' then raise exception 'حساب التزام العربون غير صالح أو غير نشط'; end if;
 select v_liability.opening_balance+coalesce(sum(jl.credit-jl.debit),0) into v_liability_balance from public.journal_lines jl join public.journal_entries je on je.id=jl.journal_entry_id where jl.account_id=v_liability.id and je.status='posted';
 if v_liability_balance<p_amount then raise exception 'رصيد التزام العربون غير كافٍ للرد'; end if;
 select v_cash.opening_balance+coalesce(sum(jl.debit-jl.credit),0) into v_cash_balance from public.journal_lines jl join public.journal_entries je on je.id=jl.journal_entry_id where jl.account_id=v_cash.id and je.status='posted';
 if v_cash_balance<p_amount then raise exception 'رصيد الخزينة أو البنك غير كافٍ للرد'; end if;
 v_description:='رد عربون حجز وحدة '||v_unit.unit_code||' - '||v_res.customer_name;
 insert into public.transactions(transaction_type,amount,transaction_date,description,project_id,person_id,from_account_id,to_account_id,request_id)
 values('transfer',p_amount,coalesce(p_refund_date,now()),v_description,v_unit.project_id,null,v_cash.id,v_liability.id,p_request_id) returning id into v_tx_id;
 insert into public.journal_entries(entry_date,description,status,transaction_id) values(coalesce(p_refund_date,now()),v_description,'draft',v_tx_id) returning id into v_entry_id;
 insert into public.journal_lines(journal_entry_id,account_id,debit,credit,description) values(v_entry_id,v_liability.id,p_amount,0,v_description),(v_entry_id,v_cash.id,0,p_amount,v_description);
 update public.journal_entries set status='posted' where id=v_entry_id and status='draft';
 if not found then raise exception 'فشل ترحيل قيد رد العربون'; end if;
 insert into public.unit_reservation_deposit_refunds(deposit_id,account_id,amount,refund_date,notes,request_id,transaction_id,created_by)
 values(p_deposit_id,p_account_id,p_amount,coalesce(p_refund_date,now()),nullif(btrim(p_notes),''),p_request_id,v_tx_id,auth.uid()) returning id into v_refund_id;
 return v_refund_id;
end;
$function$
;
