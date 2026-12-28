// Lo común de las funciones: CORS, errores y clientes de Supabase.
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2.45.4";

// Percha usa su propio esquema: el proyecto de Supabase se comparte con ROM Systems, que está en "public".
const db = { schema: "percha" as const };
// deno-lint-ignore no-explicit-any
export type Base = SupabaseClient<any, "percha", any>;

// Las funciones se identifican con el token de sesión (no con cookies), por eso se admite cualquier origen:
// cada tienda puede tener su propio dominio.
export const CABECERAS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};

export class ErrorApi extends Error {
  constructor(public status: number, mensaje: string) { super(mensaje); }
}

export const texto = (e: unknown) => e instanceof Error ? e.message : String(e);

export const URL_BASE = Deno.env.get("SUPABASE_URL")!;

export function clienteServicio(): Base {
  return createClient(URL_BASE, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { db, auth: { persistSession: false } });
}

/** Cliente que actúa como quien llama (respeta la RLS) y su usuario. Falla si no hay sesión válida. */
export async function clienteUsuario(req: Request): Promise<{ db: Base; id: string }> {
  const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!jwt) throw new ErrorApi(401, "Inicia sesión para continuar");
  const cliente = createClient(URL_BASE, Deno.env.get("SUPABASE_ANON_KEY")!, {
    db, auth: { persistSession: false }, global: { headers: { Authorization: `Bearer ${jwt}` } },
  });
  const { data, error } = await cliente.auth.getUser(jwt);
  if (error || !data?.user) throw new ErrorApi(401, "Tu sesión venció: vuelve a entrar");
  return { db: cliente, id: data.user.id };
}

export const json = (cuerpo: unknown, status = 200) =>
  new Response(JSON.stringify(cuerpo), { status, headers: { ...CABECERAS, "Content-Type": "application/json" } });

export function servir(manejar: (req: Request, cuerpo: Record<string, unknown>) => Promise<Response>) {
  Deno.serve(async (req) => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: CABECERAS });
    try {
      const cuerpo = req.method === "POST" ? await req.json().catch(() => ({})) : {};
      return await manejar(req, cuerpo ?? {});
    } catch (e) {
      const status = e instanceof ErrorApi ? e.status : 500;
      if (status === 500) console.error(texto(e));
      return json({ error: texto(e) }, status);
    }
  });
}

export function uuid(v: unknown, campo: string): string {
  if (typeof v !== "string" || !/^[0-9a-f-]{36}$/i.test(v)) throw new ErrorApi(400, `Falta ${campo}`);
  return v;
}
