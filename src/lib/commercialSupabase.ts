import { createClient } from "@supabase/supabase-js";
import type { Database } from "../types/commercial-database.types";
import { resilientSupabaseFetch } from "./resilientFetch";

// Local Vite development is intentionally restricted to the isolated Supabase dev project.
// Cloudflare Preview/Production receive their own values through Pages environment variables.
const DEVELOPMENT_PROJECT_REF = "buvaukrdvsxvfynwyoku";
const supabaseUrl = import.meta.env.VITE_SUPABASE_URL?.trim() ?? "";
const supabaseKey = import.meta.env.VITE_SUPABASE_ANON_KEY?.trim() ?? "";
const expectedProjectRef = import.meta.env.VITE_SUPABASE_PROJECT_REF?.trim() ?? "";

function resolveProjectRef(url: string) {
  try {
    const parsed = new URL(url);
    if (parsed.protocol !== "https:" || (parsed.hostname !== "supabase.co" && !parsed.hostname.endsWith(".supabase.co"))) {
      return "";
    }
    return parsed.hostname.split(".")[0];
  } catch {
    return "";
  }
}

const actualProjectRef = resolveProjectRef(supabaseUrl);
export const isCommercialDevProject = actualProjectRef === DEVELOPMENT_PROJECT_REF;
const localDevelopmentTargetIsSafe = !import.meta.env.DEV || isCommercialDevProject;
export const isSupabaseConfigured = Boolean(
  supabaseUrl &&
  supabaseKey &&
  expectedProjectRef &&
  actualProjectRef &&
  actualProjectRef === expectedProjectRef &&
  localDevelopmentTargetIsSafe
);

let activeOrganizationId: string | null = null;

export function setActiveOrganizationId(organizationId: string | null) {
  activeOrganizationId = organizationId;
}

const organizationScopedFetch: typeof fetch = async (input, init) => {
  const inheritedHeaders = init?.headers ?? (input instanceof Request ? input.headers : undefined);
  const headers = new Headers(inheritedHeaders);
  if (activeOrganizationId) headers.set("x-organization-id", activeOrganizationId);
  else headers.delete("x-organization-id");
  return resilientSupabaseFetch(input, { ...init, headers });
};

// Fail closed when configuration is missing/mismatched or local development targets Production.
export const supabase = isSupabaseConfigured
  ? createClient<Database>(supabaseUrl, supabaseKey, { global: { fetch: organizationScopedFetch } })
  : null;
