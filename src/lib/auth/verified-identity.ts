import "server-only";
import type { SupabaseClient } from "@supabase/supabase-js";

export async function getVerifiedIdentity(client: Pick<SupabaseClient, "auth">) {
  const { data, error } = await client.auth.getClaims();
  const claims = data?.claims;
  if (error || !claims?.sub) {
    return null;
  }

  // This is identity only. CRM permissions and current account state come from PostgreSQL.
  return { userId: claims.sub, assurance: claims.aal === "aal2" ? "aal2" : "aal1" } as const;
}
