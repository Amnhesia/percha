// Recorre la app en un emulador de Android con un "Yape" de mentira y un servidor de mentira.
// Lo que importa: que mande el pago una sola vez, solo sus datos, y que no salga nada más del celular. Lo mismo con los avisos de Shalom.
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';

const S = process.env.SALIDA ?? 'salida', YAPE = 'com.bcp.innovacxion.yapeapp', APP = 'pe.percha.cobros'; fs.mkdirSync(S, { recursive: true });
const adb = (...a) => execFileSync('adb', a, { encoding: 'utf8', maxBuffer: 1 << 26 }), sh = (c) => adb('shell', c), espera = (ms) => new Promise((r) => setTimeout(r, ms));
const mal = []; let bien = 0; const ok = (n, c, x) => { c ? bien++ : mal.push(n); console.log(c ? '  ok ' : 'MAL  ', n, c ? '' : JSON.stringify(x)?.slice(0, 500)); };
const foto = (n) => fs.writeFileSync(`${S}/${n}.png`, execFileSync('adb', ['exec-out', 'screencap', '-p'], { maxBuffer: 1 << 26 }));
const nodos = () => { for (let i = 0; i < 4; i++) { try { sh('uiautomator dump /sdcard/v.xml'); return [...sh('cat /sdcard/v.xml').matchAll(/<node [^>]*>/g)].map(([n]) => { const a = (k) => n.match(new RegExp(` ${k}="([^"]*)"`))?.[1] ?? ''; const [x1, y1, x2, y2] = a('bounds').match(/\d+/g).map(Number); return { texto: a('text'), desc: a('content-desc'), clase: a('class'), x: (x1 + x2) >> 1, y: (y1 + y2) >> 1 }; }); } catch { /* la pantalla se estaba moviendo */ } } return []; };
const busca = async (re, seg = 12) => { for (let i = 0; i < seg; i++) { const l = nodos(), n = l.find((n) => re.test(n.texto) || re.test(n.desc)); if (n) return n; const w = l.find((n) => n.texto === 'Wait'); if (w) sh(`input tap ${w.x} ${w.y}`); await espera(1000); } foto('no-encontrado'); throw new Error(`No aparece ${re}: ${nodos().map((n) => n.texto).filter(Boolean).join(' | ').slice(0, 400)}`); };
// Lo que no está a la vista se busca bajando.
const baja = async (re) => { for (let i = 0; i < 6; i++) { if (nodos().some((n) => re.test(n.texto) || re.test(n.desc))) return true; sh('input swipe 540 1350 540 650 250'); await espera(600); } return false; };
const toca = async (re) => { let hay = false; for (let i = 0; i < 4 && !hay; i++) { hay = nodos().some((n) => re.test(n.texto) || re.test(n.desc)); if (!hay) await espera(700); } if (!hay) await baja(re); const n = await busca(re); sh(`input tap ${n.x} ${n.y}`); await espera(700); };

// ---------- Servidor de mentira ----------
const pedidos = []; let encendido = true, usa = false;
// Una página de Shalom de mentira: mismas palabras, misma forma y la misma demora en mostrar el estado.
const enCamino = [], buscados = [], vistos = []; let sesionViva = true, muestra = '';
const paginaShalom = () => `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"></head><body style="font:20px sans-serif"><div id="v"></div><script>
const v = document.getElementById('v'), ir = (r) => { history.pushState({}, '', r); pinta(); };
function pinta() {
  fetch('/falso/muestra?q=' + (location.pathname === '/rastrea/login' ? 'ingreso' : 'busqueda'));
  if (location.pathname === '/rastrea/login') { v.innerHTML = '<h1>Inicia sesión</h1><form><input id="email" type="email" placeholder="Correo"><input id="password" type="password" placeholder="Contraseña"><button>Ingresar</button></form><a href="https://pro.shalom.pe/password/reset">¿Olvidaste tu contraseña?</a>'; v.querySelector('form').onsubmit = (e) => { e.preventDefault(); localStorage.setItem('token', 'secreto-de-shalom'); localStorage.setItem('token_expires_at', Date.now() + 9e9); fetch('/falso/entrar'); ir('/rastrea'); }; return; }
  v.innerHTML = '<h1>Conoce dónde se encuentra tu envío</h1><form><input type="text" placeholder="N° de Orden"><input type="text" placeholder="Código de Orden"><button>Buscar</button></form><p>protected by reCAPTCHA</p><div id="r"></div>';
  const [o, c] = v.querySelectorAll('input'); v.querySelector('form').onsubmit = async (e) => { e.preventDefault(); const j = await (await fetch('/falso/buscar?o=' + o.value + '&c=' + c.value)).json();
    if (j.vencida) { localStorage.clear(); return ir('/rastrea/login'); }
    if (j.error) { v.insertAdjacentHTML('beforeend', '<div class="swal2-popup swal2-toast swal2-show"><h2 class="swal2-title">' + j.error + '</h2></div>'); return; }
    document.getElementById('r').innerHTML = '<div><div><div class="t"></div><p class="d"></p></div><div><p> N° DE ORDEN: ' + o.value + '</p><p> Desde el ' + j.desde + '</p></div><div><p> En origen </p><p> En tránsito </p><p> En destino </p><p> Entregado </p></div></div>'; setTimeout(() => requestAnimationFrame(() => { v.querySelector('.t').textContent = j.titulo + ' '; v.querySelector('.d').innerHTML = j.titulo === 'Entregado' ? 'Entregado a PERSONA PRIVADA<br>El día ' + j.cuando + '.' : ''; }), 900); }; }
pinta();</script></body></html>`;
const respuestas = { 81000001: { titulo: 'En destino', desde: '30/12/26 a las 07:35' }, 81000002: { titulo: 'Entregado', desde: '28/12/26 a las 11:43', cuando: '31/12/26 a las 11:43' }, 81000003: { error: 'No se encontró la orden' } };
// La gestión: primero la publicada de verdad, para ver que se dibuja en el navegador interno; después una página que pide lo que la app presta.
let gestion = 'publicada'; const enLaApp = [];
// Un PDF de verdad, con su índice en su sitio: Android rechaza los mal formados.
const pdf = (() => { let s = '%PDF-1.4\n'; const sitios = ['<</Type/Catalog/Pages 2 0 R>>', '<</Type/Pages/Kids[3 0 R]/Count 1>>', '<</Type/Page/Parent 2 0 R/MediaBox[0 0 226 400]>>'].map((o, i) => { const d = s.length; s += `${i + 1} 0 obj\n${o}\nendobj\n`; return d; }), x = s.length;
  return Buffer.from(`${s}xref\n0 4\n0000000000 65535 f \n${sitios.map((d) => `${String(d).padStart(10, '0')} 00000 n \n`).join('')}trailer\n<</Size 4/Root 1 0 R>>\nstartxref\n${x}\n%%EOF\n`).toString('base64'); })();
const paginaGestion = `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"></head><body style="font:22px sans-serif"><h1>Gestión de prueba</h1>
<button onclick="PerchaApp.imprimir('${pdf}', 'B001-00000128.pdf')">Imprimir boleta</button><br><br><button onclick="PerchaApp.guardar('${pdf}', '../../F001-1.pdf')">Bajar factura</button><br><br>
<button onclick="window.open('https://wa.me/51900000000?text=hola', '_blank', 'noopener,noreferrer')">Escribir por WhatsApp</button><br><br><button onclick="location.hash = '#/mas'">Ir a Más</button><br><br><button onclick="PerchaApp.cobros()">Ver cobros</button><br><br><button onclick="PerchaApp.imprimir(btoa('%PDF-1.4 roto'), 'roto.pdf')">Imprimir dañado</button><p id="d"></p>
<script>addEventListener('hashchange', () => { d.textContent = 'Ruta ' + (location.hash || 'inicio'); }); localStorage.setItem('percha', '1'); fetch('/falso/app?v=' + PerchaApp.version());</script></body></html>`;
const servidor = http.createServer((q, r) => { let c = ''; q.on('data', (d) => (c += d)); q.on('end', () => {
  if (!encendido) return q.socket.destroy();
  const u = new URL(q.url, 'http://x');
  if (u.pathname.startsWith('/rastrea')) { r.setHeader('Content-Type', 'text/html; charset=utf-8'); return r.end(paginaShalom()); }
  if (u.pathname === '/falso/app') { enLaApp.push(u.searchParams.get('v')); return r.end('{}'); }
  if (u.pathname.startsWith('/percha/gestion/')) {
    if (gestion !== 'publicada') { r.setHeader('Content-Type', 'text/html; charset=utf-8'); return r.end(u.pathname.endsWith('/') ? paginaGestion : ''); }
    return void fetch('https://amnhesia.github.io' + u.pathname).then(async (x) => { r.statusCode = x.status; r.setHeader('Content-Type', x.headers.get('content-type') ?? 'application/octet-stream'); r.end(Buffer.from(await x.arrayBuffer())); }).catch(() => q.socket.destroy());
  }
  if (u.pathname === '/falso/muestra') { muestra = u.searchParams.get('q'); return r.end('{}'); }
  if (u.pathname === '/falso/entrar') { sesionViva = true; return r.end('{}'); }
  if (u.pathname === '/falso/buscar') { buscados.push(`${u.searchParams.get('o')} ${u.searchParams.get('c')}`); r.setHeader('Content-Type', 'application/json'); return r.end(JSON.stringify(sesionViva ? respuestas[u.searchParams.get('o')] ?? { error: 'No se encontró la orden' } : { vencida: true })); }
  if (q.method === 'GET') { r.statusCode = 404; return r.end(); }
  const d = JSON.parse(c || '{}'), f = q.url.split('/').pop(); pedidos.push({ f, d, perfil: q.headers['content-profile'] }); r.setHeader('Content-Type', 'application/json');
  if (f === 'telefono_activar') { if (d.p_codigo.replace(/\W/g, '') !== 'ABCD2345') { r.statusCode = 400; return r.end(JSON.stringify({ message: 'El código no existe o ya venció. Pide otro en Percha' })); } return r.end(JSON.stringify({ llave: 'llave-de-prueba', tienda_id: 't1', desde: Date.now(), tienda: 'Retama', nombre: 'Caja' })); }
  if (f === 'telefono_sincronizar' && d.p_avisos) return r.end(JSON.stringify({ usa, avisos: d.p_avisos.map((a) => ({ clave: a.clave, estado: 'aplicado', detalle: /llegó/.test(a.texto) ? 'Pedido 31: llegó a la agencia' : 'Pedido 31: en camino' })) }));
  if (f === 'telefono_envios') { vistos.push(...d.p_vistos); for (const x of d.p_vistos) { const i = enCamino.findIndex((e) => e.orden === x.orden); if (x.titulo === 'Entregado') enCamino.splice(i, 1); } return r.end(JSON.stringify({ lista: enCamino, dichos: d.p_vistos.map((x) => ({ orden: x.orden, codigo: x.codigo, estado: 'aplicado', detalle: x.titulo === 'Entregado' ? 'Entregado' : 'Llegó a la agencia' })) })); }
  r.end(JSON.stringify(d.p_pagos.map((p, i) => ({ clave: p.clave, estado: p.monto === '45.00' ? 'por_asignar' : 'asignado', detalle: p.monto === '45.00' ? 'Nadie tiene pendiente ese monto' : `Pedido ${20 + i}` })))); }); });
await new Promise((r) => servidor.listen(8099, '0.0.0.0', r));
const pagos = () => pedidos.filter((p) => p.f === 'telefono_sincronizar' && p.d.p_pagos).flatMap((p) => p.d.p_pagos);
const aviso = (id, texto, paquete = YAPE, titulo = '') => sh(`am broadcast -f 0x20 -n ${paquete}/pe.percha.falsa.Aviso --ei id ${id} --es texto '${texto}'${titulo ? ` --es titulo '${titulo}'` : ''}`);
const envios = () => pedidos.filter((p) => p.f === 'telefono_sincronizar' && p.d.p_avisos).flatMap((p) => p.d.p_avisos), lee = () => pedidos.filter((p) => p.f === 'telefono_sincronizar' && p.d.p_avisos).at(-1)?.d.p_lee, llegan = async (n, seg = 25) => { for (let i = 0; i < seg && envios().length < n; i++) await espera(1000); return envios(); };
const llega = async (n, seg = 25) => { for (let i = 0; i < seg && pagos().length < n; i++) await espera(1000); return pagos(); };

const sube = () => sh('input swipe 540 700 540 2000 120'), actividad = () => sh('dumpsys activity activities | grep -i resumedactivity'), reloj = async (h) => { sh('settings put global auto_time 0'); sh(`su 0 date @${Math.floor(Date.now() / 1000) + h * 3600}`); await espera(1500); };

try {
  // El emulador recién encendido va lento: que sus propios avisos de "no responde" no tapen la app.
  sh('settings put global hide_error_dialogs 1'); sh('am force-stop com.android.launcher3 || true'); await espera(8000);
  sh(`am start -W --activity-clear-top -n ${APP}/.Principal`); await busca(/Vincula este celular/, 40); foto('1-vincular'); ok('la administración está a la vista desde el inicio', nodos().some((n) => n.texto === 'Administrar mi tienda'));
  // El escáner: en el emulador la cámara no ve un QR. Debe abrirse o explicar que no pudo, y volver sin cerrarse.
  await toca(/^Escanear el código QR$/); await espera(4000); foto('6-escaner'); const e6 = nodos(); ok('el escáner abre la cámara o lo explica', e6.some((n) => /Apunta al código QR|No se pudo usar la cámara/.test(n.texto)), e6.map((n) => n.texto)); if (e6.some((n) => n.texto === 'Cancelar')) await toca(/^Cancelar$/); await busca(/Vincula este celular/);
  if (process.env.SOLO === 'administrar') { try { adb('root'); await espera(4000); } catch { /* ya lo es */ } } else {
  sh(`am start -W -a android.intent.action.VIEW -d 'perchacobros://vincular?c=ZZZZ7777' ${APP}`); await busca(/¿Vincular este celular\?/); foto('7-desde-la-camara'); ok('un enlace no vincula sin preguntar', pedidos.length === 0, pedidos); await toca(/^(Cancelar|CANCELAR)$/);
  await toca(/Código para vincular|^Tu código$/); sh('input text ZZZZ9999'); await toca(/^Vincular$/); await busca(/no existe o ya venció/); ok('un código malo se explica', true);
  await toca(/Código para vincular|ZZZZ9999/); sh('input keyevent KEYCODE_MOVE_END'); for (let i = 0; i < 9; i++) sh('input keyevent KEYCODE_DEL'); sh('input text abcd2345'); await toca(/^Vincular$/); await busca(/Falta un permiso/); foto('2-permiso'); ok('se vincula y pide el permiso', pedidos.some((p) => p.perfil === 'percha'));
  sh(`cmd notification allow_listener ${APP}/${APP}.EscuchaPagos`); await espera(2500); sh(`am start -W --activity-clear-top -n ${APP}/.Principal`); await busca(/Escuchando pagos/); ok('con el permiso, escucha', true);
  await busca(/Enciende el inicio automático/); foto('5-inicio-automatico'); await toca(/^Abrir inicio automático$/); await espera(2500); ok('si la pantalla de la marca no existe, abre los datos de la app', /com\.android\.settings/.test(sh('dumpsys activity activities | grep -m1 -i resumedactivity')), sh('dumpsys activity activities | grep -i resumedactivity'));
  sh(`am start -W --activity-clear-top -n ${APP}/.Principal`); await toca(/^Ya lo encendí$/); await busca(/Últimos pagos/); ok('y no lo vuelve a pedir', !nodos().some((n) => /inicio automático/.test(n.texto)));

  aviso(1, 'Lidia Cas* te envió un pago por S/ 1. El cód. de seguridad es: 296'); let p = await llega(1);
  ok('un Yape llega a la tienda con monto, nombre y código', p.length === 1 && p[0].monto === '1.00' && p[0].nombre === 'Lidia Cas*' && p[0].codigo === '296' && p[0].app === 'yape', p);
  ok('y no manda nada más', Object.keys(p[0]).sort().join() === 'app,banco,clave,codigo,fecha,monto,nombre', p[0]);
  aviso(2, 'Lidia Cas* te envió un pago por S/ 1. El cód. de seguridad es: 296'); aviso(3, 'Yapeaste S/ 20 a Maria'); aviso(4, 'Tu clave dinámica es 123456 para pagar S/ 50'); aviso(5, 'Gana un premio de S/ 500'); aviso(6, 'Rosa Quispe te envió un pago por S/ 60. El cód. de seguridad es: 777', 'com.otra.app'); await espera(6000);
  ok('el repetido, lo enviado, las claves, las promociones y otras apps no salen del celular', pagos().length === 1 && !JSON.stringify(pagos().map(({ clave, ...resto }) => resto)).match(/123456|premio|Maria|777/), pagos());
  aviso(7, 'Yape! ANA MAMANI te envió un pago por S/ 1,250.50. El cód. de seguridad es: 105'); p = await llega(2); ok('montos con miles', p[1]?.monto === '1250.50', p);

  aviso(11, 'ROSA QUISPE te transfirió S/ 80.00', 'com.bcp.bank.bcp', 'Recibiste una transferencia'); aviso(12, 'Transferiste S/ 80.00 a ROSA QUISPE', 'com.bcp.bank.bcp', 'Transferencia exitosa'); await espera(5000); const deBanco = pagos().filter((x) => x.app === 'transferencia'); ok('una transferencia al BCP llega con su banco, y la que sale no', deBanco.length === 1 && deBanco[0].monto === '80.00' && deBanco[0].nombre === 'ROSA QUISPE' && deBanco[0].banco === 'BCP', deBanco); pedidos.splice(0, pedidos.length, ...pedidos.filter((x) => !x.d.p_pagos?.some((y) => y.app === 'transferencia')));

  encendido = false; aviso(8, 'JUAN PEREZ te envió un pago por S/ 45. El cód. de seguridad es: 331'); await espera(5000); await busca(/Por enviar a la tienda/); ok('sin conexión, el pago queda guardado', pagos().length === 2); foto('3-sin-conexion');
  encendido = true; for (let i = 0; i < 6 && pagos().length < 3; i++) { try { sh(`cmd jobscheduler run -f ${APP} 2`); } catch { /* todavía no está programado */ } await espera(4000); } p = pagos(); ok('y se envía solo al volver', p.length === 3 && p[2].codigo === '331', p);
  await espera(1500); await busca(/Nadie tiene pendiente/); foto('4-escuchando'); ok('la pantalla dice qué pasó con cada pago', nodos().some((n) => /Pedido 20 confirmado/.test(n.texto)), nodos().map((n) => n.texto));

  sh(`am kill ${APP}`); sh('input keyevent KEYCODE_HOME'); await espera(1500); sh(`am kill ${APP}`); await espera(2000); aviso(9, 'MARTA RIOS te envió un pago por S/ 9.70. El cód. de seguridad es: 918'); p = await llega(4); ok('sigue escuchando con la app cerrada', p.length === 4 && p[3].monto === '9.70', p);

  // Sin el permiso no debe decirle a la tienda que sigue escuchando; al recuperarlo, vuelve solo.
  const latidos = () => pedidos.filter((x) => x.f === 'telefono_sincronizar' && x.d.p_pagos).length; sh(`cmd notification disallow_listener ${APP}/${APP}.EscuchaPagos`); await espera(4000); const antes = latidos(); try { sh(`cmd jobscheduler run -f ${APP} 1`); } catch { /* ya corría */ } await espera(6000);
  ok('sin permiso no dice que escucha', latidos() === antes, [antes, latidos()]); sh(`cmd notification allow_listener ${APP}/${APP}.EscuchaPagos`); for (let i = 0; i < 20 && latidos() === antes; i++) await espera(1000); ok('al recuperarlo avisa a la tienda', latidos() > antes); const van = pagos().length; aviso(10, 'LUZ VEGA te envió un pago por S/ 3. El cód. de seguridad es: 415'); p = await llega(van + 1); ok('y vuelve a leer pagos', p.at(-1)?.monto === '3.00', p.at(-1));

  // ---------- Los avisos de Shalom: solo si la tienda lo usa y la persona lo activa ----------
  const SHALOM = 'pe.com.shalom.overskull', WA = 'com.whatsapp';
  ok('sin envíos por Shalom, la app ni lo menciona', lee() === false && !nodos().some((n) => /Shalom/.test(n.texto)), lee());
  usa = true; sh('input keyevent KEYCODE_HOME'); await espera(800); sh(`am start -W --activity-clear-top -n ${APP}/.Principal`); await espera(3000); await baja(/^Leer los avisos de Shalom$/); await busca(/^Leer los avisos de Shalom$/); foto('8-shalom-activar');
  ok('sin la app de Shalom instalada, igual se ofrece', true); await toca(/^Leer los avisos de Shalom$/); await baja(/^Instalar la app de Shalom$/); await busca(/^Instalar la app de Shalom$/); foto('9-falta-shalom'); ok('y dice que falta instalarla', true);
  adb('install', '-g', `${S}/shalom-debug.apk`); await espera(2500); sh(`am start -W --activity-clear-top -n ${APP}/.Principal`); await toca(/^Dejar de leer los avisos de Shalom$/); await espera(2000); await baja(/^Leer los avisos de Shalom$/); await busca(/^Leer los avisos de Shalom$/); ok('se puede dejar de leer', lee() === false);
  aviso(20, 'Tu envío 80000011 está en tránsito', SHALOM, 'Shalom'); await espera(5000); ok('apagado, un aviso de Shalom no sale del celular', envios().length === 0, envios());
  await toca(/^Leer los avisos de Shalom$/); let v = await llegan(1); ok('al activarlo se lee también lo que estaba en la barra', v.length === 1 && v[0].fuente === 'app' && v[0].texto === 'Tu envío 80000011 está en tránsito' && lee() === true, [v, lee()]); ok('con lo justo', Object.keys(v[0]).sort().join() === 'clave,fecha,fuente,texto', v[0]);
  aviso(21, 'Tu envío 80000011 llegó a la agencia. Clave de recojo: 4821', SHALOM, 'Shalom'); v = await llegan(2); ok('la clave de recojo se tapa antes de salir', v[1]?.texto === 'Tu envío 80000011 llegó a la agencia. Clave de recojo: ****', v);
  aviso(22, 'Tu envío 80000011 llegó a la agencia. Clave de recojo: 4821', SHALOM, 'Shalom'); aviso(23, 'Tu código de verificación es 445566', SHALOM, 'Shalom'); aviso(24, 'Te mandé tu envío por Shalom, orden 80000099', WA, 'Rosa Quispe'); aviso(25, 'Tu envío 80000099 llegó', 'com.otra.app', 'Shalom'); await espera(6000);
  ok('el repetido, los códigos de acceso, los amigos y otras apps no salen', envios().length === 2 && !/445566|80000099|Rosa/.test(JSON.stringify(pedidos)), envios());
  aviso(26, 'Tu envío 80000011 ya salió hacia su destino', WA, 'Shalom Empresarial'); v = await llegan(3); ok('un WhatsApp de Shalom sobre un envío sí', v[2]?.fuente === 'whatsapp', v);
  encendido = false; aviso(27, 'Tu envío 80000022 está en tránsito', SHALOM, 'Shalom'); await espera(5000); encendido = true; const pagosAntes = pagos().length; aviso(28, 'LUIS ROJAS te envió un pago por S/ 12. El cód. de seguridad es: 640'); await llega(pagosAntes + 1); v = await llegan(4); ok('sin conexión se guarda y sale después, sin estorbar a los pagos', v.length === 4 && /80000022/.test(v[3].texto) && pagos().length === pagosAntes + 1, [v, pagos().length]);
  const sesion = pedidos.filter((p) => p.f === 'telefono_sincronizar');
  const instalacion = pedidos.find((p) => p.f === 'telefono_activar')?.d.p_instalacion;
  ok('una sola instalación para pagos y avisos, sin elegir tienda', !!instalacion && sesion.length > 0 && sesion.every((p) => p.d.p_instalacion === instalacion && p.d.p_llave === 'llave-de-prueba' && !p.d.p_tienda));
  await espera(1500); sube(); await espera(400); sube(); await baja(/^Conectar mi cuenta de Shalom$/); await toca(/^Conectar mi cuenta de Shalom$/); await busca(/Percha no la ve ni la guarda/, 25); await busca(/^Correo$/, 25).catch(() => {}); foto('11-shalom-ingreso');
  // ---------- La cuenta de Shalom: la persona entra en su página y la app solo mira el estado ----------
  enCamino.push({ orden: '81000001', codigo: 'AB12', pedidos: '41' }, { orden: '81000002', codigo: 'CD34', pedidos: '42' }, { orden: '7654321', codigo: 'EF56', pedidos: '43' });
  ok('antes de entrar no busca nada', buscados.length === 0 && !pedidos.some((p) => p.f === 'telefono_envios'));
  // El lector de pantalla del celular virtual a veces entrega la página sin sus casillas: entonces se entra con el teclado.
  const ingreso = async (seg = 40) => { for (let i = 0; i < seg && muestra !== 'ingreso'; i++) await espera(1000); if (muestra !== 'ingreso') { foto('sin-ingreso'); throw new Error('no aparece el ingreso de Shalom'); } await espera(1500); };
  const entra = async () => { await ingreso(); let l = []; for (let i = 0; i < 8 && l.length !== 2; i++) { l = nodos().filter((n) => /EditText/.test(n.clase)); if (l.length !== 2) await espera(800); }
    if (l.length === 2) sh(`input tap ${l[0].x} ${l[0].y}`); else { const t = await busca(/^Inicia sesión$/); sh(`input tap ${t.x} ${t.y}`); await espera(500); sh('input keyevent KEYCODE_TAB'); } await espera(900);
    sh('input text tienda@ejemplo.pe'); await espera(500); sh('input keyevent KEYCODE_TAB'); await espera(700); sh('input text claveprivada99'); muestra = ''; sh('input keyevent KEYCODE_ENTER'); };
  await entra(); await busca(/^Listo$/, 60); await espera(500); foto('12-shalom-listo'); const dice = nodos().map((n) => n.texto).join('\n');
  ok('busca cada envío con su número y su código', buscados.join() === '81000001 AB12,81000002 CD34', buscados); ok('manda el estado y sus fechas', JSON.stringify(vistos) === JSON.stringify([{ orden: '81000001', codigo: 'AB12', titulo: 'En destino', desde: '30/12/26 07:35', cuando: '30/12/26 07:35' }, { orden: '81000002', codigo: 'CD34', titulo: 'Entregado', desde: '28/12/26 11:43', cuando: '31/12/26 11:43' }]), vistos);
  ok('ni la contraseña, ni la sesión, ni quién recogió salen del celular', !/claveprivada|secreto-de-shalom|PERSONA|ejemplo\.pe/.test(JSON.stringify(pedidos))); ok('dice qué pasó con cada uno', /Pedido 41: Llegó a la agencia/.test(dice) && /Pedido 42: Entregado/.test(dice) && /Pedido 43: revisa el número de orden/.test(dice), dice);
  await toca(/^Cerrar$/); await baja(/^Revisar mis envíos ahora$/); await busca(/^Revisar mis envíos ahora$/); foto('13-shalom-conectada'); ok('la cuenta queda conectada, con lo último que se vio', nodos().some((n) => /Pedido 41: Llegó a la agencia/.test(n.texto)), nodos().map((n) => n.texto));
  sesionViva = false; await toca(/^Revisar mis envíos ahora$/); await busca(/^Vuelve a entrar$/, 40); ok('si Shalom cierra la sesión, pide entrar otra vez', true); await entra(); await busca(/^Listo$/, 60); ok('y la revisión sigue sola', vistos.length === 3 && vistos[2].orden === '81000001', vistos);
  await toca(/^Cerrar$/); respuestas[81000001] = { error: 'No se pudo verificar la seguridad. Inténtalo nuevamente.' }; await baja(/^Revisar mis envíos ahora$/); await toca(/^Revisar mis envíos ahora$/); await busca(/^La revisión se detuvo$/, 60); foto('14-shalom-detenida'); const hubo = buscados.length; await espera(6000); ok('si Shalom pone un freno, se detiene y no insiste', buscados.length === hubo && vistos.length === 3 && nodos().some((n) => /no dejó seguir/.test(n.texto)), [buscados, vistos.length]);
  await toca(/^Cerrar$/); await baja(/^Quitar mi cuenta de Shalom$/); await toca(/^Quitar mi cuenta de Shalom$/); await espera(1500); sube(); await espera(400); sube(); await baja(/^Conectar mi cuenta de Shalom$/); muestra = ''; await toca(/^Conectar mi cuenta de Shalom$/); await ingreso(); await busca(/^Inicia sesión$/); await espera(4000); ok('al quitarla, Shalom vuelve a pedir la contraseña', muestra === 'ingreso' && buscados.length === hubo, [muestra, buscados, hubo]); await toca(/^Cerrar$/);
  await espera(1500); sube(); await baja(/Pedido 31: llegó a la agencia/); await busca(/Pedido 31: llegó a la agencia/); foto('10-shalom'); ok('la pantalla dice qué pasó con cada aviso', true);
  // ---------- La revisión sola ----------
  const avisos = () => sh('dumpsys notification --noredact').split('NotificationRecord').filter((x) => x.includes(`pkg=${APP}`)).join('\n'), tarea = async () => { try { sh(`cmd jobscheduler run -f ${APP} 1`); } catch { /* ya corría */ } };
  const lima = Number(new Intl.DateTimeFormat('en', { timeZone: 'America/Lima', hour: 'numeric', hourCycle: 'h23' }).format()), deDia = lima >= 7 && lima <= 21;
  respuestas[81000001] = { titulo: 'Entregado', desde: '30/12/26 a las 07:35', cuando: '31/12/26 a las 09:10' }; sesionViva = true; sube(); await espera(400); sube(); await baja(/^Conectar mi cuenta de Shalom$/); muestra = ''; await toca(/^Conectar mi cuenta de Shalom$/); await entra(); await busca(/^Listo$/, 60); await toca(/^Cerrar$/);
  ok('con la cuenta conectada dice que revisa sola', (await baja(/cada 4 horas/), nodos().some((n) => /cada 4 horas/.test(n.texto)))); foto('15-shalom-sola');
  // Se adelanta el reloj de la app: así no hay que esperar cuatro horas.
  const base = vistos.length, porVer = () => vistos.length - base;
  try { adb('root'); await espera(4000); } catch { /* ya lo es */ }
  enCamino.push({ orden: '81000005', codigo: 'GH78', pedidos: '45' }); respuestas[81000005] = { titulo: 'En destino', desde: '31/12/26 a las 08:00' };
  sh('input keyevent KEYCODE_HOME'); await espera(1500); let horas = 5; if (!deDia || lima + 5 > 21) { horas = (24 - lima + 8) % 24; if (horas < 5) horas += 24; } await reloj(horas); await tarea(); for (let i = 0; i < 60 && porVer() < 1; i++) await espera(1000);
  ok('con la app cerrada, revisa sola y manda el estado', porVer() === 1 && vistos.at(-1).orden === '81000005' && vistos.at(-1).titulo === 'En destino', [horas, vistos.slice(base), buscados]); await espera(4000);
  ok('sin abrirse encima de lo que la persona hace', !actividad().includes(APP), actividad()); ok('y avisa que el envío llegó', /Un envío cambió/.test(avisos()) && /Pedido 45/.test(avisos()), avisos().slice(0, 600));
  const despues = buscados.length; await tarea(); await espera(9000); ok('no vuelve a preguntar hasta que toca', buscados.length === despues, buscados);
  sesionViva = false; await reloj(horas + 24); await tarea(); for (let i = 0; i < 50 && !/Vuelve a entrar a Shalom/.test(avisos()); i++) await espera(1000); ok('si Shalom cerró la sesión, avisa y no insiste', /Vuelve a entrar a Shalom/.test(avisos()), avisos().slice(0, 600));
  const veces = buscados.length; await reloj(horas + 48); await tarea(); await espera(9000); ok('y espera a la persona', buscados.length === veces); sh(`am start -W --activity-clear-top -n ${APP}/.Principal`); await espera(1500); sube(); await baja(/^Entrar a Shalom$/); await busca(/^Entrar a Shalom$/); foto('16-shalom-entrar');
  sesionViva = true; respuestas[81000005] = { error: 'No se pudo verificar la seguridad. Inténtalo nuevamente.' }; muestra = ''; await toca(/^Entrar a Shalom$/); await entra(); await busca(/^La revisión se detuvo$/, 60); await toca(/^Cerrar$/); const frenos = buscados.length; await reloj(horas + 53); await tarea(); await espera(9000); ok('después de un freno deja a Shalom en paz medio día', buscados.length === frenos, [frenos, buscados.length]);

  }
  // ---------- Administrar la tienda ----------
  await reloj(0); sh('settings put global auto_time 1'); sh(`am start -W --activity-clear-top -n ${APP}/.Principal`); await espera(1500); sube(); await espera(300); sube(); await espera(300); sube(); await toca(/^Administrar mi tienda$/); await espera(25000); foto('17-gestion-publicada'); ok('abre la gestión publicada', /Administrar/.test(actividad()), actividad());
  sh('input keyevent KEYCODE_BACK'); await espera(1500); ok('«atrás» no cierra la gestión a medias', !actividad().includes('Principal'), actividad()); gestion = 'prueba'; sh(`am force-stop ${APP}`); sh(`monkey -p ${APP} -c android.intent.category.LAUNCHER 1`); await busca(/Gestión de prueba/, 40); ok('la próxima vez abre directo ahí', enLaApp.at(-1) === '6', enLaApp); foto('18-gestion-prueba');
  await toca(/^Imprimir boleta$/); await busca(/^Imprimir$/); foto('19-imprimir'); ok('imprimir ofrece papel, enviar o abrir', nodos().some((n) => n.texto === 'Enviar o compartir') && nodos().some((n) => n.texto === 'B001-00000128.pdf')); await toca(/^Imprimir$/); await espera(5000); foto('20-papel');
  // El celular virtual puede venir sin el servicio de impresión: ahí la app no se cierra y ofrece enviarlo.
  if (/android\.software\.print/.test(sh('pm list features'))) { ok('y abre la impresión de Android', /printspooler/.test(actividad()), actividad()); sh('input keyevent KEYCODE_BACK'); await espera(1500); }
  else { ok('sin servicio de impresión, lo dice y ofrece enviarlo', nodos().some((n) => /no puede imprimir directo/.test(n.texto)), [actividad(), sh('pm list features | grep -i print; pm list packages | grep -i print; true')]); await toca(/^(Cancelar|CANCELAR)$/); }
  await toca(/^Imprimir dañado$/); await toca(/^Imprimir$/); await espera(2500); ok('un archivo dañado se avisa y no cierra la app', nodos().some((n) => /llegó dañado/.test(n.texto)), actividad()); await toca(/^(Entendido|ENTENDIDO)$/);
  await toca(/^Bajar factura$/); await busca(/^Enviar o compartir$/); ok('el nombre del archivo no puede salirse de su carpeta', nodos().some((n) => /F001-1\.pdf$/.test(n.texto) && !n.texto.includes('/')), nodos().map((n) => n.texto)); await toca(/^Enviar o compartir$/); await espera(3000); ok('compartir abre la lista de apps', /Chooser|Resolver/i.test(actividad()), actividad()); foto('21-compartir'); sh('input keyevent KEYCODE_BACK'); await espera(1500);
  await toca(/^Escribir por WhatsApp$/); await espera(3500); ok('WhatsApp se abre fuera de la app', !actividad().includes('Administrar'), actividad()); foto('22-whatsapp'); sh('input keyevent KEYCODE_BACK'); await espera(1000); sh(`monkey -p ${APP} -c android.intent.category.LAUNCHER 1`); await busca(/Gestión de prueba/, 20); ok('y al volver, la gestión sigue donde estaba', enLaApp.length === 1, enLaApp);
  await toca(/^Ir a Más$/); await busca(/Ruta #\/mas/); sh('input keyevent KEYCODE_BACK'); await busca(/Ruta inicio/); ok('«atrás» vuelve dentro de la gestión', true); await toca(/^Ver cobros$/); await busca(/Escuchando pagos|No está escuchando|Vincula este celular/); ok('y de ahí se vuelve a los cobros', true);
} catch (e) { mal.push(`se detuvo: ${e.message}`); console.log(e.stack); try { foto('se-detuvo'); fs.writeFileSync(`${S}/registro.txt`, adb('logcat', '-b', 'crash', '-d') + '\n----------\n' + adb('logcat', '-d', '-t', '400')); } catch { /* sin emulador */ } }
console.log(`\n${bien} correctas, ${mal.length} con problemas`); mal.forEach((m) => console.log(' -', m));
fs.writeFileSync(`${S}/resultado.txt`, `${process.env.SOLO ? `Solo ${process.env.SOLO}: ` : ''}${bien} correctas, ${mal.length} con problemas\n${mal.join('\n')}`);
servidor.close(); servidor.closeAllConnections?.(); process.exit(mal.length ? 1 : 0);
