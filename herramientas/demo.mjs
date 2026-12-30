// Convierte el sitio ya compilado (sitio/gestion y sitio/tienda) en una demostración que funciona sin servidor.
//   node herramientas/demo.mjs sitio
import { PGlite } from '@electric-sql/pglite';
import { unaccent } from '@electric-sql/pglite/contrib/unaccent';
import { build } from 'esbuild';
import fs from 'node:fs';
import path from 'node:path';
import { crearServidor, extraer, instalar } from '../demo/nucleo.mjs';
import { deno, esquema, RAIZ } from './demo-piezas.mjs';

const sitio = path.resolve(process.argv[2] ?? 'sitio'), destino = path.join(sitio, 'demo'), en = (...x) => path.join(RAIZ, ...x);
fs.rmSync(destino, { recursive: true, force: true }); fs.mkdirSync(destino, { recursive: true });

// 1. Programas. La edición da nombre a la base de cada navegador: mientras no cambie, se conserva lo que alguien probó y solo
// se le suman las migraciones nuevas. Cámbiala si cambia la tienda de muestra o una migración ya publicada.
const EDICION = '4', partes = esquema();
const comun = { bundle: true, format: 'esm', platform: 'browser', target: 'es2022', minify: true, logLevel: 'error', plugins: [deno], external: ['node:*'] };
await Promise.all([['pagina', 'demo'], ['trabajador', 'trabajador'], ['funciones', 'funciones']].map(([de, a]) => build({ ...comun, entryPoints: [en('demo', `${de}.mjs`)], outfile: path.join(destino, `${a}.js`) })));
fs.writeFileSync(path.join(destino, 'demo.js'), fs.readFileSync(path.join(destino, 'demo.js'), 'utf8').replace('__VERSION__', EDICION));
const pglite = en('node_modules/@electric-sql/pglite/dist');
for (const f of ['pglite.wasm', 'pglite.data', 'initdb.wasm', 'unaccent.tar.gz']) fs.copyFileSync(path.join(pglite, f), path.join(destino, f));
fs.copyFileSync(en('demo/sw.js'), path.join(sitio, 'sw.js'));

// 2. Datos de muestra: los crea el mismo script que prepara la nube, sobre una base en memoria.
const base = 'http://localhost/demo', pg = await PGlite.create({ extensions: { unaccent } }), red = globalThis.fetch;
await instalar(pg, partes);
globalThis.PERCHA_DEMO = { SUPABASE_URL: base, SUPABASE_ANON_KEY: 'demo', SUPABASE_SERVICE_ROLE_KEY: 'demo-servicio' };
const funciones = async () => (await import(path.join(destino, 'funciones.js'))).default;
const atender = crearServidor({ pg, funciones, archivos: { guardar: async () => {}, leer: async () => null, borrar: async () => {} } });
globalThis.fetch = async (a, b) => { const r = a instanceof Request && !b ? a : new Request(a, b); return r.url.startsWith(base) ? atender(r, r.url.slice(base.length + 1)) : red(r); };
Object.assign(process.env, { SUPABASE_URL: base, SUPABASE_ANON_KEY: 'demo', SUPABASE_SERVICE_ROLE_KEY: 'demo-servicio', ADMIN_CORREO: 'plataforma@percha.demo', ADMIN_CLAVE: 'percha-demo', DUENO_CORREO: 'retama@percha.demo', DUENO_CLAVE: 'percha-demo' });
process.argv.push('--muestra');
await import('./preparar.mjs');
// Unas agencias de Shalom para elegir: su web no deja leer la lista desde otro navegador.
await pg.query('insert into percha.agencias select * from jsonb_populate_recordset(null::percha.agencias, $1::jsonb)', [fs.readFileSync(en('demo/agencias.json'), 'utf8')]);
// Un pedido esperando, para que haya algo que atender desde el primer minuto.
const publico = async (f, datos) => { const r = await fetch(`${base}/rest/v1/rpc/${f}`, { method: 'POST', headers: { apikey: 'demo', 'Content-Profile': 'percha' }, body: JSON.stringify(datos) }), j = await r.json(); if (!r.ok) throw new Error(`${f}: ${j.message}`); return j; };
const web = await publico('tienda_publica', { p_clave: 'retama' }), prenda = web.prendas.find((p) => p.variantes.some((v) => v.stock > 1));
await publico('crear_pedido', { p_clave: 'retama', p_datos: { nombre: 'Lucía Prueba', telefono: '900000000', entrega: 'recojo', metodo_pago: 'yape', acepta: true, tipo_doc: '1', num_doc: '00000000' }, p_items: [{ variante_id: prenda.variantes.find((v) => v.stock > 1).id, cantidad: 1 }] });
fs.writeFileSync(path.join(destino, 'esquema.json'), JSON.stringify({ ...partes, semilla: await extraer(pg) }));

// 3. Las páginas cargan primero la demostración, y ella abre la aplicación.
const cambiar = (archivo, pares) => { let t = fs.readFileSync(archivo, 'utf8'); for (const [a, b] of pares) { if (!t.includes(a)) throw new Error(`${archivo}: no está ${a}`); t = t.replace(a, b); } fs.writeFileSync(archivo, t); };
for (const app of ['gestion', 'tienda']) cambiar(path.join(sitio, app, 'index.html'), [
  ['<script src="flutter_bootstrap.js" async></script>', '<script type="module" src="../demo/demo.js"></script>'],
  ['<meta charset="UTF-8">', '<meta charset="UTF-8">\n  <meta name="robots" content="noindex">'],
]);
// El trabajador de servicio de Flutter (ya en desuso) recargaría la página y le quitaría el sitio a sw.js.
for (const app of ['gestion', 'tienda']) {
  const f = path.join(sitio, app, 'flutter_bootstrap.js'), t = fs.readFileSync(f, 'utf8'), n = t.replace(/_flutter\.loader\.load\(\{\s*serviceWorkerSettings:[\s\S]*?\}\s*\}\);/, '_flutter.loader.load();');
  if (/_flutter\.loader\.load\(\{[^)]*serviceWorkerSettings/.test(n)) throw new Error('No se pudo quitar el trabajador de servicio de Flutter');
  fs.writeFileSync(f, n);
}
cambiar(path.join(sitio, 'index.html'), [['<!-- demostración -->', fs.readFileSync(en('demo/portada.html'), 'utf8').trim()]]);
console.log(`Demostración ${EDICION} lista en ${path.relative(process.cwd(), destino)}`);
process.exit(0);
