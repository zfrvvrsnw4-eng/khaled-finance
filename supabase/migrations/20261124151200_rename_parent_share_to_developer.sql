-- Rename the former parent-share terminology to developer terminology.
-- Development-only rollout; preserve existing numeric values and historical rows.

begin;

alter table public.agreements
  rename column baba_profit_cut_pct to developer_profit_share_pct;

alter table public.settlement_agreement_snapshots
  rename column baba_profit_cut_pct to developer_profit_share_pct;

alter table public.settlement_allocations
  rename column baba_profit_cut to developer_profit_share;

alter table public.projects
  rename column baba_loss_share_pct to legacy_developer_loss_share_pct;

alter table public.project_closures
  rename column owner_profit_due to developer_profit_due;

do $migration$
declare
  v_function record;
  v_definition text;
begin
  for v_function in
    select p.oid
    from pg_proc p
    join pg_namespace n on n.oid=p.pronamespace
    where n.nspname in ('public','private')
      and p.prokind='f'
      and (
        pg_get_functiondef(p.oid) like '%baba_profit_cut_pct%'
        or pg_get_functiondef(p.oid) like '%baba_profit_cut%'
        or pg_get_functiondef(p.oid) like '%baba_loss_share_pct%'
        or pg_get_functiondef(p.oid) like '%owner_profit_due%'
        or pg_get_functiondef(p.oid) like '%الوالد%'
        or pg_get_functiondef(p.oid) like '%مستحق الوالد%'
      )
  loop
    v_definition := pg_get_functiondef(v_function.oid);

    v_definition := replace(v_definition,'baba_profit_cut_pct','developer_profit_share_pct');
    v_definition := replace(v_definition,'baba_profit_cut','developer_profit_share');
    v_definition := replace(v_definition,'baba_loss_share_pct','legacy_developer_loss_share_pct');
    v_definition := replace(v_definition,'owner_profit_due','developer_profit_due');

    v_definition := replace(v_definition,'v_baba_gross_profit','v_developer_gross_profit');
    v_definition := replace(v_definition,'v_baba_opening_loss','v_legacy_developer_opening_loss');
    v_definition := replace(v_definition,'v_baba_recovered','v_legacy_developer_recovered');
    v_definition := replace(v_definition,'v_baba_current_loss','v_legacy_developer_current_loss');
    v_definition := replace(v_definition,'v_baba_loss_pct','v_legacy_developer_loss_pct');
    v_definition := replace(v_definition,'v_baba_cut','v_developer_share');

    v_definition := replace(v_definition,'Baba loss percentage','Legacy developer loss percentage');
    v_definition := replace(v_definition,'مستحق الوالد','مستحق المطوّر');
    v_definition := replace(v_definition,'استحقاق الوالد','استحقاق المطوّر');
    v_definition := replace(v_definition,'حصة الوالد','حصة المطوّر');
    v_definition := replace(v_definition,'مستحقات الوالد','مستحقات المطوّر');

    -- New v2 settlements identify this entitlement as developer, while old approved
    -- rows with party_type='owner' remain readable and payable for historical compatibility.
    v_definition := replace(
      v_definition,
      'p_settlement_id,''owner'',null,v_developer_gross_profit,0,',
      'p_settlement_id,''developer'',null,v_developer_gross_profit,0,'
    );
    v_definition := replace(
      v_definition,
      'p_settlement_id, ''owner'', NULL,',
      'p_settlement_id, ''developer'', NULL,'
    );

    -- Closeout must include legacy owner-tagged developer entitlements and new developer rows.
    v_definition := replace(
      v_definition,
      'a.party_type=''owner''',
      'a.party_type in (''owner'',''developer'')'
    );

    v_definition := replace(v_definition,'مستحقات المالك - ','مستحقات المطوّر - ');
    v_definition := replace(v_definition,'توزيعات أرباح المالك - ','توزيعات أرباح المطوّر - ');
    v_definition := replace(v_definition,'إثبات مستحقات أرباح المالك عند إقفال المشروع','إثبات مستحقات أرباح المطوّر عند إقفال المشروع');
    v_definition := replace(v_definition,'توزيع أرباح المالك عند إقفال المشروع','توزيع أرباح المطوّر عند إقفال المشروع');
    v_definition := replace(v_definition,'إثبات التزام مستحق للمالك','إثبات التزام مستحق للمطوّر');

    execute v_definition;
  end loop;
end;
$migration$;

commit;
