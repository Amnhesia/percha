// RUC en el padrón reducido de SUNAT, publicado en trozos (github.com/Amnhesia/romsystems-padron-ruc,
// derivado de joelibaceta/static-padron-ruc, MIT, Copyright (c) 2026 Joel Ibaceta). Es el mismo lector de ROM Systems.
import { bytesLimitados, Circuito, textoLimitado } from "./lectura.ts";

type Grupo = { shardCount: number; sha256?: Record<string, string> };
type Meta = { shards: Grupo; domicilio?: Grupo; generatedAt?: string; codes?: Record<string, Record<string, string>> };
type Origen = { base: string; circuito: Circuito; meta?: { en: number; datos: Meta }; pidiendo?: Promise<Meta> };
export type Contribuyente = { nombre: string; estado: string; condicion: string; ubigeo: string | null; direccion: string | null };
/** "no figura" y "no responde" son cosas distintas: solo la primera dice algo del RUC. */
export type Respuesta = { estado: "encontrado"; datos: Contribuyente } | { estado: "no_figura" } | { estado: "no_responde" };

// PERCHA_PADRON_RESPALDO_URL: otra copia, por si la principal falla.
const origenes: Origen[] = [...new Set([Deno.env.get("PERCHA_PADRON_URL") || "https://amnhesia.github.io/romsystems-padron-ruc", Deno.env.get("PERCHA_PADRON_RESPALDO_URL") ?? ""])]
  .map((u) => u.trim().replace(/\/+$/, "")).filter((u) => u.startsWith("https://")).map((base) => ({ base, circuito: new Circuito() }));

// Memoria corta y acotada: varias consultas seguidas suelen caer en trozos ya leídos.
const VIGENCIA = 300_000, MAXIMO = 4_000_000;
const memoria = new Map<string, { texto: string; en: number }>(), pidiendo = new Map<string, Promise<string>>();

async function traer(url: string, ms: number): Promise<Uint8Array<ArrayBuffer>> {
  const plazo = AbortSignal.timeout(ms), r = await fetch(url, { signal: plazo, redirect: "error" });
  if (!r.ok) { await r.body?.cancel(); throw new Error(`padrón ${r.status}`); }
  return await bytesLimitados(r, 2_000_000, plazo);
}
function leerMeta(o: Origen): Promise<Meta> {
  if (o.meta && Date.now() - o.meta.en < VIGENCIA) return Promise.resolve(o.meta.datos);
  return o.pidiendo ??= (async () => {
    const m = JSON.parse(new TextDecoder().decode(await traer(`${o.base}/meta.json`, 5000))) as Meta;
    for (const g of [m.shards, m.domicilio]) if (g && !(Number.isInteger(g.shardCount) && g.shardCount >= 256 && g.shardCount <= 4096)) throw new Error("padrón: índice no válido");
    if (!m.shards) throw new Error("padrón: índice no válido");
    o.meta = { en: Date.now(), datos: m };
    return m;
  })().finally(() => { o.pidiendo = undefined; });
}
async function fila(o: Origen, m: Meta, dir: "shards" | "dom", ruc: string): Promise<string[] | null> {
  const g = (dir === "shards" ? m.shards : m.domicilio)!, h = Number(BigInt(ruc) % BigInt(g.shardCount)).toString(16).padStart(3, "0"), firma = g.sha256?.[h];
  if (g.sha256 && !firma) throw new Error("padrón: falta la firma del trozo");
  const url = `${o.base}/${dir}/${h[0]}/${h}.tsv.gz`, clave = `${firma ?? m.generatedAt}:${url}`, previo = memoria.get(clave);
  let texto = previo && Date.now() - previo.en < VIGENCIA ? previo.texto : null;
  if (texto === null) {
    let p = pidiendo.get(clave);
    if (!p) {
      p = (async () => {
        const bytes = await traer(url, dir === "dom" ? 2500 : 4000);
        if (firma) {
          const real = [...new Uint8Array(await crypto.subtle.digest("SHA-256", bytes))].map((b) => b.toString(16).padStart(2, "0")).join("");
          if (real !== firma) { o.meta = undefined; throw new Error("padrón: el trozo no coincide con su firma"); }
        }
        const t = bytes[0] === 0x1f && bytes[1] === 0x8b
          ? await textoLimitado(new Response(new Blob([bytes]).stream().pipeThrough(new DecompressionStream("gzip"))), 8_000_000) : new TextDecoder().decode(bytes);
        memoria.delete(clave);
        if (t.length <= MAXIMO) {
          let usado = 0; for (const x of memoria.values()) usado += x.texto.length;
          for (const [k, x] of memoria) { if (memoria.size < 16 && usado + t.length <= MAXIMO) break; memoria.delete(k); usado -= x.texto.length; }
          memoria.set(clave, { texto: t, en: Date.now() });
        }
        return t;
      })().finally(() => pidiendo.delete(clave));
      pidiendo.set(clave, p);
    }
    texto = await p;
  }
  const i = texto.startsWith(ruc + "\t") ? 0 : texto.indexOf("\n" + ruc + "\t") + 1;
  return i === 0 && !texto.startsWith(ruc + "\t") ? null : texto.slice(i, (texto.indexOf("\n", i) + 1 || texto.length + 1) - 1).split("\t");
}

export async function buscarRuc(ruc: string): Promise<Respuesta> {
  for (const o of origenes) {
    const terminar = o.circuito.pedir();
    if (!terminar) continue;
    try {
      const m = await leerMeta(o), f = await fila(o, m, "shards", ruc);
      if (!f) { terminar(true); return { estado: "no_figura" }; }
      if (!f[1]?.trim()) throw new Error("padrón: registro no válido");
      const dom = m.domicilio ? await fila(o, m, "dom", ruc).catch(() => null) : null;     // la dirección es opcional
      const nombreDe = (g: string, c: string) => m.codes?.[g]?.[c] ?? c;
      terminar(true);
      return { estado: "encontrado", datos: {
        nombre: f[1].trim(), estado: nombreDe("estado", f[2]), condicion: nombreDe("cond", f[3]),
        ubigeo: /^\d{1,6}$/.test(f[4] ?? "") && Number(f[4]) > 0 ? f[4].padStart(6, "0") : null,
        direccion: dom?.[1]?.trim() || null,
      } };
    } catch (e) {
      terminar(false);
      console.error("padron", e instanceof Error ? e.message : e);
    }
  }
  return { estado: "no_responde" };
}

function digito(base: string): string {
  const s = [5, 4, 3, 2, 7, 6, 5, 4, 3, 2].reduce((a, p, i) => a + p * Number(base[i]), 0);
  const d = 11 - (s % 11);
  return String(d === 10 ? 0 : d === 11 ? 1 : d);
}
export const rucDeDni = (dni: string) => "10" + dni + digito("10" + dni);
export const rucValido = (r: string) => /^(10|15|16|17|20)\d{9}$/.test(r) && r[10] === digito(r.slice(0, 10));
