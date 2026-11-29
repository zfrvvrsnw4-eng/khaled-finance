import { createClient } from "npm:@supabase/supabase-js@2.49.1";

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
    headers: { "Content-Type": "application/json" },
  });
}

const hmacFields = [
  "amount_cents", "created_at", "currency", "error_occured", "has_parent_transaction",
  "id", "integration_id", "is_3d_secure", "is_auth", "is_capture", "is_refunded",
  "is_standalone_payment", "is_voided", "order.id", "owner", "pending",
  "source_data.pan", "source_data.sub_type", "source_data.type", "success",
];

function valueAtPath(obj: Record<string, any>, path: string) {
  return path.split(".").reduce((value, key) => value && typeof value === "object" ? value[key] : undefined, obj as any);
}

function valueString(value: unknown): string {
  if (value === null || value === undefined) return "";
  if (typeof value === "boolean") return value ? "true" : "false";
  return String(value);
}

async function verifyHmac(obj: Record<string, any>, received: string, secret: string) {
  if (!/^[a-f0-9]{128}$/i.test(received)) return false;
  const message = hmacFields.map((field) => valueString(valueAtPath(obj, field))).join("");
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-512" }, false, ["sign"]);
  const signature = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(message)));
  const expected = Array.from(signature).map((byte) => byte.toString(16).padStart(2, "0")).join("");
  let mismatch = expected.length ^ received.length;
  for (let i = 0; i < expected.length; i++) mismatch |= expected.charCodeAt(i) ^ (received.toLowerCase().charCodeAt(i) || 0);
  return mismatch === 0;
}

async function sha256(value: string) {
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value)));
  return Array.from(digest).map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  const secret = Deno.env.get("PAYMOB_HMAC_SECRET");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || defaultKey("SUPABASE_SECRET_KEYS");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const integrationIds = (Deno.env.get("PAYMOB_INTEGRATION_IDS") || Deno.env.get("PAYMOB_INTEGRATION_ID") || "")
    .split(",").map((value) => Number(value.trim())).filter((value) => Number.isInteger(value) && value > 0);
  const mode = (Deno.env.get("PAYMOB_MODE") || "test").toLowerCase();
  if (!secret || !serviceRoleKey || !supabaseUrl || integrationIds.length === 0) return json({ error: "Webhook is not configured." }, 503);

  try {
    const rawBody = await req.text();
    const body = JSON.parse(rawBody);
    const obj = body?.obj;
    const receivedHmac = new URL(req.url).searchParams.get("hmac") || "";
    if (!obj || !(await verifyHmac(obj, receivedHmac, secret))) return json({ error: "Invalid callback signature." }, 401);

    if (body.type && body.type !== "TRANSACTION") return json({ received: true, ignored: true });
    const live = obj.is_live === true;
    if ((mode === "test" && live) || (mode === "live" && !live)) return json({ error: "Payment environment mismatch." }, 400);
    if (!integrationIds.includes(Number(obj.integration_id))) return json({ error: "Integration mismatch." }, 400);

    const paymobOrderId = String(obj.order?.id || "");
    const transactionId = String(obj.id || "");
    if (!paymobOrderId || !transactionId) return json({ error: "Missing transaction references." }, 400);

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: paymentOrder, error: lookupError } = await admin
      .from("subscription_payment_orders")
      .select("id,amount_minor,currency,status,expires_at")
      .eq("paymob_order_id", paymobOrderId)
      .maybeSingle();
    if (lookupError) throw lookupError;
    if (!paymentOrder) return json({ error: "Unknown subscription payment order." }, 404);

    if (obj.pending === true) return json({ received: true, pending: true });
    // An authorization-only callback is not a completed payment. Wait for the capture/standalone event.
    if (obj.success === true && obj.is_auth === true && obj.is_capture !== true && obj.is_standalone_payment !== true) {
      return json({ received: true, awaiting_capture: true });
    }
    const successful = obj.success === true
      && (obj.is_capture === true || obj.is_standalone_payment === true)
      && obj.error_occured !== true
      && obj.is_refunded !== true
      && obj.is_voided !== true
      && Number(obj.amount_cents) === Number(paymentOrder.amount_minor)
      && String(obj.currency || "") === paymentOrder.currency;

    const { data: processed, error: processError } = await admin.rpc("process_paymob_subscription_payment", {
      p_payment_order_id: paymentOrder.id,
      p_provider_event_id: `${transactionId}:${successful ? "success" : "failure"}`,
      p_paymob_order_id: paymobOrderId,
      p_transaction_id: transactionId,
      p_amount_minor: Number(obj.amount_cents),
      p_currency: String(obj.currency || ""),
      p_success: successful,
      p_payload_hash: await sha256(rawBody),
    });
    if (processError) throw processError;
    return json({ received: true, processed });
  } catch (error) {
    console.error("paymob-webhook processing failed", error);
    return json({ error: "Callback processing failed; provider may retry." }, 500);
  }
});
