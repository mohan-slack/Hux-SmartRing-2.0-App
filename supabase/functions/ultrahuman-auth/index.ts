// HUX — ultrahuman-auth (Supabase Edge Function, Deno)
// ---------------------------------------------------
// Lets a user connect their Ultrahuman account (Ring AIR) so HUX can read
// nightly HRV, sleep stages and breathing from Ultrahuman's Partner API.
//
// This function only holds the Ultrahuman CLIENT SECRET: it swaps codes
// for tokens, refreshes them and revokes them. It never stores tokens and
// never reads health data: the phone keeps the tokens (secure storage)
// and calls the Ultrahuman API directly.
//
//   GET  ?code=…&state=…      Ultrahuman's redirect lands here (the app's
//                             registered redirect URL) and is bounced to
//                             the app as hux://ultrahuman?code=…&state=…
//   POST {action:"exchange", code}            signed-in users only
//   POST {action:"refresh",  refresh_token}   signed-in users only
//   POST {action:"revoke",   token}           signed-in users only
//
// Refresh returns a new refresh token; the app always keeps the new one.
//
// Setup:
//   supabase secrets set ULTRAHUMAN_CLIENT_ID=… ULTRAHUMAN_CLIENT_SECRET=…
//   supabase secrets set ULTRAHUMAN_REDIRECT_URI=https://<project>.supabase.co/functions/v1/ultrahuman-auth
//   supabase functions deploy ultrahuman-auth

import { callerId, json, tooLarge } from "../_shared/auth.ts";

const BASE = "https://partner.ultrahuman.com/api/partners/oauth";
const SAFE = /^[A-Za-z0-9._~-]{1,2048}$/;

function env(name: string): string {
  const v = Deno.env.get(name);
  if (!v) throw new Error(`missing ${name}`);
  return v;
}

/** Only the fields the app needs, never the raw provider reply. */
function tokenReply(t: Record<string, unknown>): Response {
  const access = t.access_token, refresh = t.refresh_token, expires = t.expires_in;
  if (typeof access !== "string" || typeof expires !== "number") return json({ error: "ultrahuman_reply" }, 502);
  return json({
    access_token: access,
    refresh_token: typeof refresh === "string" ? refresh : null,
    expires_in: expires,
  });
}

async function post(path: string, form: Record<string, string>): Promise<Response> {
  return await fetch(`${BASE}/${path}`, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    // Ultrahuman takes the client id and secret in the form body.
    body: new URLSearchParams({
      ...form,
      client_id: env("ULTRAHUMAN_CLIENT_ID"),
      client_secret: env("ULTRAHUMAN_CLIENT_SECRET"),
    }),
    signal: AbortSignal.timeout(10_000),
  });
}

async function token(form: Record<string, string>): Promise<Response> {
  const res = await post("token", form);
  if (!res.ok) {
    // Never echo Ultrahuman's body: it can contain token details.
    return json({ error: res.status === 400 || res.status === 401 ? "ultrahuman_rejected" : "ultrahuman_unavailable" }, 502);
  }
  return tokenReply(await res.json());
}

Deno.serve(async (req) => {
  try {
    if (req.method === "GET") {
      const url = new URL(req.url);
      const code = url.searchParams.get("code") ?? "";
      const state = url.searchParams.get("state") ?? "";
      const error = url.searchParams.get("error") ?? "";
      const target = new URL("hux://ultrahuman");
      if (code && SAFE.test(code)) target.searchParams.set("code", code);
      if (state && SAFE.test(state)) target.searchParams.set("state", state);
      if (error && SAFE.test(error)) target.searchParams.set("error", error);
      return new Response(null, { status: 302, headers: { Location: target.toString(), "Cache-Control": "no-store" } });
    }
    if (req.method !== "POST") return json({ error: "method" }, 405);
    if (tooLarge(req, 8_000)) return json({ error: "too_large" }, 413);
    if (!(await callerId(req))) return json({ error: "unauthorized" }, 401);

    const body = await req.json().catch(() => null) as Record<string, unknown> | null;
    const action = body?.action;
    if (action === "exchange") {
      const code = body?.code;
      if (typeof code !== "string" || !SAFE.test(code)) return json({ error: "bad_request" }, 400);
      return await token({ grant_type: "authorization_code", code, redirect_uri: env("ULTRAHUMAN_REDIRECT_URI") });
    }
    if (action === "refresh") {
      const refresh = body?.refresh_token;
      if (typeof refresh !== "string" || !SAFE.test(refresh)) return json({ error: "bad_request" }, 400);
      return await token({ grant_type: "refresh_token", refresh_token: refresh });
    }
    if (action === "revoke") {
      const t = body?.token;
      if (typeof t !== "string" || !SAFE.test(t)) return json({ error: "bad_request" }, 400);
      const res = await post("revoke", { token: t });
      // 200 = revoked or already invalid.
      return json({ revoked: res.ok }, res.ok ? 200 : 502);
    }
    return json({ error: "bad_request" }, 400);
  } catch (_) {
    return json({ error: "server" }, 500);
  }
});
