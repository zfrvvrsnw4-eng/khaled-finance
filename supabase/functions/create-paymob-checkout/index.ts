import { createClient } from "npm:@supabase/supabase-js@2.49.1";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function defaultKey(jsonEnvName: string): string | null {
  try {
    const values = JSON.parse(Deno.env.get(jsonEnvName) || "{}");
    return typeof values.default === "string" ? values.default : null;
  } catch {
    return null;
  }
}

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function splitName(value: string) {
  const parts = value.trim().split(/\s+/).filter(Boolean);
  return {
    first: (parts.shift() || "Mizan").slice(0, 50),
    last: (parts.join(" ") || "Customer").slice(0, 50),
  };
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") || defaultKey("SUPABASE_PUBLISHABLE_KEYS");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || defaultKey("SUPABASE_SECRET_KEYS");
  const paymobSecret = Deno.env.get("PAYMOB_SECRET_KEY");
  const paymobPublic = Deno.env.get("PAYMOB_PUBLIC_KEY");
  const integrationIds = (Deno.env.get("PAYMOB_INTEGRATION_IDS") || Deno.env.get("PAYMOB_INTEGRATION_ID") || "")
    .split(",").map((value) => Number(value.trim())).filter((value) => Number.isInteger(value) && value > 0);
  const mode = (Deno.env.get("PAYMOB_MODE") || "test").toLowerCase();

  if (!supabaseUrl || !anonKey || !serviceRoleKey) return json({ error: "Payment service is not configured." }, 503);
  if (!paymobSecret || !paymobPublic || integrationIds.length === 0) {
    return json({ error: "Paymob test credentials have not been configured by the platform administrator." }, 503);
  }
  if (mode !== "test") return json({ error: "Live payment processing is disabled until production approval." }, 403);

  const authHeader = req.headers.get("Authorization");
  if (!authHeader?.startsWith("Bearer ")) return json({ error: "Authentication required." }, 401);

  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  try {
    const { data: userData, error: userError } = await userClient.auth.getUser();
    const user = userData.user;
    if (userError || !user) return json({ error: "Invalid or expired session." }, 401);

    const body = await req.json();
    const organizationId = String(body.organizationId || "");
    const planCode = String(body.planCode || "");
    const phone = String(body.phone || "").trim();
    if (!organizationId || !/^[0-9a-f-]{36}$/i.test(organizationId)) return json({ error: "Invalid organization." }, 400);
    if (!/^\+?[0-9]{10,15}$/.test(phone.replace(/[\s()-]/g, ""))) return json({ error: "Enter a valid phone number with country code." }, 400);

    const { data: membership, error: memberError } = await admin
      .from("organization_members")
      .select("id,role,status")
      .eq("organization_id", organizationId)
      .eq("user_id", user.id)
      .eq("status", "active")
      .maybeSingle();
    if (memberError) throw memberError;
    if (!membership || membership.role !== "organization_owner") return json({ error: "Only the organization owner can purchase a subscription." }, 403);

    const { data: plan, error: planError } = await admin
      .from("subscription_plans")
      .select("id,code,name,billing_interval,price_minor,currency,active")
      .eq("code", planCode)
      .eq("active", true)
      .maybeSingle();
    if (planError) throw planError;
    if (!plan || Number(plan.price_minor) <= 0 || plan.currency !== "EGP") return json({ error: "This subscription plan is not available for online payment." }, 400);

    const { data: organization, error: orgError } = await admin
      .from("organizations")
      .select("id,display_name")
      .eq("id", organizationId)
      .eq("status", "active")
      .maybeSingle();
    if (orgError) throw orgError;
    if (!organization) return json({ error: "Organization is not active." }, 400);

    const { data: currentSubscription, error: subscriptionError } = await admin
      .from("subscriptions")
      .select("plan_id,status,current_period_end")
      .eq("organization_id", organizationId)
      .maybeSingle();
    if (subscriptionError) throw subscriptionError;
    const currentPeriodEnd = currentSubscription?.current_period_end
      ? new Date(currentSubscription.current_period_end).getTime()
      : 0;
    if (currentSubscription?.status === "active" && currentPeriodEnd > Date.now()
        && currentSubscription.plan_id !== plan.id) {
      return json({ error: "Plan changes are available after the current paid period. You can renew the same plan now." }, 409);
    }

    const nowIso = new Date().toISOString();
    await admin.from("subscription_payment_orders")
      .update({ status: "expired", updated_at: nowIso })
      .eq("organization_id", organizationId)
      .eq("status", "pending")
      .lt("expires_at", nowIso);
    const { data: pendingOrder, error: pendingError } = await admin
      .from("subscription_payment_orders")
      .select("id,failure_reason")
      .eq("organization_id", organizationId)
      .eq("status", "pending")
      .gt("expires_at", nowIso)
      .limit(1)
      .maybeSingle();
    if (pendingError) throw pendingError;
    if (pendingOrder?.failure_reason) {
      // A failed attempt does not close the Paymob intention. It may still be retried,
      // and a delayed success callback must not race with a second checkout.
      return json({
        error: "The previous payment attempt failed, but its Paymob session is still valid. Retry from the existing checkout or wait for it to expire before starting another session.",
      }, 409);
    } else if (pendingOrder) {
      return json({ error: "A payment session is already pending for this organization. Complete it or wait for it to expire before starting another." }, 409);
    }

    const paymentOrderId = crypto.randomUUID();
    const specialReference = paymentOrderId;
    const { error: insertError } = await admin.from("subscription_payment_orders").insert({
      id: paymentOrderId,
      organization_id: organizationId,
      plan_id: plan.id,
      created_by: user.id,
      special_reference: specialReference,
      amount_minor: Number(plan.price_minor),
      currency: plan.currency,
      status: "pending",
    });
    if (insertError?.code === "23505") return json({ error: "A payment session is already pending for this organization." }, 409);
    if (insertError) throw insertError;

    const name = splitName(String(user.user_metadata?.full_name || user.email?.split("@")[0] || "Mizan Customer"));
    const phoneDigits = phone.replace(/[\s()-]/g, "");
    const normalizedPhone = phoneDigits.startsWith("+") ? phoneDigits : phoneDigits.startsWith("0") ? `+2${phoneDigits}` : `+${phoneDigits}`;
    const origin = req.headers.get("origin") || "";
    const notificationUrl = `${supabaseUrl}/functions/v1/paymob-webhook`;
    const allowedOrigin = origin === "https://mizandoc.site"
      || origin === "https://www.mizandoc.site"
      || origin === "https://khaled-finance.pages.dev"
      || /^https:\/\/[a-z0-9-]+\.khaled-finance\.pages\.dev$/i.test(origin)
      || /^http:\/\/localhost:\d+$/i.test(origin);
    const redirectUrl = allowedOrigin ? `${origin}/saas?payment=return` : undefined;

    const intentionPayload: Record<string, unknown> = {
      amount: Number(plan.price_minor),
      currency: "EGP",
      payment_methods: integrationIds,
      items: [{
        name: `Mizan Doc - ${plan.name}`,
        amount: Number(plan.price_minor),
        description: `${plan.billing_interval === "year" ? "Annual" : "Monthly"} software subscription`,
        quantity: 1,
      }],
      billing_data: {
        apartment: "NA",
        first_name: name.first,
        last_name: name.last,
        street: "NA",
        building: "NA",
        phone_number: normalizedPhone,
        city: "Cairo",
        country: "EG",
        email: user.email || "",
        floor: "NA",
        state: "Cairo",
      },
      extras: { subscription_payment_order_id: paymentOrderId, organization_id: organizationId },
      special_reference: specialReference,
      expiration: 2700,
      notification_url: notificationUrl,
    };
    if (redirectUrl) intentionPayload.redirection_url = redirectUrl;

    const paymobResponse = await fetch("https://accept.paymob.com/v1/intention/", {
      method: "POST",
      headers: {
        Authorization: `Token ${paymobSecret}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(intentionPayload),
    });

    const intention = await paymobResponse.json().catch(() => ({}));
    if (!paymobResponse.ok || !intention.client_secret || !intention.intention_order_id) {
      await admin.from("subscription_payment_orders").update({
        status: "failed",
        failure_reason: `Paymob intention creation failed (HTTP ${paymobResponse.status})`,
        updated_at: new Date().toISOString(),
      }).eq("id", paymentOrderId);
      return json({ error: "Could not start the payment session. Please try again." }, 502);
    }

    const { error: updateError } = await admin.from("subscription_payment_orders").update({
      paymob_intention_id: String(intention.id || ""),
      paymob_order_id: String(intention.intention_order_id),
      updated_at: new Date().toISOString(),
    }).eq("id", paymentOrderId);
    if (updateError) throw updateError;

    const checkoutUrl = `https://accept.paymob.com/unifiedcheckout/?publicKey=${encodeURIComponent(paymobPublic)}&clientSecret=${encodeURIComponent(intention.client_secret)}`;
    return json({ checkout_url: checkoutUrl, payment_order_id: paymentOrderId });
  } catch (error) {
    console.error("create-paymob-checkout failed", error);
    return json({ error: "Unable to create the payment session." }, 500);
  }
});
