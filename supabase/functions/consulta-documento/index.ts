// Completa el nombre de un cliente: POST { tienda_id, tipo: "dni" | "ruc", numero }
// Orden: clientes de la tienda → padrón de SUNAT. Un DNI solo figura en el padrón si la persona tiene RUC 10;
// si no aparece, la app deja escribir el nombre a mano.
import { clienteUsuario, ErrorApi, json, servir, uuid } from "../_shared/base.ts";
import { buscarRuc, rucDeDni, rucValido } from "../_shared/padron.ts";

servir(async (req, c) => {
  if (req.method !== "POST") throw new ErrorApi(405, "Método no permitido");
  const { db } = await clienteUsuario(req);
  const tienda = uuid(c.tienda_id, "la tienda"), numero = String(c.numero ?? "").trim(), dni = c.tipo === "dni";
  if (dni ? !/^\d{8}$/.test(numero) : !rucValido(numero)) throw new ErrorApi(422, dni ? "El DNI tiene 8 dígitos" : "El RUC no es válido");
  const { data: t } = await db.from("tiendas").select("id").eq("id", tienda).maybeSingle();
  if (!t) throw new ErrorApi(403, "No tienes acceso a esta tienda");

  const { data: propio } = await db.from("clientes").select("nombre, direccion, telefono, correo").eq("tienda_id", tienda).eq("tipo_doc", dni ? "1" : "6").eq("num_doc", numero).maybeSingle();
  if (propio) return json({ fuente: "clientes", ...propio });
  try {
    const p = await buscarRuc(dni ? rucDeDni(numero) : numero);
    if (!p) return json({ fuente: null, mensaje: dni ? "Escribe el nombre a mano" : "El RUC no figura en el padrón de SUNAT" });
    let distrito: string | null = null;
    if (p.ubigeo) {
      const { data: u } = await db.from("ubigeos").select("distrito, provincia, departamento").eq("codigo", p.ubigeo).maybeSingle();
      if (u) distrito = `${u.distrito}, ${u.provincia}, ${u.departamento}`;
    }
    const direccion = p.direccion ? [p.direccion, distrito].filter(Boolean).join(", ") : null;
    return json({ fuente: "sunat", nombre: p.nombre, direccion, calle: p.direccion, ubigeo: p.ubigeo, estado: p.estado, condicion: p.condicion });
  } catch (e) {
    console.error("padron", e);
    return json({ fuente: null, mensaje: "La consulta no responde ahora. Escribe el nombre a mano" });
  }
});
