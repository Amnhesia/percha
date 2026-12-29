// API REST de SUNAT para guías de remisión: token con usuario SOL y credencial de la API, envío (da un ticket) y consulta.
import { b64, desdeB64, leerCdr, type Sol, zip } from "./soap.ts";

export const AUTH = "https://api-seguridad.sunat.gob.pe/v1", CPE = "https://api-cpe.sunat.gob.pe/v1";
export interface Gre { id: string; clave: string }
export interface OpcionesGre { pedir?: typeof fetch; auth?: string; cpe?: string }
/** `definitivo`: volver a intentar lo mismo no sirve hasta corregir algo. */
export class ErrorGre extends Error { constructor(mensaje: string, readonly definitivo = false, readonly estado = 0) { super(mensaje); } }
export interface RespuestaGuia { estado: "en_proceso" | "aceptado" | "rechazado"; codigo: string | null; descripcion: string; cdr: Uint8Array | null; enlace: string | null }

const tokens = new Map<string, { valor: string; hasta: number }>();

async function pedir(o: OpcionesGre, url: string, init: RequestInit): Promise<{ estado: number; json: Record<string, unknown> | null }> {
  let r: Response;
  try { r = await (o.pedir ?? fetch)(url, { ...init, signal: AbortSignal.timeout(30_000) }); } catch { throw new ErrorGre("SUNAT no respondió. Se intentará de nuevo."); }
  const t = await r.text(); let json = null; try { json = JSON.parse(t); } catch { /* a veces responde con una página */ }
  return { estado: r.status, json };
}

export async function tokenGre(sol: Sol, gre: Gre, o: OpcionesGre = {}): Promise<string> {
  const llave = `${sol.ruc}|${sol.usuario}|${sol.clave}|${gre.id}|${gre.clave}|${o.auth ?? AUTH}`, hay = tokens.get(llave);
  if (hay && hay.hasta > Date.now()) return hay.valor;
  const { estado, json } = await pedir(o, `${o.auth ?? AUTH}/clientessol/${encodeURIComponent(gre.id)}/oauth2/token/`, {
    method: "POST", headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "password", scope: "https://api-cpe.sunat.gob.pe", client_id: gre.id, client_secret: gre.clave, username: sol.ruc + sol.usuario, password: sol.clave }).toString(),
  });
  if (estado === 200 && typeof json?.access_token === "string") {
    tokens.set(llave, { valor: json.access_token, hasta: Date.now() + (Number(json.expires_in ?? 600) - 60) * 1000 });
    return json.access_token;
  }
  // Lo normal es un 400 con «access_denied». Un 200 sin token pero con motivo también es un rechazo.
  if ((estado >= 400 && estado < 500 && estado !== 408 && estado !== 429) || (estado === 200 && (json?.error || json?.msg))) {
    throw new ErrorGre("SUNAT no aceptó la credencial de guías. Revisa el id y la clave de la API, y que el usuario SOL sea del mismo RUC.", true, estado);
  }
  throw new ErrorGre("SUNAT no respondió al pedir el acceso. Se intentará de nuevo.");
}

async function llamar(sol: Sol, gre: Gre, o: OpcionesGre, ruta: string, init: RequestInit): Promise<Record<string, unknown>> {
  for (let vez = 0; ; vez++) {
    const token = await tokenGre(sol, gre, o);
    const { estado, json } = await pedir(o, (o.cpe ?? CPE) + ruta, { ...init, headers: { ...init.headers, Authorization: `Bearer ${token}` } });
    if (estado >= 200 && estado < 300 && json) return json;
    if (estado === 401 && vez === 0) { tokens.clear(); continue; }         // SUNAT venció el token antes de tiempo
    if (estado === 401 || estado === 403) throw new ErrorGre("SUNAT no dio permiso para guías. En SOL, la credencial de la API debe incluir «Guías de Remisión Electrónica».", true, estado);
    const e = (json?.errors as { cod?: string; msg?: string }[] | undefined)?.map((x) => x.msg).filter(Boolean).join(". ") || json?.msg || json?.message;
    if (estado >= 400 && estado < 500 && estado !== 408 && estado !== 429) throw new ErrorGre(`SUNAT no recibió la guía: ${e ?? `respuesta ${estado}`}`, true, estado);
    throw new ErrorGre(e ? `SUNAT tuvo un problema: ${String(e).slice(0, 200)}. Se intentará de nuevo.` : "SUNAT no respondió. Se intentará de nuevo.", false, estado);
  }
}

/** Envía la guía firmada. Devuelve el ticket con el que se pregunta por ella. */
export async function enviarGuia(sol: Sol, gre: Gre, nombre: string, xml: string, o: OpcionesGre = {}): Promise<string> {
  const archivo = zip(`${nombre}.xml`, new TextEncoder().encode(xml)), hash = new Uint8Array(await crypto.subtle.digest("SHA-256", archivo as BufferSource));
  const j = await llamar(sol, gre, o, `/contribuyente/gem/comprobantes/${encodeURIComponent(nombre)}`, {
    method: "POST", headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ archivo: { nomArchivo: `${nombre}.zip`, arcGreZip: b64(archivo), hashZip: Array.from(hash, (x) => x.toString(16).padStart(2, "0")).join("") } }),
  });
  if (typeof j.numTicket !== "string" || !j.numTicket) throw new ErrorGre(j.msg ? `SUNAT no recibió la guía: ${String(j.msg).slice(0, 200)}` : "SUNAT recibió la guía, pero no dio su número de ticket.");
  return j.numTicket;
}

export async function consultarGuia(sol: Sol, gre: Gre, ticket: string, o: OpcionesGre = {}): Promise<RespuestaGuia> {
  const j = await llamar(sol, gre, o, `/contribuyente/gem/comprobantes/envios/${encodeURIComponent(ticket)}`, { method: "GET" });
  const cod = String(j.codRespuesta ?? ""), err = j.error as { numError?: string; desError?: string } | undefined;
  if (cod === "98") return { estado: "en_proceso", codigo: null, descripcion: "SUNAT la está revisando", cdr: null, enlace: null };
  const cdr = j.indCdrGenerado === "1" && typeof j.arcCdr === "string" ? desdeB64(j.arcCdr) : null, c = cdr ? leerCdr(cdr) : null;
  if (cod === "0") return { estado: "aceptado", codigo: c?.codigo ?? "0", descripcion: [c?.descripcion || "Aceptada por SUNAT", ...(c?.notas ?? [])].join(". "), cdr, enlace: c?.enlace ?? null };
  if (cod === "99") {
    // 1033: ya estaba aceptada. Pasa si el primer envío llegó y su respuesta se perdió.
    if (Number(err?.numError) === 1033) return { estado: "aceptado", codigo: "1033", descripcion: "SUNAT ya la tenía aceptada", cdr, enlace: c?.enlace ?? null };
    return { estado: "rechazado", codigo: String(err?.numError ?? c?.codigo ?? "99"), descripcion: err?.desError || c?.descripcion || "SUNAT la rechazó sin decir el motivo", cdr, enlace: null };
  }
  throw new ErrorGre(`SUNAT respondió algo que no se entiende (${cod || "vacío"}). Se preguntará de nuevo.`);
}
