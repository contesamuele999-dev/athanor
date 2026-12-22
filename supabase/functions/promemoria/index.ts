// Modalità facilitata: spedisce i promemoria scelti da due_reminders(). La chiama il cron (schema v6).
import { createClient } from "npm:@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";

const url = Deno.env.get("SUPABASE_URL")!;
const key = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") || "{}").default || Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const sb = createClient(url, key, { auth: { persistSession: false } });

// deno-lint-ignore no-explicit-any
async function q(p: PromiseLike<{ data: any; error: any }>) {
  const { data, error } = await p;
  if (error) throw error;
  return data;
}
const config = () => q(sb.from("push_config").select("*").single());

Deno.serve(async (req) => {
  let c = await config();
  if (req.headers.get("x-cron-secret") !== c.cron_secret) return new Response("Non autorizzato", { status: 401 });

  if (!c.public_key) { // primo avvio: "is null" evita che due avvii insieme si sovrascrivano
    const k = webpush.generateVAPIDKeys();
    await q(sb.from("push_config").update({ public_key: k.publicKey, private_key: k.privateKey }).is("public_key", null));
    c = await config();
  }

  const due = await q(sb.rpc("due_reminders"));
  // deno-lint-ignore no-explicit-any
  const results = await Promise.allSettled(due.map(async (d: any) => {
    const r = webpush.generateRequestDetails(
      { endpoint: d.endpoint, keys: { p256dh: d.p256dh, auth: d.auth } },
      JSON.stringify({ title: d.title, body: d.body }),
      // dopo un'ora un promemoria non consegnato non serve più
      { TTL: 3600, vapidDetails: { subject: url, publicKey: c.public_key, privateKey: c.private_key } },
    );
    const res = await fetch(r.endpoint, { method: r.method, headers: r.headers as HeadersInit, body: r.body, signal: AbortSignal.timeout(10000) });
    if (res.status === 404 || res.status === 410) await q(sb.from("push_subscriptions").delete().eq("endpoint", d.endpoint)); // dispositivo non più iscritto
    else if (!res.ok) throw new Error(`${res.status} ${await res.text()}`);
  }));
  for (const r of results) if (r.status === "rejected") console.error(r.reason);
  return Response.json({ inviati: results.filter((r) => r.status === "fulfilled").length, errori: results.filter((r) => r.status === "rejected").length });
});
