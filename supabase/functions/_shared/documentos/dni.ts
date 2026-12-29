// Nombre de una persona por su DNI, en datos.org.pe. Es el conector de ROM Systems:
//  · solo desde el servidor: para quien ya entró a su tienda o, con tope, para el comprador en la web; una dirección fija, sin credenciales ni reintentos;
//  · solo se toman nombres y apellidos, y solo si el documento devuelto es el mismo;
//  · nada se guarda aquí ni se anota en los registros: el nombre queda únicamente si la tienda guarda al cliente.
// No está acreditado que lo opere RENIEC ni que cubra a todas las personas: por eso siempre se puede escribir a mano.
import { Circuito, textoLimitado } from "./lectura.ts";

const URL_DNI = "https://api.datos.org.pe/reniec/dni/";

const ENTIDADES: Record<string, string> = {
  amp: "&", quot: '"', apos: "'", nbsp: " ", Ntilde: "Ñ", ntilde: "ñ", Uuml: "Ü", uuml: "ü", Ouml: "Ö", ouml: "ö", Auml: "Ä", auml: "ä", Euml: "Ë", euml: "ë", Iuml: "Ï", iuml: "ï",
  Aacute: "Á", Eacute: "É", Iacute: "Í", Oacute: "Ó", Uacute: "Ú", aacute: "á", eacute: "é", iacute: "í", oacute: "ó", uacute: "ú",
  Agrave: "À", Egrave: "È", Igrave: "Ì", Ograve: "Ò", Ugrave: "Ù", agrave: "à", egrave: "è", igrave: "ì", ograve: "ò", ugrave: "ù",
  Acirc: "Â", Ecirc: "Ê", Icirc: "Î", Ocirc: "Ô", Ucirc: "Û", acirc: "â", ecirc: "ê", icirc: "î", ocirc: "ô", ucirc: "û", Ccedil: "Ç", ccedil: "ç",
};
const letra = (m: string, n: number) => n > 31 && n <= 0x10ffff ? String.fromCodePoint(n) : m;
/** Los nombres llegan con tildes y Ñ como "HA&Ntilde;ARI", a veces dos veces ("&amp;Ntilde;"). */
export function nombrePersona(v: unknown): string | null {
  if (typeof v !== "string" || v.length > 400) return null;
  let t = v;
  for (let i = 0; i < 3; i++) {
    const s = t.replace(/&#(\d{1,7});/g, (m, d) => letra(m, Number(d))).replace(/&#x([0-9a-f]{1,6});/gi, (m, h) => letra(m, parseInt(h, 16)))
      .replace(/&([A-Za-z]{2,8});/g, (m, n) => ENTIDADES[n] ?? m);
    if (s === t) break;
    t = s;
  }
  t = t.replace(/\s+/g, " ").trim();
  return t.length > 0 && t.length <= 200 && /\p{L}/u.test(t) && !/[\p{Cc}<>&;]/u.test(t) ? t : null;
}

/** "APELLIDOS NOMBRES", como en los comprobantes; con `natural`, "NOMBRES APELLIDOS", como se presenta una persona. */
export function leerDni(dni: string, r: unknown, natural = false): string | null {
  if (!r || typeof r !== "object" || Array.isArray(r)) return null;
  const d = r as Record<string, unknown>;
  if (d.dni !== dni || "error" in d || d.success === false) return null;
  const n = nombrePersona(d.nombres), ap = nombrePersona(d.apellido_paterno), am = nombrePersona(d.apellido_materno);
  // Hay personas con un solo apellido; sin nombre o sin ningún apellido no sirve.
  return n && (ap || am) ? (natural ? [n, ap, am] : [ap, am, n]).filter(Boolean).join(" ") : null;
}

export interface Turnos {
  /** 0 = puede consultar; más = milisegundos de espera; null = no se pudo coordinar (entonces no se consulta). */
  pedir(): Promise<number | null>;
  pausar(segundos: number): Promise<void>;
}
const circuito = new Circuito();

/** null = no se obtuvo (apagado, ocupado, caído o sin datos): sigue la siguiente fuente. */
export async function buscarDni(dni: string, turnos: Turnos, op: { http?: typeof fetch; circuito?: Circuito; plazo?: number; encendido?: boolean; natural?: boolean } = {}): Promise<string | null> {
  if (!(op.encendido ?? Deno.env.get("PERCHA_DATOS_ORG_PE") !== "false") || !/^\d{8}$/.test(dni)) return null;
  const terminar = (op.circuito ?? circuito).pedir();
  if (!terminar) return null;
  const corte = new AbortController(), inicio = Date.now();
  let status = 0, motivo = "sin turno", bien = true, reloj: ReturnType<typeof setTimeout> | undefined;
  const consulta = async () => {
    const espera = await turnos.pedir();
    corte.signal.throwIfAborted();
    if (espera !== 0) { bien = espera !== null; return null; }      // esperar turno no es una falla del servicio
    motivo = "no responde"; bien = false;
    const r = await (op.http ?? fetch)(URL_DNI + dni, { headers: { Accept: "application/json" }, redirect: "manual", signal: corte.signal });
    status = r.status;
    try {
      if (r.status === 429) {
        const s = Number(r.headers.get("retry-after"));
        motivo = "pide esperar";
        await turnos.pausar(Number.isInteger(s) && s > 0 ? Math.min(86_400, s) : 10);
        return null;
      }
      motivo = "respuesta no válida";
      if (r.status !== 200 || !/^application\/json\b/i.test(r.headers.get("content-type") ?? "")) return null;
      const nombre = leerDni(dni, JSON.parse(await textoLimitado(r, 16_384, corte.signal)), op.natural);
      bien = true; motivo = nombre ? "encontrado" : "sin datos";
      return nombre;
    } finally {
      if (r.body && !r.bodyUsed) await r.body.cancel();
    }
  };
  try {
    return await Promise.race([consulta(), new Promise<never>((_, no) => { reloj = setTimeout(() => { corte.abort(); no(new Error("plazo")); }, op.plazo ?? 4000); })]);
  } catch {
    bien = false;
    if (corte.signal.aborted) motivo = "plazo vencido";
    return null;
  } finally {
    clearTimeout(reloj);
    corte.abort();
    terminar(bien);
    console.info(JSON.stringify({ fuente: "datos_org_pe", motivo, status, ms: Date.now() - inicio }));   // sin DNI ni nombres
  }
}
