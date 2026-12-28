// Sirve las fotos que se suben en la demostración, que viven en este navegador.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));
self.addEventListener('fetch', (e) => {
  if (e.request.method !== 'GET' || !e.request.url.startsWith(new URL('demo/storage/v1/object/public/percha-tiendas/', self.registration.scope).href)) return;
  e.respondWith(caches.match(e.request.url).then((r) => r ?? new Response('', { status: 404 })));
});
