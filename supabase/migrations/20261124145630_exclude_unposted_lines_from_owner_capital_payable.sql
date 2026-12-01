do $migration$
declare
  v_definition text;
  v_old text := 'select a.opening_balance+coalesce(sum(jl.credit-jl.debit),0)';
  v_new text := 'select a.opening_balance+coalesce(sum(case when je.status=''posted'' then jl.credit-jl.debit else 0 end),0)';
begin
  v_definition := pg_get_functiondef(
    'private.record_project_owner_capital_closure_payment(uuid,uuid,numeric,timestamp with time zone,text,text,uuid)'::regprocedure
  );
  if position(v_old in v_definition)=0 then
    raise exception 'Could not locate payable-balance query anchor';
  end if;
  v_definition := replace(v_definition,v_old,v_new);
  execute v_definition;
end;
$migration$;
