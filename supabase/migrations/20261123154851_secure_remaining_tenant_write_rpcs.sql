-- Secure remaining customer-facing financial write RPCs.

-- These SECURITY DEFINER functions resolve and verify the active tenant before writes.

-- The legacy unscoped settlement preparation function is disabled; v2 is the scoped path.

begin;

CREATE OR REPLACE FUNCTION public.create_unit_installment_schedule(p_sale_id uuid, p_installment_count integer, p_first_due_date date)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'pg_temp'
AS $function$
declare
  v_sale public.unit_sales%rowtype;
  v_paid numeric(18,2);
  v_remaining numeric(18,2);
  v_base_cents bigint;
  v_total_cents bigint;
  v_amount numeric(18,2);
  v_inst_id uuid;
  v_receipt record;
  v_inst record;
  v_receipt_left numeric(18,2);
  v_inst_left numeric(18,2);
  v_alloc numeric(18,2);
  v_count integer := 0;
  i integer;
  v_due date;
begin
  perform private.require_financial_record_org('unit_sales', p_sale_id);
  if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then
    raise exception 'غير مصرح بإنشاء جدول أقساط';
  end if;
  if p_sale_id is null or p_first_due_date is null or p_installment_count is null
     or p_installment_count < 1 or p_installment_count > 120 then
    raise exception 'بيانات جدول الأقساط غير صحيحة';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('unit-installment-schedule:'||p_sale_id::text,0));
  select * into v_sale from public.unit_sales where id=p_sale_id and status='active' for update;
  if not found then raise exception 'عقد البيع غير موجود أو غير نشط'; end if;

  if exists(select 1 from public.unit_installments where sale_id=p_sale_id) then
    raise exception 'يوجد جدول أقساط لهذا العقد بالفعل';
  end if;

  select coalesce(sum(amount),0) into v_paid
  from public.unit_sale_receipts where sale_id=p_sale_id and status='completed';

  v_remaining := round(v_sale.sale_price-v_paid,2);
  if v_remaining <= 0 then raise exception 'لا يوجد رصيد متبقٍ لإنشاء أقساط'; end if;

  v_total_cents := round(v_remaining*100)::bigint;
  v_base_cents := v_total_cents / p_installment_count;

  for i in 1..p_installment_count loop
    v_due := (p_first_due_date + (i-1)*interval '1 month')::date;
    v_amount := case when i=p_installment_count
      then (v_total_cents-v_base_cents*(p_installment_count-1))/100.0
      else v_base_cents/100.0 end;
    insert into public.unit_installments(sale_id,installment_no,due_date,amount,description)
    values(p_sale_id,i,v_due,v_amount,'قسط '||i||' من عقد '||left(p_sale_id::text,8))
    returning id into v_inst_id;
    v_count := v_count+1;
  end loop;

  -- Allocate receipts collected before the installment plan existed, oldest first.
  for v_receipt in
    select id,amount from public.unit_sale_receipts
    where sale_id=p_sale_id and status='completed'
    order by receipt_date,id
  loop
    v_receipt_left := v_receipt.amount;
    for v_inst in
      select i.id,i.amount-coalesce((select sum(a.amount) from public.unit_installment_allocations a where a.installment_id=i.id),0) as balance
      from public.unit_installments i
      where i.sale_id=p_sale_id
      order by i.due_date,i.installment_no
    loop
      exit when v_receipt_left <= 0;
      v_inst_left := greatest(v_inst.balance,0);
      if v_inst_left > 0 then
        v_alloc := least(v_receipt_left,v_inst_left);
        insert into public.unit_installment_allocations(installment_id,receipt_id,amount)
        values(v_inst.id,v_receipt.id,v_alloc);
        v_receipt_left := v_receipt_left-v_alloc;
      end if;
    end loop;
    if v_receipt_left > 0 then
      raise exception 'تعذر توزيع كامل إيصال التحصيل على الأقساط';
    end if;
  end loop;

  return v_count;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.record_project_cost(p_project_id uuid, p_cost_type text, p_amount numeric, p_cost_date timestamp with time zone, p_description text, p_account_id uuid, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'pg_temp'
AS $function$
declare
 v_account public.accounts%rowtype;
 v_expense_account_id uuid;
 v_existing public.project_cost_entries%rowtype;
 v_transaction_id uuid;
 v_cost_id uuid;
begin
  perform private.require_financial_record_org('projects', p_project_id);
  perform private.require_financial_record_org('accounts', p_account_id);
 if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then raise exception 'غير مصرح بتسجيل تكاليف المشروعات'; end if;
 if p_request_id is null or p_amount is null or p_amount<=0 then raise exception 'مبلغ التكلفة ورقم الطلب مطلوبان'; end if;
 if p_cost_type not in ('land','construction','engineering','permits','utilities','marketing','other') then raise exception 'نوع التكلفة غير صحيح'; end if;
 if nullif(btrim(p_description),'') is null then raise exception 'وصف التكلفة مطلوب'; end if;
 perform pg_advisory_xact_lock(hashtextextended('project-cost:'||p_request_id::text,0));
 select * into v_existing from public.project_cost_entries where request_id=p_request_id;
 if found then
  if v_existing.project_id is distinct from p_project_id or v_existing.cost_type is distinct from p_cost_type or v_existing.amount is distinct from p_amount or v_existing.account_id is distinct from p_account_id then raise exception 'رقم الطلب مستخدم لتكلفة مختلفة'; end if;
  return v_existing.id;
 end if;
 select * into v_account from public.accounts where id=p_account_id for update;
 if not found or not v_account.is_active or v_account.account_type not in ('cash','bank') or v_account.currency<>'EGP' then raise exception 'اختر خزينة أو حسابًا بنكيًا نشطًا بالجنيه المصري'; end if;
 if v_account.project_id is not null and v_account.project_id<>p_project_id then raise exception 'حساب الصرف مرتبط بمشروع آخر'; end if;
 select id into v_expense_account_id from public.accounts
 where project_id=p_project_id and account_type='expense' and currency='EGP' and is_active
 and account_name not ilike '%test%' and account_name not ilike '%تجريب%'
 order by created_at limit 1 for update;
 if v_expense_account_id is null then raise exception 'لا يوجد حساب مصروفات نشط لهذا المشروع. أضف حساب مصروفات من قسم الحسابات أولًا'; end if;
 v_transaction_id:=public.record_and_post_transaction('expense',p_amount,coalesce(p_cost_date,now()),p_description,p_project_id,null,p_account_id,v_expense_account_id,p_request_id);
 insert into public.project_cost_entries(project_id,cost_type,amount,cost_date,description,account_id,transaction_id,request_id)
 values(p_project_id,p_cost_type,p_amount,coalesce(p_cost_date,now()),p_description,p_account_id,v_transaction_id,p_request_id)
 returning id into v_cost_id;
 return v_cost_id;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.record_unit_sale_receipt(p_sale_id uuid, p_account_id uuid, p_amount numeric, p_receipt_date timestamp with time zone, p_reference_number text, p_notes text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'pg_temp'
AS $function$
declare
 v_sale public.unit_sales%rowtype;
 v_unit public.project_units%rowtype;
 v_account public.accounts%rowtype;
 v_revenue_account_id uuid;
 v_existing public.unit_sale_receipts%rowtype;
 v_collected numeric(18,2);
 v_transaction_id uuid;
 v_receipt_id uuid;
 v_description text;
begin
  perform private.require_financial_record_org('unit_sales', p_sale_id);
  perform private.require_financial_record_org('accounts', p_account_id);
 if auth.uid() is null or coalesce(public.current_user_role(),'') not in ('owner','operator') then raise exception 'غير مصرح بتسجيل تحصيلات بيع الوحدات'; end if;
 if p_request_id is null or p_amount is null or p_amount<=0 then raise exception 'مبلغ التحصيل ورقم الطلب مطلوبان'; end if;
 perform pg_advisory_xact_lock(hashtextextended('unit-sale-receipt:'||p_request_id::text,0));
 select * into v_existing from public.unit_sale_receipts where request_id=p_request_id;
 if found then
  if v_existing.sale_id is distinct from p_sale_id or v_existing.account_id is distinct from p_account_id or v_existing.amount is distinct from p_amount then raise exception 'رقم الطلب مستخدم لتحصيل مختلف'; end if;
  return v_existing.id;
 end if;
 select * into v_sale from public.unit_sales where id=p_sale_id and status='active' for update;
 if not found then raise exception 'عقد بيع الوحدة غير موجود أو ملغي'; end if;
 select * into v_unit from public.project_units where id=v_sale.unit_id;
 if not found then raise exception 'الوحدة المرتبطة بالعقد غير موجودة'; end if;
 select coalesce(sum(amount),0) into v_collected from public.unit_sale_receipts where sale_id=p_sale_id and status='completed';
 if p_amount>greatest(v_sale.sale_price-v_collected,0) then raise exception 'مبلغ التحصيل يتجاوز المتبقي على المشتري. المتبقي: %',greatest(v_sale.sale_price-v_collected,0); end if;
 select * into v_account from public.accounts where id=p_account_id for update;
 if not found or not v_account.is_active or v_account.account_type not in ('cash','bank') or v_account.currency<>'EGP' then raise exception 'اختر خزينة أو حسابًا بنكيًا نشطًا بالجنيه المصري'; end if;
 if v_account.project_id is not null and v_account.project_id<>v_unit.project_id then raise exception 'حساب التحصيل مرتبط بمشروع آخر'; end if;
 select id into v_revenue_account_id from public.accounts
 where project_id=v_unit.project_id and account_type='revenue' and currency='EGP' and is_active
 and account_name not ilike '%test%' and account_name not ilike '%تجريب%'
 order by created_at limit 1 for update;
 if v_revenue_account_id is null then raise exception 'لا يوجد حساب إيرادات نشط لهذا المشروع. أضف حساب إيرادات من قسم الحسابات أولًا'; end if;
 v_description:='تحصيل دفعة من بيع الوحدة '||v_unit.unit_code||' - '||v_sale.buyer_name;
 v_transaction_id:=public.record_and_post_transaction('income',p_amount,coalesce(p_receipt_date,now()),v_description,v_unit.project_id,null,v_revenue_account_id,p_account_id,p_request_id);
 insert into public.unit_sale_receipts(sale_id,account_id,amount,receipt_date,reference_number,notes,request_id,transaction_id)
 values(p_sale_id,p_account_id,p_amount,coalesce(p_receipt_date,now()),nullif(btrim(p_reference_number),''),nullif(btrim(p_notes),''),p_request_id,v_transaction_id)
 returning id into v_receipt_id;
 return v_receipt_id;
end;
$function$
;

revoke all on function public.prepare_project_settlement(uuid) from public, anon, authenticated;

grant execute on function public.prepare_project_settlement(uuid) to service_role;

revoke all on function public.create_unit_installment_schedule(uuid, integer, date) from public, anon;

grant execute on function public.create_unit_installment_schedule(uuid, integer, date) to authenticated;

revoke all on function public.record_project_cost(uuid, text, numeric, timestamp with time zone, text, uuid, uuid) from public, anon;

grant execute on function public.record_project_cost(uuid, text, numeric, timestamp with time zone, text, uuid, uuid) to authenticated;

revoke all on function public.record_unit_sale_receipt(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) from public, anon;

grant execute on function public.record_unit_sale_receipt(uuid, uuid, numeric, timestamp with time zone, text, text, uuid) to authenticated;

commit;