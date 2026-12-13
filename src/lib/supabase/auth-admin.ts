import "server-only";
import { createClient } from "@supabase/supabase-js";
import { z } from "zod";
import { getPublicSupabaseConfig } from "./public-env";

const secretKeySchema = z.string().regex(/^sb_secret_[A-Za-z0-9_-]+$/);

// Authorize the employee and record the invite before invoking privileged Auth operations.
export function createSupabaseAuthAdmin() {
  const { url } = getPublicSupabaseConfig();
  const key = secretKeySchema.safeParse(process.env.SUPABASE_SECRET_KEY);
  if (!key.success) {
    throw new Error("Invalid server-only Supabase configuration");
  }

  return createClient(url, key.data, {
    auth: { autoRefreshToken: false, persistSession: false, detectSessionInUrl: false },
  }).auth.admin;
}
