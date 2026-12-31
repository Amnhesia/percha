// Prueba de punta a punta contra un Supabase de desarrollo (nunca contra producción: crea y borra tiendas).
//   SUPABASE_URL=... ANON=... SERVICE=... node pruebas/flujo.mjs
// Envía boletas, facturas, notas de crédito y bajas a SUNAT BETA de verdad.
import { createClient } from '@supabase/supabase-js';
import { LLAVE } from './rastreo_falso.mjs';
const URL_ = process.env.SUPABASE_URL, ANON = process.env.ANON, SERVICE = process.env.SERVICE;
if (!/127\.0\.0\.1|localhost/.test(URL_ ?? '') && process.env.CONFIRMAR_REMOTO !== 'si') throw new Error('Solo en local, o con CONFIRMAR_REMOTO=si');
const op = { db: { schema: 'percha' }, auth: { persistSession: false } };
const srv = createClient(URL_, SERVICE, op), anon = createClient(URL_, ANON, op);
let bien = 0; const mal = [];
const ok = (n, c, extra) => { if (c) { bien++; console.log('  ok  ' + n); } else { mal.push(n); console.log('MAL   ' + n, extra === undefined ? '' : JSON.stringify(extra)?.slice(0, 400)); } };
const debe = ({ data, error }) => { if (error) throw new Error(error.message); return data; };
const falla = async (n, p, re) => { const { error } = await p; ok(n, error && re.test(error.message), error?.message ?? 'no falló'); };
const fn = async (c, nombre, body) => { const { data, error } = await c.functions.invoke('percha-' + nombre, { body }); if (!error) return data; let m = error.message; try { m = (await error.context.json()).error; } catch { /* */ } return { error: m }; };
const entrar = async (email, password) => { const c = createClient(URL_, ANON, op); debe(await c.auth.signInWithPassword({ email, password })); return c; };
const uid = Math.random().toString(36).slice(2, 8), correos = [];
const correo = (n) => { const e = `${n}-${uid}@example.com`; correos.push(e); return e; };
const usuarios = []; const tiendas = [];

try {
  console.log('\n1. La plataforma crea la tienda y su acceso');
  const cAdmin = correo('plataforma');
  const ua = debe(await srv.auth.admin.createUser({ email: cAdmin, password: 'clave-larga-1', email_confirm: true })).user; usuarios.push(ua.id);
  debe(await srv.from('plataforma_admins').insert({ user_id: ua.id }));
  const plat = await entrar(cAdmin, 'clave-larga-1');
  const intruso = createClient(URL_, ANON, op), reg = await intruso.auth.signUp({ email: correo('intruso'), password: 'clave-larga-1' });
  if (reg.error) ok('nadie se registra solo', true);
  else {                       // el proyecto se comparte: si allí se admite el registro, esa cuenta no debe ver ni crear nada en Percha
    usuarios.push(reg.data.user.id);
    const ve = await Promise.all(['tiendas', 'miembros', 'prendas', 'clientes', 'comprobantes', 'pedidos', 'plataforma_admins'].map((t) => intruso.from(t).select('*')));
    ok('quien se registra solo no ve nada de Percha', ve.every((x) => x.data?.length === 0), ve.map((x) => x.error?.message ?? x.data.length));
    ok('ni puede crear una tienda', /Solo la administración/.test((await fn(intruso, 'equipo', { accion: 'crear_tienda', nombre: 'X' })).error ?? ''));
  }
  const cDueno = correo('duena');
  const slug = `retama-${uid}`;
  let r = await fn(plat, 'equipo', { accion: 'crear_tienda', nombre: 'Retama', slug, ruc: '20000000001', razon_social: 'RETAMA PRUEBA S.A.C.', nombre_dueno: 'Dueña Prueba', correo: cDueno, clave: 'clave-larga-2' });
  ok('crear tienda', !!r.tienda_id, r); const T = r.tienda_id; tiendas.push(T);
  r = await fn(plat, 'equipo', { accion: 'crear_tienda', nombre: 'Otra', slug, nombre_dueno: 'X', correo: correo('otra'), clave: 'clave-larga-2' });
  ok('dirección repetida se rechaza', /Ya existe/.test(r.error ?? ''), r);
  const dueno = await entrar(cDueno, 'clave-larga-2');
  usuarios.push((await dueno.auth.getUser()).data.user.id);
  r = await fn(dueno, 'equipo', { accion: 'crear_tienda', nombre: 'Pirata', slug: 'pirata-' + uid, nombre_dueno: 'X', correo: correo('p'), clave: 'clave-larga-2' });
  ok('un cliente no crea tiendas', /Solo la administración/.test(r.error ?? ''), r);
  ok('la plataforma ve la tienda', debe(await plat.rpc('plataforma_tiendas')).some((t) => t.id === T));
  await falla('un cliente no ve el panel', dueno.rpc('plataforma_tiendas'), /plataforma/);

  console.log('\n2. Primero la gestión');
  let m = debe(await dueno.rpc('puesta_en_marcha', { p_tienda: T }));
  ok('gestión pendiente al empezar', m.gestion_lista === false);
  await falla('no publica la web sin la gestión', dueno.rpc('publicar_web', { p_tienda: T }), /Primero completa la gestión/);
  debe(await dueno.from('tiendas').update({ direccion: 'Jr. Gamarra 123', ubigeo: '150115', telefono: '987654321' }).eq('id', T).select());
  await falla('no puede pasarse a producción escribiendo la columna', dueno.from('tiendas').update({ sunat_entorno: 'produccion' }).eq('id', T), /permission/);
  const cats = debe(await dueno.from('categorias').select('*').eq('tienda_id', T).order('orden'));
  const nueva = (n, x = {}) => ({ nombre: n, precio: 129.9, costo: 60, categoria_id: cats[2].id, silueta: 'jean', publico: 'mujer', ...x });
  const vs = ['28', '30', '32'].map((t, i) => ({ talla: t, talla_orden: i, color: 'Índigo', color_hex: '#2F4A73', stock: 5 }));
  const P = debe(await dueno.rpc('guardar_prenda', { p_tienda: T, p_prenda: nueva('Jean recto'), p_variantes: vs }));
  const P2 = debe(await dueno.rpc('guardar_prenda', { p_tienda: T, p_prenda: nueva('Polo pima', { precio: 49.9, precio_oferta: 39.9, silueta: 'polo' }), p_variantes: [{ talla: 'M', color: 'Blanco', color_hex: '#ffffff', stock: 30 }] }));
  const va = debe(await dueno.from('variantes').select('*').eq('prenda_id', P).order('talla_orden')); const [v28, v30, v32] = va;
  const pima = debe(await dueno.from('variantes').select('*').eq('prenda_id', P2))[0];
  ok('código y SKU automáticos', /^P0001-IND-28$/.test(v28.sku), v28.sku);
  ok('stock inicial en el kárdex', debe(await dueno.from('movimientos_stock').select('*').eq('variante_id', v28.id)).length === 1);
  await falla('el stock no se escribe directo', dueno.from('variantes').update({ stock: 99 }).eq('id', v28.id), /permission/);
  await falla('oferta mayor que el precio', dueno.rpc('guardar_prenda', { p_tienda: T, p_prenda: nueva('Mal', { precio_oferta: 200 }), p_variantes: vs }), /check|violates/);
  await falla('no se quita una talla con stock', dueno.rpc('guardar_prenda', { p_tienda: T, p_prenda: nueva('Jean recto', { id: P, codigo: 'P0001' }), p_variantes: va.slice(0, 2) }), /todavía tiene stock/);
  debe(await dueno.rpc('ingresar_mercaderia', { p_tienda: T, p_datos: { proveedor: 'Taller Sur' }, p_items: [{ variante_id: v28.id, cantidad: 3, costo: 65 }] }));
  debe(await dueno.rpc('ajustar_stock', { p_tienda: T, p_ajustes: [{ variante_id: v28.id, stock: 6 }], p_motivo: 'Conteo' }));
  ok('ingreso y ajuste', debe(await dueno.from('variantes').select('stock').eq('id', v28.id).single()).stock === 6);
  m = debe(await dueno.rpc('puesta_en_marcha', { p_tienda: T })); ok('gestión lista', m.gestion_lista === true, m);

  console.log('\n3. Equipo y permisos');
  const cVend = correo('vendedor');
  r = await fn(dueno, 'equipo', { accion: 'crear_miembro', tienda_id: T, nombre: 'Vendedor', correo: cVend, clave: 'clave-larga-3', rol: 'vendedor' });
  ok('el dueño crea un vendedor', !!r.user_id, r); usuarios.push(r.user_id);
  const vend = await entrar(cVend, 'clave-larga-3');
  await falla('el vendedor no edita prendas', vend.rpc('guardar_prenda', { p_tienda: T, p_prenda: nueva('X'), p_variantes: vs }), /solo para el dueño/);
  await falla('el vendedor no ve reportes', vend.rpc('reporte', { p_tienda: T, p_desde: '2026-12-01', p_hasta: '2026-12-31' }), /dueño/);
  r = await fn(vend, 'equipo', { accion: 'cambiar_clave', tienda_id: T, user_id: usuarios[1], clave: 'robada-123' }); ok('el vendedor no cambia claves', !!r.error);
  const r2 = await fn(plat, 'equipo', { accion: 'crear_tienda', nombre: 'Vecina', slug: 'vecina-' + uid, nombre_dueno: 'V', correo: correo('vecina'), clave: 'clave-larga-4', ejemplo: true });
  tiendas.push(r2.tienda_id); const vecina = await entrar(correos.at(-1), 'clave-larga-4'); usuarios.push((await vecina.auth.getUser()).data.user.id);
  ok('tienda con ejemplo: 12 prendas', debe(await vecina.from('prendas').select('id')).length === 12);
  ok('una tienda no ve prendas de otra', debe(await vecina.from('prendas').select('id').eq('tienda_id', T)).length === 0);
  await falla('ni vende en ella', vecina.rpc('vender', { p_tienda: T, p_datos: { tipo: 'NV' }, p_items: [{ variante_id: v28.id, cantidad: 1 }], p_pagos: [] }), /acceso/);
  ok('un anónimo no lee tablas', !!(await anon.from('prendas').select('id')).error);

  console.log('\n3b. Completar datos por RUC y DNI');
  const doc = (c, tipo, numero, tienda_id = T) => fn(c, 'consulta-documento', { tienda_id, tipo, numero });
  const caido = (d) => /no responde/.test(d.mensaje ?? '');       // el padrón es un sitio aparte: si no contesta, no es un error de Percha
  let d = await doc(vend, 'ruc', '20131312955'); ok('RUC: razón social, dirección y estado', caido(d) || (d.fuente === 'sunat' && /SUPERINTENDENCIA/.test(d.nombre) && d.estado === 'ACTIVO' && !!d.calle && !!d.ubigeo), d);
  d = await doc(vend, 'ruc', '20131312954'); ok('RUC con un dígito mal', /no es válido/.test(d.error ?? ''), d);
  d = await doc(vecina, 'ruc', '20131312955'); ok('una tienda no consulta por otra', /No tienes acceso/.test(d.error ?? ''), d);
  d = await doc(plat, 'ruc', '20131312955', null); ok('la plataforma consulta al crear una tienda', caido(d) || d.fuente === 'sunat', d);
  d = await doc(dueno, 'ruc', '20131312955', null); ok('sin tienda, nadie más', /Indica la tienda/.test(d.error ?? ''), d);
  d = await doc(dueno, 'dni', '00000001', null); ok('ni por DNI', /Indica la tienda/.test(d.error ?? ''), d);
  await falla('el turno del DNI no se toca desde fuera', dueno.rpc('consulta_dni_turno'), /permission/);
  if (process.env.DNI_SIMULADO !== 'si') {        // solo el turno, sin consultar a nadie
    const turno = async () => debe(await srv.rpc('consulta_dni_turno')), t = [await turno(), await turno(), await turno()];
    ok('turnos del DNI: dos y a esperar', t[0] === 0 && t[1] === 0 && t[2] > 0 && t[2] <= 10000, t);
  }
  if (process.env.DNI_SIMULADO === 'si') {        // nunca se consultan DNI inventados en el servicio de verdad: podrían ser de alguien
    d = await doc(vend, 'dni', '00000001'); ok('DNI: apellidos y nombres', d.fuente === 'dni' && d.nombre === 'PRUEBA ÑAHUI UNO' && !('direccion' in d), d);
    debe(await vend.from('clientes').insert({ tienda_id: T, tipo_doc: '1', num_doc: '00000001', nombre: 'Uno Prueba', telefono: '987000111' }).select());
    d = await doc(vend, 'dni', '00000001'); ok('la segunda vez sale de tus clientes', d.fuente === 'clientes' && d.telefono === '987000111', d);
    d = await doc(plat, 'dni', '00000002', null); ok('la plataforma busca al dueño por su DNI', d.fuente === 'dni' && d.nombre === 'PRUEBA ÑAHUI DOS', d);
    d = await doc(vend, 'dni', '00000003'); ok('sin turno sigue con el padrón y deja escribir a mano', d.fuente !== 'dni' && (d.fuente === 'sunat' || d.reintentar === true), d);
  }

  console.log('\n3c. Tienda personal, con DNI y sin RUC');
  {
  const cPer = correo('personal'), sPer = `personal-${uid}`;
  r = await fn(plat, 'equipo', { accion: 'crear_tienda', nombre: 'Ropa Personal', slug: `mal-${uid}`, dni: '123', nombre_dueno: 'X', correo: correo('mal'), clave: 'clave-larga-7' }); ok('el DNI debe tener 8 dígitos', /8 dígitos/.test(r.error ?? ''), r);
  r = await fn(plat, 'equipo', { accion: 'crear_tienda', nombre: 'Ropa Personal', slug: sPer, dni: '00000001', razon_social: 'Prueba Ñahui Uno', nombre_dueno: 'Prueba Uno', correo: cPer, clave: 'clave-larga-7', ejemplo: true });
  ok('se crea con DNI', !!r.tienda_id, r); const P = r.tienda_id; tiendas.push(P); const per = await entrar(cPer, 'clave-larga-7'); usuarios.push((await per.auth.getUser()).data.user.id);
  const tp = debe(await per.from('tiendas').select('dni, ruc, sunat_entorno, afectacion_igv').eq('id', P).single()); ok('queda sin RUC y sin IGV', tp.dni === '00000001' && tp.ruc === null && tp.sunat_entorno === 'produccion' && tp.afectacion_igv === '20', tp);
  await falla('la tienda no cambia su DNI', per.from('tiendas').update({ dni: '00000002' }).eq('id', P), /permission/);
  const vPer = debe(await per.from('variantes').select('id, prenda_id').eq('tienda_id', P).gt('stock', 3).limit(1))[0], precioPer = Number(debe(await per.from('prendas').select('precio, precio_oferta').eq('id', vPer.prenda_id).single()).precio_oferta ?? debe(await per.from('prendas').select('precio').eq('id', vPer.prenda_id).single()).precio);
  const vendePer = (tipo, cliente) => per.rpc('vender', { p_tienda: P, p_datos: { tipo, clave: crypto.randomUUID(), cliente }, p_items: [{ variante_id: vPer.id, cantidad: 1 }], p_pagos: [{ medio: 'yape', monto: precioPer }] });
  await falla('no da boletas', vendePer('03'), /Sin RUC solo se dan notas de venta/); await falla('ni facturas', vendePer('01', { tipo_doc: '6', num_doc: '20131312955', nombre: 'SUNAT' }), /Sin RUC solo se dan notas de venta/);
  const nPer = debe(await vendePer('NV')); ok('da notas de venta sin IGV', nPer.tipo === 'NV' && nPer.estado === 'registrado' && Number(nPer.total) === precioPer && Number(nPer.total_igv) === 0, nPer);
  ok('la venta cuenta en su resumen', debe(await per.rpc('resumen_hoy', { p_tienda: P })).ventas_hoy === 1);
  await falla('no pasa a pruebas sin RUC', per.rpc('fijar_entorno', { p_tienda: P, p_entorno: 'beta' }), /registra el RUC/);
  ok('la plataforma la distingue', debe(await plat.rpc('plataforma_tiendas')).find((x) => x.id === P)?.dni === '00000001');
  debe(await per.from('tiendas').update({ direccion: 'Jr. Gamarra 1', ubigeo: '150115', telefono: '987654321' }).eq('id', P).select()); debe(await per.from('tienda_web').update({ whatsapp: '987654321', yape: '987654321', titular_pago: 'P', recojo: true, borrador: { v: 1, plantilla: 'x', paginas: [] } }).eq('tienda_id', P).select());
  await per.from('prendas').update({ web_estado: 'publicada' }).eq('id', vPer.prenda_id); const pub = await per.rpc('publicar_web', { p_tienda: P });
  debe(await per.from('tienda_web').update({ mapa: '-12.065123,-77.014987' }).eq('tienda_id', P).select());
  const mapaWeb = async () => debe(await anon.rpc('tienda_publica', { p_clave: sPer })).web, m1 = pub.error ? {} : await mapaWeb(); ok('sin permiso, la web no recibe el punto del mapa', m1.mostrar_mapa === false && m1.mapa === null, pub.error ?? m1);
  debe(await per.from('tienda_web').update({ mostrar_mapa: true }).eq('tienda_id', P).select()); const m2 = pub.error ? {} : await mapaWeb(); ok('con permiso, todos ven el punto exacto', m2.mostrar_mapa === true && m2.mapa === '-12.065123,-77.014987', m2);
  const wPer = pub.error ? null : debe(await anon.rpc('tienda_publica', { p_clave: sPer })); ok('su web avisa que es personal y no muestra el DNI', wPer?.tienda.personal === true && !JSON.stringify(wPer).includes('00000001'), pub.error ?? wPer?.tienda);
  debe(await per.from('tiendas').update({ ruc: '20100070970', razon_social: 'PRUEBA S.A.C.' }).eq('id', P).select()); const conRuc = debe(await per.from('tiendas').select('sunat_entorno, afectacion_igv').eq('id', P).single());
  ok('al registrar su RUC empieza en pruebas', conRuc.sunat_entorno === 'beta' && conRuc.afectacion_igv === '10', conRuc); const bPer = debe(await vendePer('03')); ok('y ya da boletas', bPer.tipo === '03' && bPer.entorno === 'beta' && Number(bPer.total_igv) > 0, bPer);
  debe(await per.from('tiendas').update({ ruc: null }).eq('id', P).select()); ok('si lo quita, vuelve a ser personal con su venta anterior', debe(await per.from('tiendas').select('sunat_entorno').eq('id', P).single()).sunat_entorno === 'produccion' && debe(await per.rpc('resumen_hoy', { p_tienda: P })).ventas_hoy === 1);
  }

  console.log('\n4. Caja y venta');
  const vender = (c, datos, items, pagos) => c.rpc('vender', { p_tienda: T, p_datos: { clave: crypto.randomUUID(), ...datos }, p_items: items, p_pagos: pagos });
  const ef = (monto) => [{ medio: 'efectivo', monto }];
  await falla('efectivo exige caja abierta', vender(vend, { tipo: '03' }, [{ variante_id: v28.id, cantidad: 1 }], ef(129.9)), /Abre tu caja/);
  const caja = debe(await vend.rpc('abrir_caja', { p_tienda: T, p_monto: 100 }));
  await falla('una sola caja por persona', vend.rpc('abrir_caja', { p_tienda: T, p_monto: 1 }), /Ya tienes/);
  const clave = crypto.randomUUID();
  const b1 = debe(await vender(vend, { tipo: '03', clave }, [{ variante_id: v28.id, cantidad: 2 }, { variante_id: pima.id, cantidad: 1, descuento: 2 }, { bolsas: 1 }], [{ medio: 'yape', monto: 100, referencia: '123' }, { medio: 'efectivo', monto: 198.3 }]));
  ok('total con oferta, descuento, bolsa e ICBPER', Number(b1.total) === 298.3 && Number(b1.total_icbper) === 0.5, b1);
  ok('gravado + IGV + ICBPER = total', Math.abs(b1.total_gravado + b1.total_igv + b1.total_icbper - b1.total) < 0.001);
  const rep = debe(await vender(vend, { tipo: '03', clave }, [{ variante_id: v28.id, cantidad: 2 }], ef(259.8))); ok('repetir la misma venta no la duplica', rep.id === b1.id);
  ok('descuenta stock', debe(await vend.from('variantes').select('stock').eq('id', v28.id).single()).stock === 4);
  await falla('cobro que no cuadra', vender(vend, { tipo: '03' }, [{ variante_id: v28.id, cantidad: 1 }], ef(100)), /no coincide/);
  await falla('sin stock no vende', vender(vend, { tipo: '03' }, [{ variante_id: v28.id, cantidad: 50 }], ef(1)), /No hay stock/);
  await falla('tope de descuento del vendedor', vender(vend, { tipo: '03' }, [{ variante_id: v28.id, cantidad: 1, descuento: 40 }], ef(89.9)), /hasta 10 %/);
  await falla('boleta mayor a 700 sin DNI', vender(dueno, { tipo: '03' }, [{ variante_id: pima.id, cantidad: 18 }], [{ medio: 'yape', monto: 718.2 }]), /700/);
  await falla('factura sin RUC', vender(vend, { tipo: '01' }, [{ variante_id: v30.id, cantidad: 1 }], ef(129.9)), /RUC/);
  const f1 = debe(await vender(vend, { tipo: '01', cliente: { tipo_doc: '6', num_doc: '20100070970', nombre: 'SUPERMERCADOS PERUANOS S.A.', direccion: 'Calle Morelli 181' } }, [{ variante_id: v30.id, cantidad: 3 }], [{ medio: 'transferencia', monto: 389.7 }]));
  ok('factura F001-1', f1.serie === 'F001' && f1.numero === 1);
  ok('el número no se gasta con ventas fallidas', debe(await vender(vend, { tipo: '03' }, [{ variante_id: v32.id, cantidad: 1 }], ef(129.9))).numero === 2);
  const nv = debe(await vender(vend, { tipo: 'NV' }, [{ variante_id: v32.id, cantidad: 1 }], ef(129.9)));
  ok('cliente guardado desde la factura', debe(await vend.from('clientes').select('*').eq('num_doc', '20100070970')).length === 1);
  const par = await Promise.all([1, 2, 3, 4].map(() => vender(dueno, { tipo: '03' }, [{ variante_id: v28.id, cantidad: 2 }], [{ medio: 'yape', monto: 259.8 }])));
  ok('ventas simultáneas no venden de más', par.filter((x) => !x.error).length === 2 && debe(await vend.from('variantes').select('stock').eq('id', v28.id).single()).stock === 0, par.map((x) => x.error?.message));

  console.log('\n5. SUNAT beta (envío real)');
  const env = (c, id) => fn(c, 'sunat', { accion: 'enviar', comprobante_id: id });
  const [e1, e2] = await Promise.all([env(vend, b1.id), env(vend, f1.id)]);
  ok('boleta aceptada', e1.estado === 'aceptado', e1); ok('factura aceptada', e2.estado === 'aceptado', e2);
  const fx = debe(await vend.from('comprobantes').select('*').eq('id', f1.id).single());
  ok('XML, CDR y hash guardados', !!fx.xml_path && !!fx.cdr_path && !!fx.hash, fx); ok('sin observaciones de SUNAT', !fx.sunat_observaciones, fx.sunat_observaciones);
  r = await env(vend, f1.id); ok('no se envía dos veces', /ya está aceptado/.test(r.error ?? ''), r);
  r = await env(vend, nv.id); ok('la nota de venta no va a SUNAT', /interna/.test(r.error ?? ''), r);
  const xml = await fetch(`${URL_}/functions/v1/percha-archivo-cpe?token=${f1.token}&tipo=xml`); ok('descarga pública del XML', xml.ok && (await xml.text()).includes('<Invoice'));

  console.log('\n6. Cambios y devoluciones');
  const its = debe(await vend.from('comprobante_items').select('*').eq('comprobante_id', b1.id).order('orden'));
  const nc = debe(await vend.rpc('emitir_nota_credito', { p_comprobante: b1.id, p_motivo_codigo: '07', p_motivo: 'Cambio de talla', p_items: [{ item_id: its[0].id, cantidad: 1 }], p_reembolso: 'vale' }));
  ok('nota de crédito BC01 por 129.90 con vale', nc.comprobante.serie === 'BC01' && Number(nc.comprobante.total) === 129.9 && /^V/.test(nc.vale), nc);
  ok('la prenda vuelve al stock', debe(await vend.from('variantes').select('stock').eq('id', v28.id).single()).stock === 1);
  const camb = debe(await vender(vend, { tipo: '03' }, [{ variante_id: v28.id, cantidad: 1 }], [{ medio: 'vale', monto: 129.9, referencia: nc.vale.toLowerCase() }]));
  ok('el vale paga la nueva prenda', camb.numero > 0);
  await falla('el vale no se usa dos veces', vender(vend, { tipo: '03' }, [{ variante_id: v32.id, cantidad: 1 }], [{ medio: 'vale', monto: 129.9, referencia: nc.vale }]), /le quedan/);
  await falla('no devuelve más de lo vendido', vend.rpc('emitir_nota_credito', { p_comprobante: b1.id, p_motivo_codigo: '07', p_motivo: 'Otra vez', p_items: [{ item_id: its[0].id, cantidad: 2 }], p_reembolso: 'vale' }), /solo quedan/);
  const nc2 = debe(await vend.rpc('emitir_nota_credito', { p_comprobante: b1.id, p_motivo_codigo: '06', p_motivo: 'Devolución total', p_items: null, p_reembolso: 'yape' }));
  ok('el resto completa la boleta', Math.abs(Number(nc.comprobante.total) + Number(nc2.comprobante.total) - Number(b1.total)) < 0.001, nc2.comprobante.total);
  const [e3, e4] = await Promise.all([env(vend, nc.comprobante.id), env(vend, nc2.comprobante.id)]);
  ok('notas de crédito aceptadas', e3.estado === 'aceptado' && e4.estado === 'aceptado', [e3, e4]);
  await falla('el vendedor no anula notas de venta', vend.rpc('anular_nota_venta', { p_id: nv.id, p_motivo: 'Error' }), /solo para el dueño/);
  debe(await dueno.rpc('anular_nota_venta', { p_id: nv.id, p_motivo: 'Error de registro' }));
  r = await fn(dueno, 'sunat', { accion: 'baja', comprobante_id: f1.id, motivo: 'Error en el RUC' });
  ok('baja de factura con ticket', r.estado === 'enviado', r);
  ok('factura en anulación', debe(await dueno.from('comprobantes').select('estado').eq('id', f1.id).single()).estado === 'anulando');
  const antes = debe(await dueno.from('variantes').select('stock').eq('id', v30.id).single()).stock;
  debe(await srv.rpc('sunat_lote_resultado', { p_lote: r.lote_id, r: { estado: 'aceptado', codigo: '0', descripcion: 'Aceptada' } }));
  ok('baja aceptada: anula y repone stock', debe(await dueno.from('comprobantes').select('estado').eq('id', f1.id).single()).estado === 'anulado' && debe(await dueno.from('variantes').select('stock').eq('id', v30.id).single()).stock === antes + 3);
  await env(vend, camb.id);
  r = await fn(dueno, 'sunat', { accion: 'baja', comprobante_id: camb.id, motivo: 'Error de digitación' }); ok('baja de boleta por resumen con ticket', r.estado === 'enviado', r);

  console.log('\n7. Cierre de caja');
  // 100 inicial + 198.30 + 129.90 (boleta) + 129.90 (nota de venta) − 129.90 (su anulación)
  const cierre = debe(await vend.rpc('cerrar_caja', { p_caja: caja, p_contado: 428.2 })); ok('efectivo esperado correcto', Number(cierre.esperado) === 428.2, cierre);

  console.log('\n8. Después la web');
  const dis = { version: 1, tema: {}, paginas: [{ id: 'inicio', titulo: 'Inicio', bloques: [] }] };
  debe(await dueno.from('tienda_web').update({ borrador: dis, whatsapp: '987654321', yape: '987654321', titular_pago: 'Dueña Prueba', zonas_envio: [{ nombre: 'Lima', costo: 10, plazo: '48 horas' }], envio_gratis_desde: 300 }).eq('tienda_id', T).select());
  await falla('falta autorizar prendas', dueno.rpc('publicar_web', { p_tienda: T }), /prendas autorizadas/);
  ok('antes de publicar la web no existe', debe(await anon.rpc('tienda_publica', { p_clave: slug })) === null);
  debe(await dueno.from('prendas').update({ web_estado: 'publicada' }).eq('id', P2).select());
  m = debe(await dueno.rpc('publicar_web', { p_tienda: T })); ok('web en línea', m.en_linea === true);
  let w = debe(await anon.rpc('tienda_publica', { p_clave: slug }));
  ok('solo sale la prenda autorizada', w.prendas.length === 1 && w.prendas[0].id === P2, w.prendas.map((p) => p.nombre));
  ok('sin costos ni número de Yape a la vista', !JSON.stringify(w).includes('costo_') && !('costo' in w.prendas[0]) && !('yape' in w.web));
  debe(await dueno.from('tienda_web').update({ borrador: { ...dis, prueba: 1 } }).eq('tienda_id', T).select());
  w = debe(await anon.rpc('tienda_publica', { p_clave: slug })); ok('el borrador no se ve hasta publicar', !('prueba' in w.diseno));

  console.log('\n9. Pedido del cliente');
  debe(await dueno.from('cupones').insert({ tienda_id: T, codigo: 'HOLA10', porcentaje: 10, minimo: 50 }).select());
  ok('cupón', debe(await anon.rpc('probar_cupon', { p_clave: slug, p_codigo: 'hola10', p_subtotal: 100 })).porcentaje === 10);
  const base = { nombre: 'Rosa Quispe', telefono: '987 111 222', entrega: 'envio', zona: 'Lima', direccion: 'Av. Brasil 100', distrito: 'Breña', metodo_pago: 'yape', acepta: true, tipo_doc: '1', num_doc: '45678912' };
  const pedir = (x, it) => anon.rpc('crear_pedido', { p_clave: slug, p_datos: { ...base, ...x }, p_items: it ?? [{ variante_id: pima.id, cantidad: 2, precio: 1 }] });
  await falla('sin aceptar datos', pedir({ acepta: false }), /Acepta/); await falla('celular mal', pedir({ telefono: '123' }), /9 dígitos/);
  await falla('zona inventada', pedir({ zona: 'Marte' }), /zona/); await falla('prenda no autorizada', pedir({}, [{ variante_id: v32.id, cantidad: 1 }]), /ya no está disponible/);
  await falla('más de lo que hay', pedir({}, [{ variante_id: pima.id, cantidad: 45 }]), /quedan/);
  const ped = debe(await pedir({ cupon: 'HOLA10' }));
  ok('el servidor pone el precio: 2 × 39.90 − 10 % + 10', Number(ped.total) === 81.82, ped);
  let pp = debe(await anon.rpc('pedido_publico', { p_token: ped.token })); ok('seguimiento con datos de pago', pp.pago.destino === '987654321' && pp.nombre === 'Rosa', pp);
  debe(await anon.rpc('informar_pago_pedido', { p_token: ped.token, p_operacion: '00123456' }));
  const pid = debe(await vend.from('pedidos').select('id').eq('tienda_id', T).single()).id;
  await falla('no se entrega sin cobrar', vend.rpc('mover_pedido', { p_id: pid, p_estado: 'entregado' }), /Cobra el pedido/);
  const cp = debe(await vend.rpc('cobrar_pedido', { p_id: pid, p_datos: { tipo: '03', cliente: { tipo_doc: '1', num_doc: '45678912', nombre: 'Rosa Quispe' } }, p_pagos: [{ medio: 'yape', monto: 81.82, referencia: '00123456' }] }));
  ok('boleta del pedido por el total', Number(cp.total) === 81.82, cp); r = await env(vend, cp.id); ok('boleta con envío aceptada por SUNAT', r.estado === 'aceptado', r);
  debe(await vend.rpc('mover_pedido', { p_id: pid, p_estado: 'enviado' })); debe(await vend.rpc('mover_pedido', { p_id: pid, p_estado: 'entregado' }));
  pp = debe(await anon.rpc('pedido_publico', { p_token: ped.token })); ok('entregado, con comprobante y sin datos de pago', pp.estado === 'entregado' && !!pp.comprobante_token && pp.pago === null, pp);
  const cpub = debe(await anon.rpc('comprobante_publico', { p_token: pp.comprobante_token })); ok('comprobante público sin costos', cpub.items.length === 2 && !('costo_unitario' in cpub.items[0]));
  ok('un comprobante sin Shalom no lleva seguimiento', !('shalom' in cpub));
  ok('consulta con los datos impresos', debe(await anon.rpc('buscar_comprobante', { p_clave: slug, p_tipo: '03', p_serie: 'B001', p_numero: cp.numero, p_fecha: cp.fecha_emision, p_total: 81.82 })) === cp.token);

  console.log('\n9b. El comprador escribe su DNI o RUC y se llenan sus datos');
  {
    const web = (tipo, numero, clave = slug) => fn(anon, 'consulta-documento', { web: clave, tipo, numero }), turno = async (quien, dni) => debe(await srv.rpc('consulta_web_turno', { p_clave: slug, p_quien: quien, p_dni: dni }));
    let w = await web('ruc', '20131312955'); ok('RUC sin tener cuenta: razón social, dirección y distrito', caido(w) || (/SUPERINTENDENCIA/.test(w.nombre) && !!w.calle && !!w.distrito && w.estado === 'ACTIVO'), w);
    w = await web('ruc', '20131312954'); ok('RUC mal escrito', /no es válido/.test(w.error ?? ''), w);
    w = await web('ruc', '20131312955', `no-hay-${uid}`); ok('una tienda que no está en línea no consulta', /no está disponible/.test(w.error ?? ''), w);
    w = await fn(anon, 'consulta-documento', { tienda_id: T, tipo: 'ruc', numero: '20131312955' }); ok('sin sesión no se entra por la gestión', !!w.error && !w.nombre, w);
    await falla('el tope no se toca desde fuera', anon.rpc('consulta_web_turno', { p_clave: slug, p_quien: 'x', p_dni: true }), /permission/);
    if (process.env.DNI_SIMULADO === 'si') {
      await new Promise((r) => setTimeout(r, 10500));
      w = await web('dni', '00000001'); ok('DNI: primero el nombre, y sin el celular que la tienda tiene guardado', w.fuente === 'dni' && w.nombre === 'UNO PRUEBA ÑAHUI' && !('telefono' in w) && !('correo' in w), w);
      await new Promise((r) => setTimeout(r, 10500));
    }
    const a = `a-${uid}`, t = [await turno(a, true), await turno(a, true)]; ok('la web usa un solo turno de DNI cada 10 segundos', t[1] === 'padron', t);
    for (let i = 0; i < 6; i++) await turno(a, false);
    ok('a la novena vez en 10 minutos, espera', await turno(a, false) === 'espera'); ok('y a otro visitante no le afecta', await turno(`b-${uid}`, false) === 'si');
    let i = 0; for (; i < 12; i++) { w = await web('ruc', '20131312955'); if (/a mano/.test(w.mensaje ?? '') && !caido(w)) break; } ok('quien insiste por la web llega al tope', i < 12, w);
  }

  console.log('\n9c. Envío por Shalom');
  {
    const lista = async () => debe(await anon.rpc('agencias_envio')), tel = () => '9' + String(Math.floor(Math.random() * 1e8)).padStart(8, '0');
    const sh = (x = {}, n = 1) => pedir({ zona: null, direccion: null, distrito: null, tipo_doc: '0', num_doc: '', courier: 'shalom', recibe_nombre: 'Juan Pérez Prueba', recibe_doc: '45678912', telefono: tel(), ...x }, [{ variante_id: pima.id, cantidad: n }]);
    const suyo = async (token) => debe(await vend.from('pedidos').select('*').eq('token', token).single()), ver = async (token) => debe(await anon.rpc('pedido_publico', { p_token: token }));
    await falla('si la tienda no lo activó, no se ofrece', sh(), /no envía por Shalom/); ok('ni sale en la web', debe(await anon.rpc('tienda_publica', { p_clave: slug })).web.shalom === null);
    debe(await dueno.from('tienda_web').update({ shalom: true, shalom_plazo: '2 a 4 días', contraentrega: true }).eq('tienda_id', T).select());
    let s = debe(await anon.rpc('tienda_publica', { p_clave: slug })).web.shalom; ok('la web lo ofrece: el envío se paga al recoger', s.costo === null && s.plazo === '2 a 4 días', s);
    await falla('las agencias no se cambian desde fuera', dueno.rpc('agencias_guardar', { p_version: 'x', p_lista: [] }), /permission/); await falla('ni se lee la tabla', anon.from('agencias').select('id'), /permission/);
    if (!(await lista()).length) {
      await falla('sin la lista, se escribe la agencia', sh(), /Elige la agencia/); const p = debe(await sh({ agencia: 'Av. Tahuantinsuyo, Trujillo' })); ok('y el pedido entra', (await ver(p.token)).agencia.nombre === 'Av. Tahuantinsuyo, Trujillo');
      debe(await srv.rpc('agencias_guardar', { p_version: 'prueba', p_lista: Array.from({ length: 120 }, (_, i) => ({ id: 9000000 + i, nombre: `Agencia ${i}`, direccion: `Av. Prueba ${i}`, departamento: 'La Libertad', provincia: 'Trujillo', distrito: 'La Esperanza', ubigeo: '130105', lat: -8.08, lng: -79.04, horario: 'Lunes a sábados de 8:00 a 20:00' })) }));
    }
    const l = await lista(), a = l[0]; ok('lista de agencias', l.length >= 100 && a.length === 9 && !!a[1] && !!a[5], a);
    await falla('una lista incompleta no borra la que hay', srv.rpc('agencias_guardar', { p_version: 'x', p_lista: [{ id: 1, nombre: 'x', direccion: 'x', departamento: 'x', provincia: 'x', distrito: 'x' }] }), /incompleta/); ok('siguen todas', (await lista()).length === l.length);
    debe(await srv.rpc('agencias_turno')); ok('la lista se lee una vez al día', debe(await srv.rpc('agencias_turno')).turno === false);
    const con = { agencia_id: a[0] };
    await falla('agencia inventada', sh({ agencia_id: 12345678, agencia: 'Cualquiera de Lima' }), /Elige la agencia/); await falla('sin el documento de quien recoge', sh({ ...con, recibe_doc: '123' }), /documento de quien recoge/); await falla('sin apellidos', sh({ ...con, recibe_nombre: 'Juancito' }), /apellidos/);
    await falla('no se paga al recibir', sh({ ...con, metodo_pago: 'contraentrega' }), /se pagan antes/);
    const p1 = debe(await sh(con)); let q = await ver(p1.token), f = await suyo(p1.token);
    ok('el envío no se suma: se paga al recoger', Number(p1.total) === 39.9 && q.flete_destino === true && q.courier === 'shalom' && q.agencia.nombre === a[1] && q.envio === null, q); ok('quien mira el enlace no ve el documento completo', q.recibe.documento === '•••••912' && q.recibe.nombre === 'Juan' && !JSON.stringify(q).includes('45678912'), q.recibe);
    ok('la tienda sí ve quién recoge y dónde', f.recibe_doc === '45678912' && f.recibe_nombre === 'Juan Pérez Prueba' && f.direccion.includes(a[2].slice(0, 20)) && f.distrito.startsWith(a[3]), f);
    const anota = (quien, d = {}) => quien.rpc('registrar_envio', { p_id: f.id, p_orden: '12345678', p_codigo: 'c7p9', p_clave: '4821', ...d });
    await falla('un visitante no anota envíos', anota(anon), /permission/); await falla('número de orden corto', anota(vend, { p_orden: '12' }), /número de orden/); await falla('la clave tiene 4 dígitos', anota(vend, { p_clave: '48' }), /4 dígitos/); await falla('primero sale y después llega', vend.rpc('envio_llego', { p_id: f.id }), /Primero anota/);
    await falla('ni se anota en un pedido que no va por Shalom', vend.rpc('registrar_envio', { p_id: pid, p_orden: '12345678', p_codigo: 'C7P9' }), /no va por Shalom/);
    debe(await anota(vend)); q = await ver(p1.token); ok('sale por Shalom, y sin pagar completo no se ve la clave', q.estado === 'enviado' && q.envio.orden === '12345678' && q.envio.codigo === 'C7P9' && q.envio.con_clave && q.envio.clave === null && !JSON.stringify(q).includes('4821'), q.envio);
    debe(await vend.rpc('envio_llego', { p_id: f.id })); ok('llegó a la agencia', !!(await ver(p1.token)).envio.llego_at);
    debe(await vend.rpc('cobrar_pedido', { p_id: f.id, p_datos: { tipo: 'NV' }, p_pagos: [{ medio: 'yape', monto: 39.9 }] })); q = await ver(p1.token); ok('con el pago completo aparece la clave y sigue enviado', q.envio.clave === '4821' && q.estado === 'enviado', q);
    const ticket = async (token) => debe(await anon.rpc('comprobante_publico', { p_token: token }))?.shalom;
    const agencia = await ticket(q.comprobante_token);
    ok('ticket en agencia sin clave ni datos privados', !!agencia?.llego_at && !!agencia.enviado &&
      Object.keys(agencia).sort().join() === 'entregado,enviado,estado,estimado,llego_at,preparando,rastreo', agencia);
    ok('el token del pedido no sirve para buscar el comprobante', !await ticket(p1.token));
    debe(await anota(vend, { p_clave: '4822' })); ok('se puede corregir', (await ver(p1.token)).envio.clave === '4822'); debe(await vend.rpc('mover_pedido', { p_id: f.id, p_estado: 'entregado' })); await falla('entregado ya no se corrige', anota(vend), /ya está entregado/);
    ok('la entrega manual queda en el ticket', !!(await ticket(q.comprobante_token))?.entregado);
    debe(await dueno.from('tienda_web').update({ shalom_costo: 15, envio_gratis_desde: 100 }).eq('tienda_id', T).select()); const p2 = debe(await sh({ ...con, recibe_doc: 'ce1234567' })); f = await suyo(p2.token); ok('si la tienda cobra el envío, se suma', Number(p2.total) === 54.9 && !f.flete_destino && f.recibe_doc === 'CE1234567', f);
    const c2 = debe(await vend.rpc('cobrar_pedido', { p_id: f.id, p_datos: { tipo: 'NV' }, p_pagos: [{ medio: 'yape', monto: 54.9 }] })); ok('y sale en el comprobante', debe(await vend.from('comprobante_items').select('descripcion, total').eq('comprobante_id', c2.id)).some((i) => i.descripcion === 'Envío por Shalom' && Number(i.total) === 15));
    const inicio = await ticket(c2.token);
    ok('ticket pagado antes del despacho', inicio?.estado === 'preparando' && !inicio.enviado && !inicio.estimado, inicio);
    ok('gratis desde el monto de la tienda', Number(debe(await sh(con, 3)).total) === 119.7); const n = debe(await anon.rpc('crear_pedido', { p_clave: slug, p_datos: { ...base, telefono: tel() }, p_items: [{ variante_id: pima.id, cantidad: 1 }] })); ok('el envío por zona sigue igual', Number(n.total) === 49.9 && (await ver(n.token)).courier === null, n);
    // rastreo automático
    const llave = LLAVE, conecta = (quien, l = llave) => fn(quien, 'rastreo', { accion: 'conectar', tienda_id: T, llave: l });
    ok('un vendedor no conecta el rastreo', /Solo el dueño/.test((await conecta(vend)).error ?? '')); ok('ni otra persona', /No tienes acceso|Inicia sesión|venció/.test((await conecta(anon)).error ?? '')); ok('una llave a medias se avisa', /Revisa la llave/.test((await conecta(dueno, 'corta')).error ?? ''));
    await falla('las llaves no se piden desde fuera', dueno.rpc('rastreo_turno', { p_tienda: T }), /permission/); await falla('ni se anota un rastreo inventado', dueno.rpc('rastreo_anotar', { p_tienda: T, p_lista: [] }), /permission/); await falla('ni se lee dónde está guardada', dueno.from('rastreos').select('secreto_id'), /permission/);
    const envia = async (orden) => { const p = debe(await sh(con)), g = await suyo(p.token); debe(await vend.rpc('registrar_envio', { p_id: g.id, p_orden: orden, p_codigo: 'C7P9', p_clave: '4821' })); return { ...g, token: p.token, ver: () => ver(p.token), paga: async () => debe(await vend.rpc('cobrar_pedido', { p_id: g.id, p_datos: { tipo: 'NV' }, p_pagos: [{ medio: 'yape', monto: Number(p.total) }] })) }; };
    const anotar = (id, orden, x) => srv.rpc('rastreo_anotar', { p_tienda: T, p_lista: [{ id, orden, eventos: [], aviso: null, cuando: null, ...x }] });
    {
      debe(await srv.rpc('rastreo_conectar', { p_tienda: T, p_llave: llave, p_restantes: 200 })); ok('el dueño ve su rastreo, el vendedor no', debe(await dueno.from('rastreos').select('restantes'))[0]?.restantes === 200 && debe(await vend.from('rastreos').select('restantes')).length === 0);
      const x = await envia('70000099'); let t = debe(await srv.rpc('rastreo_turno', { p_tienda: T }));
      ok('se pide lo que está en camino, con su llave', t.length === 1 && t[0].llave === llave && t[0].pedidos.some((y) => y.id === x.id && y.orden === '70000099' && !y.registrado) && !/45678912|Juan/.test(JSON.stringify(t)), t); ok('y no dos veces seguidas', debe(await srv.rpc('rastreo_turno', { p_tienda: T })).length === 0);
      ok('el respaldo no duplica el turno que acaba de tomar el servidor', !debe(await srv.rpc('rastreo_turno', {})).some((z) => z.tienda === T));
      const ev = [{ cuando: new Date().toISOString(), texto: 'En destino', lugar: 'Trujillo' }], llegan = async () => debe(await srv.rpc('llegadas_por_avisar')).filter((n) => n.slug === slug); await llegan(); debe(await srv.from('pedidos').update({ correo: 'comprador@example.com' }).eq('id', x.id).select());
      debe(await anotar(x.id, '70000099', { rastreo: 'llego', eventos: ev, cuando: ev[0].cuando })); const nuevos = await llegan(); ok('al llegar se escribe al comprador una vez', nuevos.length === 1 && nuevos[0].numero === x.numero && nuevos[0].pagado === false && (await llegan()).length === 0, nuevos);
      await falla('la lista de correos es solo del servidor', dueno.rpc('llegadas_por_avisar'), /permission/);
      let y = await x.ver(); ok('el comprador ve que llegó y los movimientos', !!y.envio.llego_at && y.envio.rastreo === 'llego' && y.envio.eventos[0].texto === 'En destino' && y.estado === 'enviado' && y.envio.clave === null, y.envio);
      debe(await anotar(x.id, '70000099', { rastreo: 'en_camino', eventos: ev })); ok('lo que llegó no vuelve atrás', (await x.ver()).envio.rastreo === 'llego'); debe(await anotar(x.id, '11111111', { rastreo: 'entregado' })); ok('lo leído de otro número no cuenta', (await x.ver()).envio.rastreo === 'llego');
      debe(await anotar(x.id, '70000099', { rastreo: 'entregado', eventos: ev })); y = await x.ver(); ok('entregado sin cobrar sigue abierto', y.estado === 'enviado' && y.envio.rastreo === 'entregado'); await x.paga(); const w = await x.ver(); ok('y al cobrarlo se cierra solo, con su hora', w.estado === 'entregado' && !!w.pasos.entregado, w.pasos);
      const z = await envia('70000098'); debe(await anotar(z.id, '70000098', { rastreo: 'problema', aviso: 'Revisa el número' })); debe(await vend.rpc('registrar_envio', { p_id: z.id, p_orden: '70000097', p_codigo: 'C7P9', p_clave: '4821' })); const g = debe(await vend.from('pedidos').select('envio_rastreo, envio_aviso, envio_eventos').eq('id', z.id).single()); ok('al corregir el número se empieza de nuevo', g.envio_rastreo === null && g.envio_aviso === null && g.envio_eventos.length === 0, g);
      await falla('un vendedor no lo apaga', vend.rpc('rastreo_desconectar', { p_tienda: T }), /Solo el dueño/); debe(await dueno.rpc('rastreo_desconectar', { p_tienda: T })); ok('el dueño sí', debe(await dueno.from('rastreos').select('restantes')).length === 0);
    }
    {          // rastreo propio: los avisos que lee el celular de la tienda
      const tel = debe(await anon.rpc('telefono_vincular', { p_codigo: debe(await dueno.rpc('vincular_telefono', { p_tienda: T, p_nombre: 'Celular Shalom' })).codigo, p_modelo: 'Prueba' })); let k = 0;
      const manda = async (texto, x = {}) => debe(await anon.rpc('telefono_avisos', { p_llave: tel.llave, p_lee: true, p_avisos: [{ clave: `${uid}-${++k}`, fuente: 'app', texto, fecha: new Date().toISOString(), ...x }] })).avisos[0], hace = (horas) => new Date(Date.now() - horas * 3600e3).toISOString(), atras = async (g, horas) => debe(await srv.from('pedidos').update({ envio_at: hace(horas) }).eq('id', g.id).select());
      await falla('sin la llave del celular no entra ningún aviso', anon.rpc('telefono_avisos', { p_llave: 'inventada', p_avisos: [] }), /ya no está vinculado/); const vacio = debe(await anon.rpc('telefono_avisos', { p_llave: tel.llave, p_lee: true })); ok('el celular sabe si la tienda usa Shalom', vacio.usa === true && vacio.avisos.length === 0, vacio); ok('y la tienda, que ya los lee', !!debe(await dueno.from('telefonos_pago').select('nombre, shalom_at')).find((f) => f.nombre === 'Celular Shalom').shalom_at);
      const dias = (n) => new Date(Date.now() - 5 * 3600e3 + n * 864e5).toISOString().slice(0, 10), a = await envia('80000011'), b = await envia('80000022'); let y = await a.ver(); ok('sale la fecha en que debería llegar', y.envio.estimado?.join() === `${dias(2)},${dias(4)}`, y.envio);
      let z = await manda('Shalom\nTu envío 80000011 está en tránsito. Te avisaremos cuando llegue a destino.'); y = await a.ver(); ok('un aviso con el número mueve solo su pedido', z.estado === 'aplicado' && z.detalle === `Pedido ${a.numero}: en camino` && y.envio.rastreo === 'en_camino' && y.envio.eventos[0].texto === 'En camino' && (await b.ver()).envio.rastreo === null, [z, y.envio]);
      const rep = { clave: `${uid}-1` }; await manda('Shalom\nTu envío 80000011 está en tránsito. Te avisaremos cuando llegue a destino.', rep); ok('el mismo aviso no cuenta dos veces', (await a.ver()).envio.eventos.length === 1);
      z = await manda('Tu envío 80000011 llegó a la agencia Prueba. Recógelo con tu DNI.'); y = await a.ver(); ok('llegó a la agencia, sin contarle al comprador el texto original', z.estado === 'aplicado' && !!y.envio.llego_at && y.envio.estimado === null && y.envio.eventos.map((e) => e.texto).join() === 'Llegó a la agencia,En camino' && !JSON.stringify(y).includes('Recógelo con tu DNI'), y.envio);
      await manda('Tu envío 80000011 está en camino', { fecha: hace(1) }); ok('un aviso atrasado no lo devuelve al camino', (await a.ver()).envio.eventos[0].texto === 'Llegó a la agencia');
      z = await manda('Tu envío llegó a destino'); ok('sin número y recién enviado, no se adivina', z.estado === 'por_reconocer' && !(await b.ver()).envio.llego_at, z); const c = await envia('80000033'); await atras(b, 30); await atras(c, 30);
      z = await manda('Tu envío llegó a destino.'); ok('sin número y con dos en camino, tampoco', z.estado === 'por_reconocer', z); debe(await dueno.rpc('envio_llego', { p_id: c.id })); z = await manda('¡Tu envío ya llegó a destino!'); ok('sin número tampoco se adivina con un único envío', z.estado === 'por_reconocer' && !(await b.ver()).envio.llego_at, z);
      for (const [fuente, texto] of [
        ['sms', 'Orden 80000022 entregada'], ['whatsapp', 'Tu envío 80000022 ha sido entregado'],
        ['app', '¿Tu envío 80000022 fue entregado?'], ['app', 'Si tu pedido 80000022 fue entregado, avísanos'],
        ['app', 'Tu envío 80000022 todavía no está listo para recoger'],
        ['app', 'Orden 80000022 pendiente de entrega'], ['app', 'Orden 80000022 será entregada mañana'],
      ]) {
        const aviso = await manda(texto, { fuente });
        ok('se revisa sin avanzar: ' + fuente + ' ' + texto, aviso.estado === 'por_reconocer' && !(await b.ver()).envio.llego_at, aviso);
      }
      z = await manda('Tu paquete fue entregado'); ok('una entrega sin número nunca se da por hecha', z.estado === 'por_reconocer', z); await b.paga(); z = await manda('Tu envío N° 080000022 fue entregado con éxito'); ok('con número, el pedido pagado se cierra solo', z.estado === 'aplicado' && (await b.ver()).estado === 'entregado', z);
      const final = await ticket((await b.ver()).comprobante_token);
      ok('el aviso automático actualiza el ticket pagado', final?.estado === 'entregado' && final.rastreo === 'entregado' && !!final.entregado && !final.estimado, final);
      z = await manda('Envía con 20% de descuento a todo el Perú'); ok('la publicidad no molesta', z.estado === 'descartado', z); ok('y los códigos de acceso ni se guardan', (await manda('Tu código de verificación es 445566')) === undefined && !debe(await srv.from('avisos_envio').select('texto').eq('tienda_id', T)).some((q) => /445566/.test(q.texto)));
      const otro = debe(await anon.rpc('telefono_vincular', { p_codigo: debe(await dueno.rpc('vincular_telefono', { p_tienda: T, p_nombre: 'Segundo celular' })).codigo })), n0 = async () => debe(await srv.from('avisos_envio').select('id').eq('tienda_id', T)).length, antes = await n0();
      const uno = { p_lee: true, p_avisos: [{ clave: `${uid}-otro`, fuente: 'app', texto: 'Tu paquete fue entregado', fecha: new Date().toISOString() }] }; debe(await anon.rpc('telefono_avisos', { p_llave: otro.llave, ...uno })); ok('el mismo aviso en dos celulares es uno solo', await n0() === antes, [antes, await n0()]);
      const d = await envia('80000044'); z = await manda('Tu guía 99887766 se encuentra en destino'); ok('un número desconocido queda por reconocer', z.estado === 'por_reconocer', z); const pend = debe(await vend.from('avisos_envio').select('id, texto, lectura').eq('estado', 'por_reconocer').like('texto', '%99887766%').single()); ok('la tienda lo ve, con lo que se entendió', pend.lectura === 'llego', pend);
      await falla('desde fuera no se resuelve', anon.rpc('resolver_aviso', { p_id: pend.id }), /permission/); await falla('ni con un pedido que no va en camino', vend.rpc('resolver_aviso', { p_id: pend.id, p_pedido: b.id, p_lectura: 'llego' }), /no está en camino/); debe(await vend.rpc('resolver_aviso', { p_id: pend.id, p_pedido: d.id, p_lectura: 'en_camino' })); z = await manda('Tu guía 99887766 está disponible para recojo'); ok('y el siguiente con ese número ya se reconoce solo', z.detalle === `Pedido ${d.numero}: llegó a la agencia`, z);
      const e = debe(await sh(con)), g = await suyo(e.token); z = await manda('Tu envío 80000055 está en tránsito'); ok('Shalom avisó antes de anotarlo', z.estado === 'por_reconocer'); debe(await vend.rpc('registrar_envio', { p_id: g.id, p_orden: '80000055', p_codigo: 'C7P9' })); ok('al anotarlo se pone al día', (await ver(e.token)).envio.rastreo === 'en_camino');
      z = await manda('No se pudo entregar tu envío 80000055'); ok('un problema se le dice a la tienda, no al comprador', /Shalom avisó/.test((await suyo(e.token)).envio_aviso) && !/No se pudo/.test(JSON.stringify(await ver(e.token))), z);
      await falla('sin pagar no se cierra desde el enlace', anon.rpc('pedido_recogido', { p_token: d.token }), /todavía no/); await d.paga(); debe(await anon.rpc('pedido_recogido', { p_token: d.token })); y = await d.ver(); ok('el comprador confirma que lo recogió', y.estado === 'entregado' && y.envio.eventos[0].texto === 'Confirmaste que lo recogiste', y);
      await falla('desde fuera no se leen', anon.from('avisos_envio').select('id'), /permission/);
      const varios = await manda('Orden 80000011 entregada, orden 80000055 en camino');
      ok('dos órdenes distintas requieren revisión y no cierran paquetes', varios.estado === 'por_reconocer' &&
        (await a.ver()).envio.rastreo === 'llego' && (await ver(e.token)).envio.rastreo === 'problema', varios);
      const lote = async (avisos) => debe(await anon.rpc('telefono_avisos', { p_llave: tel.llave, p_lee: true, p_avisos: avisos })).avisos;
      const avisos = [
        { clave: `${uid}-mal`, fuente: 'app', texto: 'Orden 80000055 entregada', fecha: 'sin fecha' },
        { clave: `${uid}-bien`, fuente: 'app', texto: 'Orden 80000055 llegó a destino', fecha: hace(0) },
      ];
      const recuperado = await lote(avisos);
      ok('una fecha dañada queda para revisión sin bloquear el lote', recuperado[0].estado === 'por_reconocer' &&
        recuperado[1].estado === 'aplicado' && (await ver(e.token)).envio.rastreo === 'llego', recuperado);
      await manda('Se registró tu envío 80000055', { fecha: hace(2) });
      await lote(avisos);
      ok('sin duplicados ni retrocesos al volver la conexión', (await ver(e.token)).envio.eventos.map((m) => m.texto).join() === 'Llegó a la agencia,En camino');
      await atras(c, 24 * 60);
      ok('una orden antigua sola no confirma entrega', (await manda('Orden 80000033 entregada')).estado === 'por_reconocer');
      ok('una orden antigua sigue activa con su código', (await manda('Orden 80000033 C7P9 entregada')).estado === 'aplicado' && (await c.ver()).envio.rastreo === 'entregado');
      if (process.env.DNI_SIMULADO) {
        for (let i = 0; i < 6; i++) {
          const bloque = Array.from({ length: 40 }, (_, j) => ({ clave: `${uid}-prueba-${i}-${j}`, fuente: 'app', texto: 'Orden 80000055 llegó a destino', fecha: hace(0) }));
          const recibidos = await lote(bloque);
          ok(`40 avisos sin cuenta externa, lote ${i + 1}`, recibidos.length === bloque.length && recibidos.every((r) => r.estado === 'aplicado'));
        }
        ok('240 avisos de llegada dejan un solo movimiento', (await ver(e.token)).envio.eventos.length === 2);
      }
    }
    if (process.env.DNI_SIMULADO) {          // con el 17TRACK de mentira del equipo de pruebas
      ok('una llave falsa se rechaza', /no reconoce la llave/.test((await conecta(dueno, llave.replace('P', 'X'))).error ?? '')); r = await conecta(dueno); ok('se conecta con la llave buena', r.revisadas !== undefined && !r.error, r);
      const n = '7' + String(Date.now() % 1e7).padStart(7, '0').slice(0, 6) + '1', a1 = await envia(n), a2 = await envia(n.slice(0, -1) + '0'), revisa = async () => { debe(await srv.from('rastreos').update({ intento_at: null }).eq('tienda_id', T).select()); return fn(vend, 'rastreo', { accion: 'revisar', tienda_id: T }); }, va = async () => (await a1.ver()).envio.rastreo;
      await revisa(); ok('al anotar el envío queda registrado', await va() === 'registrado'); ok('y se ve cuántos quedan', debe(await dueno.from('rastreos').select('restantes'))[0].restantes < 200); await a1.paga(); const visto = []; for (let i = 0; i < 4; i++) { await revisa(); visto.push(await va()); }
      const y = await a1.ver(); ok('avanza solo hasta entregado', visto.join() === 'en_camino,en_camino,llego,entregado' && y.estado === 'entregado' && y.envio.eventos.length === 4 && !!y.pasos.entregado, visto); ok('lo que no aparece sigue esperando', (await a2.ver()).envio.rastreo === 'registrado');
      debe(await srv.from('rastreos').update({ intento_at: null }).eq('tienda_id', T).select()); r = await fn(anon, 'rastreo', { accion: 'cola' }); ok('la tarea de cada media hora no devuelve nada privado', Object.keys(r).join() === 'revisadas', r);
      const respaldo = await fn(anon, 'rastreo', { accion: 'cola', solo_rastreo: true });
      ok('el respaldo de GitHub solo recibe contadores y omite el turno reciente', Object.keys(respaldo).sort().join() === 'fallos,revisadas' && respaldo.revisadas === 0 && respaldo.fallos === 0, respaldo);
      debe(await dueno.rpc('rastreo_desconectar', { p_tienda: T }));
    }
    debe(await dueno.from('tienda_web').update({ shalom: false, shalom_costo: null, envio_gratis_desde: null, contraentrega: false }).eq('tienda_id', T).select());
  }

  console.log('\n10. Libro de reclamaciones, reportes y suspensión');
  const rec = { tipo: 'reclamo', nombre: 'Rosa Quispe', tipo_doc: '1', num_doc: '45678912', direccion: 'Av. Brasil 100', telefono: '987111222', correo: 'rosa@example.com', bien: 'producto', bien_detalle: 'Polo pima', monto: '39.90', detalle: 'Llegó con una mancha', pedido: 'Cambio de prenda' };
  await falla('reclamo incompleto', anon.rpc('registrar_reclamo', { p_clave: slug, p_datos: { ...rec, detalle: '' } }), /obligatorios/);
  const tk = debe(await anon.rpc('registrar_reclamo', { p_clave: slug, p_datos: rec }));
  const rid = debe(await dueno.from('reclamos').select('id').eq('tienda_id', T).single()).id;
  ok('el vendedor no ve reclamos', debe(await vend.from('reclamos').select('id')).length === 0);
  debe(await dueno.rpc('responder_reclamo', { p_id: rid, p_respuesta: 'Te cambiamos la prenda hoy mismo.' }));
  ok('el cliente ve la respuesta', /cambiamos/.test(debe(await anon.rpc('reclamo_publico', { p_token: tk })).respuesta));
  const hoy = new Date(Date.now() - 5 * 3600e3).toISOString().slice(0, 10);
  const rp = debe(await dueno.rpc('reporte', { p_tienda: T, p_desde: hoy, p_hasta: hoy }));
  const docs = debe(await dueno.from('comprobantes').select('tipo, total, estado').eq('tienda_id', T)).filter((d) => ['emitido', 'aceptado', 'anulando', 'registrado'].includes(d.estado));
  ok('el reporte cuadra con los comprobantes', Math.abs(Number(rp.ventas) - docs.reduce((a, d) => a + (d.tipo === '07' ? -1 : 1) * d.total, 0)) < 0.01, rp.ventas);
  ok('resumen de hoy', debe(await vend.rpc('resumen_hoy', { p_tienda: T })).dias.length === 14);
  debe(await plat.rpc('plataforma_editar_tienda', { p_tienda: T, p_datos: { activa: false } }));
  await falla('suspendida no vende', vender(dueno, { tipo: 'NV' }, [{ variante_id: pima.id, cantidad: 1 }], [{ medio: 'yape', monto: 39.9 }]), /suspendida/);
  ok('suspendida sale de línea', debe(await anon.rpc('tienda_publica', { p_clave: slug })) === null);
  ok('suspendida sí consulta', debe(await dueno.from('prendas').select('id')).length === 2);
  r = await fn(vend, 'consulta-documento', { tienda_id: T, tipo: 'ruc', numero: '20131312955' }); ok('suspendida no consulta documentos', /suspendida/.test(r.error ?? ''), r);

  console.log('\n11. Locales, reservas y separaciones');
  {
    const cL = correo('locales'), sL = `locales-${uid}`; r = await fn(plat, 'equipo', { accion: 'crear_tienda', nombre: 'Dos Locales', slug: sL, ruc: '20000000001', razon_social: 'DOS LOCALES S.A.C.', nombre_dueno: 'Dueña', correo: cL, clave: 'clave-larga-8' });
    const L = r.tienda_id; tiendas.push(L); const du = await entrar(cL, 'clave-larga-8'); usuarios.push((await du.auth.getUser()).data.user.id);
    const [centro] = debe(await du.from('locales').select('*').eq('tienda_id', L)); ok('cada tienda nace con su local principal', centro.principal && centro.nombre === 'Principal');
    const gam = debe(await du.rpc('guardar_local', { p_tienda: L, p_datos: { nombre: 'Gamarra', direccion: 'Jr. Gamarra 1' } }));
    await falla('no se repite el nombre', du.rpc('guardar_local', { p_tienda: L, p_datos: { nombre: 'Gamarra' } }), /Ya hay un local/); await falla('otra tienda no toca mis locales', dueno.rpc('guardar_local', { p_tienda: L, p_datos: { nombre: 'Intruso' } }), /acceso|permiso|administra/i);
    const pr = debe(await du.rpc('guardar_prenda', { p_tienda: L, p_prenda: { nombre: 'Polo local', precio: 50, costo: 20, web_estado: 'publicada' }, p_variantes: [{ talla: 'M', color: 'Azul', stock: 5 }, { talla: 'L', color: 'Azul', stock: 1 }] }));
    const vs = debe(await du.from('variantes').select('id, talla').eq('prenda_id', pr)), M = vs.find((v) => v.talla === 'M').id, Lg = vs.find((v) => v.talla === 'L').id;
    const hay = async (v) => { const x = debe(await du.from('variantes').select('stock, reservado, existencias(local_id, stock, reservado)').eq('id', v).single()); return { total: x.stock, res: x.reservado, ...Object.fromEntries(x.existencias.map((e) => [e.local_id === gam ? 'gam' : 'centro', [e.stock, e.reservado]])) }; };
    await falla('no se traslada más de lo que hay', du.rpc('trasladar', { p_tienda: L, p_desde: centro.id, p_hacia: gam, p_items: [{ variante_id: M, cantidad: 6 }] }), /solo hay 5/);
    debe(await du.rpc('trasladar', { p_tienda: L, p_desde: centro.id, p_hacia: gam, p_items: [{ variante_id: M, cantidad: 2 }] })); let h = await hay(M); ok('el traslado mueve sin cambiar el total', h.total === 5 && h.centro[0] === 3 && h.gam[0] === 2, h);
    debe(await du.rpc('ajustar_stock', { p_tienda: L, p_ajustes: [{ variante_id: M, stock: 3 }], p_motivo: 'conteo', p_local: gam })); h = await hay(M); ok('se ajusta un local sin tocar el otro', h.total === 6 && h.centro[0] === 3 && h.gam[0] === 3, h);
    const ven = (quien, v, n, m, local) => quien.rpc('vender', { p_tienda: L, p_datos: { tipo: '03', clave: crypto.randomUUID(), local_id: local }, p_items: [{ variante_id: v, cantidad: n }], p_pagos: [{ medio: 'yape', monto: m }] });
    await falla('cada local vende solo lo suyo', ven(du, M, 4, 200, gam), /quedan 3/); const b = debe(await ven(du, M, 1, 50, gam)); h = await hay(M); ok('la venta sale de su local', b.local_id === gam && h.gam[0] === 2 && h.centro[0] === 3, h);
    // un vendedor fijo en Gamarra
    const cv = correo('vende-gam'); const vu = (await fn(du, 'equipo', { accion: 'crear_miembro', tienda_id: L, nombre: 'Vende Gamarra', correo: cv, clave: 'clave-larga-9', rol: 'vendedor' })).user_id; usuarios.push(vu); debe(await du.rpc('asignar_local', { p_tienda: L, p_user: vu, p_local: gam })); const vg = await entrar(cv, 'clave-larga-9');
    await falla('el vendedor no vende desde otro local', ven(vg, M, 1, 50, centro.id), /otro local/); ok('y sin decirlo usa el suyo', debe(await ven(vg, M, 1, 50)).local_id === gam);
    await falla('un local con prendas no se cierra', du.rpc('guardar_local', { p_tienda: L, p_datos: { id: gam, nombre: 'Gamarra', activo: false } }), /trasládalas/);

    // reserva de los pedidos de la web
    debe(await du.from('tiendas').update({ direccion: 'Jr. 1', ubigeo: '150115', telefono: '987654321' }).eq('id', L).select()); debe(await du.from('tienda_web').update({ whatsapp: '987654321', yape: '987654321', titular_pago: 'X', recojo: true, horas_reserva: 2, borrador: { v: 1, plantilla: 'x', paginas: [] } }).eq('tienda_id', L).select()); debe(await du.rpc('publicar_web', { p_tienda: L }));
    const pide = (v, n) => anon.rpc('crear_pedido', { p_clave: sL, p_datos: { nombre: 'Cliente Prueba', telefono: '9' + String(Math.floor(Math.random() * 1e8)).padStart(8, '0'), entrega: 'recojo', metodo_pago: 'yape', acepta: true }, p_items: [{ variante_id: v, cantidad: n }] }), enWeb = async (v) => debe(await anon.rpc('tienda_publica', { p_clave: sL })).prendas[0].variantes.find((x) => x.id === v).stock;
    ok('la web muestra lo del local que despacha', await enWeb(Lg) === 1 && await enWeb(M) === 3);
    const dos = await Promise.all([pide(Lg, 1), pide(Lg, 1)]); ok('dos clientes no se llevan la última prenda', dos.filter((x) => !x.error).length === 1, dos.map((x) => x.error?.message)); const p1 = dos.find((x) => !x.error).data;
    ok('el pedido guarda la prenda y dice hasta cuándo', new Date(p1.reserva_hasta) > Date.now() && (await hay(Lg)).res === 1 && await enWeb(Lg) === 0); await falla('el mostrador no vende lo reservado', ven(du, Lg, 1, 50, centro.id), /quedan 0/);
    const pub1 = debe(await anon.rpc('pedido_publico', { p_token: p1.token })); ok('el cliente lo ve en su seguimiento', pub1.reservado && !!pub1.reserva_hasta);
    const id1 = debe(await du.from('pedidos').select('id').eq('tienda_id', L).eq('numero', p1.numero).single()).id; debe(await srv.from('pedidos').update({ reserva_hasta: new Date(Date.now() - 1000).toISOString() }).eq('id', id1).select());
    const p2 = debe(await pide(Lg, 1)); ok('si no paga a tiempo, la prenda vuelve a la venta', !!p2.token && !debe(await anon.rpc('pedido_publico', { p_token: p1.token })).reservado);
    await falla('y el pedido vencido no se prepara sin stock', du.rpc('mover_pedido', { p_id: id1, p_estado: 'preparando' }), /ya no hay stock/);
    const id2 = debe(await du.from('pedidos').select('id').eq('tienda_id', L).eq('numero', p2.numero).single()).id; const c2 = debe(await du.rpc('cobrar_pedido', { p_id: id2, p_datos: { tipo: '03' }, p_pagos: [{ medio: 'yape', monto: 50 }] })); h = await hay(Lg); ok('al pagar, lo reservado pasa a vendido', c2.total === 50 && h.total === 0 && h.res === 0 && c2.local_id === centro.id, h);
    const p3 = debe(await pide(M, 2)), id3 = debe(await du.from('pedidos').select('id').eq('tienda_id', L).eq('numero', p3.numero).single()).id; debe(await du.rpc('mover_pedido', { p_id: id3, p_estado: 'cancelado', p_motivo: 'no pagó' })); ok('al cancelar se libera', (await hay(M)).res === 0);

    // separar con adelanto
    const sep = (d, items, pagos, quien = du) => quien.rpc('separar', { p_tienda: L, p_datos: { nombre: 'Rosa Prueba', telefono: '987 000 111', clave: crypto.randomUUID(), local_id: centro.id, ...d }, p_items: items, p_pagos: pagos }), y = (monto) => [{ medio: 'yape', monto }];
    debe(await du.from('tiendas').update({ separa_minimo: 20 }).eq('id', L).select()); await falla('respeta el adelanto mínimo', sep({}, [{ variante_id: M, cantidad: 2 }], y(10)), /mínimo es 20/); await falla('pide el celular', sep({ telefono: '' }, [{ variante_id: M, cantidad: 2 }], y(30)), /celular/); await falla('en efectivo pide caja', sep({}, [{ variante_id: M, cantidad: 2 }], [{ medio: 'efectivo', monto: 30 }]), /Abre tu caja/);
    const caja = debe(await du.rpc('abrir_caja', { p_tienda: L, p_monto: 0, p_local: centro.id })); const s1 = debe(await sep({}, [{ variante_id: M, cantidad: 2 }], [{ medio: 'efectivo', monto: 30 }])); h = await hay(M); ok('separa: guarda la prenda y anota el adelanto', s1.total === 100 && s1.pagado === 30 && h.res === 2 && h.centro[1] === 2, [s1, h]);
    await falla('lo separado no se vende', ven(du, M, 2, 100, centro.id), /quedan 1/); await falla('no se paga de más', du.rpc('abonar_separacion', { p_id: s1.id, p_pagos: y(80) }), /Solo faltan S\/ 70/); ok('se abona por partes', debe(await du.rpc('abonar_separacion', { p_id: s1.id, p_pagos: y(20) })).pagado === 50);
    await falla('no se entrega sin pagar lo que falta', du.rpc('entregar_separacion', { p_id: s1.id, p_datos: { tipo: '03' }, p_pagos: y(10) }), /no coincide/); const cs = debe(await du.rpc('entregar_separacion', { p_id: s1.id, p_datos: { tipo: '03' }, p_pagos: [{ medio: 'efectivo', monto: 50 }] })); h = await hay(M); ok('al entregar emite la boleta por el total', cs.total === 100 && h.res === 0 && h.centro[0] === 1, h);
    const mc = debe(await du.from('caja_movimientos').select('tipo, medio, monto').eq('caja_id', caja)); ok('la caja cuenta cada adelanto una sola vez', mc.reduce((a, x) => a + (x.medio === 'efectivo' ? x.monto : 0), 0) === 80, mc); ok('entregar dos veces no duplica', debe(await du.rpc('entregar_separacion', { p_id: s1.id, p_datos: { tipo: '03' }, p_pagos: [] })).id === cs.id);
    const s2 = debe(await sep({}, [{ variante_id: M, cantidad: 1 }], y(20))); await falla('el vendedor no cancela separaciones', vg.rpc('cancelar_separacion', { p_id: s2.id, p_motivo: 'se arrepintió', p_devolver: 'nada' }), /administra|dueño|permiso/i);
    const v2 = debe(await du.rpc('cancelar_separacion', { p_id: s2.id, p_motivo: 'se arrepintió', p_devolver: 'vale' })); ok('al cancelar vuelve la prenda y queda un vale', /^V/.test(v2.vale) && (await hay(M)).res === 0 && debe(await du.from('vales').select('saldo').eq('codigo', v2.vale).single()).saldo === 20);
    ok('otra tienda no ve locales, reservas ni separaciones', (await Promise.all(['locales', 'existencias', 'separaciones', 'reservas', 'traslados'].map((q) => dueno.from(q).select('*').eq('tienda_id', L)))).every((x) => x.data.length === 0));
    const suma = debe(await du.from('variantes').select('stock, reservado, existencias(stock, reservado)').eq('tienda_id', L)); ok('los totales cuadran con los locales', suma.every((v) => v.stock === v.existencias.reduce((a, e) => a + e.stock, 0) && v.reservado === v.existencias.reduce((a, e) => a + e.reservado, 0)), suma);
  }

  console.log('\n12. Gastos, ventas al crédito y registro de cambios');
  {
    const cG = correo('gastos'); r = await fn(plat, 'equipo', { accion: 'crear_tienda', nombre: 'Al Crédito', slug: `credito-${uid}`, ruc: '20000000001', razon_social: 'AL CREDITO S.A.C.', nombre_dueno: 'Dueña Crédito', correo: cG, clave: 'clave-larga-8' });
    const G = r.tienda_id; tiendas.push(G); const du = await entrar(cG, 'clave-larga-8'); usuarios.push((await du.auth.getUser()).data.user.id);
    const cv = correo('vende-cred'); usuarios.push((await fn(du, 'equipo', { accion: 'crear_miembro', tienda_id: G, nombre: 'Vendedora', correo: cv, clave: 'clave-larga-9', rol: 'vendedor' })).user_id); const ve = await entrar(cv, 'clave-larga-9');
    const pr = debe(await du.rpc('guardar_prenda', { p_tienda: G, p_prenda: { nombre: 'Casaca', precio: 118, costo: 50 }, p_variantes: [{ talla: 'M', color: 'Negro', stock: 20 }] })), V = debe(await du.from('variantes').select('id').eq('prenda_id', pr))[0].id, hoy = new Date(Date.now() - 5 * 3600e3), dia = (n) => new Date(hoy.getTime() + n * 864e5).toISOString().slice(0, 10);
    const gasto = (d, q = du) => q.rpc('registrar_gasto', { p_tienda: G, p_datos: { categoria: 'alquiler', concepto: 'Alquiler del mes', monto: 30, medio: 'transferencia', ...d } });
    debe(await gasto({})); await falla('el vendedor no registra gastos', gasto({}, ve), /administra|dueño|permiso/i); await falla('de la caja solo sale si hay efectivo', gasto({ medio: 'efectivo', de_caja: true }), /Abre tu caja/);
    const caja = debe(await du.rpc('abrir_caja', { p_tienda: G, p_monto: 50 })); await falla('ni más de lo que hay', gasto({ medio: 'efectivo', de_caja: true, monto: 51 }), /tanto efectivo/); const g2 = debe(await gasto({ medio: 'efectivo', de_caja: true, monto: 10, categoria: 'movilidad', concepto: 'Taxi' }));
    const enCaja = async () => debe(await du.from('caja_movimientos').select('monto, medio').eq('caja_id', caja)).filter((x) => x.medio === 'efectivo').reduce((a, x) => a + x.monto, 50); ok('el gasto sale de la caja', await enCaja() === 40); debe(await du.rpc('borrar_gasto', { p_id: g2 })); ok('al borrarlo vuelve', await enCaja() === 50);
    const cli = { tipo_doc: '6', num_doc: '20131312955', nombre: 'CLIENTE MAYORISTA', telefono: '987000222' }, ven = (q, tipo, n, pagos, cliente = cli) => q.rpc('vender', { p_tienda: G, p_datos: { tipo, clave: crypto.randomUUID(), cliente }, p_items: [{ variante_id: V, cantidad: n }], p_pagos: pagos }), cred = (monto, cuotas) => ({ medio: 'credito', monto, cuotas });
    await falla('al crédito se identifica al cliente', ven(du, '03', 1, [cred(118, [{ monto: 118, vence: dia(30) }])], { tipo_doc: '0' }), /documento del cliente/); await falla('las cuotas deben sumar', ven(du, '01', 1, [cred(118, [{ monto: 100, vence: dia(30) }])]), /suman/); await falla('y vencer en orden', ven(du, '01', 1, [cred(118, [{ monto: 59, vence: dia(30) }, { monto: 59, vence: dia(20) }])]), /después de la anterior/); await falla('no para hoy', ven(du, '01', 1, [cred(118, [{ monto: 118, vence: dia(0) }])]), /después de la anterior/);
    await falla('el vendedor necesita permiso', ven(ve, '01', 1, [cred(118, [{ monto: 118, vence: dia(30) }])]), /Solo un administrador/); debe(await du.from('tiendas').update({ credito_vendedor: true }).eq('id', G).select());
    const f1 = debe(await ven(du, '01', 2, [{ medio: 'yape', monto: 36 }, cred(200, [{ monto: 100, vence: dia(30) }, { monto: 100, vence: dia(60) }])])); const k1 = debe(await du.from('creditos').select('*, credito_cuotas(*)').eq('comprobante_id', f1.id).single()); ok('factura con una parte al crédito en dos cuotas', k1.monto === 200 && k1.credito_cuotas.length === 2 && k1.nombre === 'CLIENTE MAYORISTA', k1);
    ok('el crédito no entra a la caja', debe(await du.from('caja_movimientos').select('monto').eq('caja_id', caja).eq('tipo', 'venta')).reduce((a, x) => a + x.monto, 0) === 36);
    r = await fn(du, 'sunat', { accion: 'enviar', comprobante_id: f1.id }); ok('SUNAT acepta la factura al crédito', r.estado === 'aceptado', r); const xml = await (await fetch(`${URL_}/functions/v1/percha-archivo-cpe?token=${f1.token}&tipo=xml`)).text(); ok('el XML lleva las cuotas', /Credito/.test(xml) && /Cuota002/.test(xml) && xml.includes('200.00'), xml.slice(0, 200));
    const ab = (id, pagos, q = du) => q.rpc('abonar_credito', { p_id: id, p_pagos: pagos }); await falla('no se cobra de más', ab(k1.id, [{ medio: 'yape', monto: 201 }]), /Solo debe S\/ 200/); await falla('otra tienda no cobra mi deuda', ab(k1.id, [{ medio: 'yape', monto: 1 }], dueno), /acceso|administra|permiso/i);
    ok('se cobra por partes', debe(await ab(k1.id, [{ medio: 'efectivo', monto: 50 }], du)).pagado === 50 && await enCaja() === 100); const nc = debe(await du.rpc('emitir_nota_credito', { p_comprobante: f1.id, p_motivo_codigo: '07', p_motivo: 'devolvió una', p_items: [{ item_id: debe(await du.from('comprobante_items').select('id').eq('comprobante_id', f1.id))[0].id, cantidad: 1 }], p_reembolso: 'credito' })); ok('una devolución baja la deuda', nc.comprobante.total === 118 && debe(await du.from('creditos').select('descontado, estado').eq('id', k1.id).single()).descontado === 118);
    ok('al completar queda pagada', debe(await ab(k1.id, [{ medio: 'yape', monto: 32 }])).estado === 'pagado');
    const n1 = debe(await ven(du, 'NV', 1, [cred(118, [{ monto: 118, vence: dia(15) }])])), k2 = debe(await du.from('creditos').select('id').eq('comprobante_id', n1.id).single()).id; debe(await ab(k2, [{ medio: 'yape', monto: 18 }])); debe(await srv.from('credito_cuotas').update({ vence: dia(-3) }).eq('credito_id', k2).select()); ok('avisa la cuota vencida', debe(await du.rpc('resumen_hoy', { p_tienda: G })).cuotas_vencidas === 1);
    debe(await du.rpc('anular_nota_venta', { p_id: n1.id, p_motivo: 'error de registro' })); const k3 = debe(await du.from('creditos').select('estado, vale').eq('id', k2).single()); ok('si se anula la venta, la deuda se borra y lo pagado queda en un vale', k3.estado === 'anulado' && !!k3.vale, k3);
    const f2 = debe(await ven(du, '01', 1, [cred(118, [{ monto: 118, vence: dia(30) }])])); debe(await srv.from('comprobantes').update({ estado: 'rechazado' }).eq('id', f2.id).select()); const f3 = debe(await du.rpc('reemitir_rechazado', { p_id: f2.id, p_cliente: {} })); const k4 = debe(await du.from('creditos').select('id').eq('comprobante_id', f3.id)); ok('si SUNAT la rechaza y se vuelve a emitir, la deuda la sigue', k4.length === 1); ok('la factura impresa lleva sus cuotas', debe(await anon.rpc('comprobante_publico', { p_token: f3.token })).credito?.cuotas?.length === 1); debe(await ab(k4[0].id, [{ medio: 'yape', monto: 118 }]));
    const re = debe(await du.rpc('reporte', { p_tienda: G, p_desde: dia(0), p_hasta: dia(0) })); ok('el reporte descuenta los gastos', re.gastos === 30 && re.por_gasto[0].nombre === 'alquiler' && re.por_local[0].nombre === 'Principal' && re.por_cobrar === 0, re); ok('y se filtra por local', debe(await du.rpc('reporte', { p_tienda: G, p_desde: dia(0), p_hasta: dia(0), p_local: crypto.randomUUID() })).ventas === 0);
    debe(await du.from('prendas').update({ activa: true }).eq('id', pr).select()); debe(await du.rpc('guardar_prenda', { p_tienda: G, p_prenda: { id: pr, codigo: 'P0001', nombre: 'Casaca', precio: 99, costo: 50 }, p_variantes: [{ id: V, talla: 'M', color: 'Negro' }] })); debe(await du.rpc('ajustar_stock', { p_tienda: G, p_ajustes: [{ variante_id: V, stock: 7 }], p_motivo: 'conteo' }));
    const ch = debe(await du.from('cambios').select('*').eq('tienda_id', G).order('id')); ok('queda quién cambió el precio, de cuánto a cuánto', ch.some((x) => x.sobre === 'prenda' && x.quien === 'Dueña Crédito' && x.antes.precio === 118 && x.despues.precio === 99), ch.filter((x) => x.sobre === 'prenda')); ok('quién ajustó el stock y por qué', ch.some((x) => x.sobre === 'stock' && x.despues.stock === 7 && x.despues.motivo === 'conteo'));
    ok('quién anuló, devolvió, borró un gasto o cambió permisos', ['Anulación de', 'Nota de crédito', 'Gasto borrado', 'Datos de la tienda', 'Vendedora'].every((q) => ch.some((x) => x.titulo.startsWith(q))), ch.map((x) => x.titulo)); ok('lo ve solo la administración', debe(await ve.from('cambios').select('id')).length === 0 && debe(await ve.from('gastos').select('id')).length === 0 && debe(await dueno.from('cambios').select('id').eq('tienda_id', G)).length === 0); await falla('y nadie lo puede borrar', du.from('cambios').delete().eq('tienda_id', G), /permission/);
  }

  console.log('\n13. Promociones, medidas, avísame y visitas');
  {
    const cW = correo('vende-web'), sW = `vende-web-${uid}`; r = await fn(plat, 'equipo', { accion: 'crear_tienda', nombre: 'Vende Web', slug: sW, ruc: '20000000001', razon_social: 'VENDE WEB S.A.C.', nombre_dueno: 'Dueña Web', correo: cW, clave: 'clave-larga-8' });
    const W = r.tienda_id; tiendas.push(W); const du = await entrar(cW, 'clave-larga-8'); usuarios.push((await du.auth.getUser()).data.user.id);
    const cv = correo('vende-w'); usuarios.push((await fn(du, 'equipo', { accion: 'crear_miembro', tienda_id: W, nombre: 'Vendedora', correo: cv, clave: 'clave-larga-9', rol: 'vendedor' })).user_id); const ve = await entrar(cv, 'clave-larga-9');
    const cat = debe(await du.from('categorias').select('id').eq('tienda_id', W).eq('nombre', 'Polos').single()).id;
    const crea = async (nombre, precio, tallas, extra = {}) => { const id = debe(await du.rpc('guardar_prenda', { p_tienda: W, p_prenda: { nombre, precio, web_estado: 'publicada', categoria_id: cat, ...extra }, p_variantes: tallas.map(([talla, stock]) => ({ talla, color: 'Azul', stock })) })); return { id, v: Object.fromEntries(debe(await du.from('variantes').select('id, talla').eq('prenda_id', id)).map((x) => [x.talla, x.id])) }; };
    const A = await crea('Polo A', 100, [['M', 20], ['L', 0]]), B = await crea('Polo B', 60, [['M', 20]]), O = await crea('Polo en oferta', 80, [['M', 20]], { precio_oferta: 50 });
    const promo = (d) => du.from('promociones').insert({ tienda_id: W, nombre: '2x1 en polos', tipo: 'nxm', lleva: 2, paga: 1, alcance: 'categoria', categoria_id: cat, ...d }).select().single();
    await falla('paga menos de lo que lleva', promo({ paga: 2 }), /check/); await falla('el vendedor no crea promociones', ve.from('promociones').insert({ tienda_id: W, nombre: 'x', tipo: 'porcentaje', lleva: 1, porcentaje: 90 }), /policy|permission/); const k1 = debe(await promo({}));
    const vende = (items, monto, datos = {}, q = du) => q.rpc('vender', { p_tienda: W, p_datos: { tipo: '03', clave: crypto.randomUUID(), ...datos }, p_items: items, p_pagos: [{ medio: 'yape', monto }] }), it = (p, n = 1, x = {}) => ({ variante_id: p.v.M, cantidad: n, ...x });
    const b1 = debe(await vende([it(A), it(B)], 100, { promo: 60 })); const li = debe(await du.from('comprobante_items').select('total, descuento').eq('comprobante_id', b1.id)); ok('2x1: cobra la más cara y reparte el descuento', b1.total === 100 && li.reduce((a, x) => a + x.descuento, 0) === 60 && li.every((x) => x.total > 0), li); ok('el comprobante dice la promoción', /2x1 en polos/.test(b1.nota), b1.nota);
    await falla('si la promoción cambió, avisa antes de cobrar', vende([it(A), it(B)], 160, { promo: 0 }), /promociones cambiaron/); ok('una prenda en oferta no entra', debe(await vende([it(A), it(O)], 150)).total === 150); await falla('nadie se inventa una promoción', vende([it(A, 1, { promo: 99, promo_nombre: 'mía' })], 1), /no coincide/); ok('con el precio cambiado a mano no hay promoción', debe(await vende([it(A, 1, { precio: 90 }), it(B)], 150)).total === 150); ok('el vendedor sí aplica la promoción', debe(await vende([it(A), it(B)], 100, {}, ve)).total === 100);
    const s1 = debe(await du.rpc('separar', { p_tienda: W, p_datos: { nombre: 'Rosa Prueba', telefono: '987000111', clave: crypto.randomUUID() }, p_items: [it(A), it(B)], p_pagos: [{ medio: 'yape', monto: 30 }] })); ok('también al separar', s1.total === 100, s1);

    debe(await du.from('tiendas').update({ direccion: 'Jr. 1', ubigeo: '150115', telefono: '987654321' }).eq('id', W).select()); debe(await du.from('tienda_web').update({ whatsapp: '987654321', yape: '987654321', titular_pago: 'X', recojo: true, borrador: { v: 1, plantilla: 'x', paginas: [] } }).eq('tienda_id', W).select()); debe(await du.rpc('publicar_web', { p_tienda: W })); debe(await du.from('cupones').insert({ tienda_id: W, codigo: 'DIEZ', porcentaje: 10 }));
    const pide = (items, cupon) => anon.rpc('crear_pedido', { p_clave: sW, p_datos: { nombre: 'Cliente Prueba', telefono: '9' + String(Math.floor(Math.random() * 1e8)).padStart(8, '0'), entrega: 'recojo', metodo_pago: 'yape', acepta: true, cupon }, p_items: items });
    const p1 = debe(await pide([it(A), it(B)])); ok('la web cobra lo mismo que la tienda', p1.total === 100, p1); ok('el pedido dice la promoción', debe(await anon.rpc('pedido_publico', { p_token: p1.token })).promocion === '2x1 en polos'); ok('el cupón solo toca lo que no está en promoción', debe(await pide([it(A), it(B), it(O)], 'DIEZ')).total === 145);
    const id1 = debe(await du.from('pedidos').select('id').eq('tienda_id', W).eq('numero', p1.numero).single()).id; ok('y se cobra con ese total', debe(await du.rpc('cobrar_pedido', { p_id: id1, p_datos: { tipo: '03' }, p_pagos: [{ medio: 'yape', monto: 100 }] })).total === 100);
    debe(await du.from('promociones').update({ canal: 'tienda' }).eq('id', k1.id).select()); ok('una promoción solo de tienda no sale en la web', debe(await pide([it(A), it(B)])).total === 160 && debe(await anon.rpc('tienda_publica', { p_clave: sW })).web.promociones.length === 0); const ayer = new Date(Date.now() - 29 * 3600e3).toISOString().slice(0, 10); debe(await du.from('promociones').update({ desde: '2026-01-01', hasta: ayer }).eq('id', k1.id).select()); ok('y al vencer se apaga sola', debe(await vende([it(A), it(B)], 160)).total === 160);

    const g = debe(await du.from('guias_medidas').insert({ tienda_id: W, nombre: 'Polos', columnas: ['Pecho'], filas: [{ talla: 'M', valores: ['52'] }] }).select().single()).id; debe(await du.from('categorias').update({ guia_id: g }).eq('id', cat).select()); const w1 = debe(await anon.rpc('tienda_publica', { p_clave: sW })); ok('la guía de la categoría llega a cada prenda', w1.web.guias[0].filas[0].valores[0] === '52' && w1.prendas.every((x) => x.guia_id === g));

    const av = (v, tel = '987000333', acepta = true) => anon.rpc('avisame', { p_clave: sW, p_variante: v, p_nombre: 'Rosa', p_telefono: tel, p_acepta: acepta });
    await falla('si hay stock no hace falta aviso', av(A.v.M), /ya está disponible/); await falla('pide permiso para escribirle', av(A.v.L, '987000333', false), /Acepta/); await falla('y un celular válido', av(A.v.L, '123'), /9 dígitos/); debe(await av(A.v.L)); debe(await av(A.v.L));
    ok('pedirlo dos veces no duplica', debe(await du.from('avisos').select('id').eq('tienda_id', W)).length === 1); ok('mientras no llega, no molesta', debe(await du.rpc('resumen_hoy', { p_tienda: W })).avisos_listos === 0); debe(await du.rpc('ingresar_mercaderia', { p_tienda: W, p_datos: {}, p_items: [{ variante_id: A.v.L, cantidad: 3 }] })); ok('cuando llega la talla, avisa a la tienda', debe(await du.rpc('resumen_hoy', { p_tienda: W })).avisos_listos === 1);
    const a1 = debe(await ve.from('avisos').select('id').eq('tienda_id', W))[0].id; ok('otra tienda no ve esos celulares', debe(await dueno.from('avisos').select('id').eq('tienda_id', W)).length === 0); await falla('el público tampoco', anon.from('avisos').select('id'), /permission/); debe(await ve.rpc('marcar_aviso', { p_id: a1 })); ok('al avisarle sale de la lista', debe(await du.rpc('resumen_hoy', { p_tienda: W })).avisos_listos === 0);

    const cu = (t, d) => anon.rpc('contar_web', { p_clave: sW, p_tipo: t, p_detalle: d ?? '' }); await Promise.all([cu('visita'), cu('visita'), cu('visita'), cu('vio'), cu('prenda', A.id), cu('prenda', crypto.randomUUID()), cu('origen', 'instagram'), cu('origen', '<script>'), cu('cualquiera'), cu('bolsa')]);
    const hoyL = new Date(Date.now() - 5 * 3600e3).toISOString().slice(0, 10), es = debe(await du.rpc('estadisticas_web', { p_tienda: W, p_desde: hoyL, p_hasta: hoyL })); ok('cuenta visitas, prendas, orígenes y ventas', es.visitas === 3 && es.vieron === 1 && es.bolsa === 1 && es.pedidos === 3 && es.pagados === 1 && es.origenes.length === 1 && es.prendas.length === 1 && es.prendas[0].vistas === 1, es); await falla('el vendedor no ve estadísticas', ve.rpc('estadisticas_web', { p_tienda: W, p_desde: hoyL, p_hasta: hoyL }), /dueño/);
  }

  console.log('\n14. Yape y Plin que se confirman solos');
  {
    const cQ = correo('cobra-qr'), sQ = `cobra-qr-${uid}`; r = await fn(plat, 'equipo', { accion: 'crear_tienda', nombre: 'Cobra con QR', slug: sQ, ruc: '20000000001', razon_social: 'COBRA QR S.A.C.', nombre_dueno: 'Dueña QR', correo: cQ, clave: 'clave-larga-8' });
    const Q = r.tienda_id; tiendas.push(Q); const du = await entrar(cQ, 'clave-larga-8'); usuarios.push((await du.auth.getUser()).data.user.id);
    const cv = correo('vende-q'); usuarios.push((await fn(du, 'equipo', { accion: 'crear_miembro', tienda_id: Q, nombre: 'Vendedora', correo: cv, clave: 'clave-larga-9', rol: 'vendedor' })).user_id); const ve = await entrar(cv, 'clave-larga-9');
    const pr = async (precio) => { const id = debe(await du.rpc('guardar_prenda', { p_tienda: Q, p_prenda: { nombre: `Polo de ${precio}`, precio, web_estado: 'publicada' }, p_variantes: [{ talla: 'M', color: 'Azul', stock: 30 }] })); return debe(await du.from('variantes').select('id').eq('prenda_id', id))[0].id; };
    const [v50, v80, v90, v900] = [await pr(50), await pr(80), await pr(90), await pr(900)];
    debe(await du.from('tiendas').update({ direccion: 'Jr. 1', ubigeo: '150115', telefono: '987654321' }).eq('id', Q).select()); debe(await du.from('tienda_web').update({ whatsapp: '987654321', yape: '987654321', plin: '987654321', yape_qr: 'x/qr.png', titular_pago: 'X', recojo: true, borrador: { v: 1, plantilla: 'x', paginas: [] } }).eq('tienda_id', Q).select()); debe(await du.rpc('publicar_web', { p_tienda: Q }));
    const pide = async (v, d = {}) => { const x = debe(await anon.rpc('crear_pedido', { p_clave: sQ, p_datos: { nombre: 'Rosa Quispe Mamani', telefono: '9' + String(Math.floor(Math.random() * 1e8)).padStart(8, '0'), entrega: 'recojo', metodo_pago: 'yape', acepta: true, ...d }, p_items: [{ variante_id: v, cantidad: 1 }] })); return { ...x, ver: async () => debe(await anon.rpc('pedido_publico', { p_token: x.token })), fila: async () => debe(await du.from('pedidos').select('*').eq('tienda_id', Q).eq('numero', x.numero).single()) }; };

    await falla('el vendedor no vincula celulares', ve.rpc('vincular_telefono', { p_tienda: Q, p_nombre: 'Mío' }), /administra|dueño|permiso/i); const co = debe(await du.rpc('vincular_telefono', { p_tienda: Q, p_nombre: 'Celular de caja' })); await falla('un código inventado no sirve', anon.rpc('telefono_vincular', { p_codigo: 'AAAAAAAA' }), /no existe o ya venció/);
    const ll = debe(await anon.rpc('telefono_vincular', { p_codigo: co.codigo.slice(0, 4).toLowerCase() + '-' + co.codigo.slice(4), p_modelo: 'Prueba' })); ok('el celular se vincula con el código', ll.tienda === 'Cobra con QR' && ll.llave.length === 64); await falla('el código sirve una sola vez', anon.rpc('telefono_vincular', { p_codigo: co.codigo }), /no existe o ya venció/); await falla('sin la llave nadie manda pagos', anon.rpc('telefono_pagos', { p_llave: 'x', p_pagos: [{ clave: 'a', app: 'yape', monto: 50 }] }), /ya no está vinculado/); await falla('la llave no se puede leer', du.from('telefonos_pago').select('llave_hash'), /permission/);
    let n = 0; const paga = async (monto, nombre, codigo, x = {}) => debe(await anon.rpc('telefono_pagos', { p_llave: ll.llave, p_pagos: [{ clave: `k${++n}`, app: 'yape', monto, nombre, codigo, fecha: new Date().toISOString(), ...x }] }))[0];
    {
      const instalacion = crypto.randomUUID(), otra = crypto.randomUUID();
      debe(await plat.rpc('plataforma_editar_tienda', { p_tienda: T, p_datos: { activa: true } }));
      const codigo = async (db, tienda) => debe(await db.rpc('vincular_telefono', { p_tienda: tienda, p_nombre: 'App exclusiva' }));
      const a = await codigo(du, Q), b = await codigo(dueno, T);
      const activar = (c) => anon.rpc('telefono_activar', { p_instalacion: instalacion, p_codigo: c.codigo });
      const app = debe(await activar(a));
      ok('el QR asocia la instalación a una tienda', app.tienda_id === Q && app.desde > 0);
      await falla('no puede cambiar de tienda con otro QR', activar(b), /otra tienda/);
      await falla('la llave no se puede clonar en otra instalación', anon.rpc('telefono_activar', { p_instalacion: otra, p_llave: app.llave }), /no está vinculado/);
      const sincronizar = (datos) => anon.rpc('telefono_sincronizar', { p_instalacion: instalacion, p_llave: app.llave, ...datos });
      await falla('la instalación es obligatoria para enviar pagos', anon.rpc('telefono_pagos', { p_llave: app.llave }), /no está vinculado/);
      await falla('la instalación es obligatoria para enviar avisos', anon.rpc('telefono_avisos', { p_llave: app.llave }), /no está vinculado/);
      await falla('la llave de otra instalación no sirve', sincronizar({ p_instalacion: otra, p_pagos: [] }), /no está vinculado/);
      const antes = new Date(app.desde - 10000).toISOString(), ahora = new Date().toISOString();
      ok('ningún aviso anterior al QR cambia la tienda', !debe(await sincronizar({ p_pagos: [{ clave: 'anterior', app: 'yape', monto: 50, fecha: antes }] })).length &&
        !debe(await sincronizar({ p_avisos: [{ clave: 'otro', fuente: 'app', texto: 'Orden 80000055 entregada', fecha: antes }] })).avisos.length);
      const aviso = debe(await sincronizar({ p_lee: true, p_avisos: [{ clave: 'cruce', fuente: 'app', texto: 'Orden 80000055 entregada', fecha: ahora, tienda_id: T }] }));
      ok('una orden de otra tienda no se aplica', aviso.avisos[0].estado === 'por_reconocer' && !debe(await dueno.from('avisos_envio').select('id').eq('clave','cruce')).length);
      debe(await du.from('tienda_web').update({ emision_automatica: false }).eq('tienda_id', Q).select());
      ok('cada tienda elige la emisión por separado', debe(await dueno.from('tienda_web').select('emision_automatica').eq('tienda_id', T).single()).emision_automatica);
      const pedido = await pide(v50);
      const pago = debe(await sincronizar({ p_pagos: [{ clave: 'pago-propio', app: 'yape', nombre: 'Rosa Quispe', monto: 50, codigo: '591', fecha: new Date().toISOString(), tienda_id: T }] }));
      const fila = await pedido.fila(), pendiente = await pedido.ver();
      ok('manual conserva el pago sin emitir ni pedir otro cobro', pago[0].estado === 'asignado' && pendiente.pagado && pendiente.comprobante_espera && !pendiente.comprobante_token && !pendiente.pago && !!fila.pago_at, pendiente);
      const emitir = () => du.rpc('cobrar_pedido', { p_id: fila.id, p_datos: { tipo: '03', cliente: { tipo_doc: '0' } }, p_pagos: [] });
      const doc = debe(await emitir());
      ok('al emitir aparece el comprobante en el pedido', (await pedido.ver()).comprobante_token === doc.token && !((await pedido.ver()).comprobante_espera));
      ok('reintentar la emisión devuelve el mismo comprobante', debe(await emitir()).id === doc.id && !!doc.id);
      debe(await du.from('tienda_web').update({ emision_automatica: true }).eq('tienda_id', Q).select());
      {          // Lo que Percha Cobros 1.4 ve en Shalom con la cuenta de la tienda
        const lima = (h) => { const d = new Date(Date.now() - 5 * 3.6e6 + h * 3.6e6).toISOString(); return `${d.slice(8, 10)}/${d.slice(5, 7)}/${d.slice(2, 4)} ${d.slice(11, 16)}`; };
        const envios = (vistos = [], x = {}) => anon.rpc('telefono_envios', { p_instalacion: instalacion, p_llave: app.llave, p_vistos: vistos, ...x });
        await falla('sin la vinculación no se ven los envíos', envios([], { p_instalacion: otra }), /no está vinculado/); await falla('ni con otra llave', envios([], { p_llave: 'x' }), /no está vinculado/);
        ok('sin envíos en camino, la lista está vacía', debe(await envios()).lista.length === 0);
        const manda = async (orden, codigo) => { const x = await pide(v90), f = await x.fila(); debe(await srv.from('pedidos').update({ courier: 'shalom', entrega: 'envio', agencia: { nombre: 'Trujillo Centro', departamento: 'La Libertad' }, recibe_nombre: 'Rosa Quispe', recibe_doc: '00000000' }).eq('id', f.id).select()); debe(await du.rpc('registrar_envio', { p_id: f.id, p_orden: orden, p_codigo: codigo })); return { ...x, id: f.id }; };
        const uno = await manda('81000001', 'AB12'), dos = await manda('81000001', 'AB12'), tres = await manda('81000003', 'CD34'); let l = debe(await envios());
        ok('trae cada paquete una vez, con sus pedidos y sin datos de nadie', l.lista.length === 2 && l.lista[0].orden === '81000001' && l.lista[0].codigo === 'AB12' && l.lista[0].pedidos === `${uno.numero}, ${dos.numero}` && !/Rosa/.test(JSON.stringify(l)) && Object.keys(l.lista[0]).sort().join() === 'codigo,orden,pedidos', l);
        const ve1 = async (titulo, x = {}) => debe(await envios([{ orden: '81000001', codigo: 'AB12', titulo, desde: lima(0), cuando: '', ...x }])).dichos[0], cel = async () => debe(await du.from('telefonos_pago').select('shalom_cuenta_at').eq('id', a.id).single()).shalom_cuenta_at;
        let d = await ve1('Envío no confirmado'), g = await uno.fila(); ok('sin entregar en Shalom, el pedido no cambia', d.estado === 'aplicado' && /todavía no recibe/.test(d.detalle) && g.envio_rastreo === null && !g.envio_eventos.length, [d, g.envio_rastreo]); ok('la tienda ve cuándo se revisó', !!(await cel()));
        await ve1('En origen'); g = await uno.fila(); ok('En origen: Shalom ya lo recibió', g.envio_rastreo === 'registrado' && g.envio_eventos[0].texto === 'Shalom recibió el paquete', g.envio_eventos);
        await ve1('En tránsito'); await ve1('En tránsito'); g = await uno.fila(); ok('En tránsito: en camino, una sola vez', g.envio_rastreo === 'en_camino' && g.envio_eventos.length === 2 && (await dos.fila()).envio_rastreo === 'en_camino' && (await tres.fila()).envio_rastreo === null, g.envio_eventos);
        await ve1('Demora de envíos'); g = await uno.fila(); ok('una demora se avisa sin mover el pedido', g.envio_rastreo === 'problema' && /demora/.test(g.envio_aviso) && g.estado === 'enviado', g.envio_aviso);
        d = await ve1('PROMOCIÓN'); ok('un estado desconocido no cambia nada', d.estado === 'desconocido' && (await uno.fila()).envio_rastreo === 'problema', d); d = debe(await envios([{ orden: '81000001', codigo: 'ZZ99', titulo: 'Entregado', desde: lima(0) }])).dichos[0]; ok('el número con otro código no es ese paquete', d.estado === 'ajeno' && (await uno.fila()).envio_rastreo === 'problema', d);
        d = await ve1('Entregado', { desde: '10/10/20 11:43', cuando: '13/10/20 11:43' }); ok('un envío anterior al pedido no lo da por entregado', d.estado === 'revisar' && /Revisa el número/.test(d.detalle) && (await uno.fila()).estado === 'enviado' && (await uno.fila()).envio_rastreo === 'problema', d);
        await ve1('En destino', { cuando: lima(-0.02) }); g = await uno.fila(); ok('En destino: llegó a la agencia, con su hora', g.envio_rastreo === 'llego' && !g.envio_aviso && g.envio_eventos[0].lugar === 'Trujillo Centro' && Math.abs(Date.parse(g.envio_llego_at) - Date.now()) < 3e5, g); ok('el comprador lo ve', (await uno.ver()).envio?.rastreo === 'llego', (await uno.ver()).envio);
        await ve1('En tránsito'); g = await uno.fila(); ok('lo que llegó no vuelve a estar en camino', g.envio_rastreo === 'llego' && g.envio_eventos[0].texto === 'Llegó a la agencia', g.envio_eventos);
        await ve1('Entregado', { cuando: 'cualquier cosa' }); g = await uno.fila(); ok('entregado sin comprobante: queda para cobrar', g.envio_rastreo === 'entregado' && g.estado === 'enviado', g.estado); l = debe(await envios()); ok('lo entregado ya no se busca', l.lista.length === 1 && l.lista[0].orden === '81000003', l);
        debe(await du.rpc('cobrar_pedido', { p_id: uno.id, p_datos: { tipo: '03', cliente: { tipo_doc: '0' } }, p_pagos: [{ medio: 'yape', monto: Number(g.total) }] })); ok('al emitir su comprobante se cierra', (await uno.fila()).estado === 'entregado', (await uno.fila()).estado);
        await falla('nadie más puede escribir estados', du.schema('percha_privado').rpc('anotar_cuenta', { p_tienda: Q, p: {} }), /./); await falla('un lote enorme se rechaza', envios(Array(51).fill({})), /Revisa los envíos/);
        debe(await srv.from('pedidos').update({ estado: 'cancelado' }).in('id', [dos.id, tres.id]).select()); }
      debe(await du.rpc('quitar_telefono', { p_id: a.id }));
      await falla('al retirarlo se revocan los avisos', sincronizar({ p_avisos: [] }), /no está vinculado/);
      ok('el QR rechazado no se gastó y la administración liberó el celular', debe(await activar(b)).tienda_id === T);
      debe(await dueno.rpc('quitar_telefono', { p_id: b.id }));
      debe(await plat.rpc('plataforma_editar_tienda', { p_tienda: T, p_datos: { activa: false } }));
    }

    const p1 = await pide(v50); ok('el cliente ve el QR y que se confirma solo', (await p1.ver()).pago.qr === 'x/qr.png' && (await p1.ver()).automatico === true); let e = await paga(50, 'Rosa Qui*', '111'); let f = await p1.fila(); ok('monto y nombre coinciden: pedido pagado con su boleta', e.estado === 'asignado' && !!f.comprobante_id && f.estado === 'preparando' && f.pago_de === 'Rosa Qui*', [e, f.pago_aviso]);
    const cp = debe(await du.from('comprobante_pagos').select('medio, monto, referencia').eq('comprobante_id', f.comprobante_id)); ok('la boleta dice quién pagó', cp[0].medio === 'yape' && /Rosa Qui\*, cód\. 111/.test(cp[0].referencia), cp); ok('el cliente lo ve pagado', (await p1.ver()).pagado === true && !(await p1.ver()).pago);
    const p2 = await pide(v80); await paga(80, 'Juan Perez', '222'); f = await p2.fila(); ok('si yapea otra persona, también se aprueba, y queda quién fue', !!f.comprobante_id && f.pago_de === 'Juan Perez', f.pago_aviso);
    ok('el mismo aviso dos veces no paga dos pedidos', await (async () => { const a = await pide(v80); const x = await paga(80, 'Juan Perez', '222'); return !(await a.fila()).pago_at && x.estado === 'asignado'; })()); await srv.from('pedidos').update({ estado: 'cancelado' }).eq('tienda_id', Q).eq('total', 80).is('comprobante_id', null).select();
    const p3 = await pide(v80); e = await paga(79, 'Otra Persona', '333'); ok('con otro monto y otro nombre no se aprueba nada', e.estado === 'por_asignar' && !(await p3.fila()).pago_at && Number((await p3.fila()).pagado) === 0, e); await paga(80, 'Rosa Quispe', '334');
    const a1 = await pide(v90, { nombre: 'Ana Lopez Diaz' }), a2 = await pide(v90, { nombre: 'Luis Torres Vega' }); await paga(90, 'Luis Tor*', '444'); ok('dos pedidos por el mismo monto: el nombre desempata', !!(await a2.fila()).comprobante_id && !(await a1.fila()).pago_at);
    const a3 = await pide(v90, { nombre: 'Marta Rios Soto', paga: 'Pedro Cardenas' }); await paga(90, 'Pedro Card*', '445'); ok('o quien el cliente dijo que iba a yapear', !!(await a3.fila()).comprobante_id && !(await a1.fila()).pago_at);
    const a4 = await pide(v90, { nombre: 'Carla Nuñez Paz' }); e = await paga(90, 'Desconocido Total', '446'); ok('si no se puede saber de quién es, pregunta', e.estado === 'por_asignar' && !(await a1.fila()).pago_at && !(await a4.fila()).pago_at, e); ok('y avisa en la pantalla de hoy', debe(await du.rpc('resumen_hoy', { p_tienda: Q })).pagos_por_asignar === 1);
    debe(await anon.rpc('informar_pago_pedido', { p_token: a4.token, p_operacion: '446' })); ok('el cliente pone el código de seguridad y se confirma', !!(await a4.fila()).comprobante_id && !(await a1.fila()).pago_at);
    e = await paga(90, 'Otra Persona', '447'); ok('un solo pedido pendiente por ese monto: aprobado', !!(await a1.fila()).comprobante_id, e);

    const fa = { nombre: 'Mi Empresa', tipo_doc: '6', num_doc: '20131312955' }, b1 = await pide(v50, fa); let w = await fn(anon, 'consulta-documento', { pedido: b1.token }); f = await b1.fila(); const conRuc = w.listo && f.ruc_existe === true;
    ok('la razón social de SUNAT queda en el pedido', !w.listo || (f.ruc_existe === true && /SUPERINTENDENCIA/.test(f.razon_social) && /LIMA/i.test(f.direccion_fiscal)), [w, f.razon_social]); await paga(50, 'Rosa Quispe', '551'); f = await b1.fila();
    ok('si pidió factura, sale sola al llegar el pago', !!f.pago_at && !!f.comprobante_id && f.estado === 'preparando' && !f.pago_aviso, f.pago_aviso); const fc = debe(await du.from('comprobantes').select('*').eq('id', f.comprobante_id).single());
    ok('a nombre de quien figura en SUNAT', fc.tipo === '01' && fc.cliente_num_doc === '20131312955' && (!conRuc || (/SUPERINTENDENCIA/.test(fc.cliente_nombre) && !!fc.cliente_direccion)), fc.cliente_nombre);
    ok('y va a SUNAT sin esperar', debe(await srv.rpc('sunat_pendientes')).comprobantes.includes(fc.id)); let q = await b1.ver(); ok('el comprador ve la factura, el código y la hora de cada paso', q.comprobante.serie === 'F001' && q.comprobante.estado === 'emitido' && q.abonos.length === 1 && q.abonos[0].codigo === '551' && !!q.pasos.preparando && q.documento === '20131312955', q);
    const bx = await pide(v50, fa); debe(await srv.from('pedidos').update({ ruc_existe: false }).eq('token', bx.token).select()); await paga(50, 'Rosa Quispe', '553'); f = await bx.fila(); ok('si el RUC no figura en SUNAT no emite, y dice qué hacer', !!f.pago_at && !f.comprobante_id && /no figura en SUNAT/.test(f.pago_aviso) && (await bx.ver()).comprobante_espera === true, f.pago_aviso);
    ok('la tienda la emite después sin cobrar otra vez', !!debe(await ve.rpc('cobrar_pedido', { p_id: f.id, p_datos: { tipo: '01', cliente: { tipo_doc: '6', num_doc: '20131312955', nombre: 'SUNAT' } }, p_pagos: [{ medio: 'yape', monto: 50 }] })).id && !(await bx.fila()).pago_aviso && (await bx.ver()).abonos.length === 1);
    const b2 = await pide(v900); await paga(900, 'Rosa Quispe', '552'); f = await b2.fila(); ok('si falta el DNI para la boleta, el pago igual queda registrado', !!f.pago_at && !f.comprobante_id && !!f.pago_aviso, f.pago_aviso); debe(await srv.from('pedidos').update({ reserva_hasta: new Date(Date.now() - 1e4).toISOString() }).eq('id', f.id).select()); await pide(v50); ok('y sus prendas ya no se liberan', (await b2.ver()).reservado === true); await srv.from('pedidos').update({ estado: 'cancelado' }).eq('tienda_id', Q).eq('total', 50).is('comprobante_id', null).select();

    // Por partes
    const v70 = await pr(70), rosa = { nombre: 'Carmen Salas Ibarra', tipo_doc: '1', num_doc: '00000001' }, x1 = await pide(v70, rosa); e = await paga(20, 'Carmen Sal*', '901'); f = await x1.fila(); q = await x1.ver();
    ok('una parte de quien compró se anota sola', e.estado === 'asignado' && /faltan S\/ 50\.00/.test(e.detalle) && Number(f.pagado) === 20 && !f.pago_at, [e, f.pagado]); ok('sin el total no hay comprobante', !f.comprobante_id && q.pagado === false && q.falta === 50 && q.abonado === 20 && !q.comprobante && !!q.pago, q);
    ok('se ve quién pagó, cuánto y el código', q.abonos[0].monto === 20 && q.abonos[0].codigo === '901' && q.abonos[0].nombre === 'Carmen Sal*', q.abonos); ok('las prendas se guardan como una separación', new Date(f.reserva_hasta) - Date.now() > 14 * 864e5, f.reserva_hasta);
    await falla('nadie paga más de lo que falta', anon.rpc('pagar_parte', { p_token: x1.token, p_monto: 60 }), /Solo faltan S\/ 50\.00/); await falla('ni partes de céntimos', anon.rpc('pagar_parte', { p_token: x1.token, p_monto: 0.5 }), /S\/ 1\.00/); await falla('ni se cobra de más en la tienda', ve.rpc('registrar_parte', { p_id: f.id, p_medio: 'yape', p_monto: 51 }), /le faltan S\/ 50\.00/);
    debe(await anon.rpc('pagar_parte', { p_token: x1.token, p_monto: 15 })); e = await paga(15, 'Un Amigo', '902'); ok('una parte anunciada se reconoce aunque la pague otra persona', e.estado === 'asignado' && Number((await x1.fila()).pagado) === 35 && (await x1.ver()).parte === null, e);
    e = await paga(35, 'Un Amigo', '903'); f = await x1.fila(); q = await x1.ver(); ok('al completar el total exacto sale la boleta sola', !!f.comprobante_id && f.estado === 'preparando' && q.comprobante.tipo === '03' && q.abonos.length === 3 && q.falta === 0, [e, f.pago_aviso]); const px = debe(await du.from('comprobante_pagos').select('medio, monto, referencia').eq('comprobante_id', f.comprobante_id)); ok('con los tres pagos y sus códigos', px.length === 3 && px.reduce((a, b) => a + b.monto, 0) === 70 && ['901', '902', '903'].every((k) => px.some((y) => y.referencia.includes(k))), px); ok('el DNI no se muestra entero', q.documento === '•••••001');
    const x2 = await pide(v70, { nombre: 'Elena Paz Rojas' }); e = await paga(30, 'Elena', '911'); ok('si solo coincide el nombre de pila, se propone', e.estado === 'por_asignar' && /Puede ser una parte del pedido/.test(e.detalle), e); const gx = debe(await du.from('pagos_recibidos').select('*').eq('tienda_id', Q).eq('codigo', '911').single()); debe(await du.rpc('asignar_pago', { p_id: gx.id, p_pedido: gx.sugerido_id })); f = await x2.fila(); ok('y la tienda lo confirma', Number(f.pagado) === 30 && !f.comprobante_id, f.pagado);
    const pa = debe(await ve.from('pedido_pagos').select('*').eq('pedido_id', f.id)); await falla('el vendedor no quita pagos', ve.rpc('quitar_parte', { p_id: pa[0].id }), /dueño|administra|permiso/i); debe(await du.rpc('quitar_parte', { p_id: pa[0].id })); ok('un pago mal puesto se quita y vuelve a la lista', Number((await x2.fila()).pagado) === 0 && debe(await du.from('pagos_recibidos').select('estado').eq('id', gx.id).single()).estado === 'por_asignar'); ok('otra tienda no ve los pagos', debe(await dueno.from('pedido_pagos').select('id').eq('tienda_id', Q)).length === 0); await falla('ni el público', anon.from('pedido_pagos').select('id'), /permission/);
    await paga(25, 'Zutano Mengano', '912'); await falla('no se reclama un pago ajeno con otro monto', Promise.resolve({ error: (await anon.rpc('informar_pago_pedido', { p_token: x2.token, p_operacion: '912', p_monto: 24 })).error ?? (Number((await x2.fila()).pagado) === 0 ? { message: 'no tomado' } : null) }), /no tomado/); debe(await anon.rpc('informar_pago_pedido', { p_token: x2.token, p_operacion: '912', p_monto: 25 })); ok('con el código y el monto correctos, sí', Number((await x2.fila()).pagado) === 25);
    await falla('para recibir efectivo hace falta la caja', ve.rpc('registrar_parte', { p_id: f.id, p_medio: 'efectivo', p_monto: 20 }), /Abre tu caja/); const kj = debe(await ve.rpc('abrir_caja', { p_tienda: Q, p_monto: 0 })), kid = kj?.id ?? kj; ok('la tienda anota una parte en efectivo', debe(await ve.rpc('registrar_parte', { p_id: f.id, p_medio: 'efectivo', p_monto: 20 })) === null); await falla('cobrar pide solo lo que falta', ve.rpc('cobrar_pedido', { p_id: f.id, p_datos: { tipo: '03' }, p_pagos: [{ medio: 'yape', monto: 70 }] }), /faltan S\/ 25\.00/);
    const fin = debe(await ve.rpc('registrar_parte', { p_id: f.id, p_medio: 'efectivo', p_monto: 25, p_ref: null })); ok('y con la última parte sale el comprobante', fin?.tipo === '03' && fin.total === 70, fin); const mv = debe(await ve.from('caja_movimientos').select('tipo, medio, monto').eq('caja_id', kid)).filter((m) => m.monto > 0); ok('la caja cuenta cada billete una sola vez', mv.filter((m) => m.medio === 'efectivo').reduce((a, m) => a + m.monto, 0) === 45 && mv.length === 2, mv); const pm = debe(await du.from('comprobante_pagos').select('medio, monto').eq('comprobante_id', fin.id)); ok('el comprobante dice con qué se pagó de verdad', pm.filter((m) => m.medio === 'efectivo').length === 2 && pm.filter((m) => m.medio === 'yape').length === 1, pm);
    const x3 = await pide(v70, { nombre: 'Nadia Vera Luna' }); for (let i = 0; i < 12; i++) await anon.rpc('informar_pago_pedido', { p_token: x3.token, p_operacion: String(100 + i), p_monto: 10 }); await falla('adivinar códigos tiene tope', anon.rpc('informar_pago_pedido', { p_token: x3.token, p_operacion: '912', p_monto: 10 }), /muchos códigos/); debe(await du.from('tienda_web').update({ pago_partes: false }).eq('tienda_id', Q).select()); await falla('la tienda puede no aceptar partes', anon.rpc('pagar_parte', { p_token: x3.token, p_monto: 10 }), /no recibe pagos por partes/); e = await paga(10, 'Nadia Vera*', '921'); ok('y entonces no se anotan solas', e.estado === 'por_asignar' && (await x3.ver()).por_partes === false, e); debe(await du.from('tienda_web').update({ pago_partes: true }).eq('tienda_id', Q).select()); debe(await srv.from('pedidos').update({ estado: 'cancelado' }).eq('tienda_id', Q).is('comprobante_id', null).select());

    { // Transferencias leídas del aviso del banco.
      const banco = (monto, nombre, codigo, b = 'BCP', x = {}) => paga(monto, nombre, codigo, { app: 'transferencia', banco: b, ...x }), v37 = await pr(37), cuentas = 'BCP: 191-0000000-0-00 | CCI 00219100000000000000\nBanco de la Nación: 04-000-000000';
      debe(await du.from('tienda_web').update({ cuenta_bancaria: cuentas, yape: '900000001' }).eq('tienda_id', Q).select());
      const t1 = await pide(v37, { nombre: 'Marta Solis Vega', metodo_pago: 'transferencia' }); q = await t1.ver(); ok('el comprador ve las cuentas y el celular, y aún no se le promete que se confirma solo', q.pago.destino === cuentas && q.pago.numero === '900000001' && q.automatico === false, q.pago);
      e = await banco(37, 'MARTA SOLIS VEGA', '00451234'); f = await t1.fila(); ok('la transferencia aprueba el pedido y emite', e.estado === 'asignado' && !!f.comprobante_id, [e, f.pago_aviso]); ok('queda como transferencia, con su operación', (await t1.ver()).abonos[0].medio === 'transferencia' && (await t1.ver()).abonos[0].codigo === '00451234', (await t1.ver()).abonos);
      const t2 = await pide(v37, { nombre: 'Marta Solis Vega', metodo_pago: 'transferencia' }); ok('desde la primera, se le dice que se confirma solo', (await t2.ver()).automatico === true);
      e = await paga(37, 'MARTA SOLIS VEGA', '', { app: 'yape' }); ok('el mismo dinero avisado por dos apps no paga dos pedidos', e.estado === 'por_asignar' && /mismo pago que ya avisó BCP/.test(e.detalle) && !(await t2.fila()).pago_at, e);
      await srv.from('pagos_recibidos').update({ recibido_at: new Date(Date.now() - 36e5).toISOString() }).eq('tienda_id', Q).eq('monto', 37).select();
      e = await banco(37, '', '', 'Banco de la Nación'); ok('un aviso sin nombre aprueba si solo un pedido espera ese monto', e.estado === 'asignado' && !!(await t2.fila()).pago_at, e);
      await srv.from('pagos_recibidos').update({ recibido_at: new Date(Date.now() - 36e5).toISOString() }).eq('tienda_id', Q).eq('monto', 37).select();
      const t3 = await pide(v37, { nombre: 'Persona Uno' }), t4 = await pide(v37, { nombre: 'Persona Dos', metodo_pago: 'transferencia' }); e = await banco(37, '', '', 'Interbank'); ok('entre un Yape y una transferencia pendientes, elige la transferencia', !!(await t4.fila()).pago_at && !(await t3.fila()).pago_at, e);
      const t5 = await pide(v37, { nombre: 'Persona Tres', metodo_pago: 'transferencia' }), t6 = await pide(v37, { nombre: 'Persona Cuatro', metodo_pago: 'transferencia' }); await srv.from('pagos_recibidos').update({ recibido_at: new Date(Date.now() - 36e5).toISOString() }).eq('tienda_id', Q).eq('monto', 37).select(); e = await banco(37, '', '', 'BBVA'); ok('con dos transferencias iguales y sin nombre, pregunta', e.estado === 'por_asignar' && !(await t5.fila()).pago_at && !(await t6.fila()).pago_at, e);
      debe(await srv.from('pedidos').update({ estado: 'cancelado' }).eq('tienda_id', Q).eq('total', 37).is('comprobante_id', null).select()); debe(await srv.from('pagos_recibidos').update({ estado: 'descartado' }).eq('tienda_id', Q).eq('monto', 37).eq('estado', 'por_asignar').select());
      const w = debe(await ve.rpc('esperar_pago', { p_tienda: Q, p_monto: 38 })); await banco(38, 'Cliente Mostrador', '', 'BBVA'); const vw = debe(await ve.rpc('ver_espera', { p_id: w })); ok('el mostrador también espera transferencias', vw.estado === 'pagado' && vw.app === 'transferencia' && vw.banco === 'BBVA', vw);
      const raro = debe(await anon.rpc('telefono_pagos', { p_llave: ll.llave, p_pagos: [{ clave: 'raro', app: 'bitcoin', monto: 37, fecha: new Date().toISOString() }, { clave: 'nada', monto: 37, fecha: new Date().toISOString() }] })); ok('un medio que no existe se ignora', raro.length === 0, raro);
    }
    const es = debe(await ve.rpc('esperar_pago', { p_tienda: Q, p_monto: 33 })); ok('el mostrador espera', debe(await ve.rpc('ver_espera', { p_id: es })).estado === 'esperando'); await paga(33, 'Cliente Mostrador', '661', { app: 'plin' }); const vi = debe(await ve.rpc('ver_espera', { p_id: es })); ok('y se entera cuando llega', vi.estado === 'pagado' && vi.nombre === 'Cliente Mostrador' && vi.app === 'plin', vi);
    await paga(34, 'Se adelantó', '662'); ok('también si yapeó antes de abrir el QR', debe(await ve.rpc('ver_espera', { p_id: debe(await ve.rpc('esperar_pago', { p_tienda: Q, p_monto: 34 })) })).estado === 'pagado'); ok('otra tienda no espía mis cobros', debe(await dueno.rpc('ver_espera', { p_id: es })) === null);
    debe(await du.from('tienda_web').update({ aprueba_solo: false }).eq('tienda_id', Q).select()); const c1 = await pide(v50); await paga(50, 'Rosa Quispe', '771'); ok('con la aprobación apagada solo sugiere', !(await c1.fila()).pago_at); const g1 = debe(await du.from('pagos_recibidos').select('*').eq('tienda_id', Q).eq('codigo', '771').single()); await falla('el vendedor no ve los yapes del dueño', Promise.resolve({ error: debe(await ve.from('pagos_recibidos').select('id')).length === 0 ? { message: 'vacío' } : null }), /vacío/); await falla('no se asigna a un pedido de otro monto', du.rpc('asignar_pago', { p_id: g1.id, p_pedido: (await b2.fila()).id }), /cancelado|ya está pagado|El pago es de/); debe(await du.rpc('asignar_pago', { p_id: g1.id, p_pedido: g1.sugerido_id })); ok('y se confirma con un toque', !!(await c1.fila()).comprobante_id);
    const am = await paga(12, 'Mi amigo', '772'), g2 = debe(await du.from('pagos_recibidos').select('id').eq('tienda_id', Q).eq('codigo', '772').single()).id; debe(await du.rpc('descartar_pago', { p_id: g2 })); ok('un yape personal se descarta', am.estado === 'por_asignar' && debe(await du.from('pagos_recibidos').select('estado').eq('id', g2).single()).estado === 'descartado'); debe(await du.rpc('quitar_telefono', { p_id: co.id })); await falla('un celular quitado deja de mandar', anon.rpc('telefono_pagos', { p_llave: ll.llave, p_pagos: [] }), /ya no está vinculado/);
  }

  console.log('\n15. Compartir, contraseña por correo y pago en línea');
  {
    const cC = correo('en-linea'), sC = `en-linea-${uid}`; r = await fn(plat, 'equipo', { accion: 'crear_tienda', nombre: 'En Línea', slug: sC, ruc: '20000000001', razon_social: 'EN LINEA S.A.C.', nombre_dueno: 'Dueña Línea', correo: cC, clave: 'clave-larga-8' });
    const C = r.tienda_id; tiendas.push(C); const du = await entrar(cC, 'clave-larga-8'), dId = (await du.auth.getUser()).data.user.id; usuarios.push(dId);
    const pr = debe(await du.rpc('guardar_prenda', { p_tienda: C, p_prenda: { nombre: 'Polo', precio: 99.9, web_estado: 'publicada' }, p_variantes: [{ talla: 'M', color: 'Azul', stock: 3 }] })), V = debe(await du.from('variantes').select('id').eq('prenda_id', pr))[0].id;
    ok('una web sin publicar no se comparte', !debe(await anon.rpc('webs_en_linea')).includes(sC)); debe(await du.from('tiendas').update({ direccion: 'Jr. 1', ubigeo: '150115', telefono: '987654321' }).eq('id', C).select()); debe(await du.from('tienda_web').update({ whatsapp: '987654321', yape: '987654321', titular_pago: 'X', recojo: true, borrador: { v: 1, plantilla: 'x', paginas: [] } }).eq('tienda_id', C).select()); debe(await du.rpc('publicar_web', { p_tienda: C })); ok('la publicada sí', debe(await anon.rpc('webs_en_linea')).includes(sC));

    ok('sin correo configurado, lo dice', (await fn(anon, 'acceso', { accion: 'pedir', correo: cC })).enviado === false); await falla('nadie pide el enlace secreto desde fuera', anon.rpc('pedir_recuperacion', { p_correo: cC }), /permission/); await falla('ni con sesión', du.rpc('pedir_recuperacion', { p_correo: cC }), /permission/);
    ok('un correo que no existe no da enlace', debe(await srv.rpc('pedir_recuperacion', { p_correo: 'nadie@example.com' })) === null); const ajeno = correo('rom'), ua2 = debe(await srv.auth.admin.createUser({ email: ajeno, password: 'clave-larga-1', email_confirm: true })).user; usuarios.push(ua2.id); ok('las cuentas de ROM Systems no se tocan', debe(await srv.rpc('pedir_recuperacion', { p_correo: ajeno })) === null);
    const t1 = debe(await srv.rpc('pedir_recuperacion', { p_correo: cC.toUpperCase() })).token; ok('una clave corta no gasta el enlace', /8/.test((await fn(anon, 'acceso', { accion: 'cambiar', token: t1, clave: 'corta' })).error)); ok('el enlace cambia la contraseña', (await fn(anon, 'acceso', { accion: 'cambiar', token: t1, clave: 'otra-clave-nueva-77' })).listo === true); ok('entra con la nueva y no con la anterior', !!(await entrar(cC, 'otra-clave-nueva-77')) && !!(await createClient(URL_, ANON, op).auth.signInWithPassword({ email: cC, password: 'clave-larga-8' })).error); ok('el enlace sirve una sola vez', /ya se usó/.test((await fn(anon, 'acceso', { accion: 'cambiar', token: t1, clave: 'otra-clave-nueva-78' })).error));
    debe(await srv.rpc('pedir_recuperacion', { p_correo: cC })); debe(await srv.rpc('pedir_recuperacion', { p_correo: cC })); ok('no se puede llenar de correos a nadie', debe(await srv.rpc('pedir_recuperacion', { p_correo: cC })) === null);

    const du2 = await entrar(cC, 'otra-clave-nueva-77'), pide = (d = {}, v = V) => anon.rpc('crear_pedido', { p_clave: sC, p_datos: { nombre: 'Rosa Quispe', telefono: '9' + String(Math.floor(Math.random() * 1e8)).padStart(8, '0'), correo: 'rosa@example.com', entrega: 'recojo', metodo_pago: 'en_linea', acepta: true, ...d }, p_items: [{ variante_id: v, cantidad: 1 }] });
    await falla('sin Culqi no se ofrece pago en línea', pide(), /forma de pago/); await falla('las llaves no se guardan desde el navegador', du2.rpc('culqi_guardar', { p_tienda: C, p_publica: 'pk_test_a', p_secreta: 'sk_test_b' }), /permission/); await falla('no se mezclan llaves de prueba y de verdad', srv.rpc('culqi_guardar', { p_tienda: C, p_publica: 'pk_test_a', p_secreta: 'sk_live_b' }), /pruebas/); debe(await srv.rpc('culqi_guardar', { p_tienda: C, p_publica: 'pk_test_a', p_secreta: 'sk_test_b' })); ok('la web ya lo ofrece', debe(await anon.rpc('tienda_publica', { p_clave: sC })).web.pagos.includes('en_linea'));
    ok('la llave secreta no se ve', !JSON.stringify(debe(await du2.from('pasarelas').select('tienda_id, llave_publica, activa'))).includes('sk_') && !!(await du2.from('pasarelas').select('secreto_id')).error); await falla('Culqi necesita el correo', pide({ correo: '' }), /correo/);
    const p1 = debe(await pide()), v1 = debe(await anon.rpc('pedido_publico', { p_token: p1.token })); ok('el pedido trae la llave pública y avisa que es de prueba', v1.pago.culqi.llave === 'pk_test_a' && v1.pago.culqi.pruebas === true && !JSON.stringify(v1).includes('sk_'), v1.pago);
    const r1 = debe(await srv.rpc('culqi_reservar', { p_token: p1.token })); ok('se cobra el total del servidor', r1.centimos === 9990 && r1.secreta === 'sk_test_b'); await falla('dos cobros a la vez no', srv.rpc('culqi_reservar', { p_token: p1.token }), /se está procesando/); const c1 = debe(await srv.rpc('culqi_confirmar', { p_pedido: r1.pedido_id, p_cargo: 'chr_test_1', p_centimos: 9990, p_medio: 'tarjeta', p_detalle: 'Visa 1111' })); ok('al cobrar se emite la boleta sola', c1.comprobante === true && debe(await anon.rpc('pedido_publico', { p_token: p1.token })).pagado === true);
    const pg = debe(await du2.from('pedidos').select('comprobante_id, estado').eq('id', r1.pedido_id).single()); ok('la boleta dice con qué se pagó', /Culqi chr_test_1 Visa 1111/.test(debe(await du2.from('comprobante_pagos').select('medio, referencia').eq('comprobante_id', pg.comprobante_id).single()).referencia) && pg.estado === 'preparando'); ok('el aviso repetido de Culqi no hace nada', debe(await srv.rpc('culqi_confirmar', { p_pedido: r1.pedido_id, p_cargo: 'chr_test_1', p_centimos: 9990, p_medio: 'tarjeta' })).repetido === true); ok('un segundo cargo se avisa para devolverlo', debe(await srv.rpc('culqi_confirmar', { p_pedido: r1.pedido_id, p_cargo: 'chr_test_2', p_centimos: 9990, p_medio: 'tarjeta' })).revisar === true && /devuelve el cargo/.test(debe(await du2.from('pedidos').select('pago_aviso').eq('id', r1.pedido_id).single()).pago_aviso)); { const pz = debe(await du2.rpc('guardar_prenda', { p_tienda: C, p_prenda: { nombre: 'Polo dos', precio: 99.9, web_estado: 'publicada' }, p_variantes: [{ talla: 'M', color: 'Azul', stock: 3 }] })), V2 = debe(await du2.from('variantes').select('id').eq('prenda_id', pz))[0].id; const p5 = debe(await pide({}, V2)); debe(await anon.rpc('pagar_parte', { p_token: p5.token, p_monto: 40 })); const h1 = debe(await srv.rpc('culqi_reservar', { p_token: p5.token })); const k1 = debe(await srv.rpc('culqi_confirmar', { p_pedido: h1.pedido_id, p_cargo: 'chr_test_p1', p_centimos: h1.centimos, p_medio: 'tarjeta', p_detalle: 'Visa 1111' })); ok('con tarjeta también se paga por partes', h1.centimos === 4000 && k1.comprobante === false && k1.completo === false, [h1.centimos, k1]); ok('el aviso repetido de una parte no la suma dos veces', debe(await srv.rpc('culqi_confirmar', { p_pedido: h1.pedido_id, p_cargo: 'chr_test_p1', p_centimos: 4000, p_medio: 'tarjeta' })).repetido === true); const h2 = debe(await srv.rpc('culqi_reservar', { p_token: p5.token })); ok('luego se cobra solo lo que falta', h2.centimos === 5990, h2.centimos); ok('y al completar sale la boleta', debe(await srv.rpc('culqi_confirmar', { p_pedido: h2.pedido_id, p_cargo: 'chr_test_p2', p_centimos: 5990, p_medio: 'yape' })).comprobante === true); }
    ok('un pedido pagado no se cobra otra vez', debe(await srv.rpc('culqi_reservar', { p_token: p1.token })).ya_pagado === true);
    const p2 = debe(await pide()), p3 = debe(await pide()); debe(await srv.from('pedidos').update({ reserva_hasta: new Date(Date.now() - 1e4).toISOString() }).eq('tienda_id', C).eq('numero', p2.numero).select()); debe(await pide()); await falla('si la prenda se agotó, no se cobra', srv.rpc('culqi_reservar', { p_token: p2.token }), /se agotó/); const r3 = debe(await srv.rpc('culqi_reservar', { p_token: p3.token })); debe(await srv.rpc('culqi_soltar', { p_pedido: r3.pedido_id })); ok('si el banco rechaza, puede intentar de nuevo', debe(await srv.rpc('culqi_reservar', { p_token: p3.token })).centimos === 9990); ok('si cobró otro monto, queda para revisar', debe(await srv.rpc('culqi_confirmar', { p_pedido: r3.pedido_id, p_cargo: 'chr_test_3', p_centimos: 10990, p_medio: 'yape' })).revisar === true && /S\/ 10\.00 de más/.test(debe(await du2.from('pedidos').select('pago_aviso').eq('id', r3.pedido_id).single()).pago_aviso));
    await falla('otra tienda no quita mi Culqi', dueno.rpc('culqi_quitar', { p_tienda: C }), /acceso|administra|permiso/i); debe(await du2.rpc('culqi_quitar', { p_tienda: C })); ok('al quitarlo deja de ofrecerse', !debe(await anon.rpc('tienda_publica', { p_clave: sC })).web.pagos.includes('en_linea'));
  }

  console.log('\n16. Ventas hechas sin internet');
  {
    const cS = correo('sin-red'); r = await fn(plat, 'equipo', { accion: 'crear_tienda', nombre: 'Sin Red', slug: `sin-red-${uid}`, ruc: '20000000001', razon_social: 'SIN RED S.A.C.', nombre_dueno: 'Dueña Red', correo: cS, clave: 'clave-larga-8' });
    const N = r.tienda_id; tiendas.push(N); const du = await entrar(cS, 'clave-larga-8'); usuarios.push((await du.auth.getUser()).data.user.id); const cv = correo('vende-n'); usuarios.push((await fn(du, 'equipo', { accion: 'crear_miembro', tienda_id: N, nombre: 'Vendedora', correo: cv, clave: 'clave-larga-9', rol: 'vendedor' })).user_id); const ve = await entrar(cv, 'clave-larga-9');
    const pr = debe(await du.rpc('guardar_prenda', { p_tienda: N, p_prenda: { nombre: 'Polo', precio: 50 }, p_variantes: [{ talla: 'M', color: 'Azul', stock: 1 }] })), V = debe(await du.from('variantes').select('id').eq('prenda_id', pr))[0].id, hace = (h) => new Date(Date.now() - h * 3600e3).toISOString(), lima = (iso) => new Date(new Date(iso) - 5 * 3600e3).toISOString().slice(0, 10);
    const ven = (d, n = 1, m = 50, q = ve, x = {}) => q.rpc('vender', { p_tienda: N, p_datos: { tipo: '03', clave: crypto.randomUUID(), sin_conexion: true, promo: 0, ...d }, p_items: [{ variante_id: V, cantidad: n, ...x }], p_pagos: [{ medio: 'yape', monto: m }] }), clave = crypto.randomUUID();
    const v1 = debe(await ven({ clave, fecha: hace(30) })); ok('sale con la fecha en que se vendió', v1.fecha_emision === lima(hace(30)), v1.fecha_emision); ok('mandarla dos veces no la duplica', debe(await ven({ clave, fecha: hace(30) })).id === v1.id); const v2 = debe(await ven({ fecha: hace(1) })); ok('se registra aunque ya no hubiera stock', !!v2.id && debe(await du.from('variantes').select('stock').eq('id', V).single()).stock === -1); ok('y avisa a la administración', debe(await du.from('cambios').select('titulo, despues').eq('tienda_id', N).eq('sobre', 'stock')).some((c) => /sin internet/.test(c.despues.motivo)));
    ok('una venta vieja sale con fecha de hoy: SUNAT no recibe más de 3 días', debe(await ven({ fecha: hace(24 * 6) })).fecha_emision === lima(hace(0))); await falla('un reloj adelantado se detecta', ven({ fecha: hace(-30) }), /reloj/); await falla('con internet el stock se sigue cuidando', ven({ sin_conexion: false }), /quedan 0/); await falla('el tope de descuento del vendedor sigue valiendo', ven({ fecha: hace(1) }, 1, 10, ve, { descuento: 40 }), /descontar hasta/);
    debe(await du.from('promociones').insert({ tienda_id: N, nombre: '2x1', tipo: 'nxm', lleva: 2, paga: 1, desde: '2026-01-01', hasta: lima(hace(30)) })); ok('vale la promoción del día de la venta', debe(await ven({ fecha: hace(30), promo: 50 }, 2, 50)).total === 50); await falla('y no la de otro día', ven({ fecha: hace(1), promo: 50 }, 2, 50), /promoción de esa venta cambió/);
  }

  console.log('\n17. Guías de remisión');
  {
    const cG = correo('guias'); r = await fn(plat, 'equipo', { accion: 'crear_tienda', nombre: 'Con Guías', slug: `guias-${uid}`, ruc: '20000000001', razon_social: 'GUIAS S.A.C.', direccion: 'Jr. Gamarra 740', ubigeo: '150115', nombre_dueno: 'Dueña Guía', correo: cG, clave: 'clave-larga-8' });
    const N = r.tienda_id; tiendas.push(N); const du = await entrar(cG, 'clave-larga-8'); usuarios.push((await du.auth.getUser()).data.user.id); const cv = correo('vende-g'); usuarios.push((await fn(du, 'equipo', { accion: 'crear_miembro', tienda_id: N, nombre: 'Vendedor', correo: cv, clave: 'clave-larga-9', rol: 'vendedor' })).user_id); const ve = await entrar(cv, 'clave-larga-9');
    const pr = debe(await du.rpc('guardar_prenda', { p_tienda: N, p_prenda: { nombre: 'Casaca', precio: 100 }, p_variantes: [{ talla: 'M', color: 'Negro', stock: 9 }] })), V = debe(await du.from('variantes').select('id').eq('prenda_id', pr))[0].id;
    debe(await du.from('tiendas').update({ direccion: 'Jr. Gamarra 740', ubigeo: '150115' }).eq('id', N).select('id'));
    const uno = debe(await du.from('locales').select('id').eq('tienda_id', N))[0].id, dos = debe(await du.rpc('guardar_local', { p_tienda: N, p_datos: { nombre: 'Centro' } })), tr = debe(await du.rpc('trasladar', { p_tienda: N, p_desde: uno, p_hacia: dos, p_items: [{ variante_id: V, cantidad: 3 }] }));
    const guia = (d, q = du) => q.rpc('emitir_guia', { p_tienda: N, p_datos: { clave: crypto.randomUUID(), transporte: 'auto', peso: 2.5, ...d } });
    await falla('entre locales pide el código de SUNAT', guia({ traslado_id: tr }), /código de SUNAT/); debe(await du.rpc('guardar_local', { p_tienda: N, p_datos: { id: dos, nombre: 'Centro', codigo_sunat: '0001' } })); await falla('y la dirección del local', guia({ traslado_id: tr }), /falta la dirección/); debe(await du.rpc('guardar_local', { p_tienda: N, p_datos: { id: dos, nombre: 'Centro', codigo_sunat: '0001', direccion: 'Av. Abancay 210', ubigeo: '150101' } }));
    await falla('un vendedor no hace guías de traslados', guia({ traslado_id: tr }, ve), /dueño o un administrador/); await falla('sin peso no sale', guia({ traslado_id: tr, peso: 0 }), /peso/); await falla('con camioneta pide la placa', guia({ traslado_id: tr, transporte: 'camion' }), /placa/); await falla('y la licencia', guia({ traslado_id: tr, transporte: 'camion', placa: 'abc-123', conductor: { num_doc: '12345678', nombres: 'Juan', apellidos: 'Pérez', licencia: '12' } }), /licencia/);
    const clave = crypto.randomUUID(), g = debe(await guia({ traslado_id: tr, clave, transporte: 'camion', placa: 'abc-123', conductor: { num_doc: '12345678', nombres: 'Juan', apellidos: 'Pérez', licencia: 'q12345678' } }));
    ok('guía de traslado con lo que se movió', g.serie === 'T001' && g.numero === 1 && g.motivo === '04' && g.unidades === 3 && g.placa === 'ABC123' && g.items[0].cantidad === 3 && g.partida.direccion === 'Jr. Gamarra 740', JSON.stringify(g).slice(0, 300)); ok('tocar dos veces no la duplica', debe(await guia({ traslado_id: tr, clave })).id === g.id); await falla('un traslado, una guía', guia({ traslado_id: tr }), /Ya hay una guía/);
    r = await fn(du, 'sunat', { accion: 'guia', guia_id: g.id }); ok('en pruebas se arma y se firma, y dice que no se envió', r.estado === 'prueba' && /no se envió/.test(r.mensaje), JSON.stringify(r)); const g2 = debe(await du.from('guias').select('token, hash, xml_path, estado').eq('id', g.id).single()); const xml = await (await fetch(`${URL_}/functions/v1/percha-archivo-cpe?token=${g2.token}&tipo=xml`)).text(); ok('el XML firmado se descarga con su enlace', !!g2.hash && xml.includes('<DespatchAdvice') && xml.includes('Q12345678') && xml.includes('SignatureValue'), xml.slice(0, 120));
    const venta = async (d) => debe(await ve.rpc('vender', { p_tienda: N, p_datos: { tipo: '03', clave: crypto.randomUUID(), ...d }, p_items: [{ variante_id: V, cantidad: 1 }], p_pagos: [{ medio: 'yape', monto: 100 }] })), sinDoc = await venta({}), b = await venta({ cliente: { tipo_doc: '1', num_doc: '12345678', nombre: 'Lucía Quispe' } }), envio = { comprobante_id: b.id, transporte: 'empresa', transportista: { ruc: '20100070970', nombre: 'Olva' }, direccion: 'Calle Mercaderes 100', ubigeo: '040101' };
    await falla('una venta sin documento del cliente no puede llevar guía', guia({ ...envio, comprobante_id: sinDoc.id }, ve), /documento del cliente/); await falla('ni un transportista con el RUC de la tienda', guia({ ...envio, transportista: { ruc: '20000000001', nombre: 'Yo' } }, ve), /misma tienda/); await falla('ni sin distrito de llegada', guia({ ...envio, ubigeo: null }, ve), /distrito/);
    const gv = debe(await guia(envio, ve)); ok('guía de una venta, hecha por el vendedor', gv.motivo === '01' && gv.numero === 2 && gv.destinatario.num_doc === '12345678' && gv.llegada.ubigeo === '040101' && gv.transportista.nombre === 'OLVA'); r = await fn(ve, 'sunat', { accion: 'guia', guia_id: gv.id }); ok('también queda firmada', r.estado === 'prueba');
    ok('otra tienda no ve las guías', debe(await dueno.from('guias').select('id').eq('tienda_id', N)).length === 0); await falla('nadie anota la respuesta de SUNAT a mano', du.rpc('guia_anotar', { p_id: gv.id, r: { estado: 'aceptado' } }), /permission|permiso|not find/); ok('la credencial pide primero el certificado', /certificado/.test((await fn(du, 'sunat', { accion: 'gre', tienda_id: N, id: crypto.randomUUID(), clave: 'una-clave-larga' })).error ?? ''));
    debe(await srv.from('tiendas').update({ sunat_entorno: 'produccion' }).eq('id', N).select('id')); await falla('en producción no gasta un número si falta la credencial', guia({ traslado_id: tr }), /credencial de guías/); debe(await srv.from('tiendas').update({ sunat_entorno: 'beta' }).eq('id', N).select('id'));
    { debe(await srv.from('guias').update({ estado: 'enviado', ticket: 'x', created_at: new Date(Date.now() - 3e5).toISOString() }).eq('id', gv.id).select('id')); ok('la tarea programada pregunta por las enviadas', debe(await srv.rpc('sunat_pendientes')).guias.includes(gv.id)); debe(await srv.rpc('guia_anotar', { p_id: gv.id, r: { estado: 'rechazado', codigo: '3348', descripcion: 'El RUC no existe' } })); ok('rechazada, se puede emitir otra', debe(await guia(envio, ve)).numero === 3); }
  }
} catch (e) { mal.push('se detuvo: ' + e.message); console.error(e); }
finally {
  for (const t of tiendas.filter(Boolean)) await srv.from('tiendas').delete().eq('id', t);
  for (const u of usuarios.filter(Boolean)) await srv.auth.admin.deleteUser(u);
  await srv.from('agencias').delete().gte('id', 9000000);
}
console.log(`\n${bien} correctas, ${mal.length} con problemas`); mal.forEach((x) => console.log(' - ' + x));
process.exit(mal.length ? 1 : 0);
