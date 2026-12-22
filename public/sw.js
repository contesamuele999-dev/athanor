/* Guscio dell'app disponibile offline. I dati (Supabase) non passano mai dalla cache. */
const CACHE = "athanor-v1";
const SHELL = ["./", "manifest.webmanifest", "icons/icon-192.png"];

self.addEventListener("install", e => {
  self.skipWaiting();
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(SHELL)));
});
self.addEventListener("activate", e => e.waitUntil(
  caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim())
));
self.addEventListener("fetch", e => {
  const url = new URL(e.request.url);
  const ours = url.origin === location.origin;
  if (e.request.method !== "GET" || !(ours || url.hostname === "cdn.jsdelivr.net")) return;
  // la pagina si salva senza query: il ritorno dal login porta un codice nell'indirizzo
  const key = e.request.mode === "navigate" ? "./" : e.request;
  const net = fetch(e.request).then(r => {
    if (r.ok || r.type === "opaque") { const copy = r.clone(); e.waitUntil(caches.open(CACHE).then(c => c.put(key, copy))); }
    return r;
  });
  // rete prima, così gli aggiornamenti arrivano subito; cache se manca la connessione
  e.respondWith(net.catch(async () => (await caches.match(key)) || Response.error()));
});

/* Modalità facilitata: mostra il promemoria; al tocco apre gli esercizi. */
self.addEventListener("push", e => {
  const { title = "Athanor", body } = e.data?.json() || {};
  // stesso tag: un promemoria nuovo sostituisce quello non ancora letto
  e.waitUntil(self.registration.showNotification(title, {
    body: body || "È un buon momento per farlo.", icon: "icons/icon-192.png", tag: "esercizio", renotify: true }));
});
self.addEventListener("notificationclick", e => {
  e.notification.close();
  e.waitUntil(self.clients.matchAll({ type: "window" }).then(async ([c]) => {
    if (!c) return self.clients.openWindow("./#esercizi");
    await c.focus();
    c.postMessage("esercizi");
  }));
});
