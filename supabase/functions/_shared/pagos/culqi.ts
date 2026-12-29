// Lo que Percha usa de la API de Culqi (v2). Montos en céntimos. Las llaves nunca van a los registros.
export const API = "https://api.culqi.com/v2", SEGURA = "https://secure.culqi.com/v2";
export type Red = typeof fetch;
type J = Record<string, unknown>;
const obj = (v: unknown): J => (v && typeof v === "object" ? v : {}) as J;

export class ErrorCulqi extends Error { constructor(public status: number, m: string) { super(m); } }
export interface Cargo { id: string; centimos: number; moneda: string; bien: boolean; verificar: boolean; pedido: string | null; detalle: string; mensaje: string | null }

async function llamar(red: Red, url: string, llave: string, cuerpo?: unknown): Promise<J> {
  let r: Response;
  try {
    r = await red(url, { method: cuerpo === undefined ? "GET" : "POST", headers: { Authorization: `Bearer ${llave}`, "Content-Type": "application/json" }, body: cuerpo === undefined ? undefined : JSON.stringify(cuerpo), signal: AbortSignal.timeout(25000) });
  } catch { throw new ErrorCulqi(504, "Culqi no respondió a tiempo"); }
  const j = obj(await r.json().catch(() => null));
  if (!r.ok || j.object === "error") throw new ErrorCulqi(r.status >= 400 ? r.status : 402, String(j.user_message ?? j.merchant_message ?? "Culqi no aprobó el pago"));
  return j;
}

export function leerCargo(j: J): Cargo {
  const o = obj(j.outcome), f = obj(j.source), iin = obj(f.iin), ultimos = String(f.last_four ?? f.card_number ?? "").replace(/\D/g, "").slice(-4);
  return { id: String(j.id ?? ""), centimos: Number(j.amount ?? 0), moneda: String(j.currency_code ?? "PEN"), bien: j.object === "charge" && (o.type === "venta_exitosa" || String(j.state ?? "").toLowerCase() === "exitosa"),
    verificar: String(j.action_code ?? "").toUpperCase() === "REVIEW", pedido: obj(j.metadata).pedido_id ? String(obj(j.metadata).pedido_id) : null, detalle: [iin.card_brand, ultimos].filter(Boolean).join(" "), mensaje: (o.user_message ?? j.user_message ?? null) as string | null };
}

/** Yape: celular y código de aprobación de 6 dígitos que muestra la app. */
export async function tokenYape(red: Red, publica: string, celular: string, codigo: string, centimos: number): Promise<string> {
  const id = String((await llamar(red, `${SEGURA}/tokens/yape`, publica, { number_phone: celular, otp: codigo, amount: String(centimos) })).id ?? "");
  if (!/^ype_(test|live)_/.test(id)) throw new ErrorCulqi(502, "Yape no aprobó el código. Genera otro e intenta de nuevo");
  return id;
}
export async function cobrar(red: Red, secreta: string, d: { centimos: number; correo: string; fuente: string; pedido: string; numero: number; nombre: string; telefono: string; direccion?: string | null }): Promise<Cargo> {
  const n = d.nombre.trim().split(/\s+/);
  return leerCargo(await llamar(red, `${API}/charges`, secreta, { amount: String(d.centimos), currency_code: "PEN", email: d.correo, source_id: d.fuente, capture: true, metadata: { pedido_id: d.pedido, pedido_numero: String(d.numero) },
    antifraud_details: { first_name: n[0].slice(0, 50), last_name: (n.slice(1).join(" ") || n[0]).slice(0, 50), phone_number: d.telefono, country_code: "PE", ...(d.direccion ? { address: d.direccion.slice(0, 100), address_city: "Peru" } : {}) } }));
}
export async function consultar(red: Red, secreta: string, id: string): Promise<Cargo> {
  if (!/^chr_(test|live)_[A-Za-z0-9]+$/.test(id)) throw new ErrorCulqi(400, "Cargo no válido");
  return leerCargo(await llamar(red, `${API}/charges/${id}`, secreta));
}
/** Solo comprueba la llave: no cobra nada. */
export async function probarLlave(red: Red, secreta: string) {
  try { await llamar(red, `${API}/charges?limit=1`, secreta); }
  catch (e) { if (e instanceof ErrorCulqi && (e.status === 401 || e.status === 403)) throw new ErrorCulqi(422, "Culqi no aceptó la llave secreta. Cópiala otra vez de CulqiPanel, Desarrollo, API Keys"); throw e; }
}
/** El aviso de Culqi trae el cargo como texto. Solo sirve para saber qué consultar: nunca se le cree sin preguntar. */
export function leerAviso(c: unknown): { cargo: string; pedido: string } | null {
  let d: unknown = obj(c).data;
  if (typeof d === "string") { try { d = JSON.parse(d); } catch { return null; } }
  const cargo = String(obj(d).id ?? ""), pedido = String(obj(obj(d).metadata).pedido_id ?? "");
  return /^chr_(test|live)_[A-Za-z0-9]+$/.test(cargo) && /^[0-9a-f-]{36}$/i.test(pedido) ? { cargo, pedido } : null;
}
