import { useCallback, useEffect, useState } from "react";
import type { FormEvent } from "react";
import { ArrowLeft, BarChart3, Building2, CheckCircle2, Clock3, ShieldCheck, Sparkles, WalletCards } from "lucide-react";
import { supabase, isSupabaseConfigured, setActiveOrganizationId } from "./lib/commercialSupabase";
import App from "./App";
import "./commercial.css";

type Membership = { organization_id: string; role: string; status: string };
type Organization = { id: string; legal_name: string; display_name: string; default_currency: string; timezone: string; status: string; created_at?: string };
type Subscription = { status: string; trial_ends_at: string | null; current_period_end: string | null; subscription_plans?: { name: string; code: string; limits: Record<string, number>; features: Record<string, boolean>; billing_interval: string; price_minor: number } | null };
type BillingWorkspace = { organization: Organization; role: string; subscription?: Subscription; message: string };
type Invitation = { id: string; organization_id: string; invite_email: string; role: string; expires_at: string };
type SubscriptionPlan = { code: string; name: string; billing_interval: string; price_minor: number; currency: string; limits: Record<string, number>; features: Record<string, boolean>; active: boolean };
type PaymentOrder = { id: string; amount_minor: number; currency: string; status: string; created_at: string; paid_at: string | null };
type PlatformAuditLog = { id: string; actor_user_id: string | null; action: string; target_type: string; target_id: string | null; metadata: Record<string, unknown>; created_at: string };
type DuplicateChargeAlert = {
  alert_id: string; organization_id: string; organization_name: string; payment_order_id: string;
  original_transaction_id: string | null; duplicate_transaction_id: string; provider_event_id: string;
  amount_minor: number; currency: string; status: string; detected_at: string; resolved_at: string | null;
  resolution_note: string | null; provider_refund_transaction_id: string | null;
  refund_amount_minor: number | null; refund_confirmed_at: string | null;
};

const roleLabels: Record<string, string> = {
  organization_owner: "مالك المؤسسة",
  accountant: "محاسب",
  operator: "مشغّل",
  viewer: "مشاهد",
};

function friendlyError(message: string) {
  if (/over_email_send_rate_limit|email rate limit exceeded|too many emails|\\b429\\b/i.test(message)) return "تم إيقاف إرسال رسائل الاستعادة مؤقتًا بسبب حد الإرسال. لا تكرر الطلب الآن؛ انتظر انتهاء فترة التهدئة ثم جرّب مرة واحدة. إذا استمر الخطأ، سنراجع سجل المصادقة مباشرة.";
  if (/weak_password|password is known to be weak|pwned password|password.*(leaked|compromised)/i.test(message)) return "كلمة المرور دي ظهرت ضمن كلمات مرور مسرّبة أو غير آمنة. اختار كلمة مرور جديدة وطويلة ومختلفة عن كلمات المرور المستخدمة في مواقع تانية."; 
  if (/Invalid login credentials/i.test(message)) return "البريد الإلكتروني أو كلمة المرور غير صحيحة.";
  if (/Email not confirmed|Email verification required/i.test(message)) return "أكد بريدك الإلكتروني أولاً من رسالة التفعيل.";
  if (/User already registered/i.test(message)) return "هذا البريد مسجل بالفعل. سجّل الدخول بدلاً من إنشاء حساب جديد.";
  if (/An active owned organization already exists/i.test(message)) return "هذا الحساب لديه مؤسسة بالفعل.";
  if (/User limit reached/i.test(message)) return "وصلت المؤسسة إلى الحد الأقصى للمستخدمين في الباقة الحالية. قم بترقية الاشتراك لإضافة أعضاء آخرين.";
  if (/Project limit reached/i.test(message)) return "وصلت المؤسسة إلى الحد الأقصى للمشروعات في الباقة الحالية. قم بترقية الاشتراك لإضافة مشروعات أخرى.";
  if (/does not include real-estate management/i.test(message)) return "إدارة العقارات غير متاحة في الباقة الحالية. يلزم ترقية الاشتراك.";
  if (/does not include investment management/i.test(message)) return "إدارة الاستثمارات غير متاحة في الباقة الحالية. يلزم ترقية الاشتراك.";
  if (/Paymob test credentials|Payment service is not configured|Webhook is not configured/i.test(message)) return "بوابة الدفع لم تُجهّز بمفاتيح الاختبار بعد. لم يتم تحصيل أي مبلغ؛ يلزم إعداد بيانات Paymob السرية أولًا.";
  if (/Plan changes are available after the current paid period/i.test(message)) return "تغيير الباقة متاح بعد نهاية فترة الاشتراك المدفوعة الحالية. يمكنك تجديد نفس الباقة الآن.";
  if (/previous payment attempt failed|existing checkout|wait for it to expire/i.test(message)) return "محاولة الدفع السابقة تعثرت، لكن جلسة Paymob ما زالت صالحة. ارجع إلى صفحة الدفع السابقة وأعد المحاولة منها، أو انتظر انتهاء صلاحيتها قبل بدء محاولة جديدة؛ لا تنشئ عملية دفع ثانية الآن.";
  if (/payment session is already pending|already pending for this organization/i.test(message)) return "لديك عملية دفع معلّقة بالفعل. أكمل الدفع من صفحة Paymob المفتوحة، أو انتظر انتهاء صلاحية الجلسة قبل إنشاء عملية جديدة.";
  if (/Could not start the payment session/i.test(message)) return "تعذر إنشاء جلسة الدفع لدى Paymob. لم يتم تأكيد أي خصم؛ حاول مرة أخرى بعد قليل، وإذا استمرت المشكلة تواصل مع الدعم.";
  if (/network|fetch|timeout|connection/i.test(message)) return "تعذر الاتصال بالخدمة. تحقق من الإنترنت وحاول مرة أخرى.";
  return "حدث خطأ أثناء تنفيذ العملية. حاول مرة أخرى، وإذا تكرر الخطأ فتواصل مع الدعم.";
}

function getSubscriptionAccess(organization: Organization, subscription?: Subscription) {
  if (organization.status !== "active") {
    return { allowed: false, message: "حالة المؤسسة لا تسمح بفتح البيانات المالية حاليًا. تواصل مع إدارة المنصة." };
  }
  if (!subscription) {
    return { allowed: false, message: "لا يوجد اشتراك صالح لهذه المؤسسة. يحتاج مالك المؤسسة إلى مراجعة الاشتراك مع إدارة المنصة." };
  }
  const now = Date.now();
  const trialEnd = subscription.trial_ends_at ? new Date(subscription.trial_ends_at).getTime() : Number.NaN;
  const periodEnd = subscription.current_period_end ? new Date(subscription.current_period_end).getTime() : Number.NaN;
  if (subscription.status === "trialing" && trialEnd > now) return { allowed: true, message: "" };
  if (subscription.status === "active" && periodEnd > now) return { allowed: true, message: "" };
  if (subscription.status === "past_due" && periodEnd > now - 7 * 24 * 60 * 60 * 1000) return { allowed: true, message: "" };
  if (subscription.status === "trialing") return { allowed: false, message: "انتهت الفترة التجريبية. اختر باقة وفعّل الاشتراك لاستعادة الوصول إلى البيانات المالية." };
  if (subscription.status === "active") return { allowed: false, message: "انتهت الفترة المدفوعة. جدّد الاشتراك لاستعادة الوصول إلى البيانات المالية." };
  if (subscription.status === "past_due") return { allowed: false, message: "انتهت مهلة السماح بعد تعثر السداد. يلزم تسوية الاشتراك لاستعادة الوصول." };
  if (subscription.status === "suspended") return { allowed: false, message: "تم تعليق الاشتراك. تواصل مع إدارة المنصة لإعادة تفعيله." };
  return { allowed: false, message: "الاشتراك غير نشط حاليًا. تواصل مع إدارة المنصة لاستعادة الوصول." };
}

export default function CommercialPortal() {
  const [session, setSession] = useState<any>(null);
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState(false);
  const [mode, setMode] = useState<"login" | "signup">("signup");
  const [showResetRequest, setShowResetRequest] = useState(false);
  const [passwordRecovery, setPasswordRecovery] = useState(() => new URLSearchParams(window.location.search).get("flow") === "recovery" || new URLSearchParams(window.location.hash.slice(1)).get("type") === "recovery");
  const [newPassword, setNewPassword] = useState("");
  const [confirmNewPassword, setConfirmNewPassword] = useState("");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [fullName, setFullName] = useState("");
  const [legalName, setLegalName] = useState("");
  const [displayName, setDisplayName] = useState("");
  const [memberships, setMemberships] = useState<Membership[]>([]);
  const [invitations, setInvitations] = useState<Invitation[]>([]);
  const [inviteEmail, setInviteEmail] = useState("");
  const [inviteRole, setInviteRole] = useState<"accountant" | "operator" | "viewer">("accountant");
  const [organizations, setOrganizations] = useState<Organization[]>([]);
  const [subscriptions, setSubscriptions] = useState<Record<string, Subscription>>({});
  const [subscriptionPlans, setSubscriptionPlans] = useState<SubscriptionPlan[]>([]);
  const [activationOrganizationId, setActivationOrganizationId] = useState("");
  const [activationPlanCode, setActivationPlanCode] = useState("professional_monthly");
  const [activationNote, setActivationNote] = useState("");
  const [paymentHistory, setPaymentHistory] = useState<PaymentOrder[]>([]);
  const [duplicateChargeAlerts, setDuplicateChargeAlerts] = useState<DuplicateChargeAlert[]>([]);
  const [platformAuditLogs, setPlatformAuditLogs] = useState<PlatformAuditLog[]>([]);
  const [organizationSearch, setOrganizationSearch] = useState("");
  const [organizationStatusNotes, setOrganizationStatusNotes] = useState<Record<string,string>>({});
  const [alertNotes, setAlertNotes] = useState<Record<string, string>>({});
  const [alertRefundRefs, setAlertRefundRefs] = useState<Record<string, string>>({});
  const [alertRefundAmounts, setAlertRefundAmounts] = useState<Record<string, string>>({});
  const [isPlatformAdmin, setIsPlatformAdmin] = useState(false);
  const [activeWorkspace, setActiveWorkspace] = useState<{ organization: Organization; role: string; planLimits: Record<string, number>; planFeatures: Record<string, boolean> } | null>(null);
  const [billingWorkspace, setBillingWorkspace] = useState<BillingWorkspace | null>(null);
  const [checkoutPhone, setCheckoutPhone] = useState("");
  const [checkoutBusy, setCheckoutBusy] = useState(false);
  const [paymentReturn, setPaymentReturn] = useState(() => new URLSearchParams(window.location.search).get("payment") === "return");
  const [notice, setNotice] = useState("");
  const [passwordCompromisedWarning, setPasswordCompromisedWarning] = useState(false);
  const [error, setError] = useState("");

  const loadWorkspace = useCallback(async (userId: string) => {
    if (!supabase) return;
    // These four reads are independent; run them together to reduce startup latency.
    const planQuery = supabase
      .from("subscription_plans")
      .select("code,name,billing_interval,price_minor,currency,limits,features,active")
      .gt("price_minor", 0)
      .order("price_minor", { ascending: true });
    const [adminResult, planResult, memberResult, invitationResult] = await Promise.all([
      supabase.from("platform_admins").select("user_id").eq("user_id", userId).maybeSingle(),
      planQuery,
      supabase.from("organization_members")
        .select("organization_id, role, status")
        .eq("user_id", userId)
        .eq("status", "active"),
      supabase.from("organization_invitations")
        .select("id, organization_id, invite_email, role, expires_at")
        .is("accepted_at", null)
        .is("revoked_at", null)
        .gt("expires_at", new Date().toISOString()),
    ]);
    const { data: adminRow, error: adminError } = adminResult;
    const { data: planRows, error: planError } = planResult;
    const { data: memberRows, error: memberError } = memberResult;
    const { data: invitationRows, error: invitationError } = invitationResult;
    if (adminError) throw adminError;
    if (planError) throw planError;
    if (memberError) throw memberError;
    if (invitationError) throw invitationError;

    const platformAdmin = Boolean(adminRow);
    setIsPlatformAdmin(platformAdmin);
    if (platformAdmin) {
      const [{ data: alertRows, error: alertError }, { data: auditRows, error: auditError }] = await Promise.all([
        supabase.rpc("admin_list_paymob_duplicate_charge_alerts"),
        supabase.from("platform_audit_logs")
          .select("id,actor_user_id,action,target_type,target_id,metadata,created_at")
          .order("created_at", { ascending: false })
          .limit(30),
      ]);
      if (alertError) throw alertError;
      if (auditError) throw auditError;
      setDuplicateChargeAlerts((alertRows || []) as DuplicateChargeAlert[]);
      setPlatformAuditLogs((auditRows || []) as PlatformAuditLog[]);
    } else {
      setDuplicateChargeAlerts([]);
      setPlatformAuditLogs([]);
    }
    setSubscriptionPlans((planRows || []) as SubscriptionPlan[]);
    const activeMemberships = (memberRows || []) as Membership[];
    setMemberships(activeMemberships);
    setInvitations((invitationRows || []) as Invitation[]);
    const ids = activeMemberships.map((m) => m.organization_id);

    if (platformAdmin || ids.length) {
      const orgQuery = platformAdmin
        ? supabase.from("organizations").select("id, legal_name, display_name, default_currency, timezone, created_at, status").order("created_at", { ascending: false })
        : supabase.from("organizations").select("id, legal_name, display_name, default_currency, timezone, created_at, status").in("id", ids);
      const subQuery = platformAdmin
        ? supabase.from("subscriptions").select("organization_id, status, trial_ends_at, current_period_end, subscription_plans(name,code,limits,features,billing_interval,price_minor)").order("created_at", { ascending: false }).order("id", { ascending: false })
        : supabase.from("subscriptions").select("organization_id, status, trial_ends_at, current_period_end, subscription_plans(name,code,limits,features,billing_interval,price_minor)").in("organization_id", ids).order("created_at", { ascending: false }).order("id", { ascending: false });
      const [{ data: orgRows, error: orgError }, { data: subRows, error: subError }] = await Promise.all([orgQuery, subQuery]);
      if (orgError) throw orgError;
      if (subError) throw subError;
      setOrganizations((orgRows || []) as Organization[]);
      const map: Record<string, Subscription> = {};
      // Rows are newest-first, matching the database entitlement check. Keep the
      // first subscription per organization so older rows cannot override it.
      (subRows || []).forEach((row: any) => {
        if (!map[row.organization_id]) map[row.organization_id] = row as Subscription;
      });
      setSubscriptions(map);
    } else {
      setOrganizations([]);
      setSubscriptions({});
    }
  }, []);

  useEffect(() => {
    if (!supabase) { setLoading(false); return; }
    let alive = true;
    const { data: listener } = supabase.auth.onAuthStateChange((event, nextSession) => {
      if (event === "PASSWORD_RECOVERY") setPasswordRecovery(true);
      if (event === "SIGNED_OUT") { setPasswordRecovery(false); setPasswordCompromisedWarning(false); }
      setSession(nextSession);
      if (!nextSession) {
        setActiveOrganizationId(null); setActiveWorkspace(null); setBillingWorkspace(null);
        setMemberships([]); setInvitations([]); setOrganizations([]); setSubscriptions({}); setDuplicateChargeAlerts([]); setPlatformAuditLogs([]); setOrganizationSearch(""); setAlertNotes({}); setAlertRefundRefs({}); setAlertRefundAmounts({}); setIsPlatformAdmin(false);
        setLoading(false);
        return;
      }

      // INITIAL_SESSION is the single source for the first workspace load.
      // SIGNED_IN handles later logins; token refreshes must not reload the workspace.
      if (event !== "INITIAL_SESSION" && event !== "SIGNED_IN") return;
      setLoading(true);
      window.setTimeout(() => {
        if (!alive) return;
        void loadWorkspace(nextSession.user.id)
          .catch((e: any) => { if (alive) setError(friendlyError(e.message || "تعذر تحميل بيانات المؤسسة.")); })
          .finally(() => { if (alive) setLoading(false); });
      }, 0);
    });
    return () => { alive = false; listener.subscription.unsubscribe(); };
  }, [loadWorkspace]);

  useEffect(() => {
    const db = supabase;
    if (!paymentReturn || !session?.user?.id || !db) return;
    let cancelled = false;
    let timer: number | undefined;
    let attempts = 0;

    const clearPaymentReturn = () => {
      const url = new URL(window.location.href);
      url.searchParams.delete("payment");
      url.searchParams.delete("payment_order_id");
      window.history.replaceState({}, "", url.toString());
      setPaymentReturn(false);
    };

    const checkPayment = async () => {
      try {
        await loadWorkspace(session.user.id);
        const { data: memberRows, error: memberError } = await db
          .from("organization_members")
          .select("organization_id")
          .eq("user_id", session.user.id)
          .eq("status", "active");
        if (memberError) throw memberError;
        const organizationIds = [...new Set((memberRows || []).map((row: any) => row.organization_id))];
        if (!organizationIds.length) {
          if (!cancelled) {
            setNotice("تم الرجوع من بوابة الدفع. لم نعثر على مؤسسة مرتبطة بالحساب للتحقق من العملية.");
            clearPaymentReturn();
          }
          return;
        }
        const since = new Date(Date.now() - 60 * 60 * 1000).toISOString();
        const paymentOrderId = new URLSearchParams(window.location.search).get("payment_order_id");
        let ordersQuery = db
          .from("subscription_payment_orders")
          .select("id,organization_id,status,created_at,paid_at")
          .in("organization_id", organizationIds);
        if (paymentOrderId && /^[0-9a-f-]{36}$/i.test(paymentOrderId)) {
          ordersQuery = ordersQuery.eq("id", paymentOrderId);
        } else {
          ordersQuery = ordersQuery
            .gte("created_at", since)
            .order("created_at", { ascending: false })
            .limit(10);
        }
        const { data: orders, error: orderError } = await ordersQuery;
        if (orderError) throw orderError;
        const latest = orders?.[0];
        if (latest?.status === "succeeded") {
          await loadWorkspace(session.user.id);
          if (!cancelled) {
            setNotice("تم تأكيد الدفع وتفعيل الاشتراك بنجاح. يمكنك فتح مساحة العمل الآن.");
            clearPaymentReturn();
          }
          return;
        }
        if (latest && ["failed", "expired"].includes(latest.status)) {
          if (!cancelled) {
            setNotice("لم يتم تأكيد الدفع لهذه المحاولة. لم نفعّل الاشتراك؛ راجع سجل المدفوعات أو تواصل مع الدعم قبل بدء محاولة جديدة.");
            clearPaymentReturn();
          }
          return;
        }
        attempts += 1;
        if (attempts >= 15) {
          if (!cancelled) {
            setNotice("تم الرجوع من Paymob، لكن تأكيد العملية لم يصل بعد. لا تعاود الدفع الآن؛ حدّث الصفحة بعد قليل وراجع سجل المدفوعات.");
            clearPaymentReturn();
          }
          return;
        }
        if (!cancelled) timer = window.setTimeout(checkPayment, 2000);
      } catch (e: any) {
        if (!cancelled) {
          setError(friendlyError(e.message || "تعذر التحقق من نتيجة الدفع."));
          clearPaymentReturn();
        }
      }
    };

    setNotice("تم الرجوع من بوابة الدفع. جارٍ التحقق من تأكيد العملية...");
    void checkPayment();
    return () => {
      cancelled = true;
      if (timer !== undefined) window.clearTimeout(timer);
    };
  }, [paymentReturn, session?.user?.id, loadWorkspace]);

  async function submitAuth(event: FormEvent) {
    event.preventDefault();
    if (!supabase) return;
    setBusy(true); setError(""); setNotice("");
    try {
      if (mode === "signup") {
        const { data, error: authError } = await supabase.auth.signUp({
          email: email.trim(),
          password,
          options: {
            data: { full_name: fullName.trim() },
            // Do not fall back to Supabase's Site URL (which may still be localhost).
            emailRedirectTo: window.location.origin,
          },
        });
        if (authError) throw authError;
        if (!data.session) {
          setNotice("تم إنشاء طلب الحساب. افتح رسالة التفعيل في بريدك الإلكتروني، ثم ارجع وسجّل الدخول.");
        } else {
          setNotice("تم إنشاء حسابك بنجاح. أكمل بيانات المؤسسة لبدء التجربة المجانية.");
        }
      } else {
        const { data, error: authError } = await supabase.auth.signInWithPassword({ email: email.trim(), password });
        if (authError) throw authError;
        setPasswordCompromisedWarning(Boolean(data.weakPassword?.reasons?.includes("pwned")));
      }
    } catch (e: any) { setError(friendlyError(e.message || "تعذر إتمام العملية.")); }
    finally { setBusy(false); }
  }

  async function requestPasswordReset(event: FormEvent) {
    event.preventDefault();
    if (!supabase) return;
    setBusy(true); setError(""); setNotice("");
    try {
      const { error: resetError } = await supabase.auth.resetPasswordForEmail(email.trim(), {
        redirectTo: `${window.location.origin}/?flow=recovery`,
      });
      if (resetError) throw resetError;
      setNotice("إذا كان البريد مسجلًا، ستصلك رسالة تحتوي على رابط آمن لإعادة تعيين كلمة المرور. افحص صندوق الوارد والرسائل غير المرغوب فيها.");
      setShowResetRequest(false);
      setMode("login");
    } catch (e: any) {
      setError(friendlyError(e.message || "تعذر إرسال رابط استعادة كلمة المرور."));
    } finally {
      setBusy(false);
    }
  }

  async function saveNewPassword(event: FormEvent) {
    event.preventDefault();
    if (!supabase) return;
    setError(""); setNotice("");
    if (newPassword.length < 8) {
      setError("كلمة المرور الجديدة يجب ألا تقل عن 8 أحرف.");
      return;
    }
    if (newPassword !== confirmNewPassword) {
      setError("تأكيد كلمة المرور غير مطابق.");
      return;
    }
    setBusy(true);
    try {
      const { error: updateError } = await supabase.auth.updateUser({ password: newPassword });
      if (updateError) throw updateError;
      const { error: signOutError } = await supabase.auth.signOut();
      if (signOutError) throw signOutError;
      setPasswordRecovery(false);
      setNewPassword(""); setConfirmNewPassword(""); setPassword("");
      setMode("login"); setShowResetRequest(false);
      setNotice("تم تحديث كلمة المرور بنجاح. سجّل الدخول باستخدام كلمة المرور الجديدة.");
    } catch (e: any) {
      setError(friendlyError(e.message || "تعذر تحديث كلمة المرور. اطلب رابط استعادة جديدًا وحاول مرة أخرى."));
    } finally {
      setBusy(false);
    }
  }

  async function createOrganization(event: FormEvent) {
    event.preventDefault();
    if (!supabase) return;
    setBusy(true); setError(""); setNotice("");
    try {
      const { error: createError } = await supabase.rpc("create_customer_organization", {
        p_legal_name: legalName.trim(),
        p_display_name: displayName.trim(),
      });
      if (createError) throw createError;
      await loadWorkspace(session.user.id);
      setNotice("تم إنشاء المؤسسة وتفعيل الفترة التجريبية لمدة 14 يومًا.");
    } catch (e: any) { setError(friendlyError(e.message || "تعذر إنشاء المؤسسة.")); }
    finally { setBusy(false); }
  }

  async function createInvitation(event: FormEvent, organizationId: string) {
    event.preventDefault();
    if (!supabase) return;
    setBusy(true); setError(""); setNotice("");
    try {
      const { data: invitationId, error: inviteError } = await supabase.rpc("create_organization_invitation", {
        p_organization_id: organizationId,
        p_email: inviteEmail.trim(),
        p_role: inviteRole,
      });
      if (inviteError) throw inviteError;
      await loadWorkspace(session.user.id);
      setInviteEmail("");

      // The invitation is persisted before attempting email delivery. If the provider
      // is unavailable, keep the invitation usable and let the owner share it manually.
      const { data: emailResult, error: emailError } = await supabase.functions.invoke("send-organization-invitation", {
        body: { invitationId },
      });
      if (emailError || !emailResult?.sent) {
        setNotice("تم إنشاء الدعوة وحفظها لمدة 7 أيام، لكن تعذر إرسال البريد تلقائيًا. استخدم «نسخ تفاصيل الدعوة» لمشاركتها يدويًا.");
      } else {
        setNotice("تم إنشاء الدعوة وإرسالها إلى البريد الإلكتروني بنجاح. ويمكنك أيضًا نسخ تفاصيلها ومشاركتها يدويًا.");
      }
    } catch (e: any) { setError(friendlyError(e.message || "تعذر إنشاء الدعوة.")); }
    finally { setBusy(false); }
  }

  async function copyInvitationInstructions(invitation: Invitation) {
    setError(""); setNotice("");
    const message = [
      "دعوة للانضمام إلى Mizan Doc",
      `البريد المدعو: ${invitation.invite_email}`,
      `الصلاحية: ${roleLabels[invitation.role] || invitation.role}`,
      `رابط البرنامج: ${window.location.origin}`,
      "افتح الرابط، وأنشئ حسابًا أو سجّل الدخول باستخدام نفس البريد المذكور أعلاه. أكّد البريد الإلكتروني إذا طُلب منك ذلك، ثم افتح قسم الدعوات الواردة واضغط «قبول الدعوة».",
      `تنتهي الدعوة: ${dateLabel(invitation.expires_at)}`,
    ].join("\n");
    try {
      await navigator.clipboard.writeText(message);
      setNotice("تم نسخ تفاصيل الدعوة. ابعتها للمدعو على واتساب أو بأي وسيلة مناسبة.");
    } catch {
      setError("تعذر النسخ تلقائيًا من المتصفح. جرّب فتح البرنامج من متصفح آمن ثم أعد المحاولة.");
    }
  }

  async function acceptInvitation(invitationId: string) {
    if (!supabase) return;
    setBusy(true); setError(""); setNotice("");
    try {
      const { error: acceptError } = await supabase.rpc("accept_organization_invitation", { p_invitation_id: invitationId });
      if (acceptError) throw acceptError;
      await loadWorkspace(session.user.id);
      setNotice("تم قبول الدعوة وإضافة حسابك إلى المؤسسة بنجاح.");
    } catch (e: any) { setError(friendlyError(e.message || "تعذر قبول الدعوة.")); }
    finally { setBusy(false); }
  }

  async function revokeInvitation(invitationId: string) {
    if (!supabase) return;
    setBusy(true); setError(""); setNotice("");
    try {
      const { error: revokeError } = await supabase.rpc("revoke_organization_invitation", { p_invitation_id: invitationId });
      if (revokeError) throw revokeError;
      await loadWorkspace(session.user.id);
      setNotice("تم إلغاء الدعوة.");
    } catch (e: any) { setError(friendlyError(e.message || "تعذر إلغاء الدعوة.")); }
    finally { setBusy(false); }
  }

  function openOrganization(organization: Organization) {
    const membership = memberships.find((item) => item.organization_id === organization.id && item.status === "active");
    if (!membership) return;
    const subscription = subscriptions[organization.id];
    const access = getSubscriptionAccess(organization, subscription);
    if (!access.allowed) {
      setActiveOrganizationId(null);
      setActiveWorkspace(null);
      setBillingWorkspace({ organization, role: membership.role, subscription, message: access.message });
      return;
    }
    setBillingWorkspace(null);
    setActiveOrganizationId(organization.id);
    const rawPlan = subscription?.subscription_plans as any;
    const plan = Array.isArray(rawPlan) ? rawPlan[0] : rawPlan;
    setActiveWorkspace({ organization, role: membership.role, planLimits: plan?.limits || {}, planFeatures: plan?.features || {} });
  }

  async function openBilling(organization: Organization) {
    const membership = memberships.find((item) => item.organization_id === organization.id && item.status === "active");
    if (!membership) return;
    setActiveOrganizationId(null);
    setActiveWorkspace(null);
    setBillingWorkspace({
      organization,
      role: membership.role,
      subscription: subscriptions[organization.id],
      message: "راجع باقتك الحالية أو اختر باقة أخرى. لن تتغير صلاحيات المؤسسة إلا بعد تأكيد الدفع من بوابة Paymob.",
    });
    setPaymentHistory([]);
    setError("");
    setNotice("");
    if (membership.role === "organization_owner" && supabase) {
      const { data, error: historyError } = await supabase
        .from("subscription_payment_orders")
        .select("id,amount_minor,currency,status,created_at,paid_at")
        .eq("organization_id", organization.id)
        .order("created_at", { ascending: false })
        .limit(10);
      if (historyError) setError(friendlyError(historyError.message));
      else setPaymentHistory((data || []) as PaymentOrder[]);
    }
  }


  async function startPaymobCheckout(planCode: string) {
    if (!supabase || !billingWorkspace || !checkoutPhone.trim()) return;
    setCheckoutBusy(true); setError(""); setNotice("");
    try {
      const { data, error: checkoutError } = await supabase.functions.invoke("create-paymob-checkout", {
        body: {
          organizationId: billingWorkspace.organization.id,
          planCode,
          phone: checkoutPhone.trim(),
        },
      });
      if (checkoutError) throw checkoutError;
      if (!data?.checkout_url || typeof data.checkout_url !== "string") {
        throw new Error(data?.error || "Could not start the payment session.");
      }
      window.location.assign(data.checkout_url);
    } catch (e: any) {
      setError(friendlyError(e.message || "تعذر بدء الدفع."));
    } finally {
      setCheckoutBusy(false);
    }
  }

  async function changeOrganizationStatus(organizationId: string, nextStatus: "active" | "suspended") {
    if (!supabase || !session?.user?.id) return;
    const note = (organizationStatusNotes[organizationId] || "").trim();
    if (note.length < 5) { setError("اكتب سببًا واضحًا لا يقل عن 5 أحرف قبل تغيير حالة المؤسسة."); return; }
    setBusy(true); setError(""); setNotice("");
    try {
      const { error: statusError } = await supabase.rpc("admin_set_organization_status", {
        p_organization_id: organizationId,
        p_status: nextStatus,
        p_note: note,
      });
      if (statusError) throw statusError;
      await loadWorkspace(session.user.id);
      setOrganizationStatusNotes(current => ({ ...current, [organizationId]: "" }));
      setNotice(nextStatus === "suspended"
        ? "تم تعليق المؤسسة وتسجيل السبب في سجل التدقيق. لم تُحذف أي بيانات."
        : "تمت إعادة تفعيل المؤسسة وتسجيل السبب في سجل التدقيق.");
    } catch (e: any) { setError(friendlyError(e.message || "تعذر تغيير حالة المؤسسة.")); }
    finally { setBusy(false); }
  }

  async function activateOrganizationSubscription(event: FormEvent) {
    event.preventDefault();
    if (!supabase || !activationOrganizationId || !activationPlanCode || activationNote.trim().length < 5) return;
    setBusy(true); setError(""); setNotice("");
    try {
      const { error: activationError } = await supabase.rpc("admin_activate_subscription", {
        p_organization_id: activationOrganizationId,
        p_plan_code: activationPlanCode,
        p_note: activationNote.trim(),
      });
      if (activationError) throw activationError;
      await loadWorkspace(session.user.id);
      setActivationNote("");
      setNotice("تم تفعيل الاشتراك يدويًا وتسجيل العملية في سجل التدقيق. لم يتم تحصيل أي مبلغ عبر بوابة دفع.");
    } catch (e: any) { setError(friendlyError(e.message || "تعذر تفعيل الاشتراك.")); }
    finally { setBusy(false); }
  }

  async function reviewDuplicateChargeAlert(alertId: string, status: "no_refund_required" | "refund_requested") {
    if (!supabase || !session?.user) return;
    const note = (alertNotes[alertId] || "").trim();
    if (note.length < 5) { setError("اكتب ملاحظة مراجعة لا تقل عن 5 أحرف."); return; }
    setBusy(true); setError(""); setNotice("");
    try {
      const { error: reviewError } = await supabase.rpc("admin_review_paymob_duplicate_charge_alert", {
        p_alert_id: alertId, p_status: status, p_note: note,
      });
      if (reviewError) throw reviewError;
      await loadWorkspace(session.user.id);
      setNotice(status === "refund_requested"
        ? "تم تسجيل أن طلب الاسترداد أُرسل يدويًا إلى Paymob. أكّد الاسترداد بعد ظهور العملية بنجاح في لوحة Paymob."
        : "تم إغلاق التنبيه مع تسجيل سبب عدم الحاجة إلى الاسترداد.");
    } catch (e: any) { setError(friendlyError(e.message || "تعذر حفظ مراجعة التنبيه.")); }
    finally { setBusy(false); }
  }

  async function confirmDuplicateChargeRefund(alertId: string) {
    if (!supabase || !session?.user) return;
    const refundReference = (alertRefundRefs[alertId] || "").trim();
    const refundAmountMinor = Math.round(Number(alertRefundAmounts[alertId]) * 100);
    const note = (alertNotes[alertId] || "").trim();
    if (!refundReference || !Number.isFinite(refundAmountMinor) || refundAmountMinor < 1 || note.length < 5) {
      setError("أدخل رقم معاملة الاسترداد والمبلغ الصحيح وملاحظة التحقق.");
      return;
    }
    setBusy(true); setError(""); setNotice("");
    try {
      const { error: refundError } = await supabase.rpc("admin_confirm_paymob_duplicate_refund", {
        p_alert_id: alertId,
        p_refund_transaction_id: refundReference,
        p_refund_amount_minor: refundAmountMinor,
        p_note: note,
      });
      if (refundError) throw refundError;
      await loadWorkspace(session.user.id);
      setNotice("تم تسجيل الاسترداد بعد إدخال مرجع العملية. راجع سجل Paymob للتأكد من تطابقه مع العملية الأصلية.");
    } catch (e: any) { setError(friendlyError(e.message || "تعذر تأكيد الاسترداد.")); }
    finally { setBusy(false); }
  }

  async function signOut() {
    if (!supabase) return;
    setActiveOrganizationId(null);
    setActiveWorkspace(null);
    setBillingWorkspace(null);
    setBusy(true);
    const { error: signOutError } = await supabase.auth.signOut();
    if (signOutError) setError(friendlyError(signOutError.message));
    setBusy(false);
  }

  const dateLabel = (value?: string | null) => value
    ? new Intl.DateTimeFormat("ar-EG", { dateStyle: "long" }).format(new Date(value))
    : "—";

  if (!isSupabaseConfigured || !supabase) {
    return <main className="kf-portal"><section className="kf-config"><div className="kf-brand-mark"><WalletCards /></div><h1>Mizan Doc</h1><h2>إعداد الاتصال مطلوب</h2><p>تعذر التحقق من إعدادات Supabase لهذه البيئة. تأكد من تطابق رابط المشروع ومعرّف المشروع ومفتاح النشر في إعدادات الاستضافة.</p></section></main>;
  }

  if (passwordRecovery && !session?.user && !loading) {
    return (
      <main className="kf-portal" dir="rtl">
        <header className="kf-topbar">
          <a className="kf-brand" href="/"><span className="kf-brand-mark"><WalletCards /></span><span><b>Mizan Doc</b><small>ACCOUNTING MADE EASY</small></span></a>
        </header>
        <section className="kf-content kf-billing-content">
          <section className="kf-panel">
            <div className="kf-panel-heading"><span className="kf-eyebrow">استعادة الحساب</span><h2>رابط الاستعادة غير صالح</h2><p>قد يكون الرابط منتهي الصلاحية أو مستخدمًا من قبل. اطلب رسالة استعادة جديدة ثم افتح أحدث رابط يصلك على بريدك.</p></div>
            <button className="kf-primary" type="button" onClick={() => { setPasswordRecovery(false); setShowResetRequest(true); setError(""); setNotice(""); }}>طلب رابط جديد</button>
          </section>
        </section>
      </main>
    );
  }

  if (passwordRecovery && session?.user) {
    return (
      <main className="kf-portal" dir="rtl">
        <header className="kf-topbar">
          <a className="kf-brand" href="/"><span className="kf-brand-mark"><WalletCards /></span><span><b>Mizan Doc</b><small>ACCOUNTING MADE EASY</small></span></a>
        </header>
        <section className="kf-content kf-billing-content">
          <section className="kf-panel">
            <div className="kf-panel-heading"><span className="kf-eyebrow">أمان الحساب</span><h2>تعيين كلمة مرور جديدة</h2><p>اختر كلمة مرور قوية لا تقل عن 8 أحرف.</p></div>
            <form className="kf-form" onSubmit={saveNewPassword}>
              <label>كلمة المرور الجديدة<input type="password" value={newPassword} onChange={e=>setNewPassword(e.target.value)} required minLength={8} autoComplete="new-password" placeholder="8 أحرف على الأقل"/></label>
              <label>تأكيد كلمة المرور<input type="password" value={confirmNewPassword} onChange={e=>setConfirmNewPassword(e.target.value)} required minLength={8} autoComplete="new-password" placeholder="أعد كتابة كلمة المرور"/></label>
              <button className="kf-primary" disabled={busy}>{busy ? "جارٍ تحديث كلمة المرور…" : "حفظ كلمة المرور الجديدة"}</button>
            </form>
            {error && <div className="kf-alert kf-error" role="alert">{error}</div>}
            {notice && <div className="kf-alert kf-success" role="status">{notice}</div>}
          </section>
        </section>
      </main>
    );
  }

  if (billingWorkspace && session?.user) {
    const subscription = billingWorkspace.subscription;
    const rawCurrentPlan = subscription?.subscription_plans as any;
    const currentPlan = Array.isArray(rawCurrentPlan) ? rawCurrentPlan[0] : rawCurrentPlan;
    const activePaidPeriod = subscription?.status === "active" && Boolean(subscription.current_period_end) && new Date(subscription.current_period_end as string).getTime() > Date.now();
    const expiry = subscription?.status === "trialing" ? subscription.trial_ends_at : subscription?.current_period_end;
    const expiryTime = expiry ? new Date(expiry).getTime() : Number.NaN;
    const trialExpired = subscription?.status === "trialing" && !(expiryTime > Date.now());
    const paidPeriodExpired = subscription?.status === "active" && !(expiryTime > Date.now());
    const statusLabel = trialExpired ? "انتهت التجربة" : paidPeriodExpired ? "انتهت الفترة المدفوعة" : subscription?.status === "trialing" ? "فترة تجريبية" : subscription?.status === "active" ? "نشط" : subscription?.status === "past_due" ? "متأخر السداد" : subscription?.status || "غير محدد";
    return (
      <main className="kf-portal" dir="rtl">
        <header className="kf-topbar">
          <a className="kf-brand" href="/saas"><span className="kf-brand-mark"><WalletCards /></span><span><b>Mizan Doc</b><small>ACCOUNTING MADE EASY</small></span></a>
          <button className="kf-ghost" onClick={signOut} disabled={busy}>تسجيل الخروج</button>
        </header>
        <section className="kf-content kf-billing-content">
          <section className="kf-panel kf-billing-gate">
            <span className="kf-eyebrow">حالة الاشتراك</span>
            <h2>إدارة الاشتراك والباقات</h2>
            <p>{billingWorkspace.message}</p>
            <div className="kf-org-meta"><span>المؤسسة</span><b>{billingWorkspace.organization.display_name}</b></div>
            <div className="kf-org-meta"><span>حالة الاشتراك</span><b>{statusLabel}</b></div>
            <div className="kf-org-meta"><span>الباقة الحالية</span><b>{currentPlan?.name || "لا توجد باقة مدفوعة"}</b></div>
            <div className="kf-org-meta"><span>نهاية الفترة الحالية</span><b>{dateLabel(expiry)}</b></div>
            <p>{billingWorkspace.role === "organization_owner" ? "يمكنك مراجعة الباقات وحدود كل باقة هنا. تكامل Paymob محفوظ، وسيتم فتح الدفع الإلكتروني للعملاء بعد اعتماد الإطلاق وإتمام اختبار بوابة الدفع." : "اطلب من مالك المؤسسة مراجعة الاشتراك وتجديده."}</p>
            {billingWorkspace.role === "organization_owner" && <>
              <label className="kf-form">رقم الهاتف للتواصل وإتمام الدفع<input type="tel" value={checkoutPhone} onChange={e=>setCheckoutPhone(e.target.value)} placeholder="+2010xxxxxxxx" autoComplete="tel"/></label>
              <div className="kf-org-list">
                {subscriptionPlans.map(plan=><article className="kf-org-card" key={plan.code}>
                  <div className="kf-org-head"><span className="kf-org-icon"><WalletCards/></span><span><b>{plan.name} · {plan.billing_interval === "year" ? "سنوي" : "شهري"}</b><small>{(Number(plan.price_minor)/100).toLocaleString("ar-EG")} جنيه مصري</small></span></div>
                  <div className="kf-org-meta"><span>المستخدمون</span><b>{plan.limits.users ?? "—"}</b></div>
                  <div className="kf-org-meta"><span>المشروعات</span><b>{plan.limits.projects ?? "—"}</b></div>
                  <div className="kf-org-meta"><span>الاستثمارات</span><b>{plan.features.investments ? "متاحة" : "غير متاحة"}</b></div>
                  <div className="kf-org-meta"><span>إدارة العقارات</span><b>{plan.features.real_estate ? "متاحة" : "غير متاحة"}</b></div>
                  <div className="kf-org-meta"><span>التقارير المتقدمة</span><b>{plan.features.advanced_reports ? "متاحة" : "غير متاحة"}</b></div>
                  <div className="kf-org-meta"><span>سجل المراجعة</span><b>{plan.features.audit_log ? "متاح" : "غير متاح"}</b></div>
                  <div className="kf-org-meta"><span>إدارة الفريق</span><b>{plan.features.team_management ? "متاحة" : "غير متاحة"}</b></div>
                  <div className="kf-org-meta"><span>الدعم ذو الأولوية</span><b>{plan.features.priority_support ? "متاح" : "غير متاح"}</b></div>
                  <div className="kf-org-meta"><span>المساعدة في الإعداد</span><b>{plan.features.onboarding_support ? "متاحة" : "غير متاحة"}</b></div>
                  <button className="kf-primary kf-open-org" type="button" disabled={checkoutBusy || !checkoutPhone.trim() || !plan.active || (activePaidPeriod && currentPlan?.code !== plan.code)} onClick={()=>startPaymobCheckout(plan.code)}>{checkoutBusy ? "جارٍ تجهيز الدفع…" : activePaidPeriod && currentPlan?.code !== plan.code ? "متاح بعد نهاية الفترة الحالية" : !plan.active ? "غير متاحة حاليًا" : !checkoutPhone.trim() ? "أدخل رقم الهاتف أولًا" : "اشترك الآن"}</button>
                </article>)}
              </div>
              <p className="kf-muted">اختر إحدى الباقات المتاحة وأدخل رقم هاتفك لبدء جلسة الدفع التجريبية. حاليًا الدفع يعمل في وضع الاختبار فقط؛ لن يتم تحصيل أموال حقيقية قبل اعتماد حساب Paymob والتحويل الآمن إلى وضع الإنتاج.</p>
            </>}
            {billingWorkspace.role === "organization_owner" && <section className="kf-panel" style={{marginTop:18}}>
              <div className="kf-panel-heading"><span className="kf-eyebrow">سجل المدفوعات</span><h3>آخر عمليات الاشتراك</h3></div>
              {paymentHistory.length ? paymentHistory.map(payment=><div className="kf-org-meta" key={payment.id}>
                <span>{dateLabel(payment.created_at)} · {payment.status === "succeeded" ? "مدفوع" : payment.status === "pending" ? "قيد الانتظار" : payment.status === "failed" ? "فشل" : payment.status}</span>
                <b>{(Number(payment.amount_minor)/100).toLocaleString("ar-EG")} جنيه</b>
              </div>) : <p className="kf-muted">لا توجد عمليات دفع مسجلة لهذه المؤسسة حتى الآن.</p>}
            </section>}
            <button className="kf-ghost kf-open-org" type="button" onClick={() => { setBillingWorkspace(null); setActiveOrganizationId(null); }}>العودة إلى المؤسسات</button>
          </section>
        </section>
      </main>
    );
  }

  if (activeWorkspace && session?.user) {
    return <App
      organizationId={activeWorkspace.organization.id}
      organizationRole={activeWorkspace.role}
      organizationName={activeWorkspace.organization.display_name}
      organizationLegalName={activeWorkspace.organization.legal_name}
      fullName={session.user.user_metadata?.full_name || session.user.email || ""}
      planLimits={activeWorkspace.planLimits}
      planFeatures={activeWorkspace.planFeatures}
      passwordCompromisedWarning={passwordCompromisedWarning}
      onExit={() => { setActiveOrganizationId(null); setActiveWorkspace(null); }}
    />;
  }

  return (
    <main className="kf-portal" dir="rtl">
      <header className="kf-topbar">
        <a className="kf-brand" href="/saas"><span className="kf-brand-mark"><WalletCards /></span><span><b>Mizan Doc</b><small>ACCOUNTING MADE EASY</small></span></a>
        <div className="kf-top-actions"><span className="kf-secure"><ShieldCheck size={16}/> اتصال آمن</span>{session && <button className="kf-ghost" onClick={signOut} disabled={busy}>تسجيل الخروج</button>}</div>
      </header>
      <section className="kf-hero">
        <div className="kf-hero-copy"><span className="kf-eyebrow"><Sparkles size={15}/> نظام محاسبي ومالي للمشروعات والاستثمارات</span><h1>قرارات مالية أوضح.<br/><em>إدارة أكثر ثقة.</em></h1><p>أدر حساباتك وحركة الأموال والمشروعات العقارية والاستثمارات وتسويات الشركاء من مساحة عمل واحدة، بصلاحيات واضحة وسجل مالي قابل للمراجعة.</p><div className="kf-feature-row"><span><CheckCircle2/> حسابات وتقارير مالية</span><span><CheckCircle2/> إدارة المشروعات العقارية</span><span><CheckCircle2/> صلاحيات وسجل مراجعة</span></div></div>
        <div className="kf-hero-art"><div className="kf-art-orbit orbit-one"/><div className="kf-art-orbit orbit-two"/><div className="kf-art-card"><div className="kf-art-icon"><BarChart3/></div><small>رؤية مالية موحّدة</small><strong>كل أرقامك<br/>في مكان واحد</strong><div className="kf-art-bars"><i/><i/><i/><i/><i/><i/><i/></div></div><div className="kf-float-card"><Building2/><span>مساحة عمل مستقلة</span></div></div>
      </section>
      <section className="kf-content">
        <div className="kf-benefits"><article><span className="kf-benefit-icon"><Building2/></span><h3>مساحة عمل مستقلة</h3><p>بيانات كل مؤسسة معزولة عن المؤسسات الأخرى.</p></article><article><span className="kf-benefit-icon"><ShieldCheck/></span><h3>تحكم في الصلاحيات</h3><p>مالك ومحاسب ومشغّل ومشاهد، لكل منهم صلاحياته.</p></article><article><span className="kf-benefit-icon"><Clock3/></span><h3>جرّب المنصة</h3><p>14 يومًا لتجربة المنصة قبل اختيار الاشتراك.</p></article></div>
        <section className="kf-panel">
          {loading ? <div className="kf-loading">جارٍ تجهيز مساحة العمل…</div> : !session ? (
            showResetRequest ? (
              <><div className="kf-panel-heading"><span className="kf-eyebrow">استعادة الحساب</span><h2>نسيت كلمة المرور؟</h2><p>اكتب بريدك الإلكتروني وسنرسل لك رابطًا آمنًا لإعادة تعيينها.</p></div>
                <form className="kf-form" onSubmit={requestPasswordReset}>
                  <label>البريد الإلكتروني<input type="email" value={email} onChange={e=>setEmail(e.target.value)} required autoComplete="email" placeholder="name@example.com"/></label>
                  <button className="kf-primary" disabled={busy}>{busy ? "جارٍ إرسال الرابط…" : "إرسال رابط الاستعادة"}<ArrowLeft size={18}/></button>
                </form>
                <p className="kf-switch"><button type="button" onClick={()=>{setShowResetRequest(false);setError("");setNotice("");}}>العودة لتسجيل الدخول</button></p>
              </>
            ) : <><div className="kf-panel-heading"><span className="kf-eyebrow">ابدأ الآن</span><h2>{mode === "signup" ? "أنشئ حسابك" : "مرحبًا بعودتك"}</h2><p>{mode === "signup" ? "خطوة أولى نحو إدارة مالية أكثر تنظيمًا." : "سجّل الدخول للمتابعة إلى مساحة عملك."}</p></div>
              <form className="kf-form" onSubmit={submitAuth}>
                {mode === "signup" && <label>الاسم الكامل<input value={fullName} onChange={e=>setFullName(e.target.value)} required minLength={2} autoComplete="name" placeholder="الاسم كما تحب ظهوره"/></label>}
                <label>البريد الإلكتروني<input type="email" value={email} onChange={e=>setEmail(e.target.value)} required autoComplete="email" placeholder="name@example.com"/></label>
                <label>كلمة المرور<input type="password" value={password} onChange={e=>setPassword(e.target.value)} required minLength={8} autoComplete={mode === "signup" ? "new-password" : "current-password"} placeholder="8 أحرف على الأقل"/></label>
                <button className="kf-primary" disabled={busy}>{busy ? "جارٍ التنفيذ…" : mode === "signup" ? "إنشاء حساب" : "تسجيل الدخول"}<ArrowLeft size={18}/></button>
              </form>
              {mode === "login" && <p className="kf-switch"><button type="button" onClick={()=>{setShowResetRequest(true);setError("");setNotice("");}}>نسيت كلمة المرور؟</button></p>}
              <p className="kf-switch">{mode === "signup" ? "لديك حساب بالفعل؟" : "ليس لديك حساب؟"} <button type="button" onClick={()=>{setMode(mode === "signup" ? "login" : "signup");setError("");setNotice("");setShowResetRequest(false);}}>{mode === "signup" ? "سجّل الدخول" : "أنشئ حسابًا"}</button></p>
            </>
            )
          : isPlatformAdmin ? (
            <><div className="kf-panel-heading"><span className="kf-eyebrow">لوحة إدارة المنصة</span><h2>نظرة عامة على العملاء</h2><p>عرض مركزي للمؤسسات والاشتراكات. صلاحيات الإدارة منفصلة عن بيانات العملاء المالية.</p></div>
              <div className="kf-admin-stats"><article><small>إجمالي المؤسسات</small><b>{organizations.length}</b></article><article><small>تجارب سارية</small><b>{organizations.filter(org=>{const sub=subscriptions[org.id];return sub?.status==="trialing" && Boolean(sub.trial_ends_at) && new Date(sub.trial_ends_at as string).getTime()>Date.now();}).length}</b></article><article><small>اشتراكات مدفوعة سارية</small><b>{organizations.filter(org=>{const sub=subscriptions[org.id];return sub?.status==="active" && Boolean(sub.current_period_end) && new Date(sub.current_period_end as string).getTime()>Date.now();}).length}</b></article></div>
              <section className="kf-panel" style={{marginTop:18}}>
                <div className="kf-panel-heading"><span className="kf-eyebrow">إدارة العملاء</span><h3>بحث في المؤسسات المسجلة</h3><p>ابحث بالاسم الظاهر أو الاسم القانوني للوصول السريع إلى حساب العميل وحالة اشتراكه.</p></div>
                <input type="search" value={organizationSearch} onChange={e=>setOrganizationSearch(e.target.value)} placeholder="ابحث باسم المؤسسة…" aria-label="بحث باسم المؤسسة"/>
                <div className="kf-muted">نتائج البحث: {organizations.filter(org=>!organizationSearch.trim() || [org.display_name,org.legal_name].some(value=>value.toLowerCase().includes(organizationSearch.trim().toLowerCase()))).length} من {organizations.length}</div>
              </section>
              <section className="kf-panel" style={{marginTop:18}}>
                <div className="kf-panel-heading"><span className="kf-eyebrow">مراجعة تحصيلات Paymob</span><h3>تنبيهات التحصيل المكرر</h3><p>هذه الشاشة لا ترسل استردادًا إلى Paymob تلقائيًا. سجّل المراجعة بعد التحقق من لوحة التاجر، ثم أدخل رقم معاملة الاسترداد بعد نجاحها.</p></div>
                {duplicateChargeAlerts.length === 0 ? <p className="kf-muted">لا توجد تنبيهات تحصيل مكرر.</p> : <div className="kf-org-list">{duplicateChargeAlerts.map(alert => <article className="kf-org-card" key={alert.alert_id}>
                  <div className="kf-org-head"><span className="kf-org-icon"><ShieldCheck/></span><span><b>{alert.organization_name}</b><small>{alert.status === "requires_review" ? "يحتاج مراجعة" : alert.status === "refund_requested" ? "طلب استرداد مسجل — بانتظار التأكيد" : alert.status === "refunded" ? "تم تأكيد الاسترداد" : "لا يلزم استرداد"}</small></span></div>
                  <div className="kf-org-meta"><span>قيمة التحصيل المكرر</span><b>{(Number(alert.amount_minor)/100).toLocaleString("ar-EG")} {alert.currency}</b></div>
                  <div className="kf-org-meta"><span>تاريخ التنبيه</span><b>{dateLabel(alert.detected_at)}</b></div>
                  <div className="kf-org-meta"><span>معاملة الدفع الأصلية</span><b>{alert.original_transaction_id || "—"}</b></div>
                  <div className="kf-org-meta"><span>معاملة التحصيل المكرر</span><b>{alert.duplicate_transaction_id}</b></div>
                  <div className="kf-org-meta"><span>معرّف إشعار Paymob</span><b>{alert.provider_event_id}</b></div>
                  {alert.resolution_note && <p className="kf-muted">ملاحظة المراجعة: {alert.resolution_note}</p>}
                  {alert.status === "requires_review" && <>
                    <label className="kf-form">ملاحظة المراجعة<textarea value={alertNotes[alert.alert_id] || ""} onChange={e=>setAlertNotes(current=>({...current,[alert.alert_id]:e.target.value}))} minLength={5} maxLength={500} placeholder="اكتب نتيجة مطابقة التحصيل مع لوحة Paymob"/></label>
                    <div className="kf-form-actions">
                      <button type="button" className="kf-primary" disabled={busy} onClick={()=>reviewDuplicateChargeAlert(alert.alert_id,"refund_requested")}>سجل إرسال طلب الاسترداد يدويًا</button>
                      <button type="button" className="kf-ghost" disabled={busy} onClick={()=>reviewDuplicateChargeAlert(alert.alert_id,"no_refund_required")}>لا يلزم استرداد</button>
                    </div>
                  </>}
                  {alert.status === "refund_requested" && <>
                    <label className="kf-form">رقم معاملة الاسترداد في Paymob<input value={alertRefundRefs[alert.alert_id] || ""} onChange={e=>setAlertRefundRefs(current=>({...current,[alert.alert_id]:e.target.value}))} maxLength={100} placeholder="Refund transaction ID"/></label>
                    <label className="kf-form">المبلغ المسترد بالجنيه<input type="number" min="0.01" max={Number(alert.amount_minor)/100} step="0.01" value={alertRefundAmounts[alert.alert_id] || String(Number(alert.amount_minor)/100)} onChange={e=>setAlertRefundAmounts(current=>({...current,[alert.alert_id]:e.target.value}))}/></label>
                    <label className="kf-form">ملاحظة التحقق<input value={alertNotes[alert.alert_id] || ""} onChange={e=>setAlertNotes(current=>({...current,[alert.alert_id]:e.target.value}))} minLength={5} maxLength={500} placeholder="تأكدت من نجاح الاسترداد في لوحة Paymob"/></label>
                    <button type="button" className="kf-primary" disabled={busy} onClick={()=>confirmDuplicateChargeRefund(alert.alert_id)}>تأكيد الاسترداد بعد التحقق</button>
                  </>}
                  {alert.status === "refunded" && <div className="kf-org-meta"><span>الاسترداد المسجل</span><b>{(Number(alert.refund_amount_minor || 0)/100).toLocaleString("ar-EG")} جنيه · {alert.provider_refund_transaction_id}</b></div>}
                </article>)}</div>}
              </section>
              <section className="kf-panel" style={{marginTop:18}}>
                <div className="kf-panel-heading"><span className="kf-eyebrow">خطط الاشتراك المعتمدة</span><h3>الأسعار والحدود والمميزات</h3><p>الأسعار بالجنيه المصري. التفعيل اليدوي يسجل في سجل التدقيق ولا يمثل تحصيلًا إلكترونيًا.</p></div>
                <div className="kf-org-list">{subscriptionPlans.map(plan=><article className="kf-org-card" key={plan.code}>
                  <div className="kf-org-head"><span className="kf-org-icon"><WalletCards/></span><span><b>{plan.name} · {plan.billing_interval === "year" ? "سنوي" : "شهري"}</b><small>{(Number(plan.price_minor)/100).toLocaleString("ar-EG")} جنيه · {plan.active?"مفعّلة":"غير مفعّلة"}</small></span></div>
                  <div className="kf-org-meta"><span>حد المستخدمين</span><b>{plan.limits.users}</b></div>
                  <div className="kf-org-meta"><span>حد المشروعات</span><b>{plan.limits.projects}</b></div>
                  <div className="kf-org-meta"><span>إدارة الاستثمارات</span><b>{plan.features.investments ? "متاحة" : "غير متاحة"}</b></div>
                  <div className="kf-org-meta"><span>إدارة العقارات</span><b>{plan.features.real_estate ? "متاحة" : "غير متاحة"}</b></div>
                  <div className="kf-org-meta"><span>التقارير المتقدمة</span><b>{plan.features.advanced_reports ? "متاحة" : "غير متاحة"}</b></div>
                  <div className="kf-org-meta"><span>الدعم ذو الأولوية</span><b>{plan.features.priority_support ? "متاح" : "غير متاح"}</b></div>
                </article>)}</div>
                {subscriptionPlans.some(plan=>plan.active) ? <>
                  <form className="kf-form" onSubmit={activateOrganizationSubscription}>
                    <h3>تفعيل اشتراك لمؤسسة</h3>
                    <label>المؤسسة<select value={activationOrganizationId} onChange={e=>setActivationOrganizationId(e.target.value)} required><option value="">اختر المؤسسة</option>{organizations.map(org=><option key={org.id} value={org.id}>{org.display_name}</option>)}</select></label>
                    <label>الباقة<select value={activationPlanCode} onChange={e=>setActivationPlanCode(e.target.value)} required>{subscriptionPlans.map(plan=><option key={plan.code} value={plan.code}>{plan.name} — {plan.billing_interval === "year" ? "سنوي" : "شهري"} — {(Number(plan.price_minor)/100).toLocaleString("ar-EG")} جنيه</option>)}</select></label>
                    <label>سبب التفعيل / مرجع السداد<input value={activationNote} onChange={e=>setActivationNote(e.target.value)} minLength={5} maxLength={500} required placeholder="اكتب سبب التفعيل أو مرجع التحويل"/></label>
                    <button className="kf-primary" disabled={busy || !activationOrganizationId || activationNote.trim().length < 5}>{busy ? "جارٍ التفعيل…" : "تفعيل الاشتراك يدويًا"}</button>
                  </form>
                </> : <div className="kf-admin-note"><ShieldCheck/> لا توجد باقات مدفوعة مفعّلة حاليًا. أبقينا التفعيل اليدوي متوقفًا إلى حين اعتماد Paymob واختبار الدفع الحقيقي.</div>}
              </section>
              <div className="kf-org-list">{organizations.filter(org=>!organizationSearch.trim() || [org.display_name,org.legal_name].some(value=>value.toLowerCase().includes(organizationSearch.trim().toLowerCase()))).map(org=>{const sub=subscriptions[org.id];const plan=sub?.subscription_plans as any;const planName=Array.isArray(plan)?plan[0]?.name:plan?.name;const trialExpired=sub?.status==="trialing" && (!sub.trial_ends_at || new Date(sub.trial_ends_at).getTime()<=Date.now());const paidExpired=sub?.status==="active" && (!sub.current_period_end || new Date(sub.current_period_end).getTime()<=Date.now());const statusLabel=trialExpired?"انتهت التجربة":paidExpired?"انتهت الفترة المدفوعة":sub?.status==="trialing"?"تجريبي":sub?.status==="active"?"نشط":sub?.status==="past_due"?"متأخر السداد":sub?.status||"غير محدد";return <article className="kf-org-card" key={org.id}><div className="kf-org-head"><span className="kf-org-icon"><Building2/></span><span><b>{org.display_name}</b><small>{org.legal_name}</small></span></div><div className="kf-org-meta"><span>حالة الاشتراك</span><b>{statusLabel}</b></div><div className="kf-org-meta"><span>الخطة</span><b>{planName||"—"}</b></div><div className="kf-org-meta"><span>نهاية الفترة</span><b>{dateLabel(sub?.status==="trialing"?sub.trial_ends_at:sub?.current_period_end)}</b></div><div className="kf-org-meta"><span>حالة المؤسسة</span><b>{org.status==="active"?"نشطة":org.status==="suspended"?"معلّقة":"مغلقة"}</b></div><div className="kf-org-meta"><span>تاريخ الإنشاء</span><b>{dateLabel(org.created_at)}</b></div>{org.status!=="closed" && <div className="kf-form"><label>سبب الإجراء الإداري<input value={organizationStatusNotes[org.id]||""} onChange={e=>setOrganizationStatusNotes(current=>({...current,[org.id]:e.target.value}))} minLength={5} maxLength={500} placeholder="اكتب سبب التعليق أو إعادة التفعيل"/></label><button className={org.status==="active"?"kf-ghost":"kf-primary"} type="button" disabled={busy || (organizationStatusNotes[org.id]||"").trim().length<5} onClick={()=>changeOrganizationStatus(org.id,org.status==="active"?"suspended":"active")}>{org.status==="active"?"تعليق المؤسسة":"إعادة تفعيل المؤسسة"}</button></div>}</article>;})}</div>
              {organizations.length===0 && <p className="kf-muted">لا توجد مؤسسات مسجلة حتى الآن.</p>}

              <section className="kf-panel" style={{marginTop:18}}>
                <div className="kf-panel-heading"><span className="kf-eyebrow">الرقابة وسجل العمليات</span><h3>آخر عمليات إدارة المنصة</h3><p>سجل تدقيق مركزي يوضح من نفّذ الإجراء، ونوعه، ووقته، والبيانات المسجلة معه.</p></div>
                {platformAuditLogs.length===0 ? <p className="kf-muted">لا توجد عمليات إدارية مسجلة حتى الآن.</p> : <div className="kf-org-list">{platformAuditLogs.map(log=><article className="kf-org-card" key={log.id}>
                  <div className="kf-org-head"><span className="kf-org-icon"><ShieldCheck/></span><span><b>{log.action}</b><small>{log.target_type} · {dateLabel(log.created_at)}</small></span></div>
                  <div className="kf-org-meta"><span>معرّف الهدف</span><b>{log.target_id || "—"}</b></div>
                  <div className="kf-org-meta"><span>منفّذ العملية</span><b>{log.actor_user_id || "النظام"}</b></div>
                  {Boolean(log.metadata && Object.keys(log.metadata).length) && <pre className="kf-muted" style={{whiteSpace:"pre-wrap",overflowWrap:"anywhere"}}>{JSON.stringify(log.metadata,null,2)}</pre>}
                </article>)}</div>}
              </section>
              <div className="kf-admin-note"><ShieldCheck/> يمكن لمالك المنصة تعليق المؤسسات وإعادة تفعيلها مع تسجيل السبب. الباقات المدفوعة والدفع الإلكتروني ما زالا غير مفعّلين لحين اعتماد Paymob واختبار دورة الدفع.</div>
            </>
          ) : memberships.length === 0 ? (
            <><div className="kf-panel-heading"><span className="kf-eyebrow">إعداد مساحة العمل</span><h2>عرّفنا بمؤسستك</h2><p>سننشئ مساحة مستقلة ونفعّل لك تجربة مجانية لمدة 14 يومًا.</p></div>
              {invitations.length > 0 && <div className="kf-invitation-panel"><h3>الدعوات الواردة إليك</h3>{invitations.map(inv => <article className="kf-invitation-row" key={inv.id}><span><b>{roleLabels[inv.role] || inv.role}</b><small>دعوة لمؤسسة · تنتهي {dateLabel(inv.expires_at)}</small></span><button className="kf-primary kf-invite-action" type="button" onClick={() => acceptInvitation(inv.id)} disabled={busy}>قبول الدعوة</button></article>)}</div>}
              <form className="kf-form" onSubmit={createOrganization}>
                <label>الاسم القانوني للمؤسسة<input value={legalName} onChange={e=>setLegalName(e.target.value)} required minLength={2} maxLength={200} placeholder="اسم الشركة أو النشاط"/></label>
                <label>الاسم الظاهر داخل النظام<input value={displayName} onChange={e=>setDisplayName(e.target.value)} required minLength={2} maxLength={120} placeholder="مثال: شركة خالد للتجارة"/></label>
                <div className="kf-trial-note"><Clock3/><span><b>14 يومًا مجانًا</b><small>لا يتم تحصيل أي مبلغ عند إنشاء مساحة العمل.</small></span></div>
                <button className="kf-primary" disabled={busy}>{busy ? "جارٍ إنشاء المساحة…" : "إنشاء مساحة العمل"}<ArrowLeft size={18}/></button>
              </form>
            </>
          ) : (
            <><div className="kf-panel-heading"><span className="kf-eyebrow">مساحة العمل الخاصة بك</span><h2>أهلًا بعودتك</h2><p>تم تسجيل الدخول بنجاح. هذه المؤسسات المرتبطة بحسابك.</p></div>
              {isPlatformAdmin && <div className="kf-admin-note"><ShieldCheck/> حساب إدارة المنصة</div>}
              <div className="kf-org-list">{organizations.map(org=>{const member=memberships.find(m=>m.organization_id===org.id);const sub=subscriptions[org.id];return <article className="kf-org-card" key={org.id}><div className="kf-org-head"><span className="kf-org-icon"><Building2/></span><span><b>{org.display_name}</b><small>{org.legal_name}</small></span></div><div className="kf-org-meta"><span>الدور</span><b>{roleLabels[member?.role || ""] || member?.role}</b></div><div className="kf-org-meta"><span>الاشتراك</span><b>{sub?.status === "trialing" ? "فترة تجريبية" : sub?.status === "active" ? "نشط" : sub?.status || "غير محدد"}</b></div>{sub?.trial_ends_at && <div className="kf-org-meta"><span>نهاية التجربة</span><b>{dateLabel(sub.trial_ends_at)}</b></div>}<div className="kf-org-meta"><span>العملة</span><b>{org.default_currency}</b></div>
                <button className="kf-primary kf-open-org" type="button" disabled={!member} onClick={()=>openOrganization(org)}>فتح مساحة العمل<ArrowLeft size={16}/></button>
                {member?.role === "organization_owner" && <button className="kf-ghost kf-open-org" type="button" onClick={()=>openBilling(org)}>إدارة الاشتراك والباقات</button>}
                {member?.role === "organization_owner" && <form className="kf-invite-form" onSubmit={(event)=>createInvitation(event,org.id)}><b>إضافة عضو للفريق</b><input type="email" value={inviteEmail} onChange={event=>setInviteEmail(event.target.value)} required placeholder="البريد الإلكتروني للعضو"/><select value={inviteRole} onChange={event=>setInviteRole(event.target.value as "accountant"|"operator"|"viewer")}><option value="accountant">محاسب</option><option value="operator">مشغّل</option><option value="viewer">مشاهد</option></select><button className="kf-primary" disabled={busy}>{busy ? "جارٍ إنشاء الدعوة…" : "إنشاء دعوة"}</button></form>}
              </article>;})}</div>
              {invitations.length > 0 && <div className="kf-invitation-panel"><h3>الدعوات المعلقة</h3>{invitations.map(inv => <article className="kf-invitation-row" key={inv.id}><span><b>{inv.invite_email}</b><small>{roleLabels[inv.role] || inv.role} · تنتهي {dateLabel(inv.expires_at)}</small></span>{memberships.some(m=>m.organization_id===inv.organization_id && m.role==="organization_owner") && <><button className="kf-ghost" type="button" onClick={()=>copyInvitationInstructions(inv)} disabled={busy}>نسخ تفاصيل الدعوة</button><button className="kf-ghost" type="button" onClick={()=>revokeInvitation(inv.id)} disabled={busy}>إلغاء</button></>}{inv.invite_email.toLowerCase()===session.user.email?.toLowerCase() && <button className="kf-primary kf-invite-action" type="button" onClick={()=>acceptInvitation(inv.id)} disabled={busy}>قبول الدعوة</button>}</article>)}</div>}
              {organizations.length === 0 && <p className="kf-muted">لا توجد مؤسسة متاحة لهذا الحساب حاليًا.</p>}
            </>
          )}
          {error && <div className="kf-alert kf-error" role="alert">{error}</div>}
          {notice && <div className="kf-alert kf-success" role="status">{notice}</div>}
          <div className="kf-panel-foot"><ShieldCheck size={15}/> بياناتك محمية بسياسات صلاحيات على مستوى قاعدة البيانات.</div>
        </section>
      </section>
      <footer className="kf-footer"><span>© {new Date().getFullYear()} Mizan Doc</span></footer>
    </main>
  );
}
