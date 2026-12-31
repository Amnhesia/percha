// Deja lista la nube: crea la cuenta de la plataforma y, con --muestra, la tienda "Retama" con su web publicada.
//
//   SUPABASE_URL=… SUPABASE_ANON_KEY=… SUPABASE_SERVICE_ROLE_KEY=… \
//   ADMIN_CORREO=… ADMIN_CLAVE=… DUENO_CORREO=… DUENO_CLAVE=… node herramientas/preparar.mjs --muestra
//
// Se puede repetir: lo que ya existe no se toca.
import fs from 'node:fs';
import { createClient } from '@supabase/supabase-js';

const e = process.env, falta = ['SUPABASE_URL', 'SUPABASE_ANON_KEY', 'SUPABASE_SERVICE_ROLE_KEY', 'ADMIN_CORREO', 'ADMIN_CLAVE'].filter((k) => !e[k]);
if (falta.length) { console.error('Faltan variables: ' + falta.join(', ')); process.exit(1); }
const op = { db: { schema: 'percha' }, auth: { persistSession: false } };
const servidor = createClient(e.SUPABASE_URL, e.SUPABASE_SERVICE_ROLE_KEY, op);
const debe = ({ data, error }) => { if (error) throw new Error(error.message); return data; };
const entrar = async (email, password) => { const c = createClient(e.SUPABASE_URL, e.SUPABASE_ANON_KEY, op); debe(await c.auth.signInWithPassword({ email, password })); return c; };
const llamar = async (c, nombre, body) => { const { data, error } = await c.functions.invoke('percha-' + nombre, { body }); if (error) throw new Error((await error.context?.json?.().catch(() => null))?.error ?? error.message); return data; };

// 1. Cuenta de la plataforma (quien crea las tiendas y entrega los accesos).
const alta = await servidor.auth.admin.createUser({ email: e.ADMIN_CORREO, password: e.ADMIN_CLAVE, email_confirm: true, app_metadata: { origen: 'percha' } });
if (alta.error && alta.error.code !== 'email_exists') throw new Error(alta.error.message);
const plataforma = await entrar(e.ADMIN_CORREO, e.ADMIN_CLAVE);
const yo = (await plataforma.auth.getUser()).data.user.id;
debe(await servidor.from('plataforma_admins').upsert({ user_id: yo }));
console.log('Plataforma lista: ' + e.ADMIN_CORREO);
if (!process.argv.includes('--muestra')) process.exit(0);

// 2. Tienda de muestra.
if (!e.DUENO_CORREO || !e.DUENO_CLAVE) throw new Error('Para la tienda de muestra faltan DUENO_CORREO y DUENO_CLAVE');
if (debe(await servidor.from('tiendas').select('id').eq('slug', 'retama')).length) { console.log('La tienda de muestra ya existe'); process.exit(0); }
const { tienda_id: tienda } = await llamar(plataforma, 'equipo', { accion: 'crear_tienda', nombre: 'Retama', slug: 'retama', ruc: '20000000001', razon_social: 'RETAMA PRUEBA S.A.C.', nombre_dueno: 'Rosa', correo: e.DUENO_CORREO, clave: e.DUENO_CLAVE, ejemplo: true });
const dueno = await entrar(e.DUENO_CORREO, e.DUENO_CLAVE);
debe(await dueno.from('tiendas').update({ direccion: 'Jr. Gamarra 740, interior 12', ubigeo: '150115', telefono: '900000000', pie_comprobante: 'Cambios hasta 7 días con etiqueta puesta' }).eq('id', tienda).select());
// Los números 900000000 son de relleno: cámbialos en Mi web por los tuyos para probar WhatsApp.
debe(await dueno.from('tienda_web').update({ whatsapp: '900000000', yape: '900000000', titular_pago: 'Tienda de muestra', cuenta_bancaria: 'BCP: 191-0000000-0-00 | CCI 00219100000000000000\nBanco de la Nación: 04-000-000000', horario: 'Lunes a sábado de 10 a 20 h', envio_gratis_desde: 250, shalom: true, shalom_plazo: '2 a 4 días',
  zonas_envio: [{ nombre: 'Lima Metropolitana', costo: 10, plazo: '24 a 48 horas' }, { nombre: 'Provincias', costo: 18, plazo: '3 a 5 días' }],
  borrador: JSON.parse(fs.readFileSync(new URL('./diseno-muestra.json', import.meta.url), 'utf8')) }).eq('tienda_id', tienda).select());
debe(await dueno.rpc('publicar_web', { p_tienda: tienda }));
debe(await dueno.from('cupones').insert({ tienda_id: tienda, codigo: 'HOLA10', porcentaje: 10, minimo: 50 }).select());
console.log('Tienda de muestra publicada en /retama, dueño: ' + e.DUENO_CORREO);
