// Rastreo de los envíos de Shalom con la API oficial de 17TRACK (v2.4). Solo se le manda el número de orden.
import type { Red } from "./shalom.ts";

export const API = "https://api.17track.net/track/v2.4/", SHALOM = 101235;
export interface Pendiente { id: string; orden: string; desde: string; registrado: boolean }
export interface Lectura { id: string; orden: string; rastreo: "registrado" | "en_camino" | "llego" | "entregado" | "problema"; eventos: Evento[] | null; aviso: string | null; cuando: string | null }
export interface Evento { cuando: string | null; texto: string; lugar: string }
export interface Dep { red: Red; rpc: (f: string, a: Record<string, unknown>) => PromiseLike<{ data: unknown; error: { message: string } | null }> }
// deno-lint-ignore no-explicit-any
type J = any;

export class ErrorRastreo extends Error {
  constructor(m: string, public status = 502) { super(m); }
}

async function pedir(red: Red, llave: string, ruta: string, cuerpo: unknown): Promise<J> {
  let r: Response;
  try { r = await red(API + ruta, { method: "POST", headers: { "17token": llave, "Content-Type": "application/json" }, body: JSON.stringify(cuerpo), signal: AbortSignal.timeout(20_000) }); } catch { throw new ErrorRastreo("17TRACK no responde"); }
  const j: J = await r.json().catch(() => null), cod = Number(j?.data?.errors?.[0]?.code ?? 0);
  if (r.status === 401 || r.status === 403 || (cod <= -18010001 && cod >= -18010005)) throw new ErrorRastreo("17TRACK no reconoce la llave. Cópiala otra vez de tu cuenta", 422);
  if (!r.ok || j?.code !== 0) throw new ErrorRastreo(`17TRACK respondió con un error (${cod || r.status})`);
  return j.data ?? {};
}

export const restantes = async (red: Red, llave: string): Promise<number | null> => { const n = (await pedir(red, llave, "getquota", {}))?.quota_remain; return Number.isFinite(n) ? Number(n) : null; };

const fecha = (v: unknown) => { const d = typeof v === "string" && v ? new Date(v) : null; return d && !Number.isNaN(d.getTime()) ? d.toISOString() : null; };
const limpio = (v: unknown, n: number) => String(v ?? "").replace(/<[^>]*>/g, " ").replace(/\s+/g, " ").trim().slice(0, n);
// 17TRACK resume cada courier en 9 estados y no siempre distingue «llegó a tu ciudad»: se mira también lo que escribió Shalom.
const LLEGO = /(lleg[oó]|arrib[oó]|recibid[oa]|recepcionad[oa]|disponible|listo|se encuentra|ubicad[oa]|^en)(?!\p{L}).{0,40}destino|(disponible|list[oa]).{0,40}(recog|recoj|retir)|^(en )?(agencia (de )?)?destino$/iu;
const VIAJA = /(camino|hacia|rumbo|tr[aá]nsito|con destino|viaj|sali[oó]|por llegar|pr[oó]xim)/iu;

/** Lo que dice 17TRACK de un número, en los pasos que ve el comprador. */
export function interpretar(info: J, desde: string, ahora = Date.now()): Omit<Lectura, "id" | "orden"> {
  const eventos: Evento[] = (info?.tracking?.providers ?? []).flatMap((p: J) => p?.events ?? []).map((e: J) => ({ cuando: fecha(e?.time_utc ?? e?.time_iso), texto: limpio(e?.description, 160), lugar: limpio(e?.location, 80) })).filter((e: Evento) => e.texto)
    .sort((a: Evento, b: Evento) => (b.cuando ?? "").localeCompare(a.cuando ?? "")).slice(0, 8);
  const ultimo = eventos[0], estado = String(info?.latest_status?.status ?? "NotFound"), cuando = ultimo?.cuando ?? null, base = { eventos, cuando, aviso: null }, dias = (ahora - Date.parse(desde)) / 864e5;
  // Los números se reutilizan y también se escriben mal: un movimiento muy anterior al envío es de otro paquete.
  if (cuando && Date.parse(cuando) < Date.parse(desde) - 3 * 864e5) return { rastreo: "problema", eventos: [], cuando: null, aviso: "Ese número de orden es de un envío anterior. Revísalo en tu ticket" };
  if (estado === "Delivered" && (!cuando || Date.parse(cuando) > ahora + 600000 || Date.parse(cuando) < Date.parse(desde) - 600000)) {
    return { rastreo: "problema", eventos: [], cuando: null, aviso: "La fecha de entrega no coincide con el envío. Verifica la orden en Shalom" };
  }
  if (estado === "Delivered") return { rastreo: "entregado", ...base };
  if (estado === "AvailableForPickup") return { rastreo: "llego", ...base };
  if (estado === "Exception" || estado === "DeliveryFailure") return { rastreo: "problema", ...base, aviso: `Shalom informa un problema${ultimo ? `: ${ultimo.texto}` : ""}` };
  if (estado === "Expired") return { rastreo: "problema", ...base, aviso: "Hace muchos días que Shalom no informa movimientos. Consulta en la agencia" };
  if (!ultimo) return { rastreo: "registrado", ...base, aviso: dias > 1 ? "El rastreo todavía no encuentra este envío. Revisa el número de orden, o marca tú la llegada" : null };
  return { rastreo: LLEGO.test(ultimo.texto) && !VIAJA.test(ultimo.texto) ? "llego" : "en_camino", ...base };
}

const deA = <T>(l: T[], n: number) => Array.from({ length: Math.ceil(l.length / n) }, (_, i) => l.slice(i * n, i * n + n));

/** Registra lo nuevo, lee lo demás y anota en los pedidos lo que diga. */
export async function revisar(dep: Dep, t: { tienda: string; llave: string; pedidos: Pendiente[] | null }): Promise<boolean> {
  const pedidos = t.pedidos ?? [], lista: Lectura[] = [], de = (n: string) => pedidos.filter((p) => p.orden === n), otras = (n: string, x: Omit<Lectura, "id" | "orden">) => { for (const p of de(n)) lista.push({ id: p.id, orden: n, ...x }); };
  const vacio = { eventos: null, aviso: null, cuando: null }, unicos = (l: Pendiente[]) => [...new Set(l.map((p) => p.orden))];
  let error: string | null = null, quedan: number | null = null;
  try {
    const nuevos = new Set(unicos(pedidos.filter((p) => !p.registrado)));
    for (const g of deA(unicos(pedidos.filter((p) => p.registrado)).filter((n) => !nuevos.has(n)), 40)) {
      const d = await pedir(dep.red, t.llave, "gettrackinfo", g.map((number) => ({ number, carrier: SHALOM })));
      const pendientes = new Set(g);
      for (const a of d.accepted ?? []) {
        const orden = String(a.number);
        if (Number(a.carrier) !== SHALOM || !pendientes.delete(orden)) continue;
        for (const p of de(orden)) lista.push({ id: p.id, orden, ...interpretar(a.track_info, p.desde) });
      }
      for (const r of d.rejected ?? []) {
        const orden = String(r.number);
        if (r.error?.code === -18019902 && pendientes.delete(orden)) nuevos.add(orden);
      }
      if (pendientes.size) error = "17TRACK no confirmó todos los envíos de Shalom. Se volverá a consultar";
    }
    for (const g of deA([...nuevos], 40)) {
      const d = await pedir(dep.red, t.llave, "register", g.map((number) => ({ number, carrier: SHALOM })));
      for (const a of d.accepted ?? []) otras(String(a.number), { rastreo: "registrado", ...vacio });
      for (const r of d.rejected ?? []) {
        const cod = r.error?.code;
        if (cod === -18019901) otras(String(r.number), { rastreo: "registrado", ...vacio });
        else if (cod === -18019907 || cod === -18019908) error = "Se acabaron los envíos de tu cuenta de 17TRACK. Mientras tanto, marca tú la llegada";
        else error = `17TRACK no aceptó el número de orden ${limpio(r.number, 20)}: ${limpio(r.error?.message, 160).replace(/\.$/, "")}`;
      }
    }
    if (nuevos.size) quedan = await restantes(dep.red, t.llave);
  } catch (e) { if (!(e instanceof ErrorRastreo)) throw e; error = e.status === 422 ? e.message : `${e.message}. Se vuelve a intentar solo`; }
  const r = await dep.rpc("rastreo_anotar", { p_tienda: t.tienda, p_lista: lista, p_restantes: quedan, p_error: error });
  if (r.error) throw new Error(r.error.message);
  return error === null;
}
