// Correos de Percha. Dos secretos: PERCHA_CORREO_LLAVE (de Brevo, xkeysib-…, o de Resend, re_…) y PERCHA_CORREO_REMITENTE ("Percha <hola@tudominio.pe>").
// No usa el correo de Supabase Auth: esa configuración es de todo el proyecto y también la usa ROM Systems.
import { ErrorApi } from "./base.ts";

export const hayCorreo = () => !!Deno.env.get("PERCHA_CORREO_LLAVE") && !!Deno.env.get("PERCHA_CORREO_REMITENTE");

export async function enviarCorreo(para: string, asunto: string, texto: string, html: string, f: typeof fetch = fetch) {
  const llave = Deno.env.get("PERCHA_CORREO_LLAVE") ?? "", de = Deno.env.get("PERCHA_CORREO_REMITENTE") ?? "", m = /^\s*(.*?)\s*<([^>]+)>\s*$/.exec(de), nombre = m?.[1] || "Percha", correo = m?.[2] ?? de.trim();
  const [url, headers, cuerpo] = llave.startsWith("re_")
    ? ["https://api.resend.com/emails", { Authorization: `Bearer ${llave}` }, { from: `${nombre} <${correo}>`, to: [para], subject: asunto, text: texto, html }]
    : ["https://api.brevo.com/v3/smtp/email", { "api-key": llave }, { sender: { name: nombre, email: correo }, to: [{ email: para }], subject: asunto, textContent: texto, htmlContent: html }];
  const r = await f(url as string, { method: "POST", headers: { ...headers as Record<string, string>, "Content-Type": "application/json" }, body: JSON.stringify(cuerpo), signal: AbortSignal.timeout(15000) });
  if (!r.ok) { console.error("correo", r.status, (await r.text()).slice(0, 300)); throw new ErrorApi(502, "No se pudo enviar el correo. Intenta en unos minutos"); }
  await r.body?.cancel();
}
