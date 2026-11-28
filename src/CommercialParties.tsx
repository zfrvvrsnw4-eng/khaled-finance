import { useCallback, useEffect, useMemo, useState } from "react";
import type { FormEvent } from "react";
import { supabase } from "./lib/supabase";
import { Plus, RefreshCw, Users, UserRound, Truck } from "lucide-react";

type Party = { id:string; full_name:string; phone:string|null; email:string|null; address:string|null; tax_number:string|null; party_type:"customer"|"supplier"|"both"|"general"; notes:string|null; is_active:boolean };
const partyLabel:Record<string,string>={customer:"عميل",supplier:"مورد",both:"عميل ومورد",general:"جهة أخرى"};

export default function CommercialParties({organizationId,canManage}:{organizationId:string;canManage:boolean}) {
  const [rows,setRows]=useState<Party[]>([]);
  const [loading,setLoading]=useState(true),[saving,setSaving]=useState(false),[error,setError]=useState(""),[notice,setNotice]=useState("");
  const [search,setSearch]=useState(""),[type,setType]=useState<"customer"|"supplier"|"both">("customer"),[partyFilter,setPartyFilter]=useState<"customer"|"supplier"|"both">("customer");
  const [name,setName]=useState(""),[phone,setPhone]=useState(""),[email,setEmail]=useState(""),[address,setAddress]=useState(""),[taxNumber,setTaxNumber]=useState(""),[notes,setNotes]=useState("");
  const refresh=useCallback(async()=>{
    if(!supabase){setError("اتصال قاعدة البيانات غير متاح.");setLoading(false);return;}
    setLoading(true);setError("");
    const {data,error:e}=await (supabase as any).from("people").select("id,full_name,phone,email,address,tax_number,party_type,notes,is_active").eq("organization_id",organizationId).neq("party_type","general").order("full_name");
    if(e)setError(e.message);else setRows(data||[]);
    setLoading(false);
  },[organizationId]);
  useEffect(()=>{void refresh();},[refresh]);
  const filtered=useMemo(
    () => rows.filter((p) => {
      const matchesType = partyFilter === "both"
        ? p.party_type === "both"
        : p.party_type === partyFilter || p.party_type === "both";
      const matchesSearch = !search.trim() || [p.full_name,p.phone,p.email,p.tax_number]
        .some((v) => String(v || "").toLowerCase().includes(search.trim().toLowerCase()));
      return matchesType && matchesSearch;
    }),
    [rows,partyFilter,search]
  );
  async function save(e:FormEvent){
    e.preventDefault();if(!supabase||!name.trim())return;
    setSaving(true);setError("");setNotice("");
    const {error:e1}=await (supabase as any).from("people").insert({organization_id:organizationId,full_name:name.trim(),phone:phone.trim()||null,email:email.trim()||null,address:address.trim()||null,tax_number:taxNumber.trim()||null,party_type:type,notes:notes.trim()||null});
    if(e1)setError(e1.message);else{setName("");setPhone("");setEmail("");setAddress("");setTaxNumber("");setNotes("");setNotice("تم حفظ بيانات الجهة.");await refresh();}
    setSaving(false);
  }
  async function toggle(p:Party){
    if(!supabase||!canManage)return;setSaving(true);setError("");setNotice("");
    const {error:e}=await (supabase as any).from("people").update({is_active:!p.is_active}).eq("id",p.id).eq("organization_id",organizationId);
    if(e)setError(e.message);else{setNotice(p.is_active?"تم إيقاف التعامل مع الجهة.":"تم إعادة تفعيل الجهة.");await refresh();}
    setSaving(false);
  }
  return <section className="commercial-tab-content" dir="rtl">
    <div className="panel-head"><div><h3>العملاء والموردون</h3><p>بيانات الاتصال والتعريف بالعملاء والموردين، دون إنشاء أرصدة أو قيود مالية تلقائية.</p></div><button className="secondary" type="button" onClick={()=>void refresh()} disabled={loading}><RefreshCw size={16}/> تحديث</button></div>
    <div className="stats-grid commercial-stock-stats">
      <div className="stat-card"><span>العملاء</span><b>{rows.filter(p=>p.is_active&&(p.party_type==="customer"||p.party_type==="both")).length.toLocaleString("ar-EG")}</b></div>
      <div className="stat-card"><span>الموردون</span><b>{rows.filter(p=>p.is_active&&(p.party_type==="supplier"||p.party_type==="both")).length.toLocaleString("ar-EG")}</b></div>
      <div className="stat-card"><span>إجمالي الجهات</span><b>{rows.length.toLocaleString("ar-EG")}</b></div>
    </div>
    {error&&<p className="error" role="alert">{error}</p>}{notice&&<p className="success" role="status">{notice}</p>}
    {canManage&&<form className="project-form commercial-form-grid" onSubmit={save}>
      <h4><Users size={17}/> إضافة عميل أو مورد</h4>
      <label>نوع الجهة<select value={type} onChange={e=>setType(e.target.value as typeof type)}><option value="customer">عميل</option><option value="supplier">مورد</option><option value="both">عميل ومورد</option></select></label>
      <label>الاسم / اسم الشركة<input value={name} onChange={e=>setName(e.target.value)} required maxLength={180}/></label>
      <label>رقم الهاتف<input value={phone} onChange={e=>setPhone(e.target.value)} maxLength={40}/></label>
      <label>البريد الإلكتروني<input type="email" value={email} onChange={e=>setEmail(e.target.value)} maxLength={180}/></label>
      <label>الرقم الضريبي<input value={taxNumber} onChange={e=>setTaxNumber(e.target.value)} maxLength={80}/></label>
      <label>العنوان<input value={address} onChange={e=>setAddress(e.target.value)} maxLength={300}/></label>
      <label className="commercial-full-row">ملاحظات<input value={notes} onChange={e=>setNotes(e.target.value)} maxLength={1000}/></label>
      <div className="form-actions"><button className="primary" disabled={saving||!name.trim()}><Plus size={16}/> حفظ الجهة</button></div>
    </form>}
    <div className="commercial-tabs">
      <button type="button" className={partyFilter==="customer"?"active":""} onClick={()=>setPartyFilter("customer")}><UserRound size={16}/> العملاء</button>
      <button type="button" className={partyFilter==="supplier"?"active":""} onClick={()=>setPartyFilter("supplier")}><Truck size={16}/> الموردون</button>
      <button type="button" className={partyFilter==="both"?"active":""} onClick={()=>setPartyFilter("both")}>العملاء والموردون</button>
    </div>
    <input className="commercial-search" value={search} onChange={e=>setSearch(e.target.value)} placeholder="ابحث بالاسم أو الهاتف أو البريد أو الرقم الضريبي"/>
    {loading?<div className="empty-state">جارٍ تحميل البيانات...</div>:filtered.length===0?<div className="empty-state"><Users/><b>لا توجد جهات مسجلة في هذا التصنيف</b><p>أضف أول عميل أو مورد من النموذج أعلاه.</p></div>:<div className="project-list">{filtered.map(p=><article className="project-row" key={p.id}><div className="empty-icon"><Users/></div><div className="person-details"><b>{p.full_name}</b><p>{partyLabel[p.party_type]||"جهة"} · {p.phone||"بدون هاتف"} · {p.email||"بدون بريد"}</p><p>{p.tax_number?"رقم ضريبي: "+p.tax_number+" · ":""}{p.address||"لا يوجد عنوان"}</p></div><span className={p.is_active?"status-ok":"muted"}>{p.is_active?"نشط":"موقوف"}</span>{canManage&&<button className="secondary" type="button" disabled={saving} onClick={()=>void toggle(p)}>{p.is_active?"إيقاف":"تفعيل"}</button>}</article>)}</div>}
  </section>;
}
