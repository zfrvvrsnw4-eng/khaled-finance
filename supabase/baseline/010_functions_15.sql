-- Production-derived function definitions. Schema only; no row data.
CREATE OR REPLACE FUNCTION public.record_project_cost(p_project_id uuid, p_cost_type text, p_amount numeric, p_cost_date timestamp with time zone, p_description text, p_account_id uuid, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
declare
 v_account public.accounts%rowtype;
 v_expense_account_id uuid;
 v_existing public.project_cost_entries%rowtype;
 v_transaction_id uuid;
 v_cost_id uuid;
begin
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
