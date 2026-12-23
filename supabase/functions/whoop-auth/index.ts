// HUX — whoop-auth (Supabase Edge Function, Deno)
// -----------------------------------------------
// Lets a user connect their WHOOP account so HUX can read WHOOP's nightly
// HRV, breathing rate and skin temperature (WHOOP keeps most of these
// out of Apple Health and Health Connect).
//
// This function only holds the WHOOP CLIENT SECRET and swaps codes for
// tokens. It never stores tokens and never reads health data: the phone
// keeps the tokens (secure storage) and calls the WHOOP API directly.
//
//   GET  ?code=…&state=…      WHOOP's redirect lands here (registered as
//                             the app's redirect URL) and is bounced to
//                             the app as hux://whoop?code=…&state=…
//   POST {action:"exchange", code}            signed-in users only
//   POST {action:"refresh",  refresh_token}   signed-in users only
//
// WHOOP refresh tokens are single-use: the app always keeps the new one.
//
// Setup:
//   supabase secrets set WHOOP_CLIENT_ID=… WHOOP_CLIENT_SECRET=…
//   supabase secrets set WHOOP_REDIRECT_URI=https://<project>.supabase.co/functions/v1/whoop-auth
//   (the same URL goes in the WHOOP app's Redirect URLs)
//   supabase functions deploy whoop-auth

import { callerId, json, tooLarge } from "../_shared/auth.ts";

const TOKEN_URL = "https://api.prod.whoop.com/oauth/oauth2/token";
const SAFE = /^[A-Za-z0-9._~-]{1,1024}$/;

function env(name: string): string {
  const v = Deno.env.get(name);
  if (!v) throw new Error(`missing ${name}`);
  return v;
}

/** Only the fields the app needs, never the raw provider reply. */
function tokenReply(t: Record<string, unknown>): Response {
  const access = t.access_token, refresh = t.refresh_token, expires = t.expires_in;
  if (typeof access !== "string" || typeof expires !== "number") return json({ error: "whoop_reply" }, 502);
  return json({
    access_token: access,
    refresh_token: typeof refresh === "string" ? refresh : null,
    expires_in: expires,
  });
}

async function whoop(form: Record<string, string>): Promise<Response> {
  const res = await fetch(TOKEN_URL, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    // WHOOP takes the client id and secret in the form body.
    body: new URLSearchParams({
      ...form,
      client_id: env("WHOOP_CLIENT_ID"),
      client_secret: env("WHOOP_CLIENT_SECRET"),
    }),
    signal: AbortSignal.timeout(10_000),
  });
  if (!res.ok) {
    // Never echo WHOOP's body: it can contain token details.
    return json({ error: res.status === 400 || res.status === 401 ? "whoop_rejected" : "whoop_unavailable" }, 502);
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
      const target = new URL("hux://whoop");
      if (code && SAFE.test(code)) target.searchParams.set("code", code);
      if (state && SAFE.test(state)) target.searchParams.set("state", state);
      if (error && SAFE.test(error)) target.searchParams.set("error", error);
      return new Response(null, { status: 302, headers: { Location: target.toString(), "Cache-Control": "no-store" } });
    }
    if (req.method !== "POST") return json({ error: "method" }, 405);
    if (tooLarge(req, 4_000)) return json({ error: "too_large" }, 413);
    if (!(await callerId(req))) return json({ error: "unauthorized" }, 401);

    const body = await req.json().catch(() => null) as Record<string, unknown> | null;
    const action = body?.action;
    if (action === "exchange") {
      const code = body?.code;
      if (typeof code !== "string" || !SAFE.test(code)) return json({ error: "bad_request" }, 400);
      return await whoop({
        grant_type: "authorization_code",
        code,
        redirect_uri: env("WHOOP_REDIRECT_URI"),
      });
    }
    if (action === "refresh") {
      const refresh = body?.refresh_token;
      if (typeof refresh !== "string" || !SAFE.test(refresh)) return json({ error: "bad_request" }, 400);
      return await whoop({ grant_type: "refresh_token", refresh_token: refresh, scope: "offline" });
    }
    return json({ error: "bad_request" }, 400);
  } catch (_) {
    return json({ error: "server" }, 500);
  }
});
