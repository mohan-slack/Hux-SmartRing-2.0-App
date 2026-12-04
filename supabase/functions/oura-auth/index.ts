// HUX — oura-auth (Supabase Edge Function, Deno)
// ----------------------------------------------
// Lets a user connect their Oura account so HUX can read what Oura does
// not share with Apple Health (nightly HRV, lowest heart rate, breathing).
//
// This function only holds the Oura CLIENT SECRET and swaps codes for
// tokens. It never stores tokens and never reads health data: the phone
// keeps the tokens (secure storage) and calls the Oura API directly.
//
//   GET  ?code=…&state=…      Oura's redirect lands here (registered as the
//                             app's redirect URI) and is bounced to the app
//                             as hux://oura?code=…&state=… — no secrets used.
//   POST {action:"exchange", code, code_verifier}   signed-in users only
//   POST {action:"refresh",  refresh_token}         signed-in users only
//
// Setup:
//   supabase secrets set OURA_CLIENT_ID=… OURA_CLIENT_SECRET=…
//   supabase secrets set OURA_REDIRECT_URI=https://<project>.supabase.co/functions/v1/oura-auth
//   (the same URI goes in the Oura app's "Redirect URIs" list)
//   supabase functions deploy oura-auth

import { callerId, json, tooLarge } from "../_shared/auth.ts";

const TOKEN_URL = "https://api.ouraring.com/oauth/token";
const SAFE = /^[A-Za-z0-9._~-]{1,512}$/;

function env(name: string): string {
  const v = Deno.env.get(name);
  if (!v) throw new Error(`missing ${name}`);
  return v;
}

/** Only the fields the app needs, never the raw provider reply. */
function tokenReply(t: Record<string, unknown>): Response {
  const access = t.access_token, refresh = t.refresh_token, expires = t.expires_in;
  if (typeof access !== "string" || typeof expires !== "number") return json({ error: "oura_reply" }, 502);
  return json({
    access_token: access,
    refresh_token: typeof refresh === "string" ? refresh : null,
    expires_in: expires,
  });
}

async function oura(form: Record<string, string>): Promise<Response> {
  const res = await fetch(TOKEN_URL, {
    method: "POST",
    headers: {
      "Content-Type": "application/x-www-form-urlencoded",
      Authorization: "Basic " + btoa(`${env("OURA_CLIENT_ID")}:${env("OURA_CLIENT_SECRET")}`),
    },
    body: new URLSearchParams(form),
    signal: AbortSignal.timeout(10_000),
  });
  if (!res.ok) {
    // Never echo Oura's body: it can contain token details.
    return json({ error: res.status === 400 || res.status === 401 ? "oura_rejected" : "oura_unavailable" }, 502);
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
      const target = new URL("hux://oura");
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
      const code = body?.code, verifier = body?.code_verifier;
      if (typeof code !== "string" || !SAFE.test(code) || typeof verifier !== "string" || !SAFE.test(verifier)) {
        return json({ error: "bad_request" }, 400);
      }
      return await oura({
        grant_type: "authorization_code",
        code,
        code_verifier: verifier,
        redirect_uri: env("OURA_REDIRECT_URI"),
      });
    }
    if (action === "refresh") {
      const refresh = body?.refresh_token;
      if (typeof refresh !== "string" || !SAFE.test(refresh)) return json({ error: "bad_request" }, 400);
      return await oura({ grant_type: "refresh_token", refresh_token: refresh });
    }
    return json({ error: "bad_request" }, 400);
  } catch (_) {
    return json({ error: "server" }, 500);
  }
});
