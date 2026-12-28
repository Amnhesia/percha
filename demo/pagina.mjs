// Se carga antes que la aplicación: pone el servidor de la demostración y recién entonces la abre.
// Las aplicaciones son las mismas; no saben que el servidor está en el navegador.
const AQUI = new URL('.', import.meta.url).href, BASE = AQUI.replace(/\/$/, ''), VERSION = '__VERSION__';
const red = globalThis.fetch.bind(globalThis), canal = new BroadcastChannel('percha-demo');
const SERVICIOS = /^(rest|auth|storage|functions)\/v1\//;

// ---------- Empezar de cero ----------
// Se estrena otra base en vez de borrar la que quizá usa otra pestaña.
const VUELTA = 'percha-demo-vuelta', nombre = () => `percha-${VERSION}-${localStorage.getItem(VUELTA) ?? 0}`;
if (new URLSearchParams(location.search).has('reiniciar')) {
  const antes = nombre();
  localStorage.setItem(VUELTA, String(Number(localStorage.getItem(VUELTA) ?? 0) + 1));
  localStorage.removeItem(`sb-${location.hostname.split('.')[0]}-auth-token`);
  localStorage.removeItem(`flutter.sb-${location.hostname.split('.')[0]}-auth-token`);
  history.replaceState(null, '', location.pathname + location.hash);
  canal.postMessage('reiniciar');
  setTimeout(() => { indexedDB.deleteDatabase(`/pglite/${antes}`); caches.delete(`${antes}-archivos`); }, 4000);
}
canal.onmessage = (e) => { if (e.data === 'reiniciar') location.reload(); };

// ---------- Fotos ----------
async function vigilante() {
  if (!navigator.serviceWorker) return;
  await navigator.serviceWorker.register(new URL('../sw.js', AQUI), { scope: new URL('..', AQUI).pathname });
  if (!navigator.serviceWorker.controller) await Promise.race([new Promise((r) => navigator.serviceWorker.addEventListener('controllerchange', r, { once: true })), new Promise((r) => setTimeout(r, 2500))]);
}

// ---------- Avisos en vivo (lo que hace Realtime) ----------
const oyentes = new Set();
class Enchufe extends EventTarget {
  constructor(url) {
    super(); this.url = url; this.readyState = 0; this.binaryType = 'blob'; this.protocol = ''; this.temas = new Map(); this.bufferedAmount = 0;
    setTimeout(() => { this.readyState = 1; this.dispatchEvent(new Event('open')); oyentes.add(this); }, 0);
  }
  decir(m) { if (this.readyState === 1) this.dispatchEvent(new MessageEvent('message', { data: JSON.stringify(m) })); }
  send(t) {
    if (typeof t !== 'string') return;
    const [union, ref, tema, evento, datos] = JSON.parse(t), bien = (response = {}) => setTimeout(() => this.decir([union, ref, tema, 'phx_reply', { status: 'ok', response }]), 0);
    if (evento === 'phx_join') {
      const cambios = (datos.config?.postgres_changes ?? []).map((c, i) => ({ ...c, id: i + 1 }));
      this.temas.set(tema, cambios); bien({ postgres_changes: cambios });
      setTimeout(() => this.decir([null, null, tema, 'system', { status: 'ok', extension: 'postgres_changes', channel: tema.replace('realtime:', ''), message: 'Subscribed to PostgreSQL' }]), 5);
    } else if (evento === 'phx_leave') { this.temas.delete(tema); bien(); } else if (evento === 'heartbeat') bien();
  }
  close(code = 1000, reason = '') { if (this.readyState === 3) return; this.readyState = 3; oyentes.delete(this); setTimeout(() => this.dispatchEvent(new CloseEvent('close', { code, reason, wasClean: true })), 0); }
  pedido({ type, record }) {
    for (const [tema, cambios] of this.temas) {
      const ids = cambios.filter((c) => (c.event === '*' || c.event === type) && c.table === 'pedidos' && (!c.filter || c.filter === `tienda_id=eq.${record.tienda_id}`)).map((c) => c.id);
      if (ids.length) this.decir([null, null, tema, 'postgres_changes', { ids, data: { schema: 'percha', table: 'pedidos', type, commit_timestamp: new Date().toISOString(), columns: Object.keys(record).map((name) => ({ name, type: 'text' })), record, old_record: {}, errors: null } }]);
    }
  }
}
globalThis.WebSocket = new Proxy(globalThis.WebSocket, { construct: (T, [url, p]) => String(url).replace(/^ws/, 'http').startsWith(`${BASE}/realtime/`) ? new Enchufe(String(url)) : new T(url, p) });

// ---------- Arranque ----------
const espera = document.getElementById('espera');
const nota = Object.assign(document.createElement('p'), { textContent: 'Preparando la demostración en tu navegador' });
nota.style.cssText = 'position:absolute;left:0;right:0;top:calc(50% + 52px);margin:0;padding:0 24px;text-align:center;font:500 16px/1.5 system-ui,sans-serif;color:#13211D';
const tardar = setTimeout(() => espera?.append(nota), 700);

// Las peticiones viajan enteras al servidor en segundo plano (trabajador.mjs), que quizá vive en otra pestaña.
const via = new BroadcastChannel(nombre()), pendientes = new Map();
let trabajador, lider = null, listo = false, oido = Date.now(), alListo, alFallar;
const preparado = new Promise((si, no) => { alListo = si; alFallar = no; });
via.onmessage = ({ data: m }) => {
  if (m.t === 'pide' || m.t === 'hola') return;
  oido = Date.now();
  if (m.t === 'lider') {
    if (m.listo && (!listo || m.quien !== lider)) for (const p of pendientes.values()) via.postMessage(p.mensaje);
    lider = m.quien; listo = m.listo; if (listo) alListo();
  } else if (m.t === 'da') { pendientes.get(m.id)?.responder(new Response(m.cuerpo, { status: m.status, headers: m.cabeceras })); pendientes.delete(m.id); }
  else if (m.t === 'pedido') for (const o of oyentes) o.pedido(m);
  else if (m.t === 'falla') alFallar(new Error('El servidor de la demostración no pudo abrir'));
};
function contratar() {
  trabajador = new Worker(new URL(`./trabajador.js?base=${nombre()}`, import.meta.url), { type: 'module' });
  trabajador.onmessage = ({ data }) => { if (data === 'relevado') contratar(); };
  trabajador.onerror = (e) => alFallar(e);
}
/** Si quien atiende no da señales (el celular durmió esa pestaña), esta toma el turno. */
setInterval(() => {
  if (document.visibilityState !== 'visible' || (listo && !pendientes.size)) { oido = Date.now(); return; }
  if (Date.now() - oido > (listo ? 8000 : 25_000)) { oido = Date.now(); listo = false; trabajador.postMessage('tomar'); } else via.postMessage({ t: 'hola' });
}, 1000);
async function pedir(req, ruta) {
  const mensaje = { t: 'pide', id: crypto.randomUUID(), ruta, metodo: req.method, cabeceras: [...req.headers], cuerpo: /^(GET|HEAD)$/.test(req.method) ? null : await req.arrayBuffer() };
  return new Promise((responder) => { pendientes.set(mensaje.id, { mensaje, responder }); oido = Date.now(); if (listo) via.postMessage(mensaje); });
}

try {
  contratar(); via.postMessage({ t: 'hola' });
  await Promise.all([preparado, vigilante().catch((e) => console.warn('imágenes', e))]);
  globalThis.fetch = async (a, b) => {
    const url = String(a instanceof Request ? a.url : a), ruta = url.startsWith(AQUI) ? url.slice(AQUI.length) : '';
    return SERVICIOS.test(ruta) ? pedir(new Request(a, b), ruta) : red(a, b);
  };
  // Descargar el XML o la constancia abre una dirección del servidor: aquí se arma el archivo y se descarga.
  const abrir = globalThis.open.bind(globalThis);
  globalThis.open = (url, ...resto) => {
    const ruta = String(url).startsWith(`${AQUI}functions/v1/`) ? String(url).slice(AQUI.length) : null;
    if (!ruta) return abrir(url, ...resto);
    pedir(new Request(url), ruta).then(async (r) => {
      if (!r.ok) return alert((await r.json()).error);
      const l = Object.assign(document.createElement('a'), { href: URL.createObjectURL(await r.blob()), download: /filename="([^"]+)"/.exec(r.headers.get('content-disposition') ?? '')?.[1] ?? 'archivo' });
      l.click(); setTimeout(() => URL.revokeObjectURL(l.href), 10_000);
    });
    return null;
  };
  clearTimeout(tardar);
  document.body.append(Object.assign(document.createElement('script'), { src: 'flutter_bootstrap.js' }));
} catch (e) {
  console.error(e); clearTimeout(tardar);
  nota.textContent = 'Este navegador no pudo abrir la demostración. Prueba con Chrome, Edge o Safari actualizado, sin modo privado.';
  espera?.append(nota);
}
