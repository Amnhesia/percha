// Lectura acotada de respuestas ajenas y corte de fuentes caídas.

export async function bytesLimitados(r: Response, max: number, signal?: AbortSignal): Promise<Uint8Array<ArrayBuffer>> {
  if (!r.body) throw new Error("respuesta vacía");
  const lector = r.body.getReader(), partes: Uint8Array[] = [];
  const cortar = () => { void lector.cancel().catch(() => {}); };
  signal?.addEventListener("abort", cortar, { once: true });
  let total = 0;
  try {
    while (true) {
      signal?.throwIfAborted();
      const { done, value } = await lector.read();
      signal?.throwIfAborted();
      if (done) break;
      total += value.length;
      if (total > max) throw new Error("respuesta demasiado grande");
      partes.push(value);
    }
  } finally {
    signal?.removeEventListener("abort", cortar);
    await lector.cancel().catch(() => {});
    lector.releaseLock();
  }
  const bytes = new Uint8Array(total);
  let i = 0;
  for (const p of partes) { bytes.set(p, i); i += p.length; }
  return bytes;
}
export const textoLimitado = async (r: Response, max: number, signal?: AbortSignal) =>
  new TextDecoder("utf-8", { fatal: true }).decode(await bytesLimitados(r, max, signal));

/** Tras 3 fallas seguidas deja de insistir 30 segundos; luego prueba una sola vez. No guarda documentos. */
export class Circuito {
  private fallos = 0;
  private hasta = 0;
  private probando = false;
  constructor(private reloj: () => number = Date.now, private umbral = 3, private pausa = 30_000) {}
  /** null = no se consulta ahora. Si devuelve algo, hay que llamarlo con el resultado. */
  pedir(): ((bien: boolean) => void) | null {
    const abierto = this.fallos >= this.umbral;
    if (abierto && (this.reloj() < this.hasta || this.probando)) return null;
    if (abierto) this.probando = true;
    let dicho = false;
    return (bien) => {
      if (dicho) return;
      dicho = true;
      if (abierto) this.probando = false;
      if (bien) { this.fallos = 0; this.hasta = 0; } else if (++this.fallos >= this.umbral) this.hasta = Math.max(this.hasta, this.reloj() + this.pausa);
    };
  }
}
