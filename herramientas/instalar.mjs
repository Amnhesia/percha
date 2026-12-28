// Instala o actualiza Percha en un proyecto de Supabase que comparte con otro sistema (ROM Systems), sin tocarlo.
//
//   SUPABASE_ACCESS_TOKEN=… PROYECTO=referencia node herramientas/instalar.mjs             solo revisa y dice qué haría
//   SUPABASE_ACCESS_TOKEN=… PROYECTO=referencia node herramientas/instalar.mjs --aplicar   base, esquema en la API y funciones
//
// - No usa el historial de migraciones de Supabase: ahí van las del otro sistema, y mezclarlas haría fallar su "db push".
//   Las de Percha se anotan en percha_privado.migraciones.
// - Cada migración va en una transacción que compara, antes y después, una huella de todo lo que no es de Percha
//   (tablas, funciones, permisos, reglas, tareas, almacenes). Si algo ajeno cambia, se deshace sola.
// - Si otra operación tiene ocupada una tabla, se rinde a los 4 segundos en vez de hacer esperar al otro sistema.
//
// Para probarlo en local: PERCHA_PSQL="docker exec -i supabase_db_percha psql -U postgres -d postgres"
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync, spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const RAIZ = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..'), { PERCHA_PSQL: PSQL, SUPABASE_ACCESS_TOKEN: LLAVE, PROYECTO } = process.env;
const aplicar = process.argv.includes('--aplicar'), API = process.env.SUPABASE_API ?? 'https://api.supabase.com';
if (!PSQL && !(LLAVE && /^[a-z]{20}$/.test(PROYECTO ?? ''))) { console.error('Faltan SUPABASE_ACCESS_TOKEN y PROYECTO (la referencia de 20 letras del proyecto)'); process.exit(1); }

async function api(metodo, ruta, cuerpo) {
  const r = await fetch(`${API}/v1/projects/${PROYECTO}/${ruta}`, { method: metodo, headers: { Authorization: `Bearer ${LLAVE}`, 'Content-Type': 'application/json' }, body: cuerpo && JSON.stringify(cuerpo) });
  const t = await r.text(); let j; try { j = JSON.parse(t); } catch { j = t; }
  if (!r.ok) throw new Error(`Supabase respondió ${r.status}: ${j?.message ?? t.slice(0, 400)}`);
  return j;
}
/** Ejecuta SQL. Con `leer`, la consulta debe devolver una fila con una columna json llamada j. */
async function sql(texto, leer = false) {
  if (PSQL) {
    const [cmd, ...args] = PSQL.split(' '), r = spawnSync(cmd, [...args, '-X', '-q', '-At', '-v', 'ON_ERROR_STOP=1'], { input: texto, encoding: 'utf8', maxBuffer: 1 << 28 });
    if (r.status) throw new Error(r.stderr.trim().split('\n').slice(0, 4).join('\n'));
    return leer ? JSON.parse(r.stdout.trim().split('\n').pop()) : undefined;
  }
  const r = await api('POST', 'database/query', { query: texto });
  return leer ? r[0].j : undefined;
}

// Todo lo que existe y no es de Percha, resumido en una línea por clase. Las llaves foráneas hacia auth.users no cambian a auth.users.
const AJENO = (n) => `${n} not like 'percha%' and ${n} not like 'pg\\_%' and ${n} <> 'information_schema'`;
const PROPIO = (c, o) => `not exists (select 1 from pg_depend d join pg_extension e on e.oid = d.refobjid where d.deptype = 'e' and d.classid = '${c}'::regclass and d.objid = ${o} and e.extname = 'unaccent')`;
const HUELLA = `select jsonb_build_object(
  'esquemas', (select md5(string_agg(concat_ws('~', nspname, nspacl::text), '|' order by nspname)) from pg_namespace where ${AJENO('nspname')}),
  'tablas', (select md5(string_agg(concat_ws('~', n.nspname, c.relname, c.relkind, c.relrowsecurity, c.relforcerowsecurity, c.relacl::text, c.reloptions::text, case when c.relkind in ('v', 'm') then md5(pg_get_viewdef(c.oid)) end), '|' order by c.oid)) from pg_class c join pg_namespace n on n.oid = c.relnamespace where ${AJENO('n.nspname')}),
  'columnas', (select md5(string_agg(concat_ws('~', a.attrelid, a.attname, a.atttypid, a.atttypmod, a.attnotnull, a.attisdropped, a.attacl::text, pg_get_expr(f.adbin, f.adrelid)), '|' order by a.attrelid, a.attnum)) from pg_attribute a join pg_class c on c.oid = a.attrelid join pg_namespace n on n.oid = c.relnamespace left join pg_attrdef f on f.adrelid = a.attrelid and f.adnum = a.attnum where a.attnum > 0 and ${AJENO('n.nspname')}),
  'funciones', (select md5(string_agg(concat_ws('~', p.oid, p.proname, md5(p.prosrc), p.prosecdef, p.provolatile, p.proowner, p.proacl::text, p.proconfig::text), '|' order by p.oid)) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where ${AJENO('n.nspname')} and ${PROPIO('pg_proc', 'p.oid')}),
  'reglas', (select md5(string_agg(concat_ws('~', polrelid, polname, polcmd, polroles::text, pg_get_expr(polqual, polrelid), pg_get_expr(polwithcheck, polrelid)), '|' order by polrelid, polname)) from pg_policy p join pg_class c on c.oid = p.polrelid join pg_namespace n on n.oid = c.relnamespace where ${AJENO('n.nspname')} and p.polname not like 'percha%'),
  'disparadores', (select md5(string_agg(concat_ws('~', t.tgrelid, t.tgname, t.tgenabled, t.tgfoid, t.tgtype), '|' order by t.tgrelid, t.tgname)) from pg_trigger t join pg_class c on c.oid = t.tgrelid join pg_namespace n on n.oid = c.relnamespace where not t.tgisinternal and ${AJENO('n.nspname')}),
  'restricciones', (select md5(string_agg(concat_ws('~', c.oid, c.conname, pg_get_constraintdef(c.oid)), '|' order by c.oid)) from pg_constraint c join pg_namespace n on n.oid = c.connamespace where ${AJENO('n.nspname')}),
  'permisos por defecto', (select md5(coalesce(string_agg(concat_ws('~', d.oid, d.defaclacl::text), '|' order by d.oid), '')) from pg_default_acl d),
  'avisos en vivo', (select md5(coalesce(string_agg(concat_ws('~', p.pubname, r.prrelid), '|' order by r.oid), '')) from pg_publication_rel r join pg_publication p on p.oid = r.prpubid join pg_class c on c.oid = r.prrelid join pg_namespace n on n.oid = c.relnamespace where ${AJENO('n.nspname')}),
  'extensiones', (select md5(string_agg(concat_ws('~', extname, extversion, extnamespace), '|' order by extname)) from pg_extension where extname not in ('unaccent', 'pg_cron', 'pg_net')),
  'almacenes', (select md5(coalesce(string_agg(b::text, '|' order by b.id), '')) from storage.buckets b where b.id not like 'percha%'),
  'tareas', case when to_regclass('cron.job') is null then md5('') else (xpath('//h/text()', query_to_xml($c$select md5(coalesce(string_agg(concat_ws('~', jobid, jobname, schedule, command, active), '|' order by jobid), '')) h from cron.job where coalesce(jobname, '') not like 'percha%'$c$, false, true, '')))[1]::text end
)`;
const REGISTRO = `create schema if not exists percha_privado; create table if not exists percha_privado.migraciones (nombre text primary key, instalada timestamptz not null default now());`;

const estado = await sql(`select jsonb_build_object(
  'registro', to_regclass('percha_privado.migraciones') is not null,
  'esquemas', (select coalesce(jsonb_agg(nspname), '[]') from pg_namespace where nspname in ('percha', 'percha_privado')),
  'almacenes', (select coalesce(jsonb_agg(id), '[]') from storage.buckets where id like 'percha%'),
  'peso', pg_size_pretty(pg_database_size(current_database())), 'bytes', pg_database_size(current_database()),
  'archivos', pg_size_pretty((select coalesce(sum((metadata->>'size')::bigint), 0) from storage.objects)),
  'tablas', (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace where c.relkind = 'r' and n.nspname = 'public'),
  'cuentas', (select count(*) from auth.users)) j`, true);
if (!estado.registro && (estado.esquemas.length || estado.almacenes.length)) throw new Error('Ya hay algo llamado "percha" que este programa no instaló. No se tocó nada: revísalo antes de seguir.');
const puestas = estado.registro ? new Set(await sql('select coalesce(jsonb_agg(nombre), \'[]\') j from percha_privado.migraciones', true)) : new Set();
const todas = fs.readdirSync(path.join(RAIZ, 'supabase/migrations')).filter((f) => f.endsWith('.sql')).sort(), faltan = todas.filter((f) => !puestas.has(f));
const funciones = fs.readdirSync(path.join(RAIZ, 'supabase/functions')).filter((f) => f.startsWith('percha-'));
console.log(`Base: ${estado.peso} usados, ${estado.archivos} en archivos, ${estado.tablas} tablas del otro sistema, ${estado.cuentas} cuentas.`);
console.log(faltan.length ? `Migraciones por instalar: ${faltan.join(', ')}` : 'La base ya está al día.');
console.log(`Funciones por publicar: ${funciones.join(', ')}`);
if (!aplicar) { console.log('\nNo se cambió nada. Para hacerlo, agrega --aplicar.'); process.exit(0); }

for (const f of faltan) {
  const cuerpo = fs.readFileSync(path.join(RAIZ, 'supabase/migrations', f), 'utf8');
  await sql(`begin;
set local lock_timeout = '4s'; set local statement_timeout = '110s';
create temp table percha_huella on commit drop as ${HUELLA} h;
${REGISTRO}
${cuerpo}
insert into percha_privado.migraciones (nombre) values ('${f}');
do $percha_revisar$ declare v_antes jsonb; v_ahora jsonb; v_cambios text; begin
  select h into v_antes from percha_huella; ${HUELLA} into v_ahora;
  select string_agg(k, ', ') into v_cambios from jsonb_object_keys(v_antes) k where v_antes->k is distinct from v_ahora->k;
  if v_cambios is not null then raise exception 'Se deshizo: cambiaría algo ajeno a Percha (%)', v_cambios; end if;
end $percha_revisar$;
commit;`);
  console.log(`  instalada ${f}`);
}
if (PSQL) { console.log('Base lista (local).'); process.exit(0); }

// La API solo muestra los esquemas anotados aquí: se agrega el de Percha y se dejan los que estaban.
const conf = await api('GET', 'postgrest'), esquemas = conf.db_schema.split(',').map((x) => x.trim()).filter(Boolean);
if (!esquemas.includes('percha')) { await api('PATCH', 'postgrest', { db_schema: [...esquemas, 'percha'].join(',') }); console.log(`API: se agregó percha a ${esquemas.join(', ')}`); }
await sql(`select percha.sunat_registrar_url('https://${PROYECTO}.supabase.co')`);      // a dónde llama el reintento de envíos a SUNAT
execFileSync('npx', ['supabase', 'functions', 'deploy', ...funciones, '--project-ref', PROYECTO, '--use-api'], { cwd: RAIZ, stdio: 'inherit' });
console.log('\nListo. Falta tu cuenta y la tienda de muestra: node --env-file=.env herramientas/preparar.mjs --muestra');
