// Para abrir la gestión sin internet. Con internet siempre se usa lo último: la copia solo se usa si la red no responde.
// 'no-cache' pregunta si el archivo cambió: si no, el navegador puede dar hasta 10 minutos el que ya tenía.
const APP = 'percha-app', FOTOS = 'percha-fotos', TOPE = 500;
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));

const guardar = async (pedido, r) => {
  if (!r.ok) return;
  const c = await caches.open(APP); await c.put(pedido, r);
  for (const k of await c.keys(pedido, { ignoreSearch: true })) if (k.url !== pedido.url) await c.delete(k);          // la versión anterior (?v=)
};
async function primeroRed(e) {
  const pedido = e.request, red = fetch(pedido, { cache: 'no-cache' }).then((r) => { e.waitUntil(guardar(pedido, r.clone()).catch(() => {})); return r; });
  e.waitUntil(red.catch(() => {}));          // aunque la red tarde y se use la copia, la próxima vez ya estará lo nuevo
  const copia = async () => { const c = await caches.open(APP); return (await c.match(pedido)) ?? c.match(pedido, { ignoreSearch: true }); };
  try {
    return await Promise.race([red, new Promise((_, no) => setTimeout(no, 6000)).then(() => { throw new Error('lento'); })]);
  } catch (_) { return (await copia()) ?? red; }          // red lenta y sin copia: se espera lo que haga falta
}
async function primeroCopia(pedido) {
  const c = await caches.open(FOTOS), hay = await c.match(pedido); if (hay) return hay;
  const r = await fetch(pedido); if (!r.ok) return r;
  await c.put(pedido, r.clone()); const k = await c.keys(); for (const viejo of k.slice(0, Math.max(0, k.length - TOPE))) c.delete(viejo);
  return r;
}
self.addEventListener('message', (e) => e.waitUntil((async () => {
  const c = await caches.open(APP);
  for (const u of Array.isArray(e.data) ? e.data : []) if (String(u).startsWith(self.registration.scope) && !(await c.match(u))) { try { await guardar(new Request(u), await fetch(u)); } catch (_) { /* se guarda la próxima vez */ } }
})()));
self.addEventListener('fetch', (e) => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET') return;
  if (u.pathname.includes('/storage/v1/object/public/percha-tiendas/')) return e.respondWith(primeroCopia(e.request));
  if (u.origin === location.origin && u.href.startsWith(self.registration.scope)) e.respondWith(primeroRed(e));
});
