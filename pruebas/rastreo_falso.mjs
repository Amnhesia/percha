// Un 17TRACK de mentira, con las respuestas de su documentación: las pruebas nunca gastan envíos ni consultan números inventados en el de verdad.
export const LLAVE = 'PRUEBA0123456789PRUEBA0123456789';
const registrados = new Set(), pasos = new Map(); let cupo = 200;
const no = (number, code) => ({ number, error: { code, message: 'prueba' } });

export function rastreoFalso(url, llave, cuerpo) {
  if (llave !== LLAVE) return Response.json({ code: 401, data: { errors: [{ code: -18010002, message: 'Access token is invalid.' }] } }, { status: 401 });
  const ruta = url.split('/').pop(), accepted = [], rejected = [], hoy = new Date().toISOString();
  if (ruta === 'getquota') return Response.json({ code: 0, data: { quota_total: 200, quota_remain: cupo } });
  for (const x of JSON.parse(cuerpo)) {
    if (Object.keys(x).sort().join() !== 'carrier,number' || x.carrier !== 101235) rejected.push(no(x.number, -18010012));          // solo debe ir el número
    else if (ruta === 'register') { if (registrados.has(x.number)) rejected.push(no(x.number, -18019901)); else { registrados.add(x.number); cupo--; accepted.push({ number: x.number, carrier: x.carrier, origin: 2 }); } }
    else if (!registrados.has(x.number)) rejected.push(no(x.number, -18019902));
    else {          // cada lectura lo adelanta un paso; los que terminan en 0 nunca aparecen
      const n = x.number.endsWith('0') ? 0 : Math.min((pasos.get(x.number) ?? 0) + 1, 4); pasos.set(x.number, n);
      const events = [['Recibido en origen', 'Lima'], ['En tránsito', 'Chimbote'], ['En destino', 'Trujillo'], ['Entregado', 'Trujillo']].slice(0, n).map(([description, location]) => ({ time_utc: hoy, description, location })).reverse();
      accepted.push({ number: x.number, carrier: x.carrier, track_info: { latest_status: { status: ['NotFound', 'InTransit', 'InTransit', 'InTransit', 'Delivered'][n] }, tracking: { providers: [{ events }] } } });
    }
  }
  return Response.json({ code: 0, data: { accepted, rejected } });
}
