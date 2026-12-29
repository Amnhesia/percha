// Para abrir la gestión sin internet. Con internet siempre se usa lo último: la copia solo se usa si la red no responde.
const APP = 'percha-app', FOTOS = 'percha-fotos', TOPE = 500;
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));

const guardar = async (c, pedido, r) => { if (r.ok) (await caches.open(c)).put(pedido, r.clone()); return r; };
async function primeroRed(pedido) {
  const copia = () => caches.match(pedido, { cacheName: APP, ignoreSearch: true });
  try {
    return await Promise.race([fetch(pedido).then((r) => guardar(APP, pedido, r)), new Promise((_, no) => setTimeout(no, 6000)).then(() => { throw new Error('lento'); })]);
  } catch (e) { return (await copia()) ?? fetch(pedido); }          // red lenta y sin copia: se espera lo que haga falta
}
async function primeroCopia(pedido) {
  const c = await caches.open(FOTOS), hay = await c.match(pedido); if (hay) return hay;
  const r = await fetch(pedido); if (!r.ok) return r;
  await c.put(pedido, r.clone()); const k = await c.keys(); for (const viejo of k.slice(0, Math.max(0, k.length - TOPE))) c.delete(viejo);
  return r;
}
self.addEventListener('message', (e) => e.waitUntil((async () => {
  const c = await caches.open(APP);
  for (const u of Array.isArray(e.data) ? e.data : []) if (String(u).startsWith(self.registration.scope) && !(await c.match(u))) { try { const r = await fetch(u); if (r.ok) await c.put(u, r); } catch (_) { /* se guarda la próxima vez */ } }
})()));
self.addEventListener('fetch', (e) => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET') return;
  if (u.pathname.includes('/storage/v1/object/public/percha-tiendas/')) return e.respondWith(primeroCopia(e.request));
  if (u.origin === location.origin && u.href.startsWith(self.registration.scope)) e.respondWith(primeroRed(e.request));
});
