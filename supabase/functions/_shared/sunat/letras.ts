// Importe en letras para la leyenda 1000 del comprobante: "CIENTO VEINTE CON 50/100 SOLES".

const UNIDADES = ["", "UNO", "DOS", "TRES", "CUATRO", "CINCO", "SEIS", "SIETE", "OCHO", "NUEVE", "DIEZ",
  "ONCE", "DOCE", "TRECE", "CATORCE", "QUINCE", "DIECISÉIS", "DIECISIETE", "DIECIOCHO", "DIECINUEVE", "VEINTE",
  "VEINTIUNO", "VEINTIDÓS", "VEINTITRÉS", "VEINTICUATRO", "VEINTICINCO", "VEINTISÉIS", "VEINTISIETE", "VEINTIOCHO", "VEINTINUEVE"];
const DECENAS = ["", "", "", "TREINTA", "CUARENTA", "CINCUENTA", "SESENTA", "SETENTA", "OCHENTA", "NOVENTA"];
const CENTENAS = ["", "CIENTO", "DOSCIENTOS", "TRESCIENTOS", "CUATROCIENTOS", "QUINIENTOS", "SEISCIENTOS",
  "SETECIENTOS", "OCHOCIENTOS", "NOVECIENTOS"];

/** 0–999. `apocope` = "UN" en vez de "UNO" (delante de MIL / MILLONES). */
function centenas(n: number, apocope: boolean): string {
  if (n === 0) return "";
  if (n === 100) return "CIEN";
  const c = Math.floor(n / 100), r = n % 100;
  let resto = "";
  if (r > 0 && r < 30) resto = UNIDADES[r];
  else if (r >= 30) resto = DECENAS[Math.floor(r / 10)] + (r % 10 ? " Y " + UNIDADES[r % 10] : "");
  if (apocope) resto = resto.replace(/VEINTIUNO$/, "VEINTIÚN").replace(/UNO$/, "UN");
  return [CENTENAS[c], resto].filter(Boolean).join(" ");
}

export function enteroEnLetras(n: number): string {
  if (n === 0) return "CERO";
  const millones = Math.floor(n / 1_000_000), miles = Math.floor((n % 1_000_000) / 1000), resto = n % 1000;
  const partes: string[] = [];
  if (millones > 0) {
    partes.push(millones === 1 ? "UN MILLÓN" : `${enteroEnLetrasApocope(millones)} MILLONES`);
  }
  if (miles > 0) partes.push(miles === 1 ? "MIL" : `${centenas(miles, true)} MIL`);
  if (resto > 0) partes.push(centenas(resto, false));
  return partes.join(" ");
}

function enteroEnLetrasApocope(n: number): string {
  // Millones de millones no aplican a comprobantes; basta con hasta 999 999.
  const miles = Math.floor(n / 1000), resto = n % 1000;
  return [miles > 0 ? (miles === 1 ? "MIL" : `${centenas(miles, true)} MIL`) : "", centenas(resto, true)].filter(Boolean).join(" ");
}

export function importeEnLetras(total: number, moneda: string): string {
  const centimos = Math.round(Math.abs(total) * 100);
  const entero = Math.floor(centimos / 100), cent = centimos % 100;
  const nombre = moneda === "USD" ? "DÓLARES AMERICANOS" : moneda === "EUR" ? "EUROS" : "SOLES";
  return `${enteroEnLetras(entero)} CON ${String(cent).padStart(2, "0")}/100 ${nombre}`;
}
