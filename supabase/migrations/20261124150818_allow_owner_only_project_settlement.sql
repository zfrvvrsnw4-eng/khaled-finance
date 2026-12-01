do $migration$
declare
  v_definition text;
  v_old text;
  v_new text;
  v_owner_query text;
begin
  v_definition := pg_get_functiondef('private.prepare_project_settlement_v2(uuid)'::regprocedure);

  v_owner_query := '  select coalesce(sum(m.signed_amount),0)
  into v_owner_capital
  from public.project_owner_capital_movements m
  where m.organization_id = v_project.organization_id
    and m.project_id = v_settlement.project_id
    and m.effective_date <= v_settlement.period_end;
  if v_owner_capital < 0 then
    raise exception ''رصيد رأس مال المالك لا يمكن أن يكون سالبًا عند تاريخ التسوية'';
  end if;';

  v_old := '  if v_agreement_count = 0 or v_total_capital <= 0 then
    raise exception ''لا يوجد رأس مال مستثمر فعلي موجب من حركات استثمار مرحلة حتى تاريخ التسوية'';
  end if;

  if v_project.profit_distribution_method = ''agreement'' and v_profit_pct_sum <= 0 then
    raise exception ''مجموع نسب توزيع أرباح المستثمرين ذوي رأس المال الفعلي يجب أن يكون أكبر من صفر'';
  end if;
  if v_project.loss_distribution_method = ''agreement'' and v_loss_pct_sum <= 0 then
    raise exception ''مجموع نسب توزيع خسائر المستثمرين ذوي رأس المال الفعلي يجب أن يكون أكبر من صفر'';
  end if;

' || v_owner_query || E'\n\n';
  v_new := v_owner_query || E'\n\n' ||
  '  if v_total_capital <= 0 and v_owner_capital <= 0 then
    raise exception ''لا يوجد رأس مال فعلي موجب من المالك أو المستثمرين عند تاريخ التسوية'';
  end if;
  if v_total_capital > 0 and v_agreement_count = 0 then
    raise exception ''لا يوجد مستثمر فعلي مرتبط باتفاق سارٍ عند تاريخ التسوية'';
  end if;

  if v_total_capital > 0 and v_project.profit_distribution_method = ''agreement'' and v_profit_pct_sum <= 0 then
    raise exception ''مجموع نسب توزيع أرباح المستثمرين ذوي رأس المال الفعلي يجب أن يكون أكبر من صفر'';
  end if;
  if v_total_capital > 0 and v_project.loss_distribution_method = ''agreement'' and v_loss_pct_sum <= 0 then
    raise exception ''مجموع نسب توزيع خسائر المستثمرين ذوي رأس المال الفعلي يجب أن يكون أكبر من صفر'';
  end if;

';
  if position(v_old in v_definition)=0 then
    raise exception 'Could not locate investor capital requirement block';
  end if;
  v_definition := replace(v_definition,v_old,v_new);
  execute v_definition;
end;
$migration$;
