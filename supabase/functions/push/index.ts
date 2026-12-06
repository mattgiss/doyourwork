// DOYOURWORK `push` Edge Function (docs/design/approval-push.md).
//
// A phone that sends a chore for approval, or approves or turns one down, calls this with its own
// sign-in and a notification sealed with the family key. This asks the database which of the
// family's other phones should get it (`push_targets`, which checks the caller is in the family
// and keeps count), then hands the sealed blob to Apple or Google unopened. It can't read it.
//
// Secrets (Edge Functions -> Secrets):
//   APNS_KEY_P8        the .p8 key from Apple (Certificates, Identifiers & Profiles -> Keys), whole file
//   APNS_KEY_ID        that key's id
//   APNS_TEAM_ID       the Apple team id
//   APNS_TOPIC         the iOS app's bundle id
//   FCM_SERVICE_ACCOUNT  the Firebase service account's JSON key, whole file
// SUPABASE_URL is there already.
//
// "Verify JWT" can be off: nothing happens unless `push_targets`, called with the caller's own
// sign-in, says they're in the family.

type Body = { household: string; tags: string[]; sealed: string; kind: "alert" | "badge"; thread?: string };
type Target = { platform: "apns" | "fcm"; token: string; sandbox: boolean };

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method !== "POST") return json(405, { error: "POST only" });
  const auth = req.headers.get("authorization") ?? "";
  if (!auth.startsWith("Bearer ")) return json(401, { error: "sign in first" });

  let body: Body;
  try { body = await req.json(); } catch { return json(400, { error: "bad json" }); }
  const uuid = /^[0-9a-f-]{36}$/;
  if (!uuid.test(body.household ?? "") || !Array.isArray(body.tags) || body.tags.length < 1 || body.tags.length > 8 ||
      body.tags.some((t) => typeof t !== "string" || t.length > 64) || typeof body.sealed !== "string" ||
      body.sealed.length > 2800 || (body.kind !== "alert" && body.kind !== "badge") ||
      (body.thread !== undefined && (typeof body.thread !== "string" || body.thread.length > 64))) {
    return json(400, { error: "bad request" });
  }

  // As the caller: only a member gets an answer, and each call counts toward the household's limit.
  // The project's public key, the same one the apps carry (it only identifies the project).
  const url = Deno.env.get("SUPABASE_URL")!;
  const anon = Deno.env.get("SUPABASE_ANON_KEY") || "sb_publishable_prXq51_BMc8lnG4BY5vXmA_xJysoZxa";
  const rpc = (name: string, args: unknown) => fetch(`${url}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: { apikey: anon, authorization: auth, "content-type": "application/json" },
    body: JSON.stringify(args),
  });
  const res = await rpc("push_targets", { p_household: body.household, p_tags: body.tags });
  if (!res.ok) return json(res.status === 401 ? 401 : res.status === 400 ? 429 : 403, { error: await res.text() });
  const targets: Target[] = await res.json();

  const results = await Promise.all(targets.map(async (t) => {
    try {
      const gone = t.platform === "apns" ? await sendApns(t, body) : await sendFcm(t, body);
      if (gone) await rpc("drop_push_token", { p_household: body.household, p_token: t.token });
      return gone ? "gone" : "sent";
    } catch (e) {
      console.error(t.platform, String(e));
      return "failed";
    }
  }));
  return json(200, { sent: results.filter((r) => r === "sent").length, gone: results.filter((r) => r === "gone").length,
                     failed: results.filter((r) => r === "failed").length });
});

// ---------------------------------------------------------------------------------------------
// Apple

let apnsJwt: { token: string; at: number } | null = null;

async function apnsToken(): Promise<string> {
  // Apple wants a new one at most every 20 minutes and at least every hour.
  if (apnsJwt && Date.now() - apnsJwt.at < 40 * 60_000) return apnsJwt.token;
  const pem = Deno.env.get("APNS_KEY_P8")!;
  const der = base64Decode(pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, ""));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const now = Math.floor(Date.now() / 1000);
  const token = await signJwt({ alg: "ES256", kid: Deno.env.get("APNS_KEY_ID")! }, { iss: Deno.env.get("APNS_TEAM_ID")!, iat: now },
    (data) => crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, data));
  apnsJwt = { token, at: Date.now() };
  return token;
}

/** True if Apple says the token is no good any more. */
async function sendApns(t: Target, b: Body): Promise<boolean> {
  const alert = b.kind === "alert";
  // What shows if the phone can't open the sealed words in time: plain, and says nothing about the family.
  const payload = alert
    ? { aps: { alert: { title: "DOYOURWORK", body: "Something new is waiting." }, sound: "default", "mutable-content": 1,
               ...(b.thread ? { "thread-id": b.thread } : {}) }, m: b.sealed }
    : { aps: { "content-available": 1 }, m: b.sealed };
  const host = t.sandbox ? "api.sandbox.push.apple.com" : "api.push.apple.com";
  const res = await fetch(`https://${host}/3/device/${t.token}`, {
    method: "POST",
    headers: {
      authorization: `bearer ${await apnsToken()}`,
      "apns-topic": Deno.env.get("APNS_TOPIC")!,
      "apns-push-type": alert ? "alert" : "background",
      "apns-priority": alert ? "10" : "5",
      "apns-expiration": String(Math.floor(Date.now() / 1000) + 24 * 3600),
      "content-type": "application/json",
    },
    body: JSON.stringify(payload),
  });
  if (res.ok) return false;
  const reason = await res.text();
  if (res.status === 410 || /BadDeviceToken|Unregistered|DeviceTokenNotForTopic/.test(reason)) return true;
  throw new Error(`apns ${res.status} ${reason}`);
}

// ---------------------------------------------------------------------------------------------
// Google

let fcmAuth: { token: string; until: number; project: string } | null = null;

async function fcmAccess(): Promise<{ token: string; project: string }> {
  if (fcmAuth && Date.now() < fcmAuth.until) return fcmAuth;
  const sa = JSON.parse(Deno.env.get("FCM_SERVICE_ACCOUNT")!);
  const der = base64Decode(sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, ""));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const now = Math.floor(Date.now() / 1000);
  const assertion = await signJwt({ alg: "RS256", typ: "JWT" }, {
    iss: sa.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token", iat: now, exp: now + 3600,
  }, (data) => crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, data));
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }),
  });
  if (!res.ok) throw new Error(`google auth ${res.status} ${await res.text()}`);
  const out = await res.json();
  fcmAuth = { token: out.access_token, until: Date.now() + (out.expires_in - 300) * 1000, project: sa.project_id };
  return fcmAuth;
}

/** True if Google says the token is no good any more. */
async function sendFcm(t: Target, b: Body): Promise<boolean> {
  const { token, project } = await fcmAccess();
  // A data message only: the app opens it and decides what to show.
  const message = { token: t.token, data: { m: b.sealed, k: b.kind },
                    android: { priority: b.kind === "alert" ? "HIGH" : "NORMAL", ttl: "86400s" } };
  const res = await fetch(`https://fcm.googleapis.com/v1/projects/${project}/messages:send`, {
    method: "POST",
    headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
    body: JSON.stringify({ message }),
  });
  if (res.ok) return false;
  const reason = await res.text();
  if (res.status === 404 || /UNREGISTERED|not a valid FCM registration token/.test(reason)) return true;
  throw new Error(`fcm ${res.status} ${reason}`);
}

// ---------------------------------------------------------------------------------------------
// Helpers

async function signJwt(header: object, claims: object, sign: (data: Uint8Array) => Promise<ArrayBuffer>): Promise<string> {
  const enc = (o: object) => base64url(new TextEncoder().encode(JSON.stringify(o)));
  const input = `${enc(header)}.${enc(claims)}`;
  const sig = new Uint8Array(await sign(new TextEncoder().encode(input)));
  return `${input}.${base64url(sig)}`;
}

function base64url(bytes: Uint8Array): string {
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function base64Decode(s: string): Uint8Array {
  const bin = atob(s);
  return Uint8Array.from(bin, (c) => c.charCodeAt(0));
}
