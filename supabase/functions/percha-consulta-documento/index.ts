// Completa los datos de un cliente.
//   Gestión, con sesión: { tienda_id, tipo: "dni" | "ruc", numero }. Sin tienda_id solo consulta la plataforma, al crear una tienda.
//   Web de la tienda, sin sesión y con tope: { web: "retama", tipo, numero }.
//   Pedido con factura, sin sesión: { pedido: token }. Anota en el pedido la razón social que tiene SUNAT; con esa sale la factura.
//   RUC: clientes de la tienda → padrón de SUNAT.
//   DNI: clientes de la tienda → datos.org.pe → padrón de SUNAT (si la persona tiene RUC 10).
// Si nada responde, la aplicación deja escribir a mano. La web nunca mira los clientes de la tienda: cualquiera podría ver sus datos.
import { type Base, clienteServicio, clienteUsuario, ErrorApi, json, servir, uuid } from "../_shared/base.ts";
import { buscarDni } from "../_shared/documentos/dni.ts";
import { buscarRuc, type Contribuyente, rucDeDni, rucValido } from "../_shared/documentos/padron.ts";

/** Reconoce al mismo visitante durante el día, sin guardar su dirección. */
async function huella(req: Request): Promise<string> {
  const ip = req.headers.get("cf-connecting-ip") ?? req.headers.get("x-forwarded-for")?.split(",")[0].trim() ?? "";
  const t = new TextEncoder(), llave = await crypto.subtle.importKey("raw", t.encode(Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const b = new Uint8Array(await crypto.subtle.sign("HMAC", llave, t.encode(`${new Date().toISOString().slice(0, 10)} ${ip}`)));
  return [...b.slice(0, 16)].map((x) => x.toString(16).padStart(2, "0")).join("");
}

/** "Jr. Gamarra 740, La Victoria, Lima, Lima", como va en la factura. */
async function domicilio(db: Base, p: Contribuyente): Promise<{ direccion: string | null; distrito: string | null }> {
  const { data: u } = p.ubigeo ? await db.from("ubigeos").select("distrito, provincia, departamento").eq("codigo", p.ubigeo).maybeSingle() : { data: null };
  return { direccion: p.direccion ? [p.direccion, u && `${u.distrito}, ${u.provincia}, ${u.departamento}`].filter(Boolean).join(", ") : null, distrito: u?.distrito ?? null };
}

/** Se consulta una sola vez por pedido, y solo su propio RUC: quien tiene el enlace no puede preguntar por otro. */
async function revisarPedido(token: string) {
  if (!/^[0-9a-f]{64}$/.test(token)) throw new ErrorApi(400, "Pedido no válido");
  const db = clienteServicio();
  const { data: v } = await db.from("pedidos").select("id, num_doc").eq("token", token).eq("tipo_doc", "6").is("ruc_existe", null).is("comprobante_id", null).maybeSingle();
  if (!v) return { listo: true };
  const r = await buscarRuc(v.num_doc);
  if (r.estado === "no_responde") return { listo: false };
  const datos = r.estado === "encontrado" ? { ruc_existe: true, razon_social: r.datos.nombre.slice(0, 200), direccion_fiscal: (await domicilio(db, r.datos)).direccion?.slice(0, 250) ?? null } : { ruc_existe: false };
  const { error } = await db.from("pedidos").update(datos).eq("id", v.id).is("comprobante_id", null);
  if (error) throw new Error(error.message);
  return { listo: true };
}

servir(async (req, c) => {
  if (req.method !== "POST") throw new ErrorApi(405, "Método no permitido");
  if (c.pedido !== undefined) return json(await revisarPedido(String(c.pedido)));
  const web = c.web === undefined ? null : String(c.web), sesion = web === null ? await clienteUsuario(req) : null;
  const numero = String(c.numero ?? "").trim(), dni = c.tipo === "dni";
  if (dni ? !/^\d{8}$/.test(numero) : !rucValido(numero)) throw new ErrorApi(422, dni ? "El DNI tiene 8 dígitos" : "El RUC no es válido");

  let db: Base, soloPadron = false;
  if (!sesion) {
    db = clienteServicio();
    const { data: turno, error } = await db.rpc("consulta_web_turno", { p_clave: web, p_quien: await huella(req), p_dni: dni });
    if (error) throw new Error(error.message);
    if (turno === "cerrada") throw new ErrorApi(404, "La tienda no está disponible");
    if (turno === "espera") return json({ fuente: null, mensaje: "Escribe tus datos a mano" });
    soloPadron = turno === "padron";
  } else {
    db = sesion.db;
    if (c.tienda_id) {
      const tienda = uuid(c.tienda_id, "la tienda");
      const { data: t } = await db.from("tiendas").select("activa").eq("id", tienda).maybeSingle();
      if (!t) throw new ErrorApi(403, "No tienes acceso a esta tienda");
      if (!t.activa) throw new ErrorApi(403, "La tienda está suspendida");
      const { data: propio } = await db.from("clientes").select("nombre, direccion, telefono, correo").eq("tienda_id", tienda).eq("tipo_doc", dni ? "1" : "6").eq("num_doc", numero).maybeSingle();
      if (propio) return json({ fuente: "clientes", ...propio });
    } else {
      const { data: p } = await db.from("plataforma_admins").select("user_id").eq("user_id", sesion.id).maybeSingle();
      if (!p) throw new ErrorApi(403, "Indica la tienda");
    }
  }

  // El padrón se pide a la vez: si datos.org.pe no contesta, la respuesta de respaldo ya está lista.
  const padron = buscarRuc(dni ? rucDeDni(numero) : numero);
  if (dni && !soloPadron) {
    const admin = clienteServicio();
    const nombre = await buscarDni(numero, {
      pedir: async () => { const { data, error } = await admin.rpc("consulta_dni_turno"); return error ? null : Number(data); },
      pausar: async (s) => { await admin.rpc("consulta_dni_pausa", { p_segundos: s }); },
    }, { natural: web !== null });
    if (nombre) return json({ fuente: "dni", nombre });
  }

  const r = await padron;
  if (r.estado !== "encontrado") {
    const cayo = r.estado === "no_responde";
    return json({ fuente: null, reintentar: cayo || dni, ...(soloPadron && { ocupado: true }), mensaje: dni ? "No se encontró ese DNI. Escribe el nombre a mano" : cayo ? "La consulta de RUC no responde ahora. Escribe los datos a mano" : "El RUC no figura en el padrón de SUNAT" });
  }
  const p = r.datos;
  // De una persona solo interesa el nombre: su RUC 10 no trae domicilio y no es lo que se preguntó.
  if (dni) return json({ fuente: "sunat", nombre: p.nombre });
  const { direccion, distrito } = await domicilio(db, p);
  return json({ fuente: "sunat", nombre: p.nombre, direccion, calle: p.direccion, distrito, ubigeo: p.ubigeo, estado: p.estado, condicion: p.condicion });
});
