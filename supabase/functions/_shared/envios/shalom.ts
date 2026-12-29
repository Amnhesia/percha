// Agencias de Shalom: el archivo abierto que usa su propia web (shalom.com.pe/agencias). Sin llave.
export type Red = (url: string, init?: RequestInit) => Promise<Response>;
export interface Agencia { id: number; nombre: string; direccion: string; departamento: string; provincia: string; distrito: string; ubigeo: string | null; lat: number | null; lng: number | null; horario: string | null }
export const SITIO = "https://shalom.com.pe/data/agencias/";
type J = Record<string, unknown>;

const MENORES = new Set(["de", "del", "la", "las", "los", "el", "y", "e", "a", "al", "en", "con"]), SIGLAS = /^(ii|iii|iv|vi|vii|viii|ix|xi|xii|a\.?h\.?|aa\.?hh\.?|c\.?c\.?|s\/n)([.,;:)]*)$/i;
/** «AV. TUPAC AMARU 2315 DE LIMA» → «Av. Tupac Amaru 2315 de Lima». */
export function titulo(v: unknown): string {
  const t = String(v ?? "").replace(/\s+/g, " ").replace(/\s+([,.;:])/g, "$1").trim();
  return t.split(" ").map((w, i, l) => {
    if (SIGLAS.test(w)) return w.toUpperCase();
    const m = w.toLocaleLowerCase("es"), limpio = m.replace(/[^\p{L}]/gu, "");
    if (i > 0 && !/[.,:;(-]$/.test(l[i - 1]) && MENORES.has(limpio)) return m;
    return m.replace(/(^|[^\p{L}\p{N}'])(\p{L})/gu, (_, a, b) => a + b.toLocaleUpperCase("es"));
  }).join(" ");
}

/** «LUNES A SÁBADOS - 08:00 AM A 08:00 PM» → «Lunes a sábados de 8:00 a 20:00». */
export function horario(lineas: unknown): string | null {
  if (!Array.isArray(lineas)) return null;
  const l = lineas.filter((x) => typeof x === "string" && x.trim()).map((x: string) => {
    const t = x.toLocaleLowerCase("es").replace(/(\d{1,2}):(\d{2})\s*([ap])\.?\s?m\.?/g, (_, h, m, p) => `${(Number(h) % 12) + (p === "p" ? 12 : 0)}:${m}`).replace(/\s+-\s+(?=\d)/, " de ").trim();
    return t[0].toLocaleUpperCase("es") + t.slice(1);
  });
  return l.length ? l.join(". ") : null;
}

const numero = (v: unknown, min: number, max: number) => { const n = Number(v); return v != null && v !== "" && Number.isFinite(n) && n >= min && n <= max ? n : null; };

/** Solo las que entregan envíos a clientes, con lo que se necesita para elegirlas. */
export function normalizar(lista: unknown): Agencia[] {
  if (!Array.isArray(lista)) throw new Error("El archivo de agencias cambió de forma");
  const si = (v: unknown) => String(v) === "1";
  return (lista as J[]).filter((x) => si(x?.destino) && si(x.web) && si(x.ter_habilitado_OS) && String(x.direccion ?? "").trim() && Number.isInteger(x.ter_id)).map((x) => {
    const p = String(x.nombre ?? "").split(" / "), lat = numero(x.latitud, -19, 0.5), lng = numero(x.longitud, -82, -68), u = String(x.ubi_id ?? "");
    return { id: x.ter_id as number, nombre: titulo(x.lugar_over || p.at(-1)), direccion: titulo(x.direccion), departamento: titulo(x.departamento), provincia: titulo(x.provincia), distrito: titulo(x.zona),
      ubigeo: /^\d{5,6}$/.test(u) ? u.padStart(6, "0") : null, lat: lng == null ? null : lat, lng: lat == null ? null : lng, horario: horario(x.horario_atencion_web_lines) };
  }).filter((a) => a.nombre && a.departamento && a.provincia && a.distrito);
}

/** Lee la versión vigente. Devuelve null si es la misma que ya se tiene. */
export async function leerAgencias(red: Red, version: string | null): Promise<{ version: string; lista: Agencia[] } | null> {
  const pedir = async (archivo: string) => { const r = await red(SITIO + archivo, { headers: { Accept: "application/json" }, signal: AbortSignal.timeout(20_000) }); if (!r.ok) throw new Error(`Shalom respondió ${r.status}`); return new Uint8Array(await r.arrayBuffer()); };
  const leer = (b: Uint8Array) => { try { return JSON.parse(new TextDecoder().decode(b)); } catch { throw new Error("Shalom no devolvió la lista de agencias"); } };
  const base = (leer(await pedir("manifest.json")) as { base?: { archivo?: string; sha256?: string } })?.base;
  if (!base || !/^base-[0-9a-f]{64}\.json$/.test(base.archivo ?? "") || !/^[0-9a-f]{64}$/.test(base.sha256 ?? "")) throw new Error("Shalom cambió dónde publica sus agencias");
  if (base.sha256 === version) return null;
  const datos = await pedir(base.archivo!), sello = [...new Uint8Array(await crypto.subtle.digest("SHA-256", datos))].map((x) => x.toString(16).padStart(2, "0")).join("");
  if (sello !== base.sha256) throw new Error("La lista de agencias llegó incompleta");
  return { version: sello, lista: normalizar(leer(datos)) };
}
