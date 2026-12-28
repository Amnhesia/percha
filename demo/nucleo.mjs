// El servidor de la demostración: responde lo mismo que Supabase (la parte que usan las dos webs), pero sobre un
// Postgres que corre dentro del navegador. Las tablas, reglas y funciones son las de verdad: supabase/migrations y supabase/functions.
//
// No es un servidor seguro ni pretende serlo: todo vive en el navegador de quien prueba y nadie más lo ve.

const id = (n) => '"' + String(n).replaceAll('"', '""') + '"';
const lit = (v) => v === null || v === undefined ? 'null' : "'" + String(v).replaceAll("'", "''") + "'";
const jsonLit = (v) => lit(JSON.stringify(v)) + '::json';
const responder = (cuerpo, status = 200, cabeceras = {}) =>
  new Response(cuerpo === undefined || status === 204 ? null : typeof cuerpo === 'string' ? cuerpo : JSON.stringify(cuerpo), { status, headers: { 'Content-Type': 'application/json', ...cabeceras } });
class Falla extends Error { constructor(status, cuerpo) { super(cuerpo.message ?? cuerpo.msg ?? 'error'); this.status = status; this.cuerpo = cuerpo; } }

const migrar = (pg, { sql }) => pg.exec(sql.replace(/^create extension if not exists pg_(net|cron);$/gm, ''));

/** A una base que alguien ya usa le agrega solo lo nuevo, sin tocar sus datos. */
export async function actualizar(pg, { migraciones }) {
  const puestas = new Set((await pg.query('select migracion from public.demo_lista')).rows.map((x) => x.migracion));
  const faltan = migraciones.filter((m) => !puestas.has(m.nombre));
  for (const m of faltan) await pg.transaction(async (tx) => { await migrar(tx, m); });
  if (faltan.length) await anotar(pg, migraciones);
}
export const anotar = (pg, migraciones) => pg.exec(`delete from public.demo_lista; insert into public.demo_lista (migracion) values ${migraciones.map((m) => `('${m.nombre}')`).join(', ')}`);

/** Prepara una base vacía: el esquema mínimo de Supabase, las migraciones y, si hay, los datos de muestra. */
export async function instalar(pg, { base, migraciones, semilla }) {
  await pg.exec(base);
  for (const m of migraciones) await migrar(pg, m);
  await pg.exec(`create function public.demo_aviso_pedido() returns trigger language plpgsql as $$ begin
      perform pg_notify('demo_pedidos', json_build_object('type', tg_op, 'record', json_build_object('id', new.id, 'tienda_id', new.tienda_id, 'estado', new.estado))::text); return new; end $$;
    create trigger demo_aviso after insert or update on percha.pedidos for each row execute function public.demo_aviso_pedido();`);
  if (semilla) await sembrar(pg, semilla);
}

const ESQUEMAS = `('percha', 'auth')`;
/** Copia los datos de muestra (sin lo que ya ponen las migraciones). */
export async function extraer(pg) {
  const { rows } = await pg.query(`select table_schema e, table_name t from information_schema.tables where table_schema in ${ESQUEMAS} and table_type = 'BASE TABLE' and (table_schema, table_name) not in (('percha', 'ubigeos'), ('auth', 'sesiones')) order by 1, 2`);
  const tablas = [];
  for (const { e, t } of rows) {
    const r = await pg.query(`select coalesce(json_agg(x), '[]')::text j from ${id(e)}.${id(t)} x`);
    const filas = JSON.parse(r.rows[0].j);
    if (filas.length) tablas.push([e, t, filas]);
  }
  return { creada: new Date().toISOString(), tablas };
}
async function sembrar(pg, s) {
  await pg.transaction(async (tx) => {
    await tx.exec(`set local session_replication_role = replica`);
    for (const [e, t, filas] of s.tablas) {
      const cols = (await tx.query(`select column_name c, identity_generation g from information_schema.columns where table_schema = ${lit(e)} and table_name = ${lit(t)} and is_generated = 'NEVER' order by ordinal_position`)).rows.map((x) => id(x.c)).join(', ');
      await tx.exec(`insert into ${id(e)}.${id(t)} (${cols}) overriding system value select ${cols} from json_populate_recordset(null::${id(e)}.${id(t)}, ${jsonLit(filas)})`);
    }
    // Las fechas se corren para que la muestra parezca recién hecha.
    const { rows } = await tx.query(`select c.table_schema e, c.table_name t, string_agg(format('%1$I = %1$I + d', c.column_name), ', ') s from information_schema.columns c join information_schema.tables b using (table_schema, table_name)
      where c.table_schema = 'percha' and b.table_type = 'BASE TABLE' and c.data_type = 'timestamp with time zone' group by 1, 2`);
    for (const x of rows) await tx.exec(`update percha.${id(x.t)} set ${x.s.replaceAll('+ d', `+ (now() - ${lit(s.creada)}::timestamptz)`)}`);
    const sec = await tx.query(`select format('select setval(%L, (select coalesce(max(%I), 0) + 1 from %I.%I), false)', pg_get_serial_sequence(format('%I.%I', table_schema, table_name), column_name), column_name, table_schema, table_name) q
      from information_schema.columns where table_schema = 'percha' and pg_get_serial_sequence(format('%I.%I', table_schema, table_name), column_name) is not null`);
    for (const x of sec.rows) await tx.exec(x.q);
  });
}

// ---------- Contraseñas y sesiones ----------
const hex = (b) => [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, '0')).join('');
async function cifrar(clave, sal = hex(crypto.getRandomValues(new Uint8Array(12)))) {
  const k = await crypto.subtle.importKey('raw', new TextEncoder().encode(clave), 'PBKDF2', false, ['deriveBits']);
  return `${sal}:${hex(await crypto.subtle.deriveBits({ name: 'PBKDF2', hash: 'SHA-256', salt: new TextEncoder().encode(sal), iterations: 20000 }, k, 256))}`;
}
const b64url = (s) => btoa(String.fromCharCode(...new TextEncoder().encode(s))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
const leerToken = (t) => { try { return JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(t.split('.')[1].replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0)))); } catch { return null; } };

/**
 * pg: PGlite (o su versión compartida entre pestañas).
 * archivos: { guardar(ruta, blob), leer(ruta), borrar(ruta) }.
 * funciones: () => Promise<{ [nombre]: (Request) => Promise<Response> }>.
 */
export function crearServidor({ pg, archivos, funciones, claveAnon = 'demo', claveServicio = 'demo-servicio' }) {
  let rel;       // relaciones entre tablas, para poder pedir "*, variantes(*)"
  const relaciones = () => rel ??= pg.query(`select c.conrelid::regclass::text hija, c.confrelid::regclass::text madre, a.attname col, f.attname ref,
      exists (select 1 from pg_index i where i.indrelid = c.conrelid and i.indisunique and i.indnkeyatts = 1 and i.indkey[0] = c.conkey[1]) unica
    from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1] join pg_attribute f on f.attrelid = c.confrelid and f.attnum = c.confkey[1]
    where c.contype = 'f' and c.connamespace = 'percha'::regnamespace and array_length(c.conkey, 1) = 1`).then((r) => r.rows.map((x) => ({ ...x, hija: x.hija.replace(/^percha\.|"/g, ''), madre: x.madre.replace(/^percha\.|"/g, '') })));

  function quien(req) {
    const t = (req.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '') || req.headers.get('apikey') || claveAnon;
    if (t === claveServicio) return { role: 'service_role' };
    if (t === claveAnon) return { role: 'anon' };
    const c = leerToken(t);
    if (!c) return { role: 'anon' };
    if (c.exp * 1000 < Date.now()) throw new Falla(401, { code: 'PGRST303', message: 'JWT expired' });
    return c;
  }
  /** Como lo hace PostgREST: cada petición es una transacción con el rol y los datos de quien llama. */
  const como = (c, f) => pg.transaction(async (tx) => {
    await tx.query(`select set_config('role', ${lit(c.role)}, true), set_config('request.jwt.claims', ${lit(JSON.stringify(c))}, true)`);
    return f(tx);
  });
  const errorSql = (e, rol) => {
    const code = e.code ?? 'XX000';
    const status = code === '42501' ? (rol === 'anon' ? 401 : 403) : code === '23505' || code === '23503' ? 409 : /^(42883|42P01)$/.test(code) ? 404 : code === 'P0002' || /^(P0|22|23|42)/.test(code) ? 400 : 500;
    return new Falla(status, { code, message: e.message, details: e.detail ?? null, hint: e.hint ?? null });
  };

  // ---------- /rest/v1 ----------
  function partir(s) {           // separa por comas respetando paréntesis y comillas
    const r = []; let n = 0, q = false, a = '';
    for (const c of s) {
      if (c === '"') q = !q;
      if (!q && c === '(') n++; if (!q && c === ')') n--;
      if (c === ',' && !n && !q) { r.push(a); a = ''; } else a += c;
    }
    if (a) r.push(a);
    return r.map((x) => x.trim()).filter(Boolean);
  }
  const sinComillas = (s) => /^".*"$/.test(s) ? s.slice(1, -1).replaceAll('\\"', '"') : s;
  function condicion(col, texto) {
    let no = false; if (texto.startsWith('not.')) { no = true; texto = texto.slice(4); }
    const i = texto.indexOf('.'), op = texto.slice(0, i), v = texto.slice(i + 1);
    const simple = { eq: '=', neq: '<>', gt: '>', gte: '>=', lt: '<', lte: '<=' }[op];
    let s;
    if (simple) s = `${col} ${simple} ${lit(v)}`;
    else if (op === 'like' || op === 'ilike') s = `${col} ${op} ${lit(v.replaceAll('*', '%'))}`;
    else if (op === 'is' && /^(null|true|false|unknown)$/.test(v)) s = `${col} is ${v}`;
    else if (op === 'in') { const l = partir(v.slice(1, -1)).map((x) => lit(sinComillas(x))); s = l.length ? `${col} in (${l.join(', ')})` : 'false'; }
    else throw new Falla(400, { code: 'PGRST100', message: `La demostración no conoce el filtro "${op}"` });
    return no ? `not (${s})` : s;
  }
  function grupo(alias, tipo, texto) {   // or=(a.eq.1,b.ilike.*x*,and(…))
    const l = partir(texto.replace(/^\(|\)$/g, '')).map((x) => {
      const g = /^(and|or)\((.*)\)$/.exec(x); if (g) return grupo(alias, g[1], `(${g[2]})`);
      const i = x.indexOf('.'); return condicion(`${alias}.${id(sinComillas(x.slice(0, i)))}`, sinComillas(x.slice(i + 1)));
    });
    return `(${l.join(` ${tipo} `)})`;
  }
  async function columnas(tabla, alias, texto, nivel = 0) {
    const out = [];
    for (const c of partir(texto || '*')) {
      const e = /^(?:([\w]+):)?([\w]+)(?:!([\w]+))?\((.*)\)$/s.exec(c);
      if (e) {
        const [, otro, t2, , dentro] = e, r = await relaciones(), b = `e${nivel}_${out.length}`;
        const aMadre = r.find((x) => x.hija === tabla && x.madre === t2), deHija = aMadre ? null : r.find((x) => x.hija === t2 && x.madre === tabla);
        const u = aMadre ?? deHija; if (!u) throw new Falla(400, { code: 'PGRST200', message: `Could not find a relationship between '${tabla}' and '${t2}'` });
        const cols = await columnas(t2, b, dentro, nivel + 1);
        const donde = aMadre ? `${b}.${id(u.ref)} = ${alias}.${id(u.col)}` : `${b}.${id(u.col)} = ${alias}.${id(u.ref)}`;
        out.push(aMadre || u.unica ? `(select row_to_json(x) from (select ${cols} from percha.${id(t2)} ${b} where ${donde} limit 1) x) as ${id(otro ?? t2)}`
          : `(select coalesce(json_agg(x), '[]'::json) from (select ${cols} from percha.${id(t2)} ${b} where ${donde}) x) as ${id(otro ?? t2)}`);
      } else if (c === '*') out.push(`${alias}.*`);
      else { const m = /^(?:(\w+):)?(\w+)(?:::(\w+))?$/.exec(c); if (!m) throw new Falla(400, { code: 'PGRST100', message: `Columna no válida: ${c}` }); out.push(`${alias}.${id(m[2])}${m[3] ? '::' + id(m[3]) : ''} as ${id(m[1] ?? m[2])}`); }
    }
    return out.join(', ');
  }
  const RESERVADOS = new Set(['select', 'order', 'limit', 'offset', 'columns', 'on_conflict']);
  const donde = (alias, q) => { const l = []; for (const [k, v] of q) if (!RESERVADOS.has(k)) l.push(k === 'or' || k === 'and' ? grupo(alias, k, v) : condicion(`${alias}.${id(k)}`, v)); return l.length ? ' where ' + l.join(' and ') : ''; };
  const orden = (alias, q) => !q.get('order') ? '' : ' order by ' + q.get('order').split(',').map((x) => { const [c, ...m] = x.split('.'); return `${alias}.${id(c)}${m.includes('desc') ? ' desc' : ''}${m.includes('nullsfirst') ? ' nulls first' : m.includes('nullslast') ? ' nulls last' : ''}`; }).join(', ');

  async function tabla(req, nombre, q, quienEs) {
    const prefiere = req.headers.get('prefer') ?? '', uno = (req.headers.get('accept') ?? '').includes('vnd.pgrst.object'), T = `percha.${id(nombre)}`;
    const devolver = prefiere.includes('return=representation'), cols = await columnas(nombre, 't', q.get('select')?.replace(/\s+/g, '') ?? '*');
    const arma = (interior) => `select coalesce(json_agg(r), '[]')::text j, count(*)::int n from (${interior}) r`;
    let filas, n, total = null, status = 200;
    if (req.method === 'GET' || req.method === 'HEAD') {
      [filas, n, total] = await como(quienEs, async (tx) => {
        const w = donde('t', q), cuenta = prefiere.includes('count=') ? (await tx.query(`select count(*)::int n from ${T} t${w}`)).rows[0].n : null;
        const r = (await tx.query(arma(`select ${cols} from ${T} t${w}${orden('t', q)}${q.get('limit') ? ' limit ' + Number(q.get('limit')) : ''}${q.get('offset') ? ' offset ' + Number(q.get('offset')) : ''}`))).rows[0];
        return [r.j, r.n, cuenta];
      });
    } else {
      const cuerpo = req.method === 'DELETE' ? null : await req.json(); let sql;
      if (req.method === 'POST') {
        const l = Array.isArray(cuerpo) ? cuerpo : [cuerpo], c = [...new Set(l.flatMap(Object.keys))].map(id).join(', '); status = 201;
        let choque = '';
        if (prefiere.includes('resolution=')) {
          const pk = q.get('on_conflict')?.split(',') ?? (await pg.query(`select a.attname c from pg_index i join pg_attribute a on a.attrelid = i.indrelid and a.attnum = any(i.indkey) where i.indrelid = ${lit(T)}::regclass and i.indisprimary`)).rows.map((x) => x.c);
          choque = ` on conflict (${pk.map(id).join(', ')}) do ${prefiere.includes('ignore') ? 'nothing' : 'update set ' + c.split(', ').map((x) => `${x} = excluded.${x}`).join(', ')}`;
        }
        sql = `insert into ${T} as t (${c}) select ${c} from json_populate_recordset(null::${T}, ${jsonLit(l)})${choque}`;
      } else if (req.method === 'PATCH') sql = `update ${T} as t set ${Object.keys(cuerpo).map((k) => `${id(k)} = j.${id(k)}`).join(', ')} from json_populate_record(null::${T}, ${jsonLit(cuerpo)}) j${donde('t', q)}`;
      else if (req.method === 'DELETE') sql = `delete from ${T} as t${donde('t', q)}`;
      else throw new Falla(405, { message: 'Método no permitido' });
      [filas, n] = await como(quienEs, async (tx) => {
        if (!devolver) { await tx.query(sql); return ['', 0]; }
        const r = (await tx.query(`with t as (${sql} returning t.*) ${arma(`select ${cols} from t`)}`)).rows[0];
        if (uno && r.n !== 1) throw new Falla(406, { code: 'PGRST116', message: 'JSON object requested, multiple (or no) rows returned', details: `The result contains ${r.n} rows`, hint: null });
        return [r.j, r.n];
      });
      if (!devolver) return responder(undefined, status === 201 ? 201 : 204);
    }
    const rango = { 'Content-Range': `${n ? `0-${n - 1}` : '*'}/${total ?? '*'}` };
    if (uno) {
      if (n !== 1) throw new Falla(406, { code: 'PGRST116', message: 'JSON object requested, multiple (or no) rows returned', details: `The result contains ${n} rows`, hint: null });
      return responder(filas.slice(1, -1), status, rango);
    }
    return responder(req.method === 'HEAD' ? undefined : filas, status, rango);
  }

  const firmas = new Map();
  async function rpc(req, nombre, quienEs) {
    const args = req.method === 'GET' ? {} : JSON.parse(await req.text() || '{}');
    if (!firmas.has(nombre)) firmas.set(nombre, (await pg.query(`select p.proretset conjunto, t.typname tipo, (select json_object_agg(n, format_type(p.proargtypes[i - 1], null)) from unnest(p.proargnames) with ordinality a (n, i) where i <= p.pronargs) args
      from pg_proc p join pg_type t on t.oid = p.prorettype where p.pronamespace = 'percha'::regnamespace and p.proname = ${lit(nombre)}`)).rows[0]);
    const f = firmas.get(nombre), k = Object.keys(args);
    if (!f || k.some((x) => !f.args?.[x])) { if (!f) firmas.delete(nombre); throw new Falla(404, { code: 'PGRST202', message: `Could not find the function percha.${nombre}(${k.join(', ')}) in the schema cache` }); }
    const llamada = `percha.${id(nombre)}(${k.map((x) => `${id(x)} => a.${id(x)}`).join(', ')})`, de = k.length ? ` from json_to_record(${jsonLit(args)}) as a (${k.map((x) => `${id(x)} ${f.args[x]}`).join(', ')})` : '';
    const r = await como(quienEs, async (tx) => {
      if (f.conjunto) return (await tx.query(`select coalesce(json_agg(r), '[]')::text j from (select ${llamada} r${de}) x`)).rows[0].j;
      if (f.tipo === 'void') { await tx.query(`select ${llamada}${de}`); return undefined; }
      return (await tx.query(`select to_json(${llamada})::text j${de}`)).rows[0].j ?? 'null';
    });
    return r === undefined ? responder(undefined, 204) : responder(r);
  }

  // ---------- /auth/v1 ----------
  const usuario = (u) => ({ id: u.id, aud: 'authenticated', role: 'authenticated', email: u.email, email_confirmed_at: u.created_at, phone: '', app_metadata: { provider: 'email', providers: ['email'], ...u.raw_app_meta_data }, user_metadata: u.meta ?? {}, identities: [], created_at: u.created_at, updated_at: u.created_at, is_anonymous: false });
  const noAuth = (status, error_code, msg) => new Falla(status, { code: status, error_code, msg });
  const fila = async (sql) => (await pg.query(sql)).rows[0];
  async function sesion(u) {
    const ahora = Math.floor(Date.now() / 1000), dura = 43200, refresh_token = hex(crypto.getRandomValues(new Uint8Array(16)));
    await pg.query(`insert into auth.sesiones values (${lit(refresh_token)}, ${lit(u.id)})`);
    const datos = { iss: 'demostracion', sub: u.id, aud: 'authenticated', role: 'authenticated', email: u.email, session_id: crypto.randomUUID(), iat: ahora, exp: ahora + dura };
    return responder({ access_token: `${b64url('{"alg":"HS256","typ":"JWT"}')}.${b64url(JSON.stringify(datos))}.${b64url('demostracion')}`, token_type: 'bearer', expires_in: dura, expires_at: ahora + dura, refresh_token, user: usuario(u) });
  }
  async function auth(req, ruta, q) {
    const cuerpo = async () => JSON.parse(await req.text() || '{}');
    if (ruta === 'token') {
      const c = await cuerpo();
      if (q.get('grant_type') === 'refresh_token') {
        const u = await fila(`delete from auth.sesiones s using auth.users u where s.token = ${lit(c.refresh_token)} and u.id = s.user_id returning u.*`);
        if (!u) throw noAuth(400, 'refresh_token_not_found', 'Invalid Refresh Token');
        return sesion(u);
      }
      const u = await fila(`select * from auth.users where email = ${lit(String(c.email ?? '').toLowerCase())}`);
      if (!u || u.clave !== await cifrar(String(c.password ?? ''), u.clave.split(':')[0])) throw noAuth(400, 'invalid_credentials', 'Invalid login credentials');
      return sesion(u);
    }
    if (ruta === 'signup') throw noAuth(422, 'signup_disabled', 'Signups not allowed for this instance');
    if (ruta === 'logout') return responder(undefined, 204);
    const c = quien(req);
    if (ruta === 'user') {
      const u = c.sub && await fila(`select * from auth.users where id = ${lit(c.sub)}`);
      if (!u) throw noAuth(403, 'user_not_found', 'User from sub claim in JWT does not exist');
      if (req.method === 'PUT') {
        const { password } = await cuerpo();
        if (password !== undefined) {
          if (password.length < 8) throw noAuth(422, 'weak_password', 'Password should be at least 8 characters.');
          if (u.clave === await cifrar(password, u.clave.split(':')[0])) throw noAuth(422, 'same_password', 'New password should be different from the old password.');
          await pg.query(`update auth.users set clave = ${lit(await cifrar(password))} where id = ${lit(u.id)}`);
        }
      }
      return responder(usuario(u));
    }
    if (ruta.startsWith('admin/users')) {
      if (c.role !== 'service_role') throw noAuth(403, 'not_admin', 'User not allowed');
      const uid = ruta.split('/')[2];
      if (req.method === 'POST') {
        const x = await cuerpo(), email = String(x.email).toLowerCase();
        if (await fila(`select 1 from auth.users where email = ${lit(email)}`)) throw noAuth(422, 'email_exists', 'A user with this email address has already been registered');
        return responder(usuario(await fila(`insert into auth.users (email, clave, meta, raw_app_meta_data) values (${lit(email)}, ${lit(await cifrar(x.password))}, ${lit(JSON.stringify(x.user_metadata ?? {}))}, ${lit(JSON.stringify(x.app_metadata ?? {}))}) returning *`)));
      }
      if (req.method === 'GET') { const u = await fila(`select * from auth.users where id = ${lit(uid)}`); if (!u) throw noAuth(404, 'user_not_found', 'User not found'); return responder(usuario(u)); }
      if (req.method === 'DELETE') { await pg.query(`delete from auth.users where id = ${lit(uid)}`); return responder({}); }
      if (req.method === 'PUT') { const x = await cuerpo(); return responder(usuario(await fila(`update auth.users set clave = ${lit(await cifrar(x.password))} where id = ${lit(uid)} returning *`))); }
    }
    throw noAuth(404, 'not_found', 'Not found');
  }

  // ---------- /storage/v1 ----------
  const noArchivo = (s, message) => new Falla(s, { statusCode: String(s), error: s === 404 ? 'not_found' : s === 403 ? 'Unauthorized' : 'invalid', message });
  async function almacen(req, ruta) {
    const c = quien(req), p = ruta.split('/').map(decodeURIComponent);
    const servir = async (r) => { const a = await archivos.leer(r); if (!a) throw noArchivo(404, 'Object not found'); return new Response(a, { headers: { 'Content-Type': a.type } }); };
    if (p[0] === 'object' && p[1] === 'public') return servir(p.slice(2).join('/'));
    if (p[0] === 'object' && p[1] === 'list') {
      const { prefix = '', limit = 100, offset = 0, sortBy } = await req.json(), pre = prefix && !prefix.endsWith('/') ? prefix + '/' : prefix;
      const r = await como(c, (tx) => tx.query(`select id, name, created_at, metadata from storage.objects where bucket_id = ${lit(p[2])} and starts_with(name, ${lit(pre)}) order by ${sortBy?.column === 'created_at' ? 'created_at' : 'name'} ${sortBy?.order === 'desc' ? 'desc' : 'asc'}`));
      const vistos = new Map();
      for (const x of r.rows) { const n = x.name.slice(pre.length).split('/'); if (n.length > 1) vistos.has(n[0]) || vistos.set(n[0], { name: n[0], id: null, created_at: null, updated_at: null, metadata: null }); else vistos.set(n[0], { ...x, name: n[0], updated_at: x.created_at, last_accessed_at: x.created_at }); }
      return responder([...vistos.values()].slice(offset, offset + limit));
    }
    if (p[0] !== 'object') throw noArchivo(404, 'Not found');
    const cubo = p[1], nombre = p.slice(p[1] === 'authenticated' ? 2 : 2).join('/');
    if (req.method === 'GET') {
      const r = await como(c, (tx) => tx.query(`select 1 from storage.objects where bucket_id = ${lit(cubo)} and name = ${lit(nombre)}`));
      if (!r.rows.length) throw noArchivo(404, 'Object not found');
      return servir(`${cubo}/${nombre}`);
    }
    if (req.method === 'DELETE') {
      const { prefixes } = await req.json(); if (!prefixes.length) return responder([]);
      const r = await como(c, (tx) => tx.query(`delete from storage.objects where bucket_id = ${lit(cubo)} and name in (${prefixes.map(lit).join(', ')}) returning id, name, bucket_id`));
      for (const x of r.rows) await archivos.borrar(`${cubo}/${x.name}`);
      return responder(r.rows);
    }
    let blob; const tipo = req.headers.get('content-type') ?? '';
    if (tipo.startsWith('multipart/')) { for (const v of (await req.formData()).values()) if (typeof v !== 'string') blob = v; } else blob = new Blob([await req.arrayBuffer()], { type: tipo });
    const b = await fila(`select * from storage.buckets where id = ${lit(cubo)}`);
    if (!b || !blob) throw noArchivo(404, 'Bucket not found');
    if (blob.size > Number(b.file_size_limit)) throw noArchivo(413, 'The object exceeded the maximum allowed size');
    if (!b.allowed_mime_types.includes(blob.type)) throw noArchivo(415, `mime type ${blob.type} is not supported`);
    const poner = `insert into storage.objects (bucket_id, name, owner, metadata) values (${lit(cubo)}, ${lit(nombre)}, ${lit(c.sub)}, ${lit(JSON.stringify({ size: blob.size, mimetype: blob.type }))})`;
    try { await como(c, (tx) => tx.query(poner + (req.headers.get('x-upsert') === 'true' || req.method === 'PUT' ? ' on conflict (bucket_id, name) do update set metadata = excluded.metadata' : ''))); }
    catch (e) { throw e.code === '23505' ? noArchivo(409, 'The resource already exists') : noArchivo(e.code === '42501' ? 403 : 400, e.message); }
    await archivos.guardar(`${cubo}/${nombre}`, new Blob([await blob.arrayBuffer()], { type: blob.type }));
    return responder({ Key: `${cubo}/${nombre}`, Id: nombre });
  }

  /** `ruta` es lo que sigue a la dirección del servidor: "rest/v1/prendas?select=*". */
  return async function atender(req, ruta) {
    const u = new URL(ruta, 'http://demo/'), q = u.searchParams, [servicio, , ...resto] = u.pathname.slice(1).split('/'), camino = resto.join('/');
    let rol = 'anon';
    try {
      if (servicio === 'auth') return await auth(req, camino, q);
      if (servicio === 'storage') return await almacen(req, camino);
      if (servicio === 'functions') {
        if (camino === 'percha-sunat' && req.method === 'POST' && (await req.clone().json().catch(() => ({}))).accion === 'certificado') throw new Falla(422, { error: 'En la demostración no se guardan certificados ni claves SOL. Se cargan en la versión conectada a su servidor.' });
        const f = (await funciones())[camino]; if (!f) throw new Falla(404, { error: 'No existe' });
        return await f(req);
      }
      if (servicio === 'rest') {
        const c = quien(req); rol = c.role;
        return resto[0] === 'rpc' ? await rpc(req, resto[1], c) : await tabla(req, resto[0], q, c);
      }
      throw new Falla(404, { message: 'No existe' });
    } catch (e) {
      if (e instanceof Falla) return responder(e.cuerpo, e.status);
      const f = errorSql(e, rol); if (f.status === 500) console.error('demo', e);
      return responder(f.cuerpo, f.status);
    }
  };
}
