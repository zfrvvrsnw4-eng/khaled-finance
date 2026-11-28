import { useCallback, useEffect, useMemo, useState } from "react";
import type { FormEvent } from "react";
import { supabase } from "./lib/supabase";
import { ArrowDownToLine, ArrowUpFromLine, Boxes, Package, Plus, RefreshCw, Warehouse, Users } from "lucide-react";
import CommercialParties from "./CommercialParties";

type Project = { id: string; project_name: string; project_type?: string; status?: string };
type Product = { id: string; product_name: string; sku: string | null; barcode: string | null; base_unit: string; purchase_price: number; sale_price: number; reorder_level: number; category_id: string | null; is_active: boolean; track_stock: boolean };
type Category = { id: string; name: string };
type Store = { id: string; project_id: string | null; warehouse_name: string; is_active: boolean; is_default: boolean };
type Balance = { product_id: string; warehouse_id: string; project_id: string | null; product_name: string; sku: string | null; base_unit: string; reorder_level: number; warehouse_name: string; on_hand: number; stock_value: number; average_cost: number };
type Movement = { id: string; product_id: string; warehouse_id: string; project_id: string | null; movement_type: string; quantity: number; unit_cost: number; movement_date: string; reference: string | null; notes: string | null };
const movementLabels: Record<string,string> = { opening:"رصيد افتتاحي", purchase:"توريد / شراء", sale:"بيع / صرف", adjustment_in:"تسوية زيادة", adjustment_out:"تسوية عجز", customer_return:"مرتجع عميل", supplier_return:"مرتجع مورد" };
const money = (v:number) => Number(v||0).toLocaleString("ar-EG",{minimumFractionDigits:2,maximumFractionDigits:2});
const today = () => { const d=new Date(); return d.getFullYear()+"-"+String(d.getMonth()+1).padStart(2,"0")+"-"+String(d.getDate()).padStart(2,"0")+"T"+String(d.getHours()).padStart(2,"0")+":"+String(d.getMinutes()).padStart(2,"0"); };

export default function CommercialInventory({organizationId,projects,canManage,setupProjectId,onContinue,onSetupProgress}:{organizationId:string;projects:Project[];canManage:boolean;setupProjectId?:string|null;onContinue?:(step:string)=>void;onSetupProgress?:(projectId:string,ready:boolean)=>void}) {
  const [tab,setTab]=useState<"balances"|"products"|"movements"|"warehouses"|"parties">("balances");
  const [products,setProducts]=useState<Product[]>([]),[categories,setCategories]=useState<Category[]>([]),[warehouses,setWarehouses]=useState<Store[]>([]),[balances,setBalances]=useState<Balance[]>([]),[movements,setMovements]=useState<Movement[]>([]);
  const [loading,setLoading]=useState(true),[saving,setSaving]=useState(false),[error,setError]=useState(""),[notice,setNotice]=useState(""),[search,setSearch]=useState("");
  const [productName,setProductName]=useState(""),[sku,setSku]=useState(""),[barcode,setBarcode]=useState(""),[unit,setUnit]=useState("قطعة"),[categoryId,setCategoryId]=useState(""),[purchasePrice,setPurchasePrice]=useState("0"),[salePrice,setSalePrice]=useState("0"),[reorderLevel,setReorderLevel]=useState("0"),[trackStock,setTrackStock]=useState(true),[newCategory,setNewCategory]=useState("");
  const [warehouseName,setWarehouseName]=useState(""),[warehouseProjectId,setWarehouseProjectId]=useState("");
  const [selectedProductId,setSelectedProductId]=useState(""),[selectedWarehouseId,setSelectedWarehouseId]=useState(""),[movementType,setMovementType]=useState("purchase"),[quantity,setQuantity]=useState(""),[unitCost,setUnitCost]=useState(""),[movementDate,setMovementDate]=useState(today),[reference,setReference]=useState(""),[notes,setNotes]=useState("");

  const refresh=useCallback(async()=>{
    if(!supabase){setError("اتصال قاعدة البيانات غير متاح.");setLoading(false);return;}
    setLoading(true);setError("");
    const [p,c,w,b,m]=await Promise.all([
      (supabase as any).from("commercial_products").select("id,product_name,sku,barcode,base_unit,purchase_price,sale_price,reorder_level,category_id,is_active,track_stock").eq("organization_id",organizationId).order("product_name"),
      (supabase as any).from("commercial_product_categories").select("id,name").eq("organization_id",organizationId).eq("is_active",true).order("name"),
      (supabase as any).from("commercial_warehouses").select("id,project_id,warehouse_name,is_active,is_default").eq("organization_id",organizationId).eq("is_active",true).order("warehouse_name"),
      (supabase as any).from("commercial_stock_balances").select("*").eq("organization_id",organizationId).order("product_name"),
      (supabase as any).from("commercial_stock_movements").select("id,product_id,warehouse_id,movement_type,quantity,unit_cost,movement_date,reference,notes").eq("organization_id",organizationId).order("movement_date",{ascending:false}).limit(100)
    ]);
    const failed=[p,c,w,b,m].find(x=>x.error);
    if(failed)setError(failed.error.message||"تعذر تحميل بيانات التجارة.");
    else{setProducts(p.data||[]);setCategories(c.data||[]);setWarehouses(w.data||[]);setBalances(b.data||[]);setMovements(m.data||[]);
      if(setupProjectId){const pw=(w.data||[]).filter((x:Store)=>x.project_id===setupProjectId);if(!pw.some((x:Store)=>x.id===selectedWarehouseId))setSelectedWarehouseId(pw[0]?.id||"");onSetupProgress?.(setupProjectId,pw.length>0&&(p.data||[]).length>0&&(b.data||[]).some((x:Balance)=>x.project_id===setupProjectId));}
      else if(!w.data?.some((x:Store)=>x.id===selectedWarehouseId)&&w.data?.length)setSelectedWarehouseId(w.data[0].id);}
    setLoading(false);
  },[organizationId,selectedWarehouseId,setupProjectId]);
  useEffect(()=>{void refresh();},[refresh]);
  useEffect(()=>{if(setupProjectId)setWarehouseProjectId(setupProjectId);},[setupProjectId]);

  const filteredProducts=useMemo(()=>products.filter(p=>!search.trim()||[p.product_name,p.sku,p.barcode].some(v=>String(v||"").toLowerCase().includes(search.trim().toLowerCase()))),[products,search]);
  const totalValue=balances.reduce((s,r)=>s+Number(r.stock_value||0),0);
  const lowStockCount=balances.filter(r=>Number(r.on_hand)<=Number(r.reorder_level)).length;

  async function saveProduct(e:FormEvent){
    e.preventDefault();if(!supabase)return;setSaving(true);setError("");setNotice("");
    const {error:e1}=await (supabase as any).from("commercial_products").insert({organization_id:organizationId,product_name:productName.trim(),sku:sku.trim()||null,barcode:barcode.trim()||null,base_unit:unit.trim()||"قطعة",category_id:categoryId||null,purchase_price:Number(purchasePrice||0),sale_price:Number(salePrice||0),reorder_level:Number(reorderLevel||0),track_stock:trackStock});
    if(e1)setError(e1.message);else{setProductName("");setSku("");setBarcode("");setPurchasePrice("0");setSalePrice("0");setReorderLevel("0");setNotice("تم حفظ الصنف.");await refresh();}setSaving(false);
  }
  async function saveCategory(){
    if(!supabase||!newCategory.trim())return;setSaving(true);setError("");setNotice("");
    const {error:e1}=await (supabase as any).from("commercial_product_categories").insert({organization_id:organizationId,name:newCategory.trim()});
    if(e1)setError(e1.message);else{setNewCategory("");setNotice("تمت إضافة التصنيف.");await refresh();}setSaving(false);
  }
  async function saveWarehouse(e:FormEvent){
    e.preventDefault();if(!supabase)return;setSaving(true);setError("");setNotice("");
    const {error:e1}=await (supabase as any).from("commercial_warehouses").insert({organization_id:organizationId,warehouse_name:warehouseName.trim(),project_id:warehouseProjectId||null,is_default:false});
    if(e1)setError(e1.message);else{setWarehouseName("");setNotice("تم إنشاء المخزن.");await refresh();}setSaving(false);
  }
  async function saveMovement(e:FormEvent){
    e.preventDefault();if(!supabase)return;
    const product=products.find(p=>p.id===selectedProductId),warehouse=warehouses.find(w=>w.id===selectedWarehouseId);
    if(!product||!warehouse){setError("اختر الصنف والمخزن.");return;}
    setSaving(true);setError("");setNotice("");
    const {error:e1}=await (supabase as any).rpc("record_commercial_stock_movement",{p_product_id:selectedProductId,p_warehouse_id:selectedWarehouseId,p_project_id:warehouse.project_id,p_movement_type:movementType,p_quantity:Number(quantity),p_unit_cost:Number(unitCost||product.purchase_price||0),p_movement_date:new Date(movementDate).toISOString(),p_reference:reference.trim()||null,p_notes:notes.trim()||null,p_request_id:crypto.randomUUID()});
    if(e1)setError(e1.message);else{setQuantity("");setReference("");setNotes("");setMovementDate(today());setNotice("تم تسجيل حركة المخزون.");await refresh();}setSaving(false);
  }
  async function toggleProduct(p:Product){
    if(!supabase||!canManage)return;setSaving(true);setError("");setNotice("");
    const {error:e1}=await (supabase as any).from("commercial_products").update({is_active:!p.is_active,updated_at:new Date().toISOString()}).eq("id",p.id).eq("organization_id",organizationId);
    if(e1)setError(e1.message);else{setNotice(p.is_active?"تم إيقاف الصنف.":"تم تفعيل الصنف.");await refresh();}setSaving(false);
  }

  return <section className="panel commercial-inventory" dir="rtl">
    <div className="panel-head"><div><h3>إدارة النشاط التجاري والمخزون</h3><p>{setupProjectId?"تجهيز مخزون مشروع: "+(projects.find(p=>p.id===setupProjectId)?.project_name||"المشروع"):"كتالوج أصناف، مخازن، أرصدة، وحركة توريد وبيع مع منع صرف كمية أكبر من المتاح"}</p></div><div className="form-actions"><button className="secondary" type="button" onClick={()=>void refresh()} disabled={loading}><RefreshCw size={16}/> تحديث</button>{setupProjectId&&onContinue&&<button className="primary" type="button" onClick={()=>onContinue("expense")}>التالي: المصروفات التشغيلية ←</button>}</div></div>
    <div className="stats-grid commercial-stock-stats">
      <div className="stat-card"><span>الأصناف النشطة</span><b>{products.filter(p=>p.is_active).length.toLocaleString("ar-EG")}</b></div>
      <div className="stat-card"><span>قيمة المخزون الدفترية</span><b>{money(totalValue)} ج.م</b></div>
      <div className="stat-card"><span>أصناف عند حد الطلب</span><b>{lowStockCount.toLocaleString("ar-EG")}</b></div>
      <div className="stat-card"><span>المخازن النشطة</span><b>{warehouses.length.toLocaleString("ar-EG")}</b></div>
    </div>
    <div className="commercial-tabs" role="tablist" aria-label="أقسام إدارة التجارة">
      <button type="button" className={tab==="balances"?"active":""} onClick={()=>setTab("balances")}><Boxes size={16}/> أرصدة المخزون</button>
      <button type="button" className={tab==="products"?"active":""} onClick={()=>setTab("products")}><Package size={16}/> الأصناف</button>
      <button type="button" className={tab==="movements"?"active":""} onClick={()=>setTab("movements")}><ArrowDownToLine size={16}/> حركة المخزون</button>
      <button type="button" className={tab==="warehouses"?"active":""} onClick={()=>setTab("warehouses")}><Warehouse size={16}/> المخازن</button>
      <button type="button" className={tab==="parties"?"active":""} onClick={()=>setTab("parties")}><Users size={16}/> العملاء والموردون</button>
    </div>
    {error&&<p className="error" role="alert">{error}</p>}{notice&&<p className="success" role="status">{notice}</p>}
    {loading?<div className="empty-state">جارٍ تحميل بيانات الأصناف والمخزون...</div>:<>
      {tab==="balances"&&<div className="commercial-tab-content">
        <input className="commercial-search" value={search} onChange={e=>setSearch(e.target.value)} placeholder="ابحث باسم الصنف أو الكود أو الباركود"/>
        {balances.filter(r=>!search||[r.product_name,r.sku].some(v=>String(v||"").toLowerCase().includes(search.toLowerCase()))).length===0?<div className="empty-state"><Boxes/><b>لا توجد أرصدة مخزون بعد</b><p>أضف صنفًا ومخزنًا ثم سجّل رصيدًا افتتاحيًا أو حركة توريد.</p></div>:<div className="table-wrap"><table className="data-table"><thead><tr><th>الصنف</th><th>المخزن</th><th>الرصيد</th><th>متوسط التكلفة</th><th>قيمة المخزون</th><th>الحالة</th></tr></thead><tbody>{balances.filter(r=>!search||[r.product_name,r.sku].some(v=>String(v||"").toLowerCase().includes(search.toLowerCase()))).map(r=><tr key={r.product_id+r.warehouse_id}><td><b>{r.product_name}</b><small>{r.sku||"بدون كود"}</small></td><td>{r.warehouse_name}</td><td>{Number(r.on_hand).toLocaleString("ar-EG")} {r.base_unit}</td><td>{money(Number(r.average_cost))} ج.م</td><td>{money(Number(r.stock_value))} ج.م</td><td>{Number(r.on_hand)<=Number(r.reorder_level)?<span className="status-warning">وصل لحد الطلب</span>:<span className="status-ok">متاح</span>}</td></tr>)}</tbody></table></div>}
      </div>}
      {tab==="products"&&<div className="commercial-tab-content">
        {canManage&&<form className="project-form commercial-form-grid" onSubmit={saveProduct}>
          <h4>إضافة صنف جديد</h4>
          <label>اسم الصنف<input value={productName} onChange={e=>setProductName(e.target.value)} required maxLength={180} placeholder="مثال: عطر 100 مل / أرز 1 كجم"/></label>
          <label>كود الصنف<input value={sku} onChange={e=>setSku(e.target.value)} placeholder="اختياري"/></label>
          <label>الباركود<input value={barcode} onChange={e=>setBarcode(e.target.value)} placeholder="اختياري"/></label>
          <label>الوحدة<input value={unit} onChange={e=>setUnit(e.target.value)} required placeholder="قطعة / عبوة / كجم / لتر"/></label>
          <label>التصنيف<select value={categoryId} onChange={e=>setCategoryId(e.target.value)}><option value="">بدون تصنيف</option>{categories.map(c=><option key={c.id} value={c.id}>{c.name}</option>)}</select></label>
          <label>سعر الشراء المرجعي<input type="number" min="0" step="0.01" value={purchasePrice} onChange={e=>setPurchasePrice(e.target.value)}/></label>
          <label>سعر البيع<input type="number" min="0" step="0.01" value={salePrice} onChange={e=>setSalePrice(e.target.value)}/></label>
          <label>حد إعادة الطلب<input type="number" min="0" step="0.001" value={reorderLevel} onChange={e=>setReorderLevel(e.target.value)}/></label>
          <label className="commercial-check"><input type="checkbox" checked={trackStock} onChange={e=>setTrackStock(e.target.checked)}/> متابعة كميات المخزون</label>
          <div className="form-actions"><button className="primary" disabled={saving||!productName.trim()}><Plus size={16}/> حفظ الصنف</button></div>
        </form>}
        {canManage&&<div className="commercial-category-add"><input value={newCategory} onChange={e=>setNewCategory(e.target.value)} placeholder="تصنيف جديد: عطور، إكسسوارات، مواد غذائية..."/><button className="secondary" type="button" disabled={saving||!newCategory.trim()} onClick={()=>void saveCategory()}>إضافة تصنيف</button></div>}
        <input className="commercial-search" value={search} onChange={e=>setSearch(e.target.value)} placeholder="بحث في الأصناف"/>
        <div className="project-list">{filteredProducts.map(p=><article className="project-row" key={p.id}><div className="empty-icon"><Package/></div><div className="person-details"><b>{p.product_name}</b><p>كود: {p.sku||"—"} · باركود: {p.barcode||"—"} · الوحدة: {p.base_unit}</p><p>شراء مرجعي: {money(Number(p.purchase_price))} · بيع: {money(Number(p.sale_price))} · حد الطلب: {p.reorder_level}</p></div><span className={p.is_active?"status-ok":"muted"}>{p.is_active?"نشط":"موقوف"}</span>{canManage&&<button className="secondary" type="button" disabled={saving} onClick={()=>void toggleProduct(p)}>{p.is_active?"إيقاف":"تفعيل"}</button>}</article>)}</div>
      </div>}
      {tab==="movements"&&<div className="commercial-tab-content">
        {canManage&&<form className="project-form commercial-form-grid" onSubmit={saveMovement}>
          <h4>تسجيل حركة مخزون</h4>
          <label>نوع الحركة<select value={movementType} onChange={e=>setMovementType(e.target.value)}>{Object.entries(movementLabels).map(([v,l])=><option value={v} key={v}>{l}</option>)}</select></label>
          <label>الصنف<select value={selectedProductId} onChange={e=>setSelectedProductId(e.target.value)} required><option value="">اختر الصنف</option>{products.filter(p=>p.is_active&&p.track_stock).map(p=><option key={p.id} value={p.id}>{p.product_name}{p.sku?" ("+p.sku+")":""}</option>)}</select></label>
          <label>المخزن<select value={selectedWarehouseId} onChange={e=>setSelectedWarehouseId(e.target.value)} required><option value="">اختر المخزن</option>{warehouses.filter(w=>!setupProjectId||w.project_id===setupProjectId).map(w=><option key={w.id} value={w.id}>{w.warehouse_name}{w.project_id?" — "+(projects.find(p=>p.id===w.project_id)?.project_name||"مشروع"):" — عام"}</option>)}</select></label>
          <label>الكمية<input type="number" min="0.001" step="0.001" value={quantity} onChange={e=>setQuantity(e.target.value)} required/></label>
          {!["sale","adjustment_out","supplier_return"].includes(movementType)&&<label>تكلفة الوحدة<input type="number" min="0" step="0.01" value={unitCost} onChange={e=>setUnitCost(e.target.value)} placeholder={products.find(p=>p.id===selectedProductId)?.purchase_price?.toString()||"0"} required/></label>}
          <label>تاريخ الحركة<input type="datetime-local" value={movementDate} onChange={e=>setMovementDate(e.target.value)} required/></label>
          <label>رقم فاتورة / مرجع<input value={reference} onChange={e=>setReference(e.target.value)} placeholder="اختياري"/></label>
          <label>ملاحظات<input value={notes} onChange={e=>setNotes(e.target.value)} placeholder="اختياري"/></label>
          <p className="muted commercial-full-row">يُحتسب متوسط تكلفة المخزون المتحرك تلقائيًا، ولا يسمح النظام بصرف كمية أكبر من الرصيد المتاح. هذه الخطوة تحدّث الكميات والتكلفة المخزنية فقط؛ أما التحصيل والسداد المحاسبي فيُسجّلان من الحركات المالية إلى حين ربط الفواتير آليًا.</p>
          <div className="form-actions"><button className="primary" disabled={saving||!selectedProductId||!selectedWarehouseId||!quantity||Number(quantity)<=0}><Plus size={16}/> تسجيل الحركة</button></div>
        </form>}
        <div className="project-list">{movements.map(m=><article className="project-row" key={m.id}><div className="empty-icon">{["sale","adjustment_out","supplier_return"].includes(m.movement_type)?<ArrowUpFromLine/>:<ArrowDownToLine/>}</div><div className="person-details"><b>{movementLabels[m.movement_type]||m.movement_type} · {products.find(p=>p.id===m.product_id)?.product_name||"صنف"}</b><p>{new Date(m.movement_date).toLocaleString("ar-EG")} · {warehouses.find(w=>w.id===m.warehouse_id)?.warehouse_name||"مخزن"} · كمية {Number(m.quantity).toLocaleString("ar-EG")}</p><p>تكلفة الوحدة: {money(Number(m.unit_cost))} · المرجع: {m.reference||"—"}</p>{m.notes&&<p>{m.notes}</p>}</div></article>)}</div>
      </div>}
      {tab==="parties"&&<CommercialParties organizationId={organizationId} canManage={canManage}/>}
      {tab==="warehouses"&&<div className="commercial-tab-content">
        {canManage&&<form className="project-form commercial-form-grid" onSubmit={saveWarehouse}><h4>إنشاء مخزن</h4><label>اسم المخزن<input value={warehouseName} onChange={e=>setWarehouseName(e.target.value)} required placeholder="المخزن الرئيسي / فرع مدينة نصر"/></label><label>ربط بمشروع تجاري (اختياري)<select value={warehouseProjectId} onChange={e=>setWarehouseProjectId(e.target.value)}><option value="">مخزن عام للمؤسسة</option>{projects.filter(p=>p.project_type==="commercial"&&p.status==="active").map(p=><option value={p.id} key={p.id}>{p.project_name}</option>)}</select></label><div className="form-actions"><button className="primary" disabled={saving||!warehouseName.trim()}><Plus size={16}/> إنشاء المخزن</button></div></form>}
        <div className="project-list">{warehouses.map(w=><article className="project-row" key={w.id}><div className="empty-icon"><Warehouse/></div><div className="person-details"><b>{w.warehouse_name}</b><p>{w.project_id?projects.find(p=>p.id===w.project_id)?.project_name||"مشروع تجاري":"مخزن عام للمؤسسة"}</p></div><span className="status-ok">نشط</span></article>)}</div>
      </div>}
    </>}
  </section>;
}
