// El servidor de la demostración, en segundo plano para no frenar la pantalla.
// Cada pestaña abre uno, pero solo atiende el que tiene el turno (un candado del navegador). Los demás esperan:
// si esa pestaña se cierra, el siguiente abre la misma base y sigue.
import { PGlite } from '@electric-sql/pglite';
import { actualizar, anotar, crearServidor, instalar } from './nucleo.mjs';
import { sunatSimulada } from './sunat.mjs';

const AQUI = new URL('.', import.meta.url).href, BASE = AQUI.replace(/\/$/, ''), NOMBRE = new URLSearchParams(location.search).get('base');
const SERVICIOS = /^(rest|auth|storage|functions)\/v1\//;
const canal = new BroadcastChannel(NOMBRE), red = globalThis.fetch.bind(globalThis);

// Las fotos y los XML quedan en la caché del navegador; sw.js sirve las fotos como imágenes.
const dir = (r) => `${AQUI}storage/v1/object/public/${r.split('/').map(encodeURIComponent).join('/')}`, cajon = () => caches.open(`${NOMBRE}-archivos`);
const archivos = {
  guardar: async (r, b) => (await cajon()).put(dir(r), new Response(b, { headers: { 'Content-Type': b.type } })),
  leer: async (r) => (await (await cajon()).match(dir(r)))?.blob(),
  borrar: async (r) => { await (await cajon()).delete(dir(r)); },
};

const esquema = async () => (await red(new URL('./esquema.json', import.meta.url), { cache: 'no-cache' })).json();
async function abrirBase() {
  const unaccent = { name: 'unaccent', setup: async (_, emscriptenOpts) => ({ emscriptenOpts, bundlePath: new URL('./unaccent.tar.gz', import.meta.url) }) };
  let pg;            // sin relaxedDurability: guardar mientras Postgres sigue escribiendo a veces falla
  try { pg = await PGlite.create({ dataDir: `idb://${NOMBRE}`, extensions: { unaccent } }); }
  catch (e) { console.warn('Sin espacio para guardar: la demostración durará mientras la página esté abierta', e); pg = await PGlite.create({ extensions: { unaccent } }); }
  // La marca se pone al final: si alguien cerró la página a medio instalar, se empieza otra vez.
  if (!(await pg.query(`select to_regclass('public.demo_lista') is not null si`)).rows[0].si) {
    await pg.exec(`drop schema if exists percha, percha_privado, extensions, auth, storage, vault, net, cron cascade; drop publication if exists supabase_realtime; drop schema public cascade; create schema public;
      do $$ declare r text; begin foreach r in array array['anon', 'authenticated', 'service_role'] loop if exists (select 1 from pg_roles where rolname = r) then execute format('drop owned by %I', r); execute format('drop role %I', r); end if; end loop; end $$;`);
    const partes = await esquema();
    await instalar(pg, partes);
    await pg.exec('create table public.demo_lista (migracion text); revoke all on public.demo_lista from anon, authenticated');
    await anotar(pg, partes.migraciones);
    await pg.syncToFs();
  } else await actualizar(pg, await esquema());
  return pg;
}

async function atenderTodos() {
  const quien = crypto.randomUUID(); let atender = null;
  const aviso = () => canal.postMessage({ t: 'lider', quien, listo: !!atender });
  canal.onmessage = async ({ data: m }) => {
    if (m.t === 'hola') return aviso();
    if (m.t !== 'pide' || !atender) return;      // al quedar listo se avisa y las pestañas vuelven a pedir
    const conCuerpo = m.cuerpo && !/^(GET|HEAD)$/.test(m.metodo), r = await atender(new Request(AQUI + m.ruta, { method: m.metodo, headers: m.cabeceras, body: conCuerpo ? m.cuerpo : undefined }), m.ruta);
    canal.postMessage({ t: 'da', id: m.id, status: r.status, cabeceras: [...r.headers], cuerpo: r.status === 204 ? null : await r.arrayBuffer() });
  };
  aviso();
  const pg = await abrirBase(); let f;
  const servidor = crearServidor({ pg, archivos, funciones: () => f ??= (globalThis.PERCHA_DEMO = { SUPABASE_URL: BASE, SUPABASE_ANON_KEY: 'demo', SUPABASE_SERVICE_ROLE_KEY: 'demo-servicio', PERCHA_DATOS_ORG_PE: 'false' }, import(new URL('./funciones.js', import.meta.url).href).then((m) => m.default)) });
  // Las funciones llaman a su propio servidor y a SUNAT: las dos cosas se resuelven aquí.
  globalThis.fetch = async (a, b) => {
    const url = String(a instanceof Request ? a.url : a), ruta = url.startsWith(AQUI) ? url.slice(AQUI.length) : '';
    if (SERVICIOS.test(ruta)) return servidor(new Request(a, b), ruta);
    if (/^https:\/\/[\w-]+\.sunat\.gob\.pe\//.test(url)) return sunatSimulada(url, await new Request(a, b).text());
    return red(a, b);
  };
  await pg.listen('demo_pedidos', (t) => canal.postMessage({ t: 'pedido', ...JSON.parse(t) }));
  // En el servidor de verdad lo hace la base cada 2 minutos: reintenta lo que no salió.
  setInterval(() => servidor(new Request(`${BASE}/functions/v1/percha-sunat`, { method: 'POST', headers: { 'Content-Type': 'application/json', apikey: 'demo' }, body: '{"accion":"cola"}' }), 'functions/v1/percha-sunat').catch(() => {}), 120_000);
  atender = servidor; aviso();
}

function turno(robar) {
  navigator.locks.request(NOMBRE, robar ? { steal: true } : {}, async () => {
    try { await atenderTodos(); } catch (e) { console.error(e); canal.postMessage({ t: 'falla' }); return; }
    await new Promise(() => {});
  }).catch(() => { canal.close(); postMessage('relevado'); self.close(); });   // otra pestaña tomó el turno
}
onmessage = ({ data }) => { if (data === 'tomar') turno(true); };
turno(false);
