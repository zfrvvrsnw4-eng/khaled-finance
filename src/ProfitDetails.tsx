import { useEffect, useMemo, useState } from "react";
import { supabase } from "./lib/supabase";

type Row = Record<string, any>;
const money = (v: unknown) => Number(v || 0).toLocaleString("ar-EG", { maximumFractionDigits: 2 }) + " ج.م";
const date = (v: unknown) => v ? new Date(String(v)).toLocaleDateString("ar-EG") : "—";
const isCompleted = (p: Row) => !p.reversal_reason && !["reversed", "cancelled", "void"].includes(String(p.status || "").toLowerCase());

export default function ProfitDetails({ organizationId }: { organizationId: string }) {
  const [projects, setProjects] = useState<Row[]>([]);
  const [selectedId, setSelectedId] = useState("");
  const [rows, setRows] = useState<Row[]>([]);
  const [closures, setClosures] = useState<Row[]>([]);
  const [payments, setPayments] = useState<Row[]>([]);
  const [capitalTransactions, setCapitalTransactions] = useState<Row[]>([]);
  const [developerPayments, setDeveloperPayments] = useState<Row[]>([]);
  const [ownerCapitalPayments, setOwnerCapitalPayments] = useState<Row[]>([]);
  const [ownerCapitalMovements, setOwnerCapitalMovements] = useState<Row[]>([]);
  const [loading, setLoading] = useState(true);
  const [detailLoading, setDetailLoading] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    let alive = true;
    (async () => {
      if (!supabase) { setError("قاعدة البيانات غير متصلة."); setLoading(false); return; }
      setLoading(true); setError("");
      const { data, error: e } = await supabase.from("projects")
        .select("id,project_name,status").eq("organization_id", organizationId)
        .eq("status", "completed").not("project_name", "ilike", "%test%")
        .not("project_name", "ilike", "%تجريب%").order("project_name");
      if (!alive) return;
      if (e) setError("تعذر تحميل المشروعات المنتهية: " + e.message);
      else {
        setProjects(data || []);
        setSelectedId(current => current && (data || []).some((p: Row) => p.id === current) ? current : "");
      }
      setLoading(false);
    })();
    return () => { alive = false; };
  }, [organizationId]);

  useEffect(() => {
    let alive = true;
    if (!supabase || !selectedId) {
      setRows([]); setClosures([]); setPayments([]); setCapitalTransactions([]);
      setDeveloperPayments([]); setOwnerCapitalPayments([]); setOwnerCapitalMovements([]);
      return;
    }
    (async () => {
      setDetailLoading(true); setError("");
      const [closureResult, transactionResult, ownerMovementResult] = await Promise.all([
        supabase.from("project_closures")
          .select("id,project_id,final_settlement_id,closing_date,capital_returned,developer_profit_due,owner_capital_profit_due")
          .eq("project_id", selectedId),
        supabase.from("transactions")
          .select("id,person_id,amount,transaction_type,transaction_date,status,request_id,description")
          .eq("project_id", selectedId).in("transaction_type", ["investment", "withdrawal"])
          .order("transaction_date", { ascending: true }),
        supabase.from("project_owner_capital_movements")
          .select("id,movement_type,amount,signed_amount,effective_date,description,request_id,reversal_of_movement_id")
          .eq("project_id", selectedId).order("effective_date", { ascending: true }),
      ]);
      if (!alive) return;
      if (closureResult.error) { setError("تعذر تحميل بيانات الإقفال: " + closureResult.error.message); setDetailLoading(false); return; }
      if (transactionResult.error) { setError("تعذر تحميل حركات رأس المال: " + transactionResult.error.message); setDetailLoading(false); return; }
      if (ownerMovementResult.error) { setError("تعذر تحميل حركات رأس مال المالك: " + ownerMovementResult.error.message); setDetailLoading(false); return; }
      const closureRows = closureResult.data || [];
      const settlementIds = [...new Set(closureRows.map((r: Row) => r.final_settlement_id).filter(Boolean))];
      const closureIds = closureRows.map((r: Row) => r.id);
      let allocations: Row[] = [];
      let snapshots: Row[] = [];
      let paymentRows: Row[] = [];
      let devRows: Row[] = [];
      let ownerRows: Row[] = [];
      if (settlementIds.length) {
        const [a, s] = await Promise.all([
          supabase.from("settlement_allocations")
            .select("id,settlement_id,party_type,person_id,profit_base_share,developer_profit_share,net_profit_entitlement,opening_loss_balance,current_loss_share,loss_recovered_from_profit,closing_loss_balance,net_payable,people!settlement_allocations_person_id_fkey_org_scope_fk(full_name)")
            .in("settlement_id", settlementIds),
          supabase.from("settlement_agreement_snapshots")
            .select("id,settlement_id,person_id,capital_amount,actual_capital_amount,developer_profit_share_pct,people!settlement_agreement_snapshots_person_id_fke_org_scope_fk(full_name)")
            .in("settlement_id", settlementIds),
        ]);
        if (a.error) setError("تعذر تحميل توزيع الأرباح: " + a.error.message);
        else allocations = a.data || [];
        if (s.error) setError("تعذر تحميل رؤوس الأموال: " + s.error.message);
        else snapshots = s.data || [];
        if (allocations.length) {
          const p = await supabase.from("settlement_payments")
            .select("id,allocation_id,amount,payment_date,payment_type,status,reference_number,reversal_reason")
            .in("allocation_id", allocations.map(r => r.id)).order("payment_date", { ascending: false });
          if (p.error) setError("تعذر تحميل مدفوعات التسوية: " + p.error.message);
          else paymentRows = p.data || [];
        }
      }
      if (closureIds.length) {
        const [d, o] = await Promise.all([
          supabase.from("project_closure_payments")
            .select("id,closure_id,amount,payment_date,status,reference_number,reversal_reason")
            .in("closure_id", closureIds).order("payment_date", { ascending: false }),
          supabase.from("project_owner_capital_closure_payments")
            .select("id,closure_id,amount,payment_date,status,reference_number,reversal_reason")
            .in("closure_id", closureIds).order("payment_date", { ascending: false }),
        ]);
        if (d.error) setError("تعذر تحميل مدفوعات مستحق المطوّر: " + d.error.message);
        else devRows = d.data || [];
        if (o.error) setError("تعذر تحميل مدفوعات ربح رأس مال المالك: " + o.error.message);
        else ownerRows = o.data || [];
      }
      if (alive) {
        const snapshotByKey = new Map(snapshots.map(s => [s.settlement_id + ":" + s.person_id, s]));
        setRows(allocations.map(a => ({ ...a, snapshot: snapshotByKey.get(a.settlement_id + ":" + a.person_id) || null })));
        setClosures(closureRows);
        setPayments(paymentRows);
        setCapitalTransactions((transactionResult.data || []).filter((t: Row) => t.status === "active"));
        setDeveloperPayments(devRows);
        setOwnerCapitalPayments(ownerRows);
        setOwnerCapitalMovements(ownerMovementResult.data || []);
        setDetailLoading(false);
      }
    })();
    return () => { alive = false; };
  }, [selectedId]);

  const activePayments = useMemo(() => payments.filter(isCompleted), [payments]);
  const profitPaidByAllocation = useMemo(() => {
    const totals = new Map<string, number>();
    for (const p of activePayments) {
      if (p.payment_type !== "profit_payout") continue;
      totals.set(p.allocation_id, (totals.get(p.allocation_id) || 0) + Number(p.amount || 0));
    }
    return totals;
  }, [activePayments]);
  const capitalReturnedByPerson = useMemo(() => {
    const totals = new Map<string, number>();
    for (const t of capitalTransactions) if (t.transaction_type === "withdrawal" && t.person_id)
      totals.set(t.person_id, (totals.get(t.person_id) || 0) + Number(t.amount || 0));
    return totals;
  }, [capitalTransactions]);
  const project = projects.find(p => p.id === selectedId);
  const totalCapital = rows.filter(r => r.party_type === "investor").reduce((n, r) => n + Number(r.snapshot?.actual_capital_amount ?? r.snapshot?.capital_amount ?? 0), 0);
  const totalProfit = rows.filter(r => r.party_type === "investor").reduce((n, r) => n + Number(r.net_payable || 0), 0);
  const totalProfitPaid = rows.filter(r => r.party_type === "investor").reduce((n, r) => n + (profitPaidByAllocation.get(r.id) || 0), 0);
  const totalCapitalReturned = capitalTransactions.filter(t => t.transaction_type === "withdrawal").reduce((n, t) => n + Number(t.amount || 0), 0);
  const totalCapitalRemaining = Math.max(0, totalCapital - totalCapitalReturned);
  const totalInvestorProfitRemaining = Math.max(0, totalProfit - totalProfitPaid);
  const totalInvestorEntitlement = totalCapital + totalProfit;
  const totalInvestorPaid = totalCapitalReturned + totalProfitPaid;
  const totalInvestorRemaining = totalCapitalRemaining + totalInvestorProfitRemaining;
  const totalDeveloperDue = closures.reduce((n, c) => n + Number(c.developer_profit_due || 0), 0);
  const totalDeveloperPaid = developerPayments.filter(isCompleted).reduce((n, p) => n + Number(p.amount || 0), 0);
  const totalOwnerCapitalDue = closures.reduce((n, c) => n + Number(c.owner_capital_profit_due || 0), 0);
  const totalOwnerCapitalPaid = ownerCapitalPayments.filter(isCompleted).reduce((n, p) => n + Number(p.amount || 0), 0);
  const reversedOwnerMovementIds = new Set(ownerCapitalMovements.filter(m => m.movement_type === "reversal" && m.reversal_of_movement_id).map(m => m.reversal_of_movement_id));
  const ownerCapitalPrincipalReturned = ownerCapitalMovements.filter(m => m.movement_type === "withdrawal" && !reversedOwnerMovementIds.has(m.id)).reduce((n, m) => n + Number(m.amount || 0), 0);

  if (loading) return <section className={selectedId ? "panel record-detail-panel" : "panel"}><p>جارٍ تحميل تفاصيل الأرباح...</p></section>;
  return <section className="panel">
    <div className="panel-head"><div><h3>{selectedId ? "تفاصيل أرباح المشروع" : "تفاصيل الأرباح ورؤوس الأموال"}</h3></div>{!selectedId && <span className="status-ok">{projects.length} مشروع</span>}</div>
    {error && <p className="error">{error}</p>}
    {!projects.length ? <p className="muted">لا توجد مشروعات مقفلة بعد. ستظهر تفاصيل كل مشروع هنا بعد إتمام الإقفال النهائي.</p> : <>
      {!selectedId ? <div className="project-list">{projects.map(p => <button type="button" className="project-row workspace-project-card" key={p.id} onClick={() => setSelectedId(p.id)}><span className="empty-icon">↗</span><span className="person-details"><b>{p.project_name}</b></span><span>فتح التفاصيل ←</span></button>)}</div> : <><div className="form-actions"><button type="button" className="secondary" onClick={() => setSelectedId("")}>← رجوع لقائمة المشروعات</button><b>{project?.project_name || ""}</b></div>
      {project && <div className="stats-grid" style={{ marginTop: 16 }}>
        <div className="stat-card"><span>رأس المال المسجل للمستثمرين</span><b>{money(totalCapital)}</b></div>
        <div className="stat-card"><span>رأس المال المعاد فعليًا للمستثمرين</span><b>{money(totalCapitalReturned)}</b></div>
        <div className="stat-card"><span>صافي مستحقات الأرباح</span><b>{money(totalProfit)}</b></div>
        <div className="stat-card"><span>الأرباح المدفوعة للمستثمرين</span><b>{money(totalProfitPaid)}</b></div>
        <div className="stat-card"><span>إجمالي مستحقات المستثمرين (رأس مال + ربح)</span><b>{money(totalInvestorEntitlement)}</b></div>
        <div className="stat-card"><span>إجمالي ما تم رده وصرفه</span><b>{money(totalInvestorPaid)}</b></div>
        <div className="stat-card"><span>إجمالي المتبقي للمستثمرين</span><b>{money(totalInvestorRemaining)}</b></div>
        <div className="stat-card"><span>مستحق المطوّر الإضافي</span><b>{money(totalDeveloperDue)}</b></div>
        <div className="stat-card"><span>المدفوع للمطوّر</span><b>{money(totalDeveloperPaid)}</b></div>
        <div className="stat-card"><span>أصل رأس مال المالك المعاد</span><b>{money(ownerCapitalPrincipalReturned)}</b></div>
        <div className="stat-card"><span>ربح رأس مال المالك</span><b>{money(totalOwnerCapitalDue)}</b></div>
        <div className="stat-card"><span>المدفوع من ربح رأس مال المالك</span><b>{money(totalOwnerCapitalPaid)}</b></div>
      </div>}
      {detailLoading ? <p>جارٍ تجميع كشف كل مستثمر...</p> : <>
        {!rows.length ? <p className="muted">لا توجد توزيعات مرتبطة بالتسوية النهائية لهذا المشروع. راجع اعتماد التسوية قبل اعتبار الأرباح محسوبة.</p> :
          <div className="table-wrap"><table><thead><tr><th>الشخص</th><th>رأس المال باللقطة</th><th>رأس المال المعاد</th><th>المتبقي من رأس المال</th><th>ربح الحصة الأساسي</th><th>حصة المطوّر الإضافية</th><th>صافي مستحق الربح</th><th>الربح المدفوع</th><th>المتبقي من الربح</th><th>إجمالي المتبقي (رأس مال + ربح)</th></tr></thead><tbody>
            {rows.map(r => {
              const paid = profitPaidByAllocation.get(r.id) || 0;
              const payable = Number(r.net_payable || 0);
              const capital = r.party_type === "investor" ? Number(r.snapshot?.actual_capital_amount ?? r.snapshot?.capital_amount ?? 0) : 0;
              const returned = r.party_type === "investor" && r.person_id ? (capitalReturnedByPerson.get(r.person_id) || 0) : 0;
              const capitalRemaining = Math.max(0, capital - returned);
              const profitRemaining = Math.max(0, payable - paid);
              const investorRemaining = r.party_type === "investor" ? capitalRemaining + profitRemaining : 0;
              return <tr key={r.id}>
                <td>{r.people?.full_name || (r.party_type === "developer" || r.party_type === "owner" ? "المطوّر" : r.party_type === "owner_capital" ? "رأس مال المالك" : "طرف غير محدد")}<small style={{display:"block"}}>{r.party_type === "investor" ? "مستثمر" : r.party_type === "owner_capital" ? "ربح رأس مال المالك" : "استحقاق المطوّر"}</small></td>
                <td>{r.party_type === "investor" ? money(capital) : "—"}</td>
                <td>{r.party_type === "investor" ? money(returned) : "—"}</td>
                <td>{r.party_type === "investor" ? money(Math.max(0, capital-returned)) : "—"}</td>
                <td>{money(r.profit_base_share)}</td><td>{money(r.developer_profit_share)}</td>
                <td>{money(payable)}</td><td>{money(paid)}</td><td>{money(profitRemaining)}</td><td>{r.party_type === "investor" ? money(investorRemaining) : "—"}</td>
              </tr>;
            })}
          </tbody></table></div>}
        <details className="panel profit-detail-group" style={{marginTop:16}}>
          <summary><h3>تفاصيل مستحقات المطوّر</h3></summary>
          <p>الحصة الإضافية من أرباح المستثمرين: <b>{money(totalDeveloperDue)}</b> · المدفوع: <b>{money(totalDeveloperPaid)}</b> · المتبقي: <b>{money(Math.max(0,totalDeveloperDue-totalDeveloperPaid))}</b></p>
          <p>أصل رأس مال المالك المعاد: <b>{money(ownerCapitalPrincipalReturned)}</b></p>
          <p>ربح رأس مال المالك: <b>{money(totalOwnerCapitalDue)}</b> · المدفوع: <b>{money(totalOwnerCapitalPaid)}</b> · المتبقي: <b>{money(Math.max(0,totalOwnerCapitalDue-totalOwnerCapitalPaid))}</b></p>
        </details>
        <details className="panel profit-detail-group" style={{marginTop:16}}>
          <summary><h3>سجل المدفوعات الفعلية</h3></summary>
          {payments.length || developerPayments.length || ownerCapitalPayments.length ? <div className="activity-list">
            {payments.map(p => <article className="activity-item" key={"sp-"+p.id}><div><b>{p.payment_type === "profit_payout" ? "صرف أرباح مستثمر" : "دفعة تسوية أخرى"} · {p.status}</b><p>{date(p.payment_date)}{p.reference_number ? " · مرجع " + p.reference_number : ""}{p.reversal_reason ? " · سبب العكس: " + p.reversal_reason : ""}</p></div><strong>{money(p.amount)}</strong></article>)}
            {developerPayments.map(p => <article className="activity-item" key={"dp-"+p.id}><div><b>صرف مستحق المطوّر · {p.status}</b><p>{date(p.payment_date)}{p.reference_number ? " · مرجع " + p.reference_number : ""}{p.reversal_reason ? " · سبب العكس: " + p.reversal_reason : ""}</p></div><strong>{money(p.amount)}</strong></article>)}
            {ownerCapitalPayments.map(p => <article className="activity-item" key={"op-"+p.id}><div><b>صرف ربح رأس مال المالك · {p.status}</b><p>{date(p.payment_date)}{p.reference_number ? " · مرجع " + p.reference_number : ""}{p.reversal_reason ? " · سبب العكس: " + p.reversal_reason : ""}</p></div><strong>{money(p.amount)}</strong></article>)}
          </div> : <p className="muted">لا توجد مدفوعات مسجلة على التسوية أو مستحقات الإقفال.</p>}
        </details>
        <details className="panel profit-detail-group" style={{marginTop:16}}>
          <summary><h3>سجل حركات رأس مال المالك</h3></summary>
          {ownerCapitalMovements.length ? <div className="activity-list">{ownerCapitalMovements.map(m => <article className="activity-item" key={m.id}><div><b>{m.movement_type === "contribution" || m.movement_type === "opening_balance" ? "إضافة رأس مال" : m.movement_type === "withdrawal" ? "رد / سحب من أصل رأس المال" : m.movement_type === "reversal" ? "عكس حركة رأس مال سابقة" : "حركة رأس مال"}</b><p>{date(m.effective_date)} · {m.description || "بدون بيان"}</p></div><strong>{money(Math.abs(Number(m.signed_amount || 0)))}</strong></article>)}</div> : <p className="muted">لا توجد حركات رأس مال للمالك مسجلة.</p>}
        </details>
        <details className="panel profit-detail-group" style={{marginTop:16}}>
          <summary><h3>سجل رد رؤوس أموال المستثمرين</h3></summary>
          {capitalTransactions.some(t => t.transaction_type === "withdrawal") ? <div className="activity-list">{capitalTransactions.filter(t => t.transaction_type === "withdrawal").map(t => <article className="activity-item" key={t.id}><div><b>رد رأس مال مستثمر · {t.status}</b><p>{date(t.transaction_date)} · {t.description || "بدون بيان"}</p></div><strong>{money(t.amount)}</strong></article>)}</div> : <p className="muted">لا توجد حركات رد رأس مال للمستثمرين مسجلة.</p>}
          <p className="muted">رأس المال المسجل في لقطة الاتفاقية ليس إثباتًا بأنه رُدّ. إثبات الرد هنا يعتمد على حركة سحب نشطة وقيدها المحاسبي، وليس على إنشاء التسوية وحده.</p>
        </details>
      </>}
      </>}
    </>}
  </section>;
}
