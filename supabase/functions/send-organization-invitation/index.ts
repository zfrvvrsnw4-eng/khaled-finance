import { createClient } from "npm:@supabase/supabase-js@2.49.1";

const corsHeaders = {
  "Access-Control-Allow-Origin": "https://khaled-finance.pages.dev",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info, x-organization-id",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};

function defaultKey(jsonEnvName: string): string | null {
  try {
    const values = JSON.parse(Deno.env.get(jsonEnvName) || "{}");
    return typeof values.default === "string" ? values.default : null;
  } catch {
    return null;
  }
}

function json(data: unknown, status = 200, origin?: string) {
  const allowedOrigin = origin && (
    origin === "https://khaled-finance.pages.dev" ||
    /^https:\/\/[a-z0-9-]+\.khaled-finance\.pages\.dev$/i.test(origin) ||
    /^http:\/\/localhost:\d+$/.test(origin)
  ) ? origin : "https://khaled-finance.pages.dev";
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Access-Control-Allow-Origin": allowedOrigin, "Content-Type": "application/json" },
  });
}

function escapeHtml(value: string) {
  return value.replace(/[&<>"']/g, (char) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
  })[char] || char);
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin") || "";
  if (req.method === "OPTIONS") return new Response("ok", {
    headers: { ...corsHeaders, "Access-Control-Allow-Origin": (
      origin === "https://khaled-finance.pages.dev" ||
      /^https:\/\/[a-z0-9-]+\.khaled-finance\.pages\.dev$/i.test(origin) ||
      /^http:\/\/localhost:\d+$/.test(origin)
    ) ? origin : "https://khaled-finance.pages.dev" },
  });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405, origin);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") || defaultKey("SUPABASE_PUBLISHABLE_KEYS");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || defaultKey("SUPABASE_SECRET_KEYS");
  const resendKey = Deno.env.get("RESEND_API_KEY");
  const fromEmail = Deno.env.get("INVITATION_FROM_EMAIL");
  if (!supabaseUrl || !anonKey || !serviceKey) return json({ error: "Invitation service is not configured." }, 503, origin);
  if (!resendKey || !fromEmail) return json({ error: "Email delivery is not configured. Add RESEND_API_KEY and INVITATION_FROM_EMAIL to Development Edge Function secrets." }, 503, origin);

  const authHeader = req.headers.get("Authorization");
  if (!authHeader?.startsWith("Bearer ")) return json({ error: "Authentication required." }, 401, origin);

  try {
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const admin = createClient(supabaseUrl, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await userClient.auth.getUser();
    if (authError || !authData.user) return json({ error: "Invalid or expired session." }, 401, origin);

    const body = await req.json();
    const invitationId = String(body.invitationId || "");
    if (!/^[0-9a-f-]{36}$/i.test(invitationId)) return json({ error: "Invalid invitation." }, 400, origin);

    const { data: invitation, error: invitationError } = await admin
      .from("organization_invitations")
      .select("id,organization_id,invite_email,role,expires_at,accepted_at,revoked_at,organizations(display_name)")
      .eq("id", invitationId)
      .maybeSingle();
    if (invitationError) throw invitationError;
    if (!invitation || invitation.accepted_at || invitation.revoked_at || new Date(invitation.expires_at).getTime() <= Date.now()) {
      return json({ error: "Invitation is missing, expired, accepted, or revoked." }, 409, origin);
    }

    const { data: membership, error: membershipError } = await admin
      .from("organization_members")
      .select("id")
      .eq("organization_id", invitation.organization_id)
      .eq("user_id", authData.user.id)
      .eq("role", "organization_owner")
      .eq("status", "active")
      .maybeSingle();
    if (membershipError) throw membershipError;
    if (!membership) return json({ error: "Only an active organization owner can send this invitation." }, 403, origin);

    const allowedOrigin = origin === "https://khaled-finance.pages.dev" ||
      /^https:\/\/[a-z0-9-]+\.khaled-finance\.pages\.dev$/i.test(origin) ||
      /^http:\/\/localhost:\d+$/.test(origin);
    if (!allowedOrigin) return json({ error: "Unapproved application origin." }, 400, origin);

    const organization = Array.isArray(invitation.organizations) ? invitation.organizations[0] : invitation.organizations;
    const organizationName = String(organization?.display_name || "Mizan Doc");
    const roleNames: Record<string, string> = {
      accountant: "محاسب", operator: "مشغل", viewer: "مشاهد",
    };
    const roleName = roleNames[invitation.role] || "عضو";
    const appUrl = origin + "/saas";
    const safeOrg = escapeHtml(organizationName);
    const safeRole = escapeHtml(roleName);
    const safeUrl = escapeHtml(appUrl);
    const html = `<!doctype html><html lang="ar" dir="rtl"><body style="font-family:Arial,sans-serif;background:#f5f7fb;padding:24px;color:#172033"><main style="max-width:560px;margin:auto;background:#fff;padding:32px;border-radius:16px"><h2>دعوة للانضمام إلى ${safeOrg}</h2><p>تمت دعوتك للانضمام إلى مؤسسة ${safeOrg} على Mizan Doc بصلاحية: <b>${safeRole}</b>.</p><p>أنشئ حسابًا أو سجّل الدخول باستخدام البريد الإلكتروني الذي استلم هذه الرسالة، ثم افتح قسم الدعوات لقبولها.</p><p style="margin:28px 0"><a href="${safeUrl}" style="background:#155eef;color:#fff;padding:13px 22px;border-radius:8px;text-decoration:none">فتح Mizan Doc</a></p><p>الدعوة صالحة حتى ${new Date(invitation.expires_at).toLocaleString("ar-EG", { timeZone: "Africa/Cairo" })} بتوقيت القاهرة، ومخصصة لهذا البريد فقط.</p><p style="color:#667085;font-size:12px">إذا لم تكن تتوقع هذه الدعوة، يمكنك تجاهل الرسالة.</p></main></body></html>`;
    const textBody = `تمت دعوتك للانضمام إلى ${organizationName} على Mizan Doc بصلاحية ${roleName}. سجّل أو ادخل باستخدام هذا البريد ثم افتح قسم الدعوات: ${appUrl}. الدعوة صالحة حتى ${invitation.expires_at}.`;

    const response = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${resendKey}`,
        "Content-Type": "application/json",
        "Idempotency-Key": `mizan-invitation-${invitation.id}-${invitation.expires_at}`,
      },
      body: JSON.stringify({
        from: fromEmail,
        to: [invitation.invite_email],
        subject: `دعوة للانضمام إلى ${organizationName} على Mizan Doc`,
        html,
        text: textBody,
      }),
    });
    const result = await response.json().catch(() => ({}));
    if (!response.ok) {
      console.error("Invitation email provider rejected the request", { status: response.status, providerCode: result?.name || result?.statusCode || "unknown" });
      return json({ error: "Invitation exists, but the email provider could not send it. Check the email provider configuration and retry." }, 502, origin);
    }
    return json({ sent: true, emailId: result.id || null }, 200, origin);
  } catch (error) {
    console.error("send-organization-invitation failed", error);
    return json({ error: "Unable to send invitation email." }, 500, origin);
  }
});