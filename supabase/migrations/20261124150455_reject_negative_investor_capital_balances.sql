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
    cross join lateral (
      select coalesce(sum(
        case when t.transaction_type=''investment'' then t.amount
             when t.transaction_type=''withdrawal'' then -t.amount
             else 0 end
      ),0) as actual_capital
      from public.transactions t
      where t.project_id=a.project_id
        and t.person_id=a.person_id
        and t.status=''active''
        and t.transaction_type in (''investment'',''withdrawal'')
        and t.transaction_date < ((v_settlement.period_end+1)::timestamp at time zone ''Africa/Cairo'')
    ) cap
    where a.project_id=v_settlement.project_id
      and a.valid_from <= v_settlement.period_start
      and (a.valid_to is null or a.valid_to >= v_settlement.period_end)
      and (not a.is_terminated or a.valid_to is not null)
      and cap.actual_capital < 0
  ) then
    raise exception ''صافي رأس مال أحد المستثمرين سالب عند تاريخ التسوية؛ راجع حركات الاستثمار والسحب'';
  end if;';
  v_new := '  if exists (
    select 1
    from (
      select t.person_id,
        sum(case when t.transaction_type=''investment'' then t.amount
                 when t.transaction_type=''withdrawal'' then -t.amount
                 else 0 end) as actual_capital
      from public.transactions t
      where t.project_id=v_settlement.project_id
        and t.status=''active''
        and t.transaction_type in (''investment'',''withdrawal'')
        and t.transaction_date < ((v_settlement.period_end+1)::timestamp at time zone ''Africa/Cairo'')
      group by t.person_id
    ) balances
    where balances.actual_capital < 0
  ) then
    raise exception ''صافي رأس مال أحد المستثمرين سالب عند تاريخ التسوية؛ راجع حركات الاستثمار والسحب'';
  end if;';
  if position(v_old in v_definition)=0 then
    raise exception 'Could not locate negative investor capital validation anchor';
  end if;
  v_definition := replace(v_definition,v_old,v_new);
  execute v_definition;
end;
$migration$;
