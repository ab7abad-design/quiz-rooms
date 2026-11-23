// AdMob server-side verification (SSV) callback.
//
// AdMob calls this URL after a player watched a rewarded ad to the end:
//   GET /functions/v1/admob-ssv?ad_network=…&ad_unit=…&reward_amount=…
//       &reward_item=…&timestamp=…&transaction_id=…&user_id=…
//       &signature=…&key_id=…
// The query (everything before "&signature=") is signed by Google with
// ECDSA P-256 / SHA-256. We check that signature against Google's published
// keys; only then the view is recorded (public.ad_ssv_view). The app sets
// user_id to the player's id through ServerSideVerificationOptions.
//
// Deploy: supabase functions deploy admob-ssv --no-verify-jwt --use-api
// (AdMob does not send a Supabase token; the signature is the check.)

import { createClient } from "jsr:@supabase/supabase-js@2";

const KEYS_URL = "https://www.gstatic.com/admob/reward/verifier-keys.json";

type VerifierKey = { keyId: number; pem: string; base64: string };
let cachedKeys: { at: number; keys: Map<string, CryptoKey> } | null = null;

async function verifierKeys(): Promise<Map<string, CryptoKey>> {
  if (cachedKeys && Date.now() - cachedKeys.at < 6 * 60 * 60 * 1000) {
    return cachedKeys.keys;
  }
  const res = await fetch(KEYS_URL);
  if (!res.ok) throw new Error(`keys ${res.status}`);
  const body = (await res.json()) as { keys: VerifierKey[] };
  const keys = new Map<string, CryptoKey>();
  for (const k of body.keys) {
    const der = Uint8Array.from(atob(k.base64), (c) => c.charCodeAt(0));
    keys.set(
      String(k.keyId),
      await crypto.subtle.importKey(
        "spki",
        der,
        { name: "ECDSA", namedCurve: "P-256" },
        false,
        ["verify"],
      ),
    );
  }
  cachedKeys = { at: Date.now(), keys };
  return keys;
}

function base64UrlDecode(s: string): Uint8Array {
  const b64 = s.replace(/-/g, "+").replace(/_/g, "/") +
    "===".slice((s.length + 3) % 4);
  return Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
}

// Google sends an ASN.1 DER signature; WebCrypto wants raw r‖s (64 bytes).
export function derToRaw(der: Uint8Array): Uint8Array {
  if (der[0] !== 0x30) throw new Error("not a DER sequence");
  let i = 2;
  if (der[1] & 0x80) i = 2 + (der[1] & 0x7f);
  const read = () => {
    if (der[i] !== 0x02) throw new Error("not a DER integer");
    const len = der[i + 1];
    let v = der.slice(i + 2, i + 2 + len);
    i += 2 + len;
    while (v.length > 32 && v[0] === 0) v = v.slice(1);
    const out = new Uint8Array(32);
    out.set(v, 32 - v.length);
    return out;
  };
  const r = read();
  const s = read();
  const raw = new Uint8Array(64);
  raw.set(r, 0);
  raw.set(s, 32);
  return raw;
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

Deno.serve(async (req) => {
  try {
    const url = new URL(req.url);
    const query = url.search.startsWith("?") ? url.search.slice(1) : url.search;
    const at = query.indexOf("&signature=");
    if (at < 0) return new Response("missing signature", { status: 400 });
    const message = query.slice(0, at);
    const params = url.searchParams;
    const signature = params.get("signature") ?? "";
    const keyId = params.get("key_id") ?? "";

    const key = (await verifierKeys()).get(keyId);
    if (!key) return new Response("unknown key", { status: 400 });
    // A malformed signature is a refused request, not a server error.
    let raw: Uint8Array;
    try {
      raw = derToRaw(base64UrlDecode(signature));
    } catch {
      return new Response("bad signature", { status: 400 });
    }
    const ok = await crypto.subtle.verify(
      { name: "ECDSA", hash: "SHA-256" },
      key,
      raw,
      new TextEncoder().encode(message),
    );
    if (!ok) return new Response("bad signature", { status: 400 });

    const userId = params.get("user_id") ?? "";
    const txn = params.get("transaction_id") ?? "";
    // AdMob's own console check sends no user: accept it, record nothing.
    if (!UUID.test(userId) || !txn) return new Response("ok", { status: 200 });

    const db = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { persistSession: false } },
    );
    const { error } = await db.rpc("ad_ssv_view", {
      uid: userId,
      txn: `admob:${txn}`,
      unit: params.get("ad_unit"),
    });
    if (error) {
      console.error("ad_ssv_view", error.message);
      return new Response("not recorded", { status: 500 });
    }
    return new Response("ok", { status: 200 });
  } catch (e) {
    console.error("admob-ssv", e);
    return new Response("error", { status: 500 });
  }
});
