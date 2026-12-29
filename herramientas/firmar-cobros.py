#!/usr/bin/env python3
"""Firma Percha Cobros con el esquema v2 de Android (Android 7 en adelante).

  python3 herramientas/firmar-cobros.py --crear firma.p12            crea la llave (una sola vez: sin ella no hay actualizaciones)
  python3 herramientas/firmar-cobros.py firma.p12 entra.apk sale.apk

La contraseña va en la variable FIRMA_CLAVE. Necesita: pip install cryptography
https://source.android.com/docs/security/features/apksigning/v2
"""
import datetime, hashlib, os, struct, sys
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from cryptography.hazmat.primitives.serialization import pkcs12
from cryptography.x509.oid import NameOID

CLAVE = os.environ["FIRMA_CLAVE"].encode()
V2, RSA_SHA256 = 0x7109871A, 0x0103


def crear(ruta):
    if os.path.exists(ruta): raise SystemExit("Ya existe: no se reemplaza una llave de firma")
    k = rsa.generate_private_key(65537, 4096); n = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "Percha Cobros")]); hoy = datetime.datetime(2026, 1, 1)
    c = x509.CertificateBuilder().subject_name(n).issuer_name(n).public_key(k.public_key()).serial_number(x509.random_serial_number()).not_valid_before(hoy).not_valid_after(hoy + datetime.timedelta(days=365 * 40)).sign(k, hashes.SHA256())
    with open(os.open(ruta, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as f: f.write(pkcs12.serialize_key_and_certificates(b"percha", k, c, None, serialization.BestAvailableEncryption(CLAVE)))
    print("Llave creada. SHA-256 del certificado:", c.fingerprint(hashes.SHA256()).hex())


def l(b): return struct.pack("<I", len(b)) + b
def seq(*x): return l(b"".join(l(i) for i in x))


def huella(partes):
    """Trozos de 1 MB de cada sección, y un resumen de todos los resúmenes."""
    d = [hashlib.sha256(b"\xa5" + struct.pack("<I", len(t)) + t).digest() for p in partes for t in (p[i:i + (1 << 20)] for i in range(0, len(p), 1 << 20))]
    return hashlib.sha256(b"\x5a" + struct.pack("<I", len(d)) + b"".join(d)).digest()


def firmar(llave, entra, sale):
    k, cert, _ = pkcs12.load_key_and_certificates(open(llave, "rb").read(), CLAVE); z = open(entra, "rb").read()
    fin = z.rfind(b"PK\x05\x06"); assert fin >= 0 and fin + 22 + struct.unpack("<H", z[fin + 20:fin + 22])[0] == len(z), "No es un APK"
    cd = struct.unpack("<I", z[fin + 16:fin + 20])[0]; assert z[cd:cd + 4] == b"PK\x01\x02"; assert z[cd - 16:cd] != b"APK Sig Block 42", "Ya está firmado"
    cuerpo, indice, final = z[:cd], z[cd:fin], z[fin:]
    datos = seq(struct.pack("<I", RSA_SHA256) + l(huella([cuerpo, indice, final]))) + seq(cert.public_bytes(serialization.Encoding.DER)) + seq()
    firma = k.sign(datos, padding.PKCS1v15(), hashes.SHA256()); publica = k.public_key().public_bytes(serialization.Encoding.DER, serialization.PublicFormat.SubjectPublicKeyInfo)
    valor = seq(l(datos) + seq(struct.pack("<I", RSA_SHA256) + l(firma)) + l(publica))
    par = struct.pack("<QI", len(valor) + 4, V2) + valor; tam = struct.pack("<Q", len(par) + 24); bloque = tam + par + tam + b"APK Sig Block 42"
    open(sale, "wb").write(cuerpo + bloque + indice + final[:16] + struct.pack("<I", cd + len(bloque)) + final[20:])
    print("Firmado:", sale, os.path.getsize(sale), "bytes")


if __name__ == "__main__":
    a = sys.argv[1:]
    crear(a[1]) if a[:1] == ["--crear"] else firmar(*a)
