// Utilidades XML en forma canónica (C14N inclusiva): el documento se arma ya canonicalizado,
// así el resumen (digest) se calcula sobre exactamente los mismos bytes que se envían.
// - Elementos vacíos se escriben con etiqueta de cierre (<a></a>).
// - Texto: se escapan &, <, > y \r. Atributos: &, <, ", \t, \n y \r.
// - Sin espacios entre etiquetas.

export function texto(v: unknown): string {
  return String(v ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/\r/g, "&#xD;");
}

export function atributo(v: unknown): string {
  return String(v ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/"/g, "&quot;")
    .replace(/\t/g, "&#x9;")
    .replace(/\n/g, "&#xA;")
    .replace(/\r/g, "&#xD;");
}

/** Elemento: nombre, atributos (en el orden dado; C14N los ordena, aquí siempre hay uno) e hijos ya serializados. */
export function el(nombre: string, attrs: Record<string, unknown> | null, ...hijos: (string | false | null | undefined)[]): string {
  const a = attrs
    ? Object.entries(attrs).filter(([, v]) => v !== null && v !== undefined)
      .sort(([x], [y]) => (x < y ? -1 : x > y ? 1 : 0))
      .map(([k, v]) => ` ${k}="${atributo(v)}"`).join("")
    : "";
  return `<${nombre}${a}>${hijos.filter((h) => typeof h === "string").join("")}</${nombre}>`;
}

/** Elemento con texto. */
export function t(nombre: string, valor: unknown, attrs: Record<string, unknown> | null = null): string {
  return el(nombre, attrs, texto(valor));
}

/** Declaraciones de espacios de nombres en orden canónico (el predeterminado primero, luego por prefijo). */
export function declaraciones(ns: Record<string, string>): string {
  return Object.entries(ns)
    .sort(([a], [b]) => (a === "" ? -1 : b === "" ? 1 : a < b ? -1 : a > b ? 1 : 0))
    .map(([p, uri]) => (p === "" ? ` xmlns="${atributo(uri)}"` : ` xmlns:${p}="${atributo(uri)}"`))
    .join("");
}

// ---------- Números (mismo criterio que el formato que SUNAT ya aceptó) ----------

/** Redondeo comercial (mitad hacia arriba) a `d` decimales. */
export function redondear(v: number, d: number): number {
  const f = 10 ** d;
  const s = Math.sign(v) || 1;
  return (s * Math.round(Math.abs(v) * f + 1e-9)) / f;
}

/** Importe con 2 decimales fijos. */
export function n2(v: unknown): string {
  return redondear(Number(v ?? 0), 2).toFixed(2);
}

/** Cantidad o valor unitario: hasta 10 decimales, sin ceros de relleno. */
export function nu(v: unknown): string {
  const x = redondear(Number(v ?? 0), 10);
  const s = String(x);
  if (/e/i.test(s)) return x.toFixed(10);
  const dec = s.includes(".") ? s.split(".")[1].length : 0;
  return dec > 10 ? x.toFixed(10) : s;
}

// ---------- Fechas en hora de Lima ----------

/** Fecha y hora de Lima a partir de 'YYYY-MM-DD' o un instante ISO con zona. */
export function fechaLima(iso: string | null | undefined): { fecha: string; hora: string; compacta: string } {
  const s = String(iso ?? "");
  const m = /^(\d{4}-\d{2}-\d{2})(?:[T ](\d{2}:\d{2}:\d{2})(?:\.\d+)?(Z|[+-]\d{2}:?\d{2})?)?$/.exec(s);
  let fecha: string, hora: string;
  if (m && (!m[2] || !m[3] || m[3] === "-05:00" || m[3] === "-0500")) {
    fecha = m[1];
    hora = m[2] ?? "00:00:00";
  } else {
    const d = s ? new Date(s) : new Date();
    const l = new Date((isNaN(d.getTime()) ? Date.now() : d.getTime()) - 5 * 3600_000);
    fecha = l.toISOString().slice(0, 10);
    hora = l.toISOString().slice(11, 19);
  }
  return { fecha, hora, compacta: fecha.replace(/-/g, "") };
}

export function correlativo(numero: unknown): string {
  return String(Math.trunc(Number(numero ?? 0))).padStart(8, "0");
}
