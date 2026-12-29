// Contraseña olvidada, sin sesión.
//   pedir   { correo }          manda un enlace de 30 minutos. Responde lo mismo exista o no la cuenta.
//   cambiar { token, clave }    el enlace sirve una sola vez
import { clienteServicio, ErrorApi, json, servir } from "../_shared/base.ts";
import { enviarCorreo, hayCorreo } from "../_shared/correo.ts";

// Fija en el servidor: si la mandara quien pide, podría llevar el enlace secreto a otra página.
const GESTION = (Deno.env.get("PERCHA_GESTION_URL") ?? "https://amnhesia.github.io/percha/gestion/").replace(/\/?$/, "/");
const escapar = (s: string) => s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]!);

servir(async (req, c) => {
  if (req.method !== "POST") throw new ErrorApi(405, "Método no permitido");
  const admin = clienteServicio();

  if (c.accion === "pedir") {
    const correo = String(c.correo ?? "").trim().toLowerCase();
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(correo)) throw new ErrorApi(422, "Revisa el correo");
    if (!hayCorreo()) return json({ enviado: false });
    const { data, error } = await admin.rpc("pedir_recuperacion", { p_correo: correo });
    if (error) throw new Error(error.message);
    if (data) {
      const enlace = `${GESTION}#/clave?t=${data.token}`, nombre = String(data.nombre).split(" ")[0];
      await enviarCorreo(correo, "Crea tu nueva contraseña de Percha", `Hola, ${nombre}.\n\nAbre este enlace para crear una contraseña nueva. Vale 30 minutos y una sola vez:\n${enlace}\n\nSi no lo pediste, ignora este correo: tu contraseña sigue igual.`,
        `<div style="font:16px/1.6 Arial,sans-serif;color:#16211e;max-width:480px"><p>Hola, ${escapar(nombre)}.</p><p>Crea una contraseña nueva con este botón. Vale 30 minutos y una sola vez.</p><p><a href="${escapar(enlace)}" style="display:inline-block;padding:13px 22px;background:#a3154c;color:#fff;border-radius:8px;text-decoration:none;font-weight:bold">Crear contraseña</a></p><p style="color:#5c6b65;font-size:14px">Si no lo pediste, ignora este correo: tu contraseña sigue igual.</p></div>`);
    }
    return json({ enviado: true });
  }

  if (c.accion === "cambiar") {
    if (typeof c.clave !== "string" || c.clave.length < 8 || c.clave.length > 72) throw new ErrorApi(422, "La contraseña debe tener entre 8 y 72 caracteres");
    const { data: user, error } = await admin.rpc("usar_recuperacion", { p_token: String(c.token ?? "") });
    if (error) throw new ErrorApi(422, error.message);
    const { error: e2 } = await admin.auth.admin.updateUserById(user, { password: c.clave });
    if (e2) throw new ErrorApi(422, "Esa contraseña es muy fácil de adivinar. Pide otro enlace y elige una distinta");
    return json({ listo: true });
  }
  throw new ErrorApi(400, "Acción no válida");
});
