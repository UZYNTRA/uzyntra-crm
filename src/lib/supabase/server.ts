import "server-only";
import { createServerClient } from "@supabase/ssr";
import { cookies } from "next/headers";
import type { NextRequest, NextResponse } from "next/server";
import { getPublicSupabaseConfig } from "./public-env";

function createRequestClient(cookieMethods: Parameters<typeof createServerClient>[2]["cookies"]) {
  const { url, publishableKey } = getPublicSupabaseConfig();
  return createServerClient(url, publishableKey, {
    cookies: cookieMethods,
    db: { schema: "crm_api" },
  });
}

export async function createServerComponentSupabaseClient() {
  const cookieStore = await cookies();
  return createRequestClient({
    getAll: () => cookieStore.getAll(),
  });
}

export async function createServerActionSupabaseClient() {
  const cookieStore = await cookies();
  return createRequestClient({
    getAll: () => cookieStore.getAll(),
    setAll: (values) => {
      for (const { name, value, options } of values) {
        cookieStore.set(name, value, options);
      }
    },
  });
}

// Return the same response from the handler so refreshed cookies and cache headers travel together.
export function createRouteHandlerSupabaseClient(request: NextRequest, response: NextResponse) {
  response.headers.set("Cache-Control", "private, no-store");
  return createRequestClient({
    getAll: () => request.cookies.getAll(),
    setAll: (values, headers) => {
      for (const { name, value, options } of values) {
        request.cookies.set(name, value);
        response.cookies.set(name, value, options);
      }
      for (const [name, value] of Object.entries(headers)) {
        response.headers.set(name, value);
      }
      response.headers.set("Cache-Control", "private, no-store");
    },
  });
}
