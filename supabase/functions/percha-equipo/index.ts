// Accesos (correo y contraseña). Nadie se registra solo.
//   crear_tienda  { nombre, slug, ruc? | dni? (personal, sin RUC), razon_social?, nombre_dueno, correo, clave, contacto?, contrato_hasta?, ejemplo? }   solo la plataforma
//   crear_miembro { tienda_id, nombre, correo, clave, rol }                                                                 dueño o administrador
//   cambiar_clave { tienda_id, user_id, clave }                                                                             dueño/administrador, o la plataforma
import type { Base } from "../_shared/base.ts";
import { clienteServicio, clienteUsuario, ErrorApi, json, servir, uuid } from "../_shared/base.ts";

function correo(v: unknown): string {
  const s = String(v ?? "").trim().toLowerCase();
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(s)) throw new ErrorApi(422, "Revisa el correo");
  return s;
}
function clave(v: unknown): string {
  if (typeof v !== "string" || v.length < 8) throw new ErrorApi(422, "La contraseña debe tener al menos 8 caracteres");
  return v;
}
/** Crea el usuario. Si el correo ya existe devuelve null: nunca se toca la contraseña de otra persona. */
async function crearUsuario(admin: Base, email: string, password: string, nombre: string): Promise<string | null> {
  const { data, error } = await admin.auth.admin.createUser({ email, password, email_confirm: true, user_metadata: { nombre }, app_metadata: { origen: "percha" } });
  if (!error) return data.user.id;
  if (/already|registered|exists/i.test(error.message)) return null;
  throw new ErrorApi(422, `No se pudo crear el acceso: ${error.message}`);
}

servir(async (req, c) => {
  if (req.method !== "POST") throw new ErrorApi(405, "Método no permitido");
  const { db, id: quien } = await clienteUsuario(req);
  const admin = clienteServicio();
  const { data: plataforma } = await admin.from("plataforma_admins").select("user_id").eq("user_id", quien).maybeSingle();

  if (c.accion === "crear_tienda") {
    if (!plataforma) throw new ErrorApi(403, "Solo la administración de la plataforma crea tiendas");
    const email = correo(c.correo);
    if (String(c.nombre ?? "").trim().length < 2) throw new ErrorApi(422, "Escribe el nombre de la tienda");
    const user = await crearUsuario(admin, email, clave(c.clave), String(c.nombre_dueno ?? ""));
    if (!user) throw new ErrorApi(409, "Ese correo ya tiene un acceso. Usa otro correo para esta tienda");
    const { data, error } = await admin.rpc("crear_tienda", { p_user: user, p_datos: { ...c, correo: email, clave: undefined } });
    if (error) {
      await admin.auth.admin.deleteUser(user);         // no dejar un acceso sin tienda
      throw new ErrorApi(422, error.message);
    }
    return json({ tienda_id: data });
  }

  const tienda = uuid(c.tienda_id, "la tienda");
  const { data: yo } = await db.from("miembros").select("rol, activo").eq("tienda_id", tienda).eq("user_id", quien).maybeSingle();
  const esAdmin = !!plataforma || (!!yo?.activo && yo.rol !== "vendedor");
  if (!esAdmin) throw new ErrorApi(403, "Solo el dueño o un administrador maneja los accesos");

  if (c.accion === "crear_miembro") {
    const { data: t } = await admin.from("tiendas").select("activa").eq("id", tienda).single();
    if (!t?.activa) throw new ErrorApi(403, "La tienda está suspendida");
    const email = correo(c.correo), nombre = String(c.nombre ?? "").trim();
    if (nombre.length < 2) throw new ErrorApi(422, "Escribe el nombre de la persona");
    const user = await crearUsuario(admin, email, clave(c.clave), nombre);
    if (!user) throw new ErrorApi(409, "Ese correo ya tiene un acceso. Usa otro correo");
    const { error } = await admin.rpc("agregar_miembro", { p_tienda: tienda, p_user: user, p_nombre: nombre, p_correo: email, p_rol: c.rol });
    if (error) { await admin.auth.admin.deleteUser(user); throw new ErrorApi(422, error.message); }
    return json({ user_id: user });
  }

  if (c.accion === "cambiar_clave") {
    const user = uuid(c.user_id, "la persona");
    const { data: m } = await admin.from("miembros").select("rol").eq("tienda_id", tienda).eq("user_id", user).maybeSingle();
    if (!m) throw new ErrorApi(404, "La persona no está en el equipo");
    if (m.rol === "dueno" && !plataforma && user !== quien) throw new ErrorApi(403, "La contraseña del dueño la cambia él mismo o la plataforma");
    const { count } = await admin.from("miembros").select("*", { count: "exact", head: true }).eq("user_id", user);
    if ((count ?? 0) > 1 && !plataforma && user !== quien) throw new ErrorApi(403, "Esa persona trabaja en otra tienda: debe cambiar su contraseña ella misma");
    // Las cuentas se comparten con ROM Systems: desde Percha solo se cambia la contraseña de las que nacieron en Percha.
    const { data: cuenta } = await admin.auth.admin.getUserById(user);
    if (cuenta?.user?.app_metadata?.origen !== "percha" && user !== quien) throw new ErrorApi(403, "Esa cuenta no se creó aquí: debe cambiar su contraseña ella misma");
    const { error } = await admin.auth.admin.updateUserById(user, { password: clave(c.clave) });
    if (error) throw new ErrorApi(422, error.message);
    return json({ ok: true });
  }
  throw new ErrorApi(400, "Acción no reconocida");
});
