import { useEffect, useMemo, useState } from "react";
import { supabase } from "./lib/supabase";

type Row = Record<string, any>;
const money = (v: unknown) => Number(v || 0).toLocaleString("ar-EG", { maximumFractionDigits: 2 }) + " ج.م";
const date = (v: unknown) => v ? new Date(String(v)).toLocaleDateString("ar-EG") : "—";

export default function ProfitDetails({ organizationId }: { organizationId: string }) {
  const [projects, setProjects] = useState<Row[]>([]);
  const [selectedId, setSelectedId] = useState("");
  const [rows, setRows] = useState<Row[]>([]);
  const [closures, setClosures] = useState<Row[]>([]);
  const [payments, setPayments] = useState<Row[]>([]);
  const [loading, setLoading] = useState(true);
  const [detailLoading, setDetailLoading] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    let alive = true;
    (async () => {
      if (!supabase) { setError("قاعدة البيانات غير متصلة."); setLoading(false); return; }
      setLoading(true);
      const { data, error: e } = await supabase.from("projects")
        .select("id,project_name,status").eq("organization_id", organizationId)
        .eq("status", "completed").order("project_name");
      if (!alive) return;
      if (e) setError("تعذر تحميل المشروعات المنتهية: " + e.message);
      else { setProjects(data || []); setSelectedId(current => current && (data || []).some((p: Row) => p.id === current) ? current : (data?.[0]?.id || "")); }
      setLoading(false);
    })();
    return () => { alive = false; };
  }, [organizationId]);

  useEffect(() => {
    let alive = true;
    if (!supabase || !selectedId) { setRows([]); setClosures([]); setPayments([]); return; }
    (async () => {
      setDetailLoading(true); setError("");
      const { data: closureRows, error: closureError } = await supabase.from("project_closures")
        .select("id,project_id,final_settlement_id,closing_date,capital_returned,developer_profit_due,owner_capital_profit_due")
        .eq("project_id", selectedId);
      if (!alive) return;
      if (closureError) { setError("تعذر تحميل بيانات الإقفال: " + closureError.message); setDetailLoading(false); return; }
      const settlementIds = [...new Set((closureRows || []).map((r: Row) => r.final_settlement_id).filter(Boolean))];
      let allocations: Row[] = [];
      let snapshots: Row[] = [];
      let paymentRows: Row[] = [];
      if (settlementIds.length) {
        const [a, s] = await Promise.all([
          supabase.from("settlement_allocations").select("id,settlement_id,party_type,person_id,profit_base_share,developer_profit_share,net_profit_entitlement,opening_loss_balance,current_loss_share,loss_recovered_from_profit,closing_loss_balance,net_payable,people(full_name)").in("settlement_id", settlementIds),
          supabase.from("settlement_agreement_snapshots").select("id,settlement_id,person_id,capital_amount,actual_capital_amount,developer_profit_share_pct,people(full_name)").in("settlement_id", settlementIds),
        ]);
        if (a.error) setError("تعذر تحميل توزيع الأرباح: " + a.error.message);
        else allocations = a.data || [];
        if (s.error) setError("تعذر تحميل رؤوس الأموال: " + s.error.message);
        else snapshots = s.data || [];
        const allocationIds = allocations.map(r => r.id);
        if (allocationIds.length) {
          const p = await supabase.from("settlement_payments")
            .select("id,allocation_id,amount,payment_date,payment_type,status,reference_number,reversal_reason")
            .in("allocation_id", allocationIds).order("payment_date", { ascending: false });
          if (p.error) setError("تعذر تحميل المدفوعات: " + p.error.message);
          else paymentRows = p.data || [];
        }
      }
      if (alive) {
        const snapshotByKey = new Map(snapshots.map(s => [s.settlement_id + ":" + s.person_id, s]));
        const enriched = allocations.map(a => ({ ...a, snapshot: snapshotByKey.get(a.settlement_id + ":" + a.person_id) || null }));
        setRows(enriched); setClosures(closureRows || []); setPayments(paymentRows); setDetailLoading(false);
      }
    })();
    return () => { alive = false; };
  }, [selectedId]);

  const paymentTotals = useMemo(() => {
    const totals = new Map<string, number>();
    for (const p of payments) if (!p.reversal_reason && !["reversed", "cancelled", "void"].includes(String(p.status || "").toLowerCase()))
      totals.set(p.allocation_id, (totals.get(p.allocation_id) || 0) + Number(p.amount || 0));
    return totals;
  }, [payments]);
  const project = projects.find(p => p.id === selectedId);
  const totalCapital = rows.filter(r => r.party_type !== "developer").reduce((n, r) => n + Number(r.snapshot?.actual_capital_amount ?? r.snapshot?.capital_amount ?? 0), 0);
  const totalProfit = rows.reduce((n, r) => n + Number(r.net_payable || 0), 0);
  const totalPaid = rows.reduce((n, r) => n + (paymentTotals.get(r.id) || 0), 0);

  if (loading) return <section className="panel"><p>جارٍ تحميل تفاصيل الأرباح...</p></section>;
  return <section className="panel">
    <div className="panel-head"><div><h3>تفاصيل الأرباح ورؤوس الأموال</h3><p>كشف موحد لكل مشروع منتهٍ، مع فصل رأس المال عن الأرباح والمدفوعات الفعلية</p></div><span className="status-ok">{projects.length} مشروع</span></div>
    {error && <p className="error">{error}</p>}
    {!projects.length ? <p className="muted">لا توجد مشروعات مقفلة بعد. ستظهر تفاصيل كل مشروع هنا بعد إتمام الإقفال النهائي.</p> : <>
      <label>اختر المشروع</label>
      <select value={selectedId} onChange={e => setSelectedId(e.target.value)}>{projects.map(p => <option key={p.id} value={p.id}>{p.project_name}</option>)}</select>
      {project && <div className="stats-grid" style={{ marginTop: 16 }}>
        <div className="stat-card"><span>إجمالي رأس المال المسجل للمستثمرين</span><b>{money(totalCapital)}</b></div>
        <div className="stat-card"><span>صافي مستحقات الأرباح بالتسوية النهائية</span><b>{money(totalProfit)}</b></div>
        <div className="stat-card"><span>مدفوعات التسويات المسجلة</span><b>{money(totalPaid)}</b></div>
        <div className="stat-card"><span>تاريخ الإقفال</span><b>{date(closures[0]?.closing_date)}</b></div>
      </div>}
      {detailLoading ? <p>جارٍ تجميع كشف كل مستثمر...</p> : <>
        {!rows.length ? <p className="muted">لا توجد توزيعات مرتبطة بالتسوية النهائية لهذا المشروع. راجع اعتماد التسوية قبل اعتبار الأرباح محسوبة.</p> :
          <div className="table-wrap"><table><thead><tr><th>الشخص</th><th>رأس المال المسجل</th><th>ربح حصته الأساسي</th><th>حصة المطوّر الإضافية</th><th>صافي مستحق الربح</th><th>المدفوع</th><th>المتبقي</th></tr></thead><tbody>
            {rows.map(r => {
              const paid = paymentTotals.get(r.id) || 0;
              const payable = Number(r.net_payable || 0);
              const capital = r.snapshot ? Number(r.snapshot.actual_capital_amount ?? r.snapshot.capital_amount ?? 0) : 0;
              return <tr key={r.id}>
                <td>{r.people?.full_name || (r.party_type === "developer" ? "المطوّر" : "طرف غير محدد")}<small style={{display:"block"}}>{r.party_type === "developer" ? "حساب المطوّر" : "مستثمر"}</small></td>
                <td>{r.party_type === "developer" ? "—" : money(capital)}</td>
                <td>{money(r.profit_base_share)}</td><td>{money(r.developer_profit_share)}</td>
                <td>{money(payable)}</td><td>{money(paid)}</td><td>{money(Math.max(0, payable-paid))}</td>
              </tr>;
            })}
          </tbody></table></div>}
        <div className="panel" style={{marginTop:16}}>
          <h3>حالة رد رأس المال</h3>
          <p className="muted">رأس المال الظاهر أعلاه هو رأس المال المثبت في لقطة الاتفاقية وقت التسوية، وليس إثباتًا بأنه رُدّ بالفعل. النظام لن يعتبره مدفوعًا إلا بوجود حركة رد رأس مال موثقة ومربوطة بالشخص والحساب والقيود المحاسبية.</p>
          {closures.map(c => <p key={c.id}>إجمالي رأس المال المعاد المسجل في الإقفال: <b>{money(c.capital_returned)}</b></p>)}
        </div>
        <div className="panel" style={{marginTop:16}}>
          <h3>سجل المدفوعات</h3>
          {payments.length ? <div className="activity-list">{payments.map(p => <article className="activity-item" key={p.id}><div><b>{p.payment_type || "دفعة تسوية"} · {p.status}</b><p>{date(p.payment_date)}{p.reference_number ? " · مرجع " + p.reference_number : ""}</p></div><strong>{money(p.amount)}</strong></article>)}</div> : <p className="muted">لا توجد مدفوعات مسجلة على توزيعات التسوية النهائية.</p>}
        </div>
      </>}
    </>}
  </section>;
}
