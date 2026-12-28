// Firma XMLDSig "enveloped" como la que SUNAT ya aceptó: C14N inclusiva, RSA-SHA1, resumen SHA1,
// firma dentro de ext:ExtensionContent y certificado X.509 en KeyInfo.
// El XML se recibe ya en forma canónica (ver xml.ts), por eso no hace falta un canonicalizador general.

const C14N = "http://www.w3.org/TR/2001/REC-xml-c14n-20010315";
const RSA_SHA1 = "http://www.w3.org/2000/09/xmldsig#rsa-sha1";
const SHA1 = "http://www.w3.org/2000/09/xmldsig#sha1";
const ENVELOPED = "http://www.w3.org/2000/09/xmldsig#enveloped-signature";
const HUECO = "<ext:ExtensionContent></ext:ExtensionContent>";

export interface Credencial {
  /** PEM con la clave privada (PKCS#8 o PKCS#1) y el certificado. */
  pem: string;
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

function bloque(pem: string, etiqueta: RegExp): { tipo: string; der: Uint8Array } | null {
  const m = new RegExp(`-----BEGIN (${etiqueta.source})-----([\\s\\S]*?)-----END \\1-----`).exec(pem);
  return m ? { tipo: m[1], der: desdeB64(m[2]) } : null;
}

// ---- ASN.1 mínimo para envolver una clave PKCS#1 en PKCS#8 ----
function largo(n: number): number[] {
  if (n < 0x80) return [n];
  const b: number[] = [];
  while (n > 0) { b.unshift(n & 0xff); n >>= 8; }
  return [0x80 | b.length, ...b];
}
function tlv(tag: number, contenido: Uint8Array): Uint8Array {
  const l = largo(contenido.length);
  const out = new Uint8Array(1 + l.length + contenido.length);
  out[0] = tag; out.set(l, 1); out.set(contenido, 1 + l.length);
  return out;
}
function concatenar(...partes: Uint8Array[]): Uint8Array {
  const out = new Uint8Array(partes.reduce((a, p) => a + p.length, 0));
  let i = 0;
  for (const p of partes) { out.set(p, i); i += p.length; }
  return out;
}
function pkcs1aPkcs8(pkcs1: Uint8Array): Uint8Array {
  const version = new Uint8Array([0x02, 0x01, 0x00]);
  const algoritmo = new Uint8Array([0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00]);
  return tlv(0x30, concatenar(version, algoritmo, tlv(0x04, pkcs1)));
}

const cacheClaves = new Map<string, Promise<CryptoKey>>();

function claveFirma(pem: string): Promise<CryptoKey> {
  let p = cacheClaves.get(pem);
  if (!p) {
    const k = bloque(pem, /RSA PRIVATE KEY|PRIVATE KEY/);
    if (!k) throw new Error("El certificado no contiene la clave privada (PEM sin cifrar).");
    const der = k.tipo === "RSA PRIVATE KEY" ? pkcs1aPkcs8(k.der) : k.der;
    p = crypto.subtle.importKey("pkcs8", new Uint8Array(der), { name: "RSASSA-PKCS1-v1_5", hash: "SHA-1" }, false, ["sign"]);
    cacheClaves.set(pem, p);
    if (cacheClaves.size > 50) cacheClaves.delete(cacheClaves.keys().next().value!);
  }
  return p;
}

export function certificadoBase64(pem: string): string {
  const c = bloque(pem, /CERTIFICATE/);
  if (!c) throw new Error("El PEM no contiene el certificado.");
  return b64(c.der);
}

function signedInfo(digest: string, ns: string): string {
  return `<ds:SignedInfo${ns}>` +
    `<ds:CanonicalizationMethod Algorithm="${C14N}"></ds:CanonicalizationMethod>` +
    `<ds:SignatureMethod Algorithm="${RSA_SHA1}"></ds:SignatureMethod>` +
    `<ds:Reference URI=""><ds:Transforms><ds:Transform Algorithm="${ENVELOPED}"></ds:Transform></ds:Transforms>` +
    `<ds:DigestMethod Algorithm="${SHA1}"></ds:DigestMethod><ds:DigestValue>${digest}</ds:DigestValue></ds:Reference>` +
    `</ds:SignedInfo>`;
}

export interface Firmado {
  /** Documento firmado, con declaración XML. */
  xml: string;
  /** DigestValue (resumen del comprobante para el QR y la representación impresa). */
  hash: string;
}

/**
 * Firma un documento canónico (`xml`) cuyo elemento raíz declara `ns`.
 * `id` es el Id del elemento ds:Signature (no forma parte del resumen).
 */
export async function firmar(xml: string, ns: string, cred: Credencial, id = "PerchaSign"): Promise<Firmado> {
  const pos = xml.indexOf(HUECO);
  if (pos < 0) throw new Error("El documento no tiene ext:ExtensionContent vacío para la firma.");
  const enc = new TextEncoder();
  const digest = b64(new Uint8Array(await crypto.subtle.digest("SHA-1", enc.encode(xml))));
  // Canonicalizar SignedInfo como subconjunto: hereda todas las declaraciones de espacios de nombres del raíz.
  const firma = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", await claveFirma(cred.pem), enc.encode(signedInfo(digest, ns))));
  const nodo = `<ds:Signature Id="${id}">${signedInfo(digest, "")}<ds:SignatureValue>${b64(firma)}</ds:SignatureValue>` +
    `<ds:KeyInfo><ds:X509Data><ds:X509Certificate>${certificadoBase64(cred.pem)}</ds:X509Certificate></ds:X509Data></ds:KeyInfo></ds:Signature>`;
  const cuerpo = xml.slice(0, pos) + "<ext:ExtensionContent>" + nodo + "</ext:ExtensionContent>" + xml.slice(pos + HUECO.length);
  return { xml: `<?xml version="1.0" encoding="utf-8"?>\n${cuerpo}`, hash: digest };
}
