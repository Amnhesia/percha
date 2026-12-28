// Descarga del XML firmado o del CDR con el enlace secreto del comprobante: GET ?token=...&tipo=xml|cdr
import { CABECERAS, clienteServicio, ErrorApi, servir } from "../_shared/base.ts";

servir(async (req) => {
  const q = new URL(req.url).searchParams;
  const token = q.get("token") ?? "", tipo = q.get("tipo") === "cdr" ? "cdr" : "xml";
  if (!/^[0-9a-f]{64}$/.test(token)) throw new ErrorApi(400, "Enlace no válido");
  const admin = clienteServicio();
  const { data } = await admin.rpc("archivo_comprobante", { p_token: token });
  const ruta = data?.[tipo] as string | undefined;
  if (!ruta) throw new ErrorApi(404, tipo === "cdr" ? "SUNAT todavía no entrega la constancia" : "El XML todavía no está listo");
  const { data: archivo, error } = await admin.storage.from("percha-comprobantes").download(ruta);
  if (error || !archivo) throw new ErrorApi(404, "El archivo no está disponible");
  return new Response(archivo, {
    headers: { ...CABECERAS, "Content-Type": tipo === "cdr" ? "application/zip" : "application/xml", "Content-Disposition": `attachment; filename="${ruta.split("/").pop()}"` },
  });
});
