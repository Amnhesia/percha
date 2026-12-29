// Copia la lista de agencias de Shalom. La llama la tarea diaria, y la gestión al activar los envíos por Shalom.
// No recibe datos ni devuelve nada privado; la base decide si ya toca leer.
import { clienteServicio, ErrorApi, json, servir } from "../_shared/base.ts";
import { leerAgencias } from "../_shared/envios/shalom.ts";

servir(async (req) => {
  if (req.method !== "POST") throw new ErrorApi(405, "Método no permitido");
  const db = clienteServicio(), { data: t, error } = await db.rpc("agencias_turno");
  if (error) throw new Error(error.message);
  if (!t.turno) return json({ omitido: true });
  const r = await leerAgencias(fetch, t.version), g = await db.rpc("agencias_guardar", { p_version: r?.version ?? null, p_lista: r?.lista ?? null });
  if (g.error) throw new Error(g.error.message);
  return json({ agencias: g.data });
});
