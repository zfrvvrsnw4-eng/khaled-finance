do $migration$
declare
  v_definition text;
  v_old text;
  v_new text;
begin
  v_definition := pg_get_functiondef('private.prepare_project_settlement_v2(uuid)'::regprocedure);
  v_old := '  if exists (
    select 1
    from public.agreements a
    where a.project_id = v_settlement.project_id
      and a.valid_from <= v_settlement.period_start
      and (a.valid_to is null or a.valid_to >= v_settlement.period_end)
      and (not a.is_terminated or a.valid_to is not null)
    group by a.person_id
    having count(*) > 1
  ) then
    raise exception ''يوجد أكثر من اتفاق سارٍ لنفس المستثمر'';
  end if;';
  v_new := v_old || E'\n\n  if exists (\n    select 1\n    from (\n      select t.person_id, sum(case when t.transaction_type=''investment'' then t.amount when t.transaction_type=''withdrawal'' then -t.amount else 0 end) as actual_capital\n      from public.transactions t\n      where t.project_id=v_settlement.project_id\n        and t.status=''active''\n        and t.transaction_type in (''investment'',''withdrawal'')\n        and t.transaction_date < ((v_settlement.period_end+1)::timestamp at time zone ''Africa/Cairo'')\n      group by t.person_id\n    ) balances\n    where balances.actual_capital > 0\n      and not exists (\n        select 1 from public.agreements a\n        where a.project_id=v_settlement.project_id\n          and a.person_id=balances.person_id\n          and a.valid_from <= v_settlement.period_start\n          and (a.valid_to is null or a.valid_to >= v_settlement.period_end)\n          and (not a.is_terminated or a.valid_to is not null)\n      )\n  ) then\n    raise exception ''يوجد مستثمر لديه رأس مال فعلي دون اتفاق سارٍ يغطي فترة التسوية'';\n  end if;';
  if position(v_old in v_definition)=0 then
    raise exception 'Could not locate agreement validation anchor in settlement function';
  end if;
  v_definition := replace(v_definition,v_old,v_new);
  execute v_definition;
end;
$migration$;
