/**
 * Bounded resilience for read-only Supabase Data API requests.
 *
 * - Retries only GET requests (never financial writes) on transient failures.
 * - Uses a small per-tab circuit breaker to avoid hammering an unhealthy API.
 * - Does not cache responses: financial balances and installment states must stay fresh.
 */
const TRANSIENT_STATUSES = new Set([429, 502, 503, 504]);
const MAX_RETRIES = 2;
const FAILURE_THRESHOLD = 6;
const FAILURE_WINDOW_MS = 30_000;
const CIRCUIT_OPEN_MS = 10_000;

let recentFailures: number[] = [];
let circuitOpenedUntil = 0;

function isReadOnlyDataApi(input: RequestInfo | URL, init?: RequestInit) {
  const url = input instanceof Request ? input.url : String(input);
  const method = (init?.method ?? (input instanceof Request ? input.method : "GET")).toUpperCase();
  return method === "GET" && url.includes("/rest/v1/");
}

function retryDelay(response: Response | null, attempt: number) {
  const retryAfter = response?.headers.get("Retry-After");
  let retryAfterMs = 0;
  if (retryAfter) {
    const seconds = Number(retryAfter);
    retryAfterMs = Number.isFinite(seconds)
      ? Math.max(0, seconds * 1_000)
      : Math.max(0, Date.parse(retryAfter) - Date.now());
  }
  const exponential = 200 * 2 ** attempt;
  return Math.min(2_000, Math.max(exponential, retryAfterMs));
}

function isRequestAborted(input: RequestInfo | URL, init?: RequestInit) {
  const signal = init?.signal ?? (input instanceof Request ? input.signal : undefined);
  return signal?.aborted === true;
}

function recordFailure(now: number) {
  recentFailures = recentFailures.filter((time) => now - time <= FAILURE_WINDOW_MS);
  recentFailures.push(now);
  if (recentFailures.length >= FAILURE_THRESHOLD) {
    circuitOpenedUntil = now + CIRCUIT_OPEN_MS;
    recentFailures = [];
  }
}

function recordSuccess() {
  recentFailures = [];
  circuitOpenedUntil = 0;
}

function safePath(input: RequestInfo | URL) {
  const rawUrl = input instanceof Request ? input.url : String(input);
  try {
    return new URL(rawUrl).pathname;
  } catch {
    return "/rest/v1/unknown";
  }
}

function reportApiHealth(path: string, status: number, durationMs: number, attempt: number) {
  // Deliberately omit query strings, request/response bodies, user IDs, and headers.
  if (status >= 500 || status === 429 || durationMs >= 1_500) {
    console.warn("[mizan-api-health]", {
      path,
      status,
      duration_ms: Math.round(durationMs),
      retry_attempt: attempt,
    });
  }
}

export const resilientSupabaseFetch: typeof fetch = async (input, init) => {
  if (!isReadOnlyDataApi(input, init)) return fetch(input, init);

  const path = safePath(input);
  const requestStartedAt = Date.now();
  const now = requestStartedAt;
  if (now < circuitOpenedUntil) {
    reportApiHealth(path, 503, Date.now() - requestStartedAt, 0);
    return new Response(
      JSON.stringify({ message: "Service temporarily unavailable. Please retry shortly." }),
      {
        status: 503,
        statusText: "Service Unavailable",
        headers: {
          "Content-Type": "application/json",
          "Retry-After": "10",
          "X-Mizan-Circuit-Breaker": "open",
        },
      },
    );
  }

  for (let attempt = 0; attempt <= MAX_RETRIES; attempt += 1) {
    let response: Response | null = null;
    try {
      const requestInput = input instanceof Request ? input.clone() : input;
      response = await fetch(requestInput, init);
      if (!TRANSIENT_STATUSES.has(response.status) || attempt === MAX_RETRIES) {
        if (response.ok) recordSuccess();
        else if (response.status >= 500 || response.status === 429) recordFailure(Date.now());
        reportApiHealth(path, response.status, Date.now() - requestStartedAt, attempt);
        return response;
      }
    } catch (error) {
      if (isRequestAborted(input, init)) {
        // A caller cancellation is not an API outage and must not trip the circuit breaker.
        throw error;
      }
      if (attempt === MAX_RETRIES) {
        recordFailure(Date.now());
        reportApiHealth(path, 0, Date.now() - requestStartedAt, attempt);
        throw error;
      }
    }

    const delay = retryDelay(response, attempt);
    await new Promise((resolve) => setTimeout(resolve, delay));
  }

  // The loop always returns or throws; this is a defensive fallback.
  return new Response(null, { status: 503, statusText: "Service Unavailable" });
};
