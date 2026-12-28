// Facturación electrónica. POST { accion, ... }
//   enviar      { comprobante_id }               firma y envía ahora (botón, y justo después de vender)
//   baja        { comprobante_id, motivo }       da de baja una factura o boleta aceptada
//   estado      { lote_id }                      pregunta por la respuesta de una baja
//   certificado { tienda_id, pfx_base64?, pfx_clave?, sol_usuario, sol_clave? }
//   cola        {}                               la llama la tarea programada cada 2 minutos; no recibe datos
import { clienteServicio, clienteUsuario, ErrorApi, json, servir, texto, URL_BASE, uuid } from "../_shared/base.ts";
import { consultarBaja, enviar, enviarBaja } from "../_shared/sunat/envio.ts";
import { type CertificadoPfx, leerPfx } from "../_shared/sunat/pfx.ts";
import { consejoSunat, consultarTicket } from "../_shared/sunat/soap.ts";

servir(async (req, c) => {
  if (req.method !== "POST") throw new ErrorApi(405, "Método no permitido");
  const admin = clienteServicio();

  if (c.accion === "cola") {
    const { data: turno } = await admin.rpc("sunat_turno");
    if (!turno) return json({ omitido: true });
    const inicio = Date.now();
    const { data } = await admin.rpc("sunat_pendientes");
    const p = data as { comprobantes: string[]; lotes: string[] };
    let enviados = 0;
    for (const id of p.comprobantes) {
      if (Date.now() - inicio > 85_000) break;
      const { data: payload, error } = await admin.rpc("sunat_preparar_servicio", { p_id: id });
      if (error) { await admin.rpc("sunat_falla", { p_id: id, p_mensaje: error.message }); continue; }
      const r = await enviar(admin, id, payload);
      if (r.estado === "aceptado" || r.estado === "rechazado") enviados++;
    }
    for (const id of p.lotes) {
      if (Date.now() - inicio > 60_000) break;       // la consulta de una baja puede tardar más de un minuto
      await consultarBaja(admin, id).catch((e) => console.error("baja", texto(e)));
    }
    return json({ enviados });
  }

  const { db } = await clienteUsuario(req);

  if (c.accion === "enviar") {
    const id = uuid(c.comprobante_id, "el comprobante");
    const { data, error } = await db.rpc("sunat_preparar", { p_id: id });
    if (error) throw new ErrorApi(409, error.message);
    await admin.rpc("sunat_registrar_url", { p_url: URL_BASE });
    return json(await enviar(admin, id, data));
  }

  if (c.accion === "baja") {
    const { data, error } = await db.rpc("sunat_preparar_baja", { p_comprobante: uuid(c.comprobante_id, "el comprobante"), p_motivo: c.motivo ?? "" });
    if (error) throw new ErrorApi(409, error.message);
    return json(await enviarBaja(admin, data));
  }

  if (c.accion === "estado") {
    const id = uuid(c.lote_id, "la baja");
    const { data } = await db.from("sunat_lotes").select("id").eq("id", id).maybeSingle();
    if (!data) throw new ErrorApi(404, "La baja no existe");
    return json(await consultarBaja(admin, id));
  }

  if (c.accion === "certificado") {
    const tienda = uuid(c.tienda_id, "la tienda");
    const { data: puede } = await db.rpc("puedo_configurar_sunat", { p_tienda: tienda });
    if (puede !== true) throw new ErrorApi(403, "Registra el RUC de la tienda y entra como dueño o administrador");
    const { data: t } = await admin.from("tiendas").select("ruc").eq("id", tienda).single();
    const ruc = String(t!.ruc);
    const usuario = String(c.sol_usuario ?? "").trim().toUpperCase();
    if (!/^[A-Z0-9]{3,20}$/.test(usuario)) throw new ErrorApi(422, "Escribe solo el usuario SOL secundario, sin el RUC delante");
    let cert: CertificadoPfx | null = null;
    if (c.pfx_base64) {
      if (String(c.pfx_base64).length > 200_000) throw new ErrorApi(413, "El archivo es demasiado grande para ser un certificado");
      try { cert = leerPfx(String(c.pfx_base64), String(c.pfx_clave ?? "")); } catch (e) { throw new ErrorApi(422, texto(e)); }
      if (cert.meta.ruc && cert.meta.ruc !== ruc) throw new ErrorApi(422, `El certificado es del RUC ${cert.meta.ruc} y la tienda tiene el ${ruc}`);
      if (cert.meta.vence && cert.meta.vence < new Date().toISOString().slice(0, 10)) throw new ErrorApi(422, `El certificado venció el ${cert.meta.vence}`);
    }
    // Se prueba el usuario SOL preguntando por un ticket que no existe: no emite nada.
    let aviso: string | null = null;
    const clave = c.sol_clave ? String(c.sol_clave) : null;
    if (clave) {
      const r = await consultarTicket("produccion", { ruc, usuario, clave }, "0000000000000");
      const cod = Number(r.sunat_codigo);
      if ([102, 103, 104, 105, 106, 107, 108, 112].includes(cod)) throw new ErrorApi(422, `SUNAT no aceptó el usuario o la clave SOL. ${r.sunat_descripcion ?? ""}`);
      if (cod === 111 || cod === 113) aviso = consejoSunat(cod);
    }
    const { error } = await admin.rpc("sunat_guardar_credenciales", { p_tienda: tienda, p_pem: cert?.pem ?? null, p_usuario: usuario, p_clave: clave, p_meta: cert?.meta ?? {} });
    if (error) throw new ErrorApi(422, error.message);
    return json({ ok: true, aviso });
  }
  throw new ErrorApi(400, "Acción no reconocida");
});
