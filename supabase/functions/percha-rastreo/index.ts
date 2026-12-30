// Los envíos por Shalom: el correo de «ya llegó» y, si la tienda conectó su cuenta, el rastreo de 17TRACK.
// El rastreo gratuito no pasa por aquí: lo manda Percha Cobros a percha.telefono_avisos.
//   conectar { tienda_id, llave }   dueño o administrador
//   revisar  { tienda_id }          el equipo, al anotar un envío
//   cola                            la tarea de cada media hora. No recibe datos ni devuelve nada privado: la base decide a quién le toca.
import { clienteServicio, clienteUsuario, ErrorApi, json, servir, texto, uuid } from "../_shared/base.ts";
import { enviarCorreo, hayCorreo } from "../_shared/correo.ts";
import { type Dep, ErrorRastreo, type Pendiente, restantes, revisar } from "../_shared/envios/rastreo.ts";

const TIENDA = (Deno.env.get("PERCHA_TIENDA_URL") ?? "https://amnhesia.github.io/percha/tienda/").replace(/\/?$/, "/");
const escapar = (s: string) => s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]!);

// deno-lint-ignore no-explicit-any
async function avisar(x: any) {
  const enlace = `${TIENDA}#/${x.slug}/pedido/${x.token}`, lineas = [`Hola, ${x.nombre}.`, `Tu pedido N.° ${x.numero} de ${x.tienda} ya está en la agencia ${x.agencia} de Shalom.`, x.direccion ?? "", "Quien recoge debe llevar su documento original. Hazlo dentro de 48 horas: después Shalom cobra por guardarlo.",
    x.pagado ? "Tu clave de recojo está en la página de tu pedido:" : "Cuando completes tu pago verás tu clave de recojo en la página de tu pedido:"].filter(Boolean);
  await enviarCorreo(x.correo, `Tu pedido de ${x.tienda} ya llegó a la agencia`, `${lineas.join("\n\n")}\n${enlace}`,
    `<div style="font:16px/1.6 Arial,sans-serif;color:#16211e;max-width:480px">${lineas.map((l) => `<p>${escapar(l)}</p>`).join("")}<p><a href="${escapar(enlace)}">Ver mi pedido</a></p></div>`);
}

servir(async (req, c) => {
  if (req.method !== "POST") throw new ErrorApi(405, "Método no permitido");
  const admin = clienteServicio(), dep: Dep = { red: fetch, rpc: (f, a) => admin.rpc(f, a) };
  let tienda: string | null = null;
  if (c.accion !== "cola") {
    const { db, id } = await clienteUsuario(req); tienda = uuid(c.tienda_id, "la tienda");
    const [{ data: yo }, { data: plataforma }] = await Promise.all([db.from("miembros").select("rol, activo").eq("tienda_id", tienda).eq("user_id", id).maybeSingle(), admin.from("plataforma_admins").select("user_id").eq("user_id", id).maybeSingle()]);
    if (!plataforma && !yo?.activo) throw new ErrorApi(403, "No tienes acceso a esta tienda");
    if (c.accion === "conectar") {
      if (!plataforma && yo?.rol === "vendedor") throw new ErrorApi(403, "Solo el dueño o un administrador conecta el rastreo");
      const llave = String(c.llave ?? "").trim(); if (!/^[A-Za-z0-9-]{16,80}$/.test(llave)) throw new ErrorApi(422, "Revisa la llave: son solo letras y números");
      let quedan: number | null; try { quedan = await restantes(fetch, llave); } catch (e) { if (e instanceof ErrorRastreo) throw new ErrorApi(e.status, e.status === 422 ? e.message : `${e.message}. Intenta en unos minutos`); throw e; }
      const { error } = await admin.rpc("rastreo_conectar", { p_tienda: tienda, p_llave: llave, p_restantes: quedan }); if (error) throw new Error(error.message);
    } else if (c.accion !== "revisar") throw new ErrorApi(400, "Acción no válida");
  }
  const { data, error } = await admin.rpc("rastreo_turno", { p_tienda: tienda }); if (error) throw new Error(error.message);
  const l = data as { tienda: string; llave: string; pedidos: Pendiente[] }[];
  // Una tienda con problemas no detiene a las demás.
  const resultados = await Promise.allSettled(l.map((t) => revisar(dep, t)));
  const fallos = resultados.filter((r) => r.status === "rejected" || !r.value).length;
  if (fallos) console.error("No se pudo completar el rastreo de todas las tiendas");
  if (c.solo_rastreo !== true && hayCorreo()) {
    const r = await admin.rpc("llegadas_por_avisar"); if (r.error) throw new Error(r.error.message);
    await Promise.all((r.data as Record<string, unknown>[]).map((x) => avisar(x).catch((e) => console.error("correo", texto(e)))));
  }
  return json(c.solo_rastreo === true ? { revisadas: l.length, fallos } : { revisadas: l.length });
});
