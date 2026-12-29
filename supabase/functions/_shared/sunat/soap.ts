// Cliente SOAP de SUNAT (billService): sendBill (01/03/07/08), sendSummary (RC/RA) y getStatus (ticket).
// Autenticación WS-Security UsernameToken: RUC + usuario SOL secundario.

import { unzipSync, zipSync } from "npm:fflate@0.8.2";

export type Entorno = "beta" | "produccion";

const URL_BILL: Record<Entorno, string> = {
  beta: "https://e-beta.sunat.gob.pe/ol-ti-itcpfegem-beta/billService",
  produccion: "https://e-factura.sunat.gob.pe/ol-ti-itcpfegem/billService",
};

export interface Sol { ruc: string; usuario: string; clave: string }

export interface ResultadoSunat {
  ok: boolean;
  /** aceptado | rechazado | error | enviado (lote con ticket) | en_proceso */
  estado: "aceptado" | "rechazado" | "error" | "enviado" | "en_proceso";
  sunat_codigo?: string | null;
  sunat_descripcion?: string | null;
  notas?: string[];
  ticket?: string | null;
  cdr_base64?: string | null;
}

// ---------- ZIP ----------
export function zip(nombre: string, contenido: Uint8Array): Uint8Array {
  return zipSync({ [nombre]: contenido }, { level: 6 });
}

function b64(bytes: Uint8Array): string {
  let s = "";
  for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(s);
}
function desdeB64(t: string): Uint8Array {
  const bin = atob(t.replace(/\s+/g, ""));
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

function entidades(s: string): string {
  return s.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&apos;/g, "'")
    .replace(/&#(\d+);/g, (_, d) => String.fromCodePoint(Number(d)))
    .replace(/&#x([0-9a-f]+);/gi, (_, h) => String.fromCodePoint(parseInt(h, 16)))
    .replace(/&amp;/g, "&");
}

/** Lee el CDR (ZIP con R-*.xml): código de respuesta, descripción y observaciones. */
export function leerCdr(zipBytes: Uint8Array): { codigo: string; descripcion: string; notas: string[]; enlace: string | null } {
  const archivos = unzipSync(zipBytes);
  const nombre = Object.keys(archivos).find((n) => /\.xml$/i.test(n) && !n.endsWith("/"));
  if (!nombre) throw new Error("El CDR no contiene un XML");
  const xml = new TextDecoder().decode(archivos[nombre]);
  const respuesta = /<cac:Response>([\s\S]*?)<\/cac:Response>/.exec(xml)?.[1] ?? xml;
  const codigo = /<cbc:ResponseCode[^>]*>([^<]*)<\/cbc:ResponseCode>/.exec(respuesta)?.[1]?.trim() ?? "";
  const descripcion = entidades(/<cbc:Description[^>]*>([^<]*)<\/cbc:Description>/.exec(respuesta)?.[1]?.trim() ?? "");
  const notas = [...xml.matchAll(/<cbc:Note[^>]*>([^<]*)<\/cbc:Note>/g)].map((m) => entidades(m[1].trim())).filter(Boolean);
  // En las guías, SUNAT manda aquí el enlace que va en el código QR.
  const enlace = entidades(/<cbc:DocumentDescription[^>]*>\s*(https:[^<\s]*)\s*<\/cbc:DocumentDescription>/.exec(xml)?.[1] ?? "") || null;
  return { codigo, descripcion, notas, enlace };
}

/** 0 = aceptado; 2000–3999 = rechazado; 4000+ = aceptado con observaciones. */
export function estadoPorCodigo(codigo: string | number): "aceptado" | "rechazado" {
  const n = Number(codigo);
  return n >= 2000 && n < 4000 ? "rechazado" : "aceptado";
}

// ---------- SOAP ----------
function sobre(sol: Sol, cuerpo: string): string {
  const esc = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  return `<?xml version="1.0" encoding="UTF-8"?>` +
    `<soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" xmlns:ser="http://service.sunat.gob.pe" ` +
    `xmlns:wsse="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd">` +
    `<soapenv:Header><wsse:Security><wsse:UsernameToken><wsse:Username>${esc(sol.ruc + sol.usuario)}</wsse:Username>` +
    `<wsse:Password>${esc(sol.clave)}</wsse:Password></wsse:UsernameToken></wsse:Security></soapenv:Header>` +
    `<soapenv:Body>${cuerpo}</soapenv:Body></soapenv:Envelope>`;
}

interface RespuestaSoap { xml: string; falla?: { codigo: string; mensaje: string } }

/** Una llamada HTTP. `reintentable` = el servidor web la rechazó antes de procesarla (no llegó a SUNAT). */
async function intento(url: string, accion: string, cuerpo: string, plazoMs: number): Promise<{ texto: string; reintentable: boolean; status: number }> {
  const ctrl = new AbortController();
  const tmr = setTimeout(() => ctrl.abort(), plazoMs);
  try {
    const r = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "text/xml; charset=utf-8", "SOAPAction": `"urn:${accion}"` },
      body: cuerpo,
      signal: ctrl.signal,
    });
    const texto = await r.text();
    const html = /text\/html/i.test(r.headers.get("content-type") ?? "") || /^\s*<html/i.test(texto);
    // SUNAT beta responde a veces 401 en HTML al reutilizar la conexión; también 502/503/504 del proxy.
    return { texto, status: r.status, reintentable: html && (r.status === 401 || r.status === 429 || r.status >= 500) };
  } catch (e) {
    throw new Error(ctrl.signal.aborted ? "SUNAT no respondió a tiempo" : `No se pudo conectar con SUNAT: ${e instanceof Error ? e.message : e}`);
  } finally {
    clearTimeout(tmr);
  }
}

async function llamar(entorno: Entorno, accion: string, sol: Sol, cuerpo: string, plazoMs = 45_000): Promise<RespuestaSoap> {
  const sobreXml = sobre(sol, cuerpo);
  let r = await intento(URL_BILL[entorno], accion, sobreXml, plazoMs);
  for (const espera of [400, 1200, 2500]) {
    if (!r.reintentable) break;
    await new Promise((s) => setTimeout(s, espera));
    r = await intento(URL_BILL[entorno], accion, sobreXml, plazoMs);
  }
  const texto = r.texto;
  if (!r.reintentable && texto.trim() === "") {
    return { xml: texto, falla: { codigo: "VACIO", mensaje: "SUNAT devolvió una respuesta vacía; suele ocurrir cuando el RUC, el usuario o la clave SOL no son correctos." } };
  }
  if (r.reintentable || !/Envelope/i.test(texto)) {
    return { xml: texto, falla: { codigo: `HTTP ${r.status}`, mensaje: `SUNAT respondió HTTP ${r.status} sin un mensaje SOAP; intenta de nuevo en unos minutos.` } };
  }
  const fc = /<faultcode[^>]*>([^<]*)<\/faultcode>/.exec(texto)?.[1];
  if (fc !== undefined) {
    const fs = entidades(/<faultstring[^>]*>([^<]*)<\/faultstring>/.exec(texto)?.[1] ?? "");
    // El código viene como "soap-env:Client.2800" o al inicio del mensaje ("0111 - ...").
    const codigo = /(\d{3,4})\s*$/.exec(fc)?.[1] ?? /^\s*(\d{3,4})\b/.exec(fs)?.[1] ?? fc;
    return { xml: texto, falla: { codigo: String(Number(codigo) || codigo), mensaje: fs || fc } };
  }
  return { xml: texto };
}

/**
 * Qué hacer ante las excepciones de SUNAT que dependen de la cuenta SOL (no del comprobante).
 * Se agrega al texto de SUNAT para que la empresa sepa cómo resolverlo; null si no hay consejo.
 */
export function consejoSunat(codigo: string | number | null | undefined): string | null {
  switch (Number(codigo)) {
    case 102: case 103: case 104:
      return "Revisa el usuario y la clave SOL en Ajustes, sección SUNAT: el usuario va sin el RUC delante.";
    case 105: case 106:
      return "El usuario SOL está inactivo o no es válido: actívalo en SUNAT Operaciones en Línea (Administración de usuarios) o crea otro usuario secundario.";
    case 111:
      return "El usuario SOL no tiene permiso para enviar comprobantes. En SUNAT Operaciones en Línea, dale los permisos de " +
        "\"SEE - Del Contribuyente y Envío de Documentos\" (marca las dos opciones \"Servicio de Envío de Documentos Electrónicos por " +
        "Servicio Web\", \"Certificado Digital\" y \"Consultar Envíos de CPE\"). Después de grabar los permisos, SUNAT tarda hasta " +
        "24 horas en activarlos: el envío se reintenta solo.";
    case 112:
      return "SUNAT exige un usuario secundario: créalo en SUNAT Operaciones en Línea (Administración de usuarios) y cárgalo en Ajustes, sección SUNAT.";
    case 113:
      return "El RUC aún no emite desde su propio sistema: en SUNAT Operaciones en Línea, en \"SEE - Del Contribuyente\", marca " +
        "\"Deseo emitir a través del SEE - Del Contribuyente\" y registra el certificado digital.";
    case 154:
      return "El RUC del comprobante no es el del usuario SOL: revisa que el usuario SOL cargado sea de esta empresa.";
    default:
      return null;
  }
}

function falla(f: { codigo: string; mensaje: string }): ResultadoSunat {
  // 2000–3999: el comprobante fue rechazado (no se reenvía igual). Otro código: problema de conexión o credenciales.
  const n = Number(f.codigo);
  const rechazo = n >= 2000 && n < 4000;
  const consejo = consejoSunat(f.codigo);
  const descripcion = consejo ? `${f.mensaje.replace(/[\s.]+$/, "")}. ${consejo}` : f.mensaje;
  return { ok: rechazo, estado: rechazo ? "rechazado" : "error", sunat_codigo: f.codigo, sunat_descripcion: descripcion, notas: [] };
}

/** Envía un comprobante firmado (sendBill) y devuelve el CDR. */
export async function enviarComprobante(entorno: Entorno, sol: Sol, nombre: string, xmlFirmado: string): Promise<ResultadoSunat> {
  const z = zip(`${nombre}.xml`, new TextEncoder().encode(xmlFirmado));
  const r = await llamar(entorno, "sendBill", sol,
    `<ser:sendBill><fileName>${nombre}.zip</fileName><contentFile>${b64(z)}</contentFile></ser:sendBill>`);
  if (r.falla) return falla(r.falla);
  const app = /<applicationResponse[^>]*>([^<]*)<\/applicationResponse>/.exec(r.xml)?.[1];
  if (!app) return { ok: false, estado: "error", sunat_descripcion: "SUNAT no devolvió el CDR" };
  const cdr = desdeB64(app);
  const l = leerCdr(cdr);
  return { ok: true, estado: estadoPorCodigo(l.codigo), sunat_codigo: l.codigo, sunat_descripcion: l.descripcion, notas: l.notas, cdr_base64: b64(cdr) };
}

/** Envía un resumen diario o una comunicación de baja (sendSummary) y devuelve el ticket. */
export async function enviarLote(entorno: Entorno, sol: Sol, nombre: string, xmlFirmado: string): Promise<ResultadoSunat> {
  const z = zip(`${nombre}.xml`, new TextEncoder().encode(xmlFirmado));
  const r = await llamar(entorno, "sendSummary", sol,
    `<ser:sendSummary><fileName>${nombre}.zip</fileName><contentFile>${b64(z)}</contentFile></ser:sendSummary>`);
  if (r.falla) {
    const f = falla(r.falla);
    return { ...f, ok: false };
  }
  const ticket = /<ticket[^>]*>([^<]*)<\/ticket>/.exec(r.xml)?.[1]?.trim();
  return ticket ? { ok: true, estado: "enviado", ticket } : { ok: false, estado: "error", sunat_descripcion: "SUNAT no devolvió el ticket" };
}

/** Consulta un ticket (getStatus): 98 = en proceso, 0 = procesado, 99 = procesado con errores. */
export async function consultarTicket(entorno: Entorno, sol: Sol, ticket: string): Promise<ResultadoSunat> {
  let r: RespuestaSoap;
  try {
    r = await llamar(entorno, "getStatus", sol, `<ser:getStatus><ticket>${ticket.replace(/[^0-9A-Za-z-]/g, "")}</ticket></ser:getStatus>`, 40_000);
  } catch (e) {
    // El ticket sigue vigente: se puede volver a consultar más tarde.
    return { ok: false, estado: "error", sunat_descripcion: `${e instanceof Error ? e.message : e}. Consulta el ticket más tarde.` };
  }
  if (r.falla) return { ...falla(r.falla), ok: false, estado: "error" };
  const codigo = /<statusCode[^>]*>([^<]*)<\/statusCode>/.exec(r.xml)?.[1]?.trim() ?? "";
  if (codigo === "98") return { ok: true, estado: "en_proceso", sunat_codigo: "98" };
  const contenido = /<content[^>]*>([^<]*)<\/content>/.exec(r.xml)?.[1];
  if (!contenido) return { ok: false, estado: "error", sunat_codigo: codigo, sunat_descripcion: "SUNAT no devolvió el CDR del ticket" };
  const cdr = desdeB64(contenido);
  const l = leerCdr(cdr);
  return {
    ok: true, estado: codigo === "0" && estadoPorCodigo(l.codigo) === "aceptado" ? "aceptado" : "rechazado",
    sunat_codigo: l.codigo || codigo, sunat_descripcion: l.descripcion, notas: l.notas, cdr_base64: b64(cdr),
  };
}

export { b64, desdeB64 };
