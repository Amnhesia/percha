// Piezas que comparten la construcción de la demostración y su prueba.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const RAIZ = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const leer = (r) => fs.readFileSync(path.join(RAIZ, r), 'utf8');
export const esquema = () => ({ base: leer('demo/base.sql'), migraciones: fs.readdirSync(path.join(RAIZ, 'supabase/migrations')).filter((f) => f.endsWith('.sql')).sort().map((f) => ({ nombre: f.split('_')[0], sql: leer('supabase/migrations/' + f) })) });

/** Las funciones importan "npm:paquete@versión", al estilo de Deno. */
export const deno = { name: 'deno', setup(b) {
  b.onResolve({ filter: /^npm:/ }, (a) => b.resolve(a.path.replace(/^npm:((?:@[^/]+\/)?[^@/]+)@[^/]+/, '$1'), { resolveDir: RAIZ, kind: 'import-statement' }));
} };
