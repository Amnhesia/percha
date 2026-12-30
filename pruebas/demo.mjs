// Recorre pruebas/flujo.mjs completo sobre el servidor de la demostración (sin red ni Supabase).
//   node pruebas/demo.mjs
import { PGlite } from '@electric-sql/pglite';
import { unaccent } from '@electric-sql/pglite/contrib/unaccent';
import { build } from 'esbuild';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { crearServidor, instalar } from '../demo/nucleo.mjs';
import { sunatSimulada } from '../demo/sunat.mjs';
import { rastreoFalso } from './rastreo_falso.mjs';
import { deno, esquema, RAIZ } from '../herramientas/demo-piezas.mjs';

const URL_ = 'http://localhost/demo', red = globalThis.fetch;
Object.assign(process.env, { SUPABASE_URL: URL_, ANON: 'demo', SERVICE: 'demo-servicio', DNI_SIMULADO: 'si' });
globalThis.PERCHA_DEMO = { SUPABASE_URL: URL_, SUPABASE_ANON_KEY: 'demo', SUPABASE_SERVICE_ROLE_KEY: 'demo-servicio', PERCHA_DATOS_ORG_PE: 'true' };

const pg = await PGlite.create({ extensions: { unaccent } });
await instalar(pg, esquema());
const carpeta = fs.mkdtempSync(path.join(os.tmpdir(), 'percha-')), salida = path.join(carpeta, 'funciones.mjs');
await build({ entryPoints: [path.join(RAIZ, 'demo/funciones.mjs')], bundle: true, format: 'esm', platform: 'node', outfile: salida, banner: { js: "import { createRequire as crear } from 'node:module'; const require = crear(import.meta.url);" }, plugins: [deno], logLevel: 'error' });
const funciones = (await import(pathToFileURL(salida))).default, disco = new Map();
fs.rmSync(carpeta, { recursive: true });
const atender = crearServidor({ pg, funciones: async () => funciones, archivos: { guardar: async (r, b) => { disco.set(r, b); }, leer: async (r) => disco.get(r), borrar: async (r) => { disco.delete(r); } } });

globalThis.fetch = async (a, b) => {
  const r = a instanceof Request && !b ? a : new Request(a, b);
  if (r.url.startsWith(URL_ + '/')) return atender(r, r.url.slice(URL_.length + 1));
  if (r.url.startsWith('https://api.17track.net/')) return rastreoFalso(r.url, r.headers.get('17token'), await r.text());
  if (r.url.startsWith('https://api.datos.org.pe/')) { const dni = r.url.split('/').pop(); return Response.json({ dni, nombres: ['', 'UNO', 'DOS', 'TRES'][Number(dni)], apellido_paterno: 'PRUEBA', apellido_materno: '&Ntilde;AHUI' }); }
  if (/sunat\.gob\.pe/.test(r.url)) return sunatSimulada(r.url, await r.text());
  return red(r);
};
await import('./flujo.mjs');
