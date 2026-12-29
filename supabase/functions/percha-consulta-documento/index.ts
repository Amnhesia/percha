// Completa los datos de un cliente: POST { tienda_id, tipo: "dni" | "ruc", numero }
//   RUC: clientes de la tienda → padrón de SUNAT.
//   DNI: clientes de la tienda → datos.org.pe → padrón de SUNAT (si la persona tiene RUC 10).
// Si nada responde, la aplicación deja escribir a mano. Sin tienda_id solo consulta la plataforma, al crear una tienda (RUC del negocio y DNI del dueño).
import { clienteServicio, clienteUsuario, ErrorApi, json, servir, uuid } from "../_shared/base.ts";
import { buscarDni } from "../_shared/documentos/dni.ts";
import { buscarRuc, rucDeDni, rucValido } from "../_shared/documentos/padron.ts";

servir(async (req, c) => {
  if (req.method !== "POST") throw new ErrorApi(405, "Método no permitido");
  const { db, id: quien } = await clienteUsuario(req);
  const numero = String(c.numero ?? "").trim(), dni = c.tipo === "dni";
  if (dni ? !/^\d{8}$/.test(numero) : !rucValido(numero)) throw new ErrorApi(422, dni ? "El DNI tiene 8 dígitos" : "El RUC no es válido");

  if (c.tienda_id) {
    const tienda = uuid(c.tienda_id, "la tienda");
    const { data: t } = await db.from("tiendas").select("activa").eq("id", tienda).maybeSingle();
    if (!t) throw new ErrorApi(403, "No tienes acceso a esta tienda");
    if (!t.activa) throw new ErrorApi(403, "La tienda está suspendida");
    const { data: propio } = await db.from("clientes").select("nombre, direccion, telefono, correo").eq("tienda_id", tienda).eq("tipo_doc", dni ? "1" : "6").eq("num_doc", numero).maybeSingle();
    if (propio) return json({ fuente: "clientes", ...propio });
  } else {
    const { data: p } = await db.from("plataforma_admins").select("user_id").eq("user_id", quien).maybeSingle();
    if (!p) throw new ErrorApi(403, "Indica la tienda");
  }

  // El padrón se pide a la vez: si datos.org.pe no contesta, la respuesta de respaldo ya está lista.
  const padron = buscarRuc(dni ? rucDeDni(numero) : numero);
  if (dni) {
    const admin = clienteServicio();
    const nombre = await buscarDni(numero, {
      pedir: async () => { const { data, error } = await admin.rpc("consulta_dni_turno"); return error ? null : Number(data); },
      pausar: async (s) => { await admin.rpc("consulta_dni_pausa", { p_segundos: s }); },
    });
    if (nombre) return json({ fuente: "dni", nombre });
  }

  const r = await padron;
  if (r.estado !== "encontrado") {
    const cayo = r.estado === "no_responde";
    return json({ fuente: null, reintentar: cayo || dni, mensaje: dni ? "No se encontró ese DNI. Escribe el nombre a mano" : cayo ? "La consulta de RUC no responde ahora. Escribe los datos a mano" : "El RUC no figura en el padrón de SUNAT" });
  }
  const p = r.datos;
  // De una persona solo interesa el nombre: su RUC 10 no trae domicilio y no es lo que se preguntó.
  if (dni) return json({ fuente: "sunat", nombre: p.nombre });
  let distrito: string | null = null;
  if (p.ubigeo) {
    const { data: u } = await db.from("ubigeos").select("distrito, provincia, departamento").eq("codigo", p.ubigeo).maybeSingle();
    if (u) distrito = `${u.distrito}, ${u.provincia}, ${u.departamento}`;
  }
  const direccion = p.direccion ? [p.direccion, distrito].filter(Boolean).join(", ") : null;
  return json({ fuente: "sunat", nombre: p.nombre, direccion, calle: p.direccion, ubigeo: p.ubigeo, estado: p.estado, condicion: p.condicion });
});
