import { createClient } from "@supabase/supabase-js";
import type { Database } from "../types/commercial-database.types";

const DEVELOPMENT_PROJECT_REF = "buvaukrdvsxvfynwyoku";
const DEVELOPMENT_SUPABASE_URL = "https://buvaukrdvsxvfynwyoku.supabase.co";
// This is the public anon browser key. Database RLS—not key secrecy—is the security boundary.
const DEVELOPMENT_SUPABASE_ANON_KEY = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImJ1dmF1a3JkdnN4dmZ5bnd5b2t1Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTU0NDIzMDEsImV4cCI6MjExMTAxODMwMX0._Pt3amQ-okrYzwQTTY-57qREb0quN6IsxNeYjroq2_A";

// Commercial v2 is intentionally pinned to the isolated development project.
 // Ignore host-provided VITE_* overrides: a stale Pages/Vercel variable must never
 // redirect this preview to another Supabase project or disable its safe client.
const supabaseUrl = DEVELOPMENT_SUPABASE_URL;
const supabaseKey = DEVELOPMENT_SUPABASE_ANON_KEY;

function resolveProjectRef(url: string) {
  try {
    return new URL(url).hostname.split(".")[0];
  } catch {
    return "";
  }
}

export const isCommercialDevProject = resolveProjectRef(supabaseUrl) === DEVELOPMENT_PROJECT_REF;
export const isSupabaseConfigured = Boolean(supabaseUrl && supabaseKey);

let activeOrganizationId: string | null = null;

export function setActiveOrganizationId(organizationId: string | null) {
  activeOrganizationId = organizationId;
}

const organizationScopedFetch: typeof fetch = async (input, init) => {
  const inheritedHeaders = init?.headers ?? (input instanceof Request ? input.headers : undefined);
  const headers = new Headers(inheritedHeaders);
  if (activeOrganizationId) headers.set("x-organization-id", activeOrganizationId);
  else headers.delete("x-organization-id");
  return fetch(input, { ...init, headers });
};
// Never even create a client when an environment override points to production.
export const supabase = isSupabaseConfigured && isCommercialDevProject
  ? createClient<Database>(supabaseUrl, supabaseKey, { global: { fetch: organizationScopedFetch } })
  : null;
