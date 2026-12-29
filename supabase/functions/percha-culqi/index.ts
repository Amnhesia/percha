// Pago en línea con la cuenta de Culqi de cada tienda.
//   pagar    { token, tipo: tarjeta|yape, fuente | celular + codigo }    el cliente, sin sesión: vale el enlace secreto de su pedido
//   conectar { tienda_id, llave_publica, llave_secreta }                 dueño o administrador
//   ?accion=aviso                                                        Culqi (webhook)
import { clienteServicio, clienteUsuario, ErrorApi, json, servir, uuid } from "../_shared/base.ts";
import { aviso, conectar, type Dep, ErrorPago, pagar } from "../_shared/pagos/manejar.ts";

servir(async (req, c) => {
  if (req.method !== "POST") throw new ErrorApi(405, "Método no permitido");
  const admin = clienteServicio(), dep: Dep = { red: fetch, rpc: (f, a) => admin.rpc(f, a) }, accion = new URL(req.url).searchParams.get("accion") ?? c.accion;
  try {
    if (accion === "pagar") return json(await pagar(dep, c));
    if (accion === "aviso") return json(await aviso(dep, c));
    if (accion === "conectar") {
      const { db, id } = await clienteUsuario(req), tienda = uuid(c.tienda_id, "la tienda");
      const [{ data: yo }, { data: plataforma }] = await Promise.all([db.from("miembros").select("rol, activo").eq("tienda_id", tienda).eq("user_id", id).maybeSingle(), admin.from("plataforma_admins").select("user_id").eq("user_id", id).maybeSingle()]);
      if (!plataforma && !(yo?.activo && yo.rol !== "vendedor")) throw new ErrorApi(403, "Solo el dueño o un administrador conecta los pagos");
      return json(await conectar(dep, tienda, String(c.llave_publica ?? "").trim(), String(c.llave_secreta ?? "").trim()));
    }
  } catch (e) { if (e instanceof ErrorPago) throw new ErrorApi(e.status, e.message); throw e; }
  throw new ErrorApi(400, "Acción no válida");
});
