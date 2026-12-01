import { useEffect, useMemo, useState } from "react";
import { supabase } from "./lib/supabase";

type Row = Record<string, any>;
type Props = { organizationId: string };

const money = (value: unknown) => Number(value || 0).toLocaleString("ar-EG", { maximumFractionDigits: 2 }) + " جنيه";
const date = (value: unknown) => value ? new Date(String(value)).toLocaleDateString("ar-EG") : "—";

function Group({ title, rows, render }: { title: string; rows: Row[]; render: (row: Row) => string }) {
  return <details className="panel archive-group" style={{ marginTop: 12 }}>
    <summary className="panel-head"><div><h3>{title}</h3><span className="muted">{rows.length}</span></div></summary>
    {rows.length ? <div className="activity-list">{rows.map((row, index) => <article className="activity-item" key={row.id || index}><div><b>{render(row)}</b><p>{row.description || row.notes || row.status || "—"} · {date(row.transaction_date || row.cost_date || row.entry_date || row.effective_date || row.refund_date || row.due_date || row.payment_date || row.receipt_date || row.closing_date || row.agreement_date || row.created_at)}</p></div><strong>{row.amount != null ? money(row.amount) : row.total_project_profit != null ? money(row.total_project_profit) : ""}</strong></article>)}</div> : <p className="muted">لا توجد سجلات.</p>}
  </details>;
}

export default function CompletedProjectsArchive({ organizationId }: Props) {
  const [projects, setProjects] = useState<Row[]>([]);
  const [selectedId, setSelectedId] = useState("");
  const [data, setData] = useState<Record<string, Row[]>>({});
  const [loading, setLoading] = useState(true);
  const [detailLoading, setDetailLoading] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    let active = true;
    if (!supabase) { setError("قاعدة البيانات غير متصلة."); setLoading(false); return; }
    (async () => {
      setLoading(true);
      const { data: rows, error: queryError } = await supabase.from("projects")
        .select("id,project_name,description,status,start_date,created_at")
        .eq("organization_id", organizationId).eq("status", "completed")
        .not("project_name", "ilike", "%test%").not("project_name", "ilike", "%تجريب%")
        .order("created_at", { ascending: false });
      if (!active) return;
      if (queryError) setError("تعذر تحميل أرشيف المشروعات: " + queryError.message);
      else { setProjects(rows || []); setSelectedId(current => current && (rows || []).some((p: Row) => p.id === current) ? current : ""); }
      setLoading(false);
    })();
    return () => { active = false; };
  }, [organizationId]);

  useEffect(() => {
    let active = true;
    if (!supabase || !selectedId) { setData({}); return; }
    (async () => {
      setDetailLoading(true); setError("");
      const specs = [
        ["transactions", () => supabase!.from("transactions").select("id,transaction_type,amount,transaction_date,description,status,created_at,reversal_journal_entry_id,from_account_id,to_account_id").eq("project_id", selectedId).order("transaction_date", { ascending: false })],
        ["agreements", () => supabase!.from("agreements").select("id,person_id,capital_amount,investor_profit_allocation_pct,investor_loss_allocation_pct,developer_profit_share_pct,agreement_date,valid_from,valid_to,is_terminated,notes,people!agreements_person_id_fkey_org_scope_fk(full_name)").eq("project_id", selectedId).order("agreement_date", { ascending: false })],
        ["costs", () => supabase!.from("project_cost_entries").select("id,cost_type,amount,cost_date,description,created_at").eq("project_id", selectedId).order("cost_date", { ascending: false })],
        ["units", () => supabase!.from("project_units").select("id,unit_code,floor_label,area_m2,unit_type,status,notes").eq("project_id", selectedId).order("unit_code")],
        ["settlements", () => supabase!.from("project_settlements").select("id,period_start,period_end,status,total_project_profit,total_project_loss,notes,approved_at,created_at").eq("project_id", selectedId).order("period_end", { ascending: false })],
        ["closures", () => supabase!.from("project_closures").select("id,closing_date,capital_returned,developer_profit_due,owner_capital_profit_due,notes,final_settlement_id").eq("project_id", selectedId)],
        ["capital", () => supabase!.from("project_owner_capital_movements").select("id,movement_type,amount,signed_amount,effective_date,description,journal_entry_id,reversal_of_movement_id,created_at").eq("project_id", selectedId).order("effective_date", { ascending: false })],
        ["losses", () => supabase!.from("party_loss_ledger").select("id,party_type,person_id,entry_type,amount,description,created_at,people!party_loss_ledger_person_id_fkey_org_scope_fk(full_name)").eq("project_id", selectedId).order("created_at", { ascending: false })],
      ] as const;
      const results = await Promise.all(specs.map(async ([key, run]) => [key, await run()] as const));
      if (!active) return;
      const next: Record<string, Row[]> = {};
      for (const [key, result] of results) {
        if (result.error) { setError("تعذر تحميل بعض تفاصيل الأرشيف (" + key + "): " + result.error.message); }
        else next[key] = (result.data || []) as Row[];
      }
      if (next.closures?.length) {
        const closureIds = next.closures.map((r: Row) => r.id);
        const [payouts, ownerPayouts] = await Promise.all([
          supabase!.from("project_closure_payments").select("id,closure_id,account_id,amount,payment_date,reference_number,notes,transaction_id,journal_entry_id,status,reversal_journal_entry_id,reversal_reason").in("closure_id", closureIds),
          supabase!.from("project_owner_capital_closure_payments").select("id,closure_id,account_id,amount,payment_date,reference_number,notes,transaction_id,journal_entry_id,status,reversal_journal_entry_id,reversal_reason").in("closure_id", closureIds),
        ]);
        if (payouts.error) setError("تعذر تحميل صرف مستحقات المطوّر: " + payouts.error.message); else next.closurePayments = payouts.data || [];
        if (ownerPayouts.error) setError("تعذر تحميل صرف ربح رأس مال المطوّر: " + ownerPayouts.error.message); else next.ownerClosurePayments = ownerPayouts.data || [];
      }

      const settlementIds = (next.settlements || []).map((r: Row) => r.id);
      if (settlementIds.length) {
        const [allocations, snapshots] = await Promise.all([
          supabase!.from("settlement_allocations").select("id,settlement_id,party_type,profit_base_share,developer_profit_share,net_profit_entitlement,opening_loss_balance,current_loss_share,loss_recovered_from_profit,closing_loss_balance,net_payable,people!settlement_allocations_person_id_fkey_org_scope_fk(full_name)").in("settlement_id", settlementIds),
          supabase!.from("settlement_agreement_snapshots").select("id,settlement_id,capital_amount,actual_capital_amount,investor_profit_allocation_pct,investor_loss_allocation_pct,developer_profit_share_pct,people!settlement_agreement_snapshots_person_id_fke_org_scope_fk(full_name)").in("settlement_id", settlementIds),
        ]);
        if (allocations.error) setError("تعذر تحميل توزيعات التسويات: " + allocations.error.message); else next.allocations = allocations.data || [];
        if (snapshots.error) setError("تعذر تحميل لقطات الاتفاقيات: " + snapshots.error.message); else next.snapshots = snapshots.data || [];
        const allocationIds = (next.allocations || []).map((r: Row) => r.id);
        if (allocationIds.length) {
          const payments = await supabase!.from("settlement_payments").select("id,allocation_id,amount,payment_date,payment_type,status,reference_number,reversal_reason").in("allocation_id", allocationIds).order("payment_date", { ascending: false });
          if (payments.error) setError("تعذر تحميل مدفوعات التسويات: " + payments.error.message); else next.settlementPayments = payments.data || [];
        }
      }
      const transactionIds = (next.transactions || []).map((r: Row) => r.id);
      const reversalEntryIds = (next.transactions || []).map((r: Row) => r.reversal_journal_entry_id).filter(Boolean);
      const capitalEntryIds = (next.capital || []).map((r: Row) => r.journal_entry_id).filter(Boolean);
      const closurePaymentRows = [...(next.closurePayments || []), ...(next.ownerClosurePayments || [])];
      const closureEntryIds = closurePaymentRows.flatMap((r: Row) => [r.journal_entry_id, r.reversal_journal_entry_id]).filter(Boolean);
      const relatedEntryIds = [...new Set([...reversalEntryIds, ...capitalEntryIds, ...closureEntryIds])];
      if (transactionIds.length || relatedEntryIds.length) {
        const [linkedEntries, relatedEntries] = await Promise.all([
          transactionIds.length ? supabase!.from("journal_entries").select("id,entry_number,entry_date,description,status,transaction_id").in("transaction_id", transactionIds).order("entry_date", { ascending: false }) : Promise.resolve({data:[],error:null}),
          relatedEntryIds.length ? supabase!.from("journal_entries").select("id,entry_number,entry_date,description,status,transaction_id").in("id", relatedEntryIds).order("entry_date", { ascending: false }) : Promise.resolve({data:[],error:null}),
        ]);
        if (linkedEntries.error) setError("تعذر تحميل قيود اليومية: " + linkedEntries.error.message);
        if (relatedEntries.error) setError("تعذر تحميل قيود رأس المال أو قيود العكس: " + relatedEntries.error.message);
        const entries = [...(linkedEntries.data || []), ...(relatedEntries.data || [])];
        next.journalEntries = Array.from(new Map(entries.map((entry: Row) => [entry.id, entry])).values());
        const entryIds = next.journalEntries.map((entry: Row) => entry.id);
        if (entryIds.length) {
          const lines = await supabase!.from("journal_lines").select("id,journal_entry_id,account_id,debit,credit,description,accounts!journal_lines_account_id_fkey_org_scope_fk(account_name,account_type)").in("journal_entry_id", entryIds).order("id");
          if (lines.error) setError("تعذر تحميل تفاصيل قيود اليومية: " + lines.error.message);
          else next.journalLines = lines.data || [];
        }
      }

      const unitIds = (next.units || []).map((r: Row) => r.id);
      if (unitIds.length) {
        const [reservations, sales] = await Promise.all([
          supabase!.from("unit_reservations").select("id,unit_id,customer_name,customer_phone,reservation_date,deposit_agreed,status,notes").in("unit_id", unitIds),
          supabase!.from("unit_sales").select("id,unit_id,buyer_name,buyer_phone,contract_date,sale_price,status,notes").in("unit_id", unitIds),
        ]);
        if (reservations.error) setError("تعذر تحميل حجوزات الوحدات: " + reservations.error.message); else next.reservations = reservations.data || [];
        if (sales.error) setError("تعذر تحميل عقود البيع: " + sales.error.message); else next.sales = sales.data || [];
        const saleIds = (next.sales || []).map((r: Row) => r.id);
        if (saleIds.length) {
          const [receipts, installments, saleRefunds] = await Promise.all([
            supabase!.from("unit_sale_receipts").select("id,sale_id,amount,receipt_date,status,reference_number,notes").in("sale_id", saleIds),
            supabase!.from("unit_installments").select("id,sale_id,installment_no,due_date,amount,description").in("sale_id", saleIds),
            supabase!.from("unit_sale_refunds").select("id,sale_id,receipt_id,amount,refund_date,notes,transaction_id,reversal_journal_entry_id").in("sale_id", saleIds).order("refund_date", { ascending: false }),
          ]);
          if (receipts.error) setError("تعذر تحميل إيصالات البيع: " + receipts.error.message); else next.receipts = receipts.data || [];
          if (installments.error) setError("تعذر تحميل أقساط البيع: " + installments.error.message); else next.installments = installments.data || [];
          if (saleRefunds.error) setError("تعذر تحميل مردودات عقود البيع: " + saleRefunds.error.message); else next.saleRefunds = saleRefunds.data || [];
          const installmentIds = (next.installments || []).map((r: Row) => r.id);
          if (installmentIds.length) {
            const allocations = await supabase!.from("unit_installment_allocations").select("id,installment_id,receipt_id,amount,created_at").in("installment_id", installmentIds).order("created_at", { ascending: false });
            if (allocations.error) setError("تعذر تحميل توزيع إيصالات الأقساط: " + allocations.error.message); else next.installmentAllocations = allocations.data || [];
          }
        }
        const reservationIds = (next.reservations || []).map((r: Row) => r.id);
        if (reservationIds.length) {
          const deposits = await supabase!.from("unit_reservation_deposits").select("id,reservation_id,account_id,liability_account_id,amount,receipt_date,notes,transaction_id,created_at").in("reservation_id", reservationIds).order("receipt_date", { ascending: false });
          if (deposits.error) setError("تعذر تحميل تفاصيل العربون: " + deposits.error.message);
          else next.deposits = deposits.data || [];
          const depositIds = (next.deposits || []).map((r: Row) => r.id);
          if (depositIds.length) {
            const [applications, refunds] = await Promise.all([
              supabase!.from("unit_reservation_deposit_applications").select("id,deposit_id,sale_id,amount,receipt_id,transaction_id,created_at").in("deposit_id", depositIds).order("created_at", { ascending: false }),
              supabase!.from("unit_reservation_deposit_refunds").select("id,deposit_id,account_id,amount,refund_date,notes,transaction_id,created_at").in("deposit_id", depositIds).order("refund_date", { ascending: false }),
            ]);
            if (applications.error) setError("تعذر تحميل استخدامات العربون: " + applications.error.message); else next.depositApplications = applications.data || [];
            if (refunds.error) setError("تعذر تحميل مردودات العربون: " + refunds.error.message); else next.depositRefunds = refunds.data || [];
          }
        }
      }
      if (active) { setData(next); setDetailLoading(false); }
    })();
    return () => { active = false; };
  }, [selectedId]);

  const project = useMemo(() => projects.find(p => p.id === selectedId), [projects, selectedId]);
  const sum = (rows: Row[], field: string) => rows.reduce((n, r) => n + Number(r[field] || 0), 0);

  if (loading) return <section className={selectedId ? "panel record-detail-panel" : "panel"}><p>جارٍ تحميل أرشيف المشروعات المنتهية...</p></section>;
  return <div>
    <section className="panel">
      <div className="panel-head"><div><h3>{selectedId ? "تفاصيل المشروع المؤرشف" : "أرشيف المشروعات المنتهية"}</h3></div>{!selectedId && <span className="status-ok">{projects.length} مشروع</span>}</div>
      {error && <p className="error">{error}</p>}
      {!projects.length ? <p className="muted">لا توجد مشروعات منتهية ومقفلة حاليًا. بمجرد إقفال أي مشروع سيظهر هنا تلقائيًا.</p> : <>
        {!selectedId ? <div className="project-list">{projects.map(p => <button type="button" className="project-row workspace-project-card" key={p.id} onClick={() => setSelectedId(p.id)}><span className="empty-icon">↗</span><span className="person-details"><b>{p.project_name}</b></span><span>فتح الملف ←</span></button>)}</div> : <><div className="form-actions"><button type="button" className="secondary" onClick={() => setSelectedId("")}>← رجوع لقائمة المشروعات</button><b>{project?.project_name || ""}</b></div>
        {project && <div className="stats-grid" style={{ marginTop: 16 }}>
          <div className="stat-card"><span>حالة المشروع</span><b>منتهي ومقفل</b></div>
          <div className="stat-card"><span>تاريخ البداية</span><b>{date(project.start_date || project.created_at)}</b></div>
          <div className="stat-card"><span>إجمالي أرباح التسويات</span><b>{money(sum(data.settlements || [], "total_project_profit"))}</b></div>
          <div className="stat-card"><span>إجمالي الخسائر المسجلة</span><b>{money(sum(data.settlements || [], "total_project_loss"))}</b></div>
        </div>}
        {project?.description && <p className="muted">{project.description}</p>}
        {detailLoading ? <p>جارٍ تجميع تفاصيل المشروع...</p> : <>
          <Group title="التسويات المعتمدة وسجل الفترات" rows={data.settlements || []} render={r => "فترة " + date(r.period_start) + " إلى " + date(r.period_end) + " · " + r.status + (r.approved_at ? " · معتمدة" : "")} />
          <Group title="توزيع الأرباح والخسائر لكل مستثمر والمطوّر" rows={data.allocations || []} render={r => (r.people?.full_name || (r.party_type === "developer" ? "المطوّر" : "طرف غير محدد")) + " · أساس الربح " + money(r.profit_base_share) + " · صافي الاستحقاق " + money(r.net_payable) + " · حصة المطوّر الإضافية " + money(r.developer_profit_share)} />
          <Group title="مدفوعات التسويات" rows={data.settlementPayments || []} render={r => "دفعة " + money(r.amount) + " · " + r.payment_type + " · " + r.status} />
          <Group title="إقفال المشروع ومستحقات المطوّر" rows={data.closures || []} render={r => "إقفال " + date(r.closing_date) + " · ربح المطوّر من المستثمرين " + money(r.developer_profit_due) + " · ربح رأس مال المطوّر " + money(r.owner_capital_profit_due) + " · رأس المال المعاد " + money(r.capital_returned)} />
          <Group title="صرف مستحقات المطوّر" rows={data.closurePayments || []} render={r => "صرف مستحقات المطوّر · " + r.status} />
          <Group title="صرف ربح رأس مال المطوّر" rows={data.ownerClosurePayments || []} render={r => "صرف ربح رأس المال · " + r.status} />
          <Group title="رأس مال المطوّر وحركاته" rows={data.capital || []} render={r => r.movement_type + " · " + money(r.amount) + " · الرصيد المتحرك " + money(r.signed_amount)} />
          <Group title="اتفاقيات المستثمرين وقت المشروع" rows={data.agreements || []} render={r => (r.people?.full_name || "مستثمر") + " · رأس المال " + money(r.capital_amount) + " · حصة المطوّر الإضافية " + (r.developer_profit_share_pct ?? 0) + "%"} />
          <Group title="المصروفات والتكاليف" rows={data.costs || []} render={r => r.cost_type + " · " + money(r.amount)} />
          <Group title="الحركات المالية" rows={data.transactions || []} render={r => r.transaction_type + " · " + money(r.amount) + " · " + r.status} />
          <Group title="الوحدات العقارية" rows={data.units || []} render={r => r.unit_code + " · " + (r.unit_type || "وحدة") + " · " + r.status + " · " + (r.area_m2 ? r.area_m2 + " م²" : "")} />
          <Group title="حجوزات الوحدات" rows={data.reservations || []} render={r => r.customer_name + " · عربون متفق عليه " + money(r.deposit_agreed) + " · " + r.status} />
          <Group title="عقود بيع الوحدات" rows={data.sales || []} render={r => r.buyer_name + " · سعر البيع " + money(r.sale_price) + " · " + r.status} />
          <Group title="إيصالات التحصيل" rows={data.receipts || []} render={r => "إيصال " + money(r.amount) + " · " + r.status} />
          <Group title="تفاصيل العربون المستلم" rows={data.deposits || []} render={r => "عربون " + money(r.amount) + " · حساب التحصيل " + (r.account_id || "غير محدد")} />
          <Group title="توزيع العربون على عقود البيع" rows={data.depositApplications || []} render={r => "استخدام عربون " + money(r.amount) + " · عقد البيع " + r.sale_id} />
          <Group title="مردودات العربون" rows={data.depositRefunds || []} render={r => "رد عربون " + money(r.amount)} />
          <Group title="مردودات عقود البيع" rows={data.saleRefunds || []} render={r => "رد من عقد البيع " + money(r.amount) + " · إيصال " + r.receipt_id} />
          <Group title="أقساط البيع" rows={data.installments || []} render={r => "قسط رقم " + r.installment_no + " · " + money(r.amount) + " · استحقاق " + date(r.due_date)} />
          <Group title="توزيع التحصيل على الأقساط" rows={data.installmentAllocations || []} render={r => "تخصيص دفعة للقسط " + r.installment_id + " · " + money(r.amount) + " · الإيصال " + r.receipt_id} />
          <Group title="قيود اليومية" rows={data.journalEntries || []} render={r => "قيد رقم " + r.entry_number + " · " + r.status + " · " + (r.description || "بدون وصف")} />
          <Group title="تفاصيل أطراف قيود اليومية" rows={data.journalLines || []} render={r => (r.accounts?.account_name || "حساب") + " · مدين " + money(r.debit) + " · دائن " + money(r.credit) + " · " + (r.description || "")} />
          <Group title="أرصدة الخسائر المرحلة" rows={data.losses || []} render={r => (r.people?.full_name || r.party_type) + " · " + r.entry_type + " · " + money(r.amount)} />
          <Group title="لقطات الاتفاقيات المحفوظة مع التسويات" rows={data.snapshots || []} render={r => (r.people?.full_name || "مستثمر") + " · رأس المال الفعلي " + money(r.actual_capital_amount ?? r.capital_amount) + " · حصة المطوّر " + (r.developer_profit_share_pct ?? 0) + "%"} />
        </>}
        </>}
      </>}
    </section>
  </div>;
}
