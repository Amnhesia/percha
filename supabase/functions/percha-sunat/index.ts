// Facturación electrónica. POST { accion, ... }
//   enviar      { comprobante_id }               firma y envía ahora (botón, y justo después de vender)
//   baja        { comprobante_id, motivo }       da de baja una factura o boleta aceptada
//   estado      { lote_id }                      pregunta por la respuesta de una baja
//   certificado { tienda_id, pfx_base64?, pfx_clave?, sol_usuario, sol_clave? }
//   guia        { guia_id }                      firma y envía una guía de remisión, o pregunta por su respuesta
//   gre         { tienda_id, id, clave }         credencial de la API de guías; se prueba antes de guardarla
//   cola        {}                               la llama la tarea programada cada 2 minutos; no recibe datos
import { clienteServicio, clienteUsuario, ErrorApi, json, servir, texto, URL_BASE, uuid } from "../_shared/base.ts";
import { credencial } from "../_shared/sunat/credenciales.ts";
import { ErrorGre, tokenGre } from "../_shared/sunat/guia.ts";
import { consultarBaja, enviar, enviarBaja, moverGuia } from "../_shared/sunat/envio.ts";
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
    const p = data as { comprobantes: string[]; lotes: string[]; guias?: string[] };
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
    for (const id of p.guias ?? []) {
      if (Date.now() - inicio > 90_000) break;
      await moverGuia(admin, id, 1).catch((e) => console.error("guia", texto(e)));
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

  if (c.accion === "guia") {
    const id = uuid(c.guia_id, "la guía");
    const { data } = await db.from("guias").select("id").eq("id", id).maybeSingle();
    if (!data) throw new ErrorApi(404, "La guía no existe");
    await admin.rpc("sunat_registrar_url", { p_url: URL_BASE });
    return json(await moverGuia(admin, id));
  }

  if (c.accion === "gre") {
    const tienda = uuid(c.tienda_id, "la tienda"), id = String(c.id ?? "").trim(), clave = String(c.clave ?? "").trim();
    const { data: puede } = await db.rpc("puedo_configurar_sunat", { p_tienda: tienda });
    if (puede !== true) throw new ErrorApi(403, "Registra el RUC de la tienda y entra como dueño o administrador");
    if (!/^[0-9a-f-]{36}$/i.test(id) || clave.length < 10 || clave.length > 200) throw new ErrorApi(422, "Copia el id y la clave tal como los da SUNAT");
    const { data: t } = await admin.from("tiendas").select("ruc").eq("id", tienda).single();
    const cred = await credencial(admin, tienda, "produccion", { ruc: t!.ruc }).catch(() => { throw new ErrorApi(422, "Primero carga el certificado digital y la clave SOL"); });
    try { await tokenGre(cred.sol, { id, clave }); } catch (e) { throw new ErrorApi(e instanceof ErrorGre && e.definitivo ? 422 : 502, texto(e)); }
    const { error } = await admin.rpc("gre_guardar", { p_tienda: tienda, p_id: id, p_clave: clave });
    if (error) throw new ErrorApi(422, error.message);
    return json({ ok: true });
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
