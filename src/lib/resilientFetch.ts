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
  const retryAfterMs = retryAfter ? Number(retryAfter) * 1000 : 0;
  const exponential = 200 * 2 ** attempt;
  return Math.min(2_000, Math.max(exponential, Number.isFinite(retryAfterMs) ? retryAfterMs : 0));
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

export const resilientSupabaseFetch: typeof fetch = async (input, init) => {
  if (!isReadOnlyDataApi(input, init)) return fetch(input, init);

  const now = Date.now();
  if (now < circuitOpenedUntil) {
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
        return response;
      }
    } catch (error) {
      if (init?.signal?.aborted || attempt === MAX_RETRIES) {
        recordFailure(Date.now());
        throw error;
      }
    }

    const delay = retryDelay(response, attempt);
    await new Promise((resolve) => setTimeout(resolve, delay));
  }

  // The loop always returns or throws; this is a defensive fallback.
  return new Response(null, { status: 503, statusText: "Service Unavailable" });
};
