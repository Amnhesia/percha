// Lectura de un certificado .pfx/.p12: clave privada (PKCS#8) + certificado de la empresa, y sus datos públicos.

import forge from "npm:node-forge@1.3.1";

export interface CertificadoPfx { pem: string; meta: Record<string, string | null> }

export class ErrorCertificado extends Error {}

function rucDe(cert: forge.pki.Certificate): string | null {
  for (const a of cert.subject.attributes) {
    const m = /\b((?:10|15|16|17|20)\d{9})\b/.exec(String(a.value ?? ""));
    if (m) return m[1];
  }
  return null;
}

function nombre(attrs: forge.pki.CertificateField[]): string | null {
  const v = (n: string) => attrs.find((a) => a.shortName === n || a.name === n)?.value as string | undefined;
  return v("CN") ?? v("O") ?? null;
}

export function leerPfx(pfxBase64: string, clave: string): CertificadoPfx {
  let p12: forge.pkcs12.Pkcs12Pfx;
  try {
    p12 = forge.pkcs12.pkcs12FromAsn1(forge.asn1.fromDer(forge.util.decode64(pfxBase64)), false, clave);
  } catch {
    throw new ErrorCertificado("No se pudo abrir el certificado: revisa el archivo .pfx/.p12 y su contraseña");
  }
  const bolsas = (tipo: string): forge.pkcs12.Bag[] => (p12.getBags({ bagType: tipo })[tipo] ?? []);
  const claves = [...bolsas(forge.pki.oids.pkcs8ShroudedKeyBag), ...bolsas(forge.pki.oids.keyBag)]
    .map((b) => b.key).filter(Boolean) as forge.pki.rsa.PrivateKey[];
  const certs = bolsas(forge.pki.oids.certBag).map((b) => b.cert).filter(Boolean) as forge.pki.Certificate[];
  if (!claves.length) throw new ErrorCertificado("El archivo no contiene la clave privada");
  const key = claves[0];
  // El de la empresa es el que corresponde a la clave privada (no los de la entidad emisora).
  const cert = certs.find((c) => {
    const pub = c.publicKey as forge.pki.rsa.PublicKey;
    return pub?.n && pub.n.compareTo(key.n) === 0 && pub.e.compareTo(key.e) === 0;
  });
  if (!cert) throw new ErrorCertificado("El certificado no corresponde a la clave privada del archivo");
  const pkcs8 = forge.pki.wrapRsaPrivateKey(forge.pki.privateKeyToAsn1(key));
  const pem = forge.pem.encode({ type: "PRIVATE KEY", body: forge.asn1.toDer(pkcs8).getBytes() }) + forge.pki.certificateToPem(cert);
  const iso = (d: Date) => d.toISOString().slice(0, 10);
  return {
    pem,
    meta: {
      titular: nombre(cert.subject.attributes), ruc: rucDe(cert), emisor: nombre(cert.issuer.attributes),
      serie: cert.serialNumber, desde: iso(cert.validity.notBefore), vence: iso(cert.validity.notAfter),
    },
  };
}
