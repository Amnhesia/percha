// Envío de comprobantes y bajas. Los importes llegan calculados desde Postgres: aquí no se recalcula nada.
import type { Base } from "../base.ts";
import { texto } from "../base.ts";
import { credencial } from "./credenciales.ts";
import { firmar } from "./firma.ts";
import { consultarTicket, desdeB64, enviarComprobante, enviarLote } from "./soap.ts";
import { consultarGuia, enviarGuia, ErrorGre, type OpcionesGre } from "./guia.ts";
import { bajaUbl, comprobanteUbl, guiaUbl, resumenUbl } from "./ubl.ts";

type J = Record<string, unknown>;
export type Resultado = { estado: string; codigo?: string | null; mensaje?: string | null };

async function guardar(admin: Base, ruta: string, bytes: Uint8Array, tipo: string): Promise<string | null> {
  const { error } = await admin.storage.from("percha-comprobantes").upload(ruta, bytes, { contentType: tipo, upsert: true });
  if (error) console.error("archivo", ruta, error.message);
  return error ? null : ruta;
}

async function rpc(admin: Base, fn: string, args: J) {
  const { data, error } = await admin.rpc(fn, args);
  if (error) throw new Error(`${fn}: ${error.message}`);
  return data;
}

/** Firma, envía y registra un comprobante. Las fallas de conexión quedan en cola; un rechazo es definitivo. */
export async function enviar(admin: Base, id: string, payload: J): Promise<Resultado> {
  if (!await rpc(admin, "sunat_reclamar", { p_id: id })) {
    return { estado: "ocupado", mensaje: "El comprobante ya se está enviando. Mira su estado en un momento." };
  }
  try {
    const emisor = { ...(payload.emisor as J) };
    const tienda = String(payload.tienda_id);
    const cred = await credencial(admin, tienda, payload.entorno, emisor);
    const doc = comprobanteUbl(payload.comprobante as J, emisor);
    const firmado = await firmar(doc.xml, doc.ns, { pem: cred.pem });
    const r = await enviarComprobante(cred.entorno, cred.sol, doc.nombre, firmado.xml);
    if (!r.ok) {
      const mensaje = r.sunat_descripcion ?? "SUNAT no respondió";
      await rpc(admin, "sunat_falla", { p_id: id, p_mensaje: mensaje });
      return { estado: "emitido", codigo: r.sunat_codigo, mensaje };
    }
    const base = `${tienda}/${cred.entorno}/${doc.nombre}`;
    const xml = await guardar(admin, `${base}.xml`, new TextEncoder().encode(firmado.xml), "application/xml");
    const cdr = r.cdr_base64 ? await guardar(admin, `${base}-CDR.zip`, desdeB64(r.cdr_base64), "application/zip") : null;
    await rpc(admin, "sunat_resultado", {
      p_id: id, r: { estado: r.estado, codigo: r.sunat_codigo, descripcion: r.sunat_descripcion, observaciones: r.notas?.join(". ") || null, hash: firmado.hash, xml_path: xml, cdr_path: cdr },
    });
    return { estado: r.estado, codigo: r.sunat_codigo, mensaje: r.sunat_descripcion };
  } catch (e) {
    await admin.rpc("sunat_falla", { p_id: id, p_mensaje: texto(e) });
    return { estado: "emitido", mensaje: texto(e) };
  }
}

/** Envía la baja preparada en Postgres: factura = RA, boleta = RC con estado 3. Devuelve el ticket. */
export async function enviarBaja(admin: Base, p: J): Promise<Resultado & { lote_id: string }> {
  const lote = String(p.lote_id);
  const cerrar = (ticket: string | null, xml: string | null, error: string | null) =>
    rpc(admin, "sunat_lote_ticket", { p_lote: lote, p_ticket: ticket, p_xml_path: xml, p_error: error });
  try {
    const emisor = { ...(p.emisor as J) };
    const cred = await credencial(admin, String(p.tienda_id), p.entorno, emisor);
    const doc = p.tipo === "RA" ? bajaUbl(p.baja as J, emisor) : resumenUbl(p.resumen as J, emisor);
    const firmado = await firmar(doc.xml, doc.ns, { pem: cred.pem });
    const r = await enviarLote(cred.entorno, cred.sol, doc.nombre, firmado.xml);
    if (!r.ok || !r.ticket) {
      const mensaje = r.sunat_descripcion ?? "SUNAT no recibió la baja";
      await cerrar(null, null, mensaje);
      return { lote_id: lote, estado: "error", mensaje };
    }
    const xml = await guardar(admin, `${p.tienda_id}/${cred.entorno}/${doc.nombre}.xml`, new TextEncoder().encode(firmado.xml), "application/xml");
    await cerrar(r.ticket, xml, null);
    return { lote_id: lote, estado: "enviado", mensaje: "SUNAT recibió la baja. La respuesta llega en unos minutos." };
  } catch (e) {
    await cerrar(null, null, texto(e)).catch(() => {});
    return { lote_id: lote, estado: "error", mensaje: texto(e) };
  }
}

export async function consultarBaja(admin: Base, lote: string): Promise<Resultado> {
  const p = await rpc(admin, "sunat_lote_datos", { p_lote: lote }) as J | null;
  if (!p) return { estado: "cerrado", mensaje: "La baja ya tiene respuesta" };
  const emisor = { ...(p.emisor as J) };
  const cred = await credencial(admin, String(p.tienda_id), p.entorno, emisor);
  const r = await consultarTicket(cred.entorno, cred.sol, String(p.ticket));
  if (!r.ok || r.estado === "en_proceso") {
    await rpc(admin, "sunat_lote_resultado", { p_lote: lote, r: { estado: "en_proceso" } });
    return { estado: "en_proceso", mensaje: r.sunat_descripcion ?? "SUNAT sigue procesando la baja" };
  }
  const cdr = r.cdr_base64 ? await guardar(admin, `${p.tienda_id}/${cred.entorno}/baja-${lote}-CDR.zip`, desdeB64(r.cdr_base64), "application/zip") : null;
  await rpc(admin, "sunat_lote_resultado", { p_lote: lote, r: { estado: r.estado, codigo: r.sunat_codigo, descripcion: r.sunat_descripcion, cdr_path: cdr } });
  return { estado: r.estado, codigo: r.sunat_codigo, mensaje: r.sunat_descripcion };
}

const espera = (ms: number) => new Promise((r) => setTimeout(r, ms));

/** Firma y envía una guía, y pregunta por su respuesta. En pruebas solo la firma: SUNAT no tiene dónde probarlas. */
export async function moverGuia(admin: Base, id: string, veces = 4, o: OpcionesGre = {}): Promise<Resultado> {
  const p = await rpc(admin, "guia_datos", { p_id: id }) as J | null;
  if (!p) return { estado: "error", mensaje: "La guía no existe" };
  let estado = String(p.estado);
  if (estado === "aceptado" || estado === "rechazado") return { estado };
  if (!await rpc(admin, "guia_reclamar", { p_id: id })) return { estado, mensaje: "La guía ya se está enviando. Mira su estado en un momento." };
  const anotar = (r: J) => rpc(admin, "guia_anotar", { p_id: id, r });
  try {
    const emisor = { ...(p.emisor as J) }, tienda = String(p.tienda_id), cred = await credencial(admin, tienda, p.entorno, emisor);
    let ticket = p.ticket as string | null;
    if (estado !== "enviado") {
      const doc = guiaUbl(p.guia as J, emisor, p.comprobante as J | null), firmado = await firmar(doc.xml, doc.ns, { pem: cred.pem });
      const xml = await guardar(admin, `${tienda}/${cred.entorno}/${doc.nombre}.xml`, new TextEncoder().encode(firmado.xml), "application/xml");
      if (cred.entorno === "beta") {
        const descripcion = "Guía de práctica, sin valor. SUNAT no tiene servidor de pruebas para guías, así que no se envió.";
        await anotar({ estado: "prueba", hash: firmado.hash, xml_path: xml, descripcion });
        return { estado: "prueba", mensaje: descripcion };
      }
      if (!cred.gre) throw new ErrorGre("Falta la credencial de guías de SUNAT. Cárgala en Ajustes, Facturación SUNAT.", true);
      ticket = await enviarGuia(cred.sol, cred.gre, doc.nombre, firmado.xml, o);
      estado = "enviado";
      // Se anota ya: si algo falla después, no se manda otra vez.
      await anotar({ estado, ticket, hash: firmado.hash, xml_path: xml });
      await espera(1500);
    }
    if (!cred.gre || !ticket) throw new ErrorGre("Falta la credencial de guías de SUNAT. Cárgala en Ajustes, Facturación SUNAT.", true);
    for (let i = 0; i < veces; i++) {
      const r = await consultarGuia(cred.sol, cred.gre, ticket, o);
      if (r.estado !== "en_proceso") {
        const cdr = r.cdr ? await guardar(admin, `${tienda}/${cred.entorno}/guia-${id}-CDR.zip`, r.cdr, "application/zip") : null;
        await anotar({ estado: r.estado, codigo: r.codigo, descripcion: r.descripcion, cdr_path: cdr, enlace: r.enlace });
        return { estado: r.estado, codigo: r.codigo, mensaje: r.descripcion };
      }
      if (i < veces - 1) await espera(2500);
    }
    await anotar({ estado: "enviado", descripcion: "SUNAT la está revisando" });
    return { estado: "enviado", mensaje: "SUNAT la recibió y la está revisando. La respuesta llega en unos minutos." };
  } catch (e) {
    await anotar({ estado, error: texto(e) }).catch(() => {});
    return { estado, mensaje: texto(e) };
  }
}
