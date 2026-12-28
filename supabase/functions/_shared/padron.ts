// Padrón reducido de SUNAT publicado en trozos (github.com/Amnhesia/romsystems-padron-ruc,
// derivado de joelibaceta/static-padron-ruc, MIT, Copyright (c) 2026 Joel Ibaceta).
const BASE = (Deno.env.get("PADRON_URL") || "https://amnhesia.github.io/romsystems-padron-ruc").replace(/\/+$/, "");

type Grupo = { shardCount: number };
type Meta = { shards: Grupo; domicilio?: Grupo; codes?: Record<string, Record<string, string>> };
export type Contribuyente = { nombre: string; estado: string; condicion: string; ubigeo: string | null; direccion: string | null };

let meta: { en: number; datos: Meta } | null = null;

async function traer(ruta: string, ms: number): Promise<Uint8Array> {
  const r = await fetch(`${BASE}/${ruta}`, { signal: AbortSignal.timeout(ms) });
  if (!r.ok) { await r.body?.cancel(); throw new Error(`padron ${r.status}`); }
  return new Uint8Array(await r.arrayBuffer());
}
async function leerMeta(): Promise<Meta> {
  if (meta && Date.now() - meta.en < 300_000) return meta.datos;
  const datos = JSON.parse(new TextDecoder().decode(await traer("meta.json", 5000))) as Meta;
  if (!Number.isInteger(datos.shards?.shardCount)) throw new Error("padron: meta inválida");
  meta = { en: Date.now(), datos };
  return datos;
}
async function fila(dir: string, ruc: string, n: number): Promise<string[] | null> {
  const h = Number(BigInt(ruc) % BigInt(n)).toString(16).padStart(3, "0");
  let bytes = await traer(`${dir}/${h[0]}/${h}.tsv.gz`, 5000);
  if (bytes[0] === 0x1f && bytes[1] === 0x8b) {
    bytes = new Uint8Array(await new Response(new Blob([bytes as BlobPart]).stream().pipeThrough(new DecompressionStream("gzip"))).arrayBuffer());
  }
  const l = new TextDecoder().decode(bytes).split("\n").find((x) => x.startsWith(ruc + "\t"));
  return l ? l.split("\t") : null;
}

/** null = el RUC no figura. Lanza si el padrón no responde. */
export async function buscarRuc(ruc: string): Promise<Contribuyente | null> {
  const m = await leerMeta();
  const f = await fila("shards", ruc, m.shards.shardCount);
  if (!f) return null;
  const dom = m.domicilio ? await fila("dom", ruc, m.domicilio.shardCount).catch(() => null) : null;
  const nombreDe = (g: string, c: string) => m.codes?.[g]?.[c] ?? c;
  return {
    nombre: f[1], estado: nombreDe("estado", f[2]), condicion: nombreDe("cond", f[3]),
    ubigeo: /^\d{1,6}$/.test(f[4] ?? "") && Number(f[4]) > 0 ? f[4].padStart(6, "0") : null,
    direccion: dom?.[1]?.trim() || null,
  };
}

function digito(base: string): string {
  const s = [5, 4, 3, 2, 7, 6, 5, 4, 3, 2].reduce((a, p, i) => a + p * Number(base[i]), 0);
  const d = 11 - (s % 11);
  return String(d === 10 ? 0 : d === 11 ? 1 : d);
}
export const rucDeDni = (dni: string) => "10" + dni + digito("10" + dni);
export const rucValido = (r: string) => /^(10|15|16|17|20)\d{9}$/.test(r) && r[10] === digito(r.slice(0, 10));
