// Con qué se firma y se envía según el entorno del comprobante.
//  · beta: certificado de prueba hecho al vuelo (SUNAT beta no valida quién lo emite) y usuario MODDATOS.
//  · produccion: certificado y clave SOL de la tienda, que solo esta función puede descifrar.
import type { Base } from "../base.ts";
import forge from "npm:node-forge@1.3.1";
import { b64, type Entorno, type Sol } from "./soap.ts";

/** RUC de pruebas cuando la tienda todavía no registró el suyo. */
export const RUC_BETA = "20000000001";

export interface Credencial { entorno: Entorno; sol: Sol; pem: string; gre?: { id: string; clave: string } }

let prueba: Promise<string> | null = null;

export function certificadoDePrueba(): Promise<string> {
  return prueba ??= (async () => {
    const par = await crypto.subtle.generateKey(
      { name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"]);
    const der = b64(new Uint8Array(await crypto.subtle.exportKey("pkcs8", par.privateKey)));
    const clavePem = `-----BEGIN PRIVATE KEY-----\n${der.match(/.{1,64}/g)!.join("\n")}\n-----END PRIVATE KEY-----\n`;
    const clave = forge.pki.privateKeyFromPem(clavePem) as forge.pki.rsa.PrivateKey;
    const cert = forge.pki.createCertificate();
    cert.publicKey = forge.pki.setRsaPublicKey(clave.n, clave.e);
    cert.serialNumber = "01" + forge.util.bytesToHex(forge.random.getBytesSync(8));
    cert.validity.notBefore = new Date(Date.now() - 86_400_000);
    cert.validity.notAfter = new Date(Date.now() + 365 * 86_400_000);
    const quien = [{ name: "commonName", value: "PERCHA PRUEBAS SUNAT" }, { name: "countryName", value: "PE" }, { name: "organizationName", value: "PERCHA BETA" }];
    cert.setSubject(quien); cert.setIssuer(quien);
    cert.sign(clave, forge.md.sha256.create());
    return clavePem + forge.pki.certificateToPem(cert);
  })();
}

/** `emisor.ruc` se completa aquí para que el XML y el usuario SOL lleven el mismo RUC. */
export async function credencial(admin: Base, tiendaId: string, entorno: unknown, emisor: Record<string, unknown>): Promise<Credencial> {
  if (entorno !== "produccion") {
    emisor.ruc ||= RUC_BETA;
    return { entorno: "beta", pem: await certificadoDePrueba(), sol: { ruc: String(emisor.ruc), usuario: "MODDATOS", clave: "moddatos" } };
  }
  const { data, error } = await admin.rpc("sunat_leer_credenciales", { p_tienda: tiendaId });
  if (error) throw new Error(`No se pudieron leer las credenciales: ${error.message}`);
  if (!data?.pem || !data.usuario || !data.clave) throw new Error("La tienda emite en producción, pero falta su certificado digital o su clave SOL");
  if (!emisor.ruc) throw new Error("La tienda no tiene RUC");
  return { entorno: "produccion", pem: data.pem, sol: { ruc: String(emisor.ruc), usuario: data.usuario, clave: data.clave }, gre: data.gre_id && data.gre_clave ? { id: data.gre_id, clave: data.gre_clave } : undefined };
}
