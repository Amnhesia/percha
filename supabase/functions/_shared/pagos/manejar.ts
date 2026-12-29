// Las tres cosas que hace percha-culqi, separadas de Deno para poder probarlas con un Culqi de mentira.
import { cobrar, consultar, ErrorCulqi, leerAviso, probarLlave, type Red, tokenYape } from "./culqi.ts";

export class ErrorPago extends Error { constructor(public status: number, m: string) { super(m); } }
export type Rpc = (fn: string, args: Record<string, unknown>) => PromiseLike<{ data: unknown; error: { message: string; code?: string } | null }>;
export interface Dep { red: Red; rpc: Rpc }
type J = Record<string, unknown>;

/** El cliente paga su pedido con tarjeta (token de Culqi Checkout) o con Yape (celular y código). */
export async function pagar(dep: Dep, c: J) {
  const token = String(c.token ?? ""), tipo = c.tipo === "yape" ? "yape" : "tarjeta", fuente = String(c.fuente ?? ""), celular = String(c.celular ?? "").replace(/\D/g, "").replace(/^51(?=9\d{8}$)/, ""), codigo = String(c.codigo ?? "").replace(/\D/g, "");
  if (!/^[0-9a-f]{64}$/.test(token)) throw new ErrorPago(400, "Pedido no válido");
  if (tipo === "yape") {
    if (!/^9\d{8}$/.test(celular)) throw new ErrorPago(422, "Escribe el celular de tu Yape: 9 dígitos");
    if (!/^\d{6}$/.test(codigo)) throw new ErrorPago(422, "Escribe el código de aprobación de 6 dígitos que ves en Yape");
  } else if (!/^tkn_(test|live)_[A-Za-z0-9]+$/.test(fuente)) throw new ErrorPago(422, "No llegó la tarjeta. Intenta de nuevo");

  const { data, error } = await dep.rpc("culqi_reservar", { p_token: token });
  if (error) throw new ErrorPago(error.code === "55P03" ? 409 : 422, error.message);
  const r = data as J; if (r.ya_pagado) return { pagado: true };
  const soltar = () => dep.rpc("culqi_soltar", { p_pedido: r.pedido_id });
  // Se cobra solo lo que el comprador vio: pudo llegar otra parte, o cambiar el monto en otra pestaña.
  if (c.centimos != null && Number(c.centimos) !== Number(r.centimos)) { await soltar(); throw new ErrorPago(409, "El monto por pagar cambió. Revísalo y vuelve a intentar"); }
  let cargo;
  try {
    const f = tipo === "yape" ? await tokenYape(dep.red, String(r.publica), celular, codigo, Number(r.centimos)) : fuente;
    cargo = await cobrar(dep.red, String(r.secreta), { centimos: Number(r.centimos), correo: String(r.correo ?? ""), fuente: f, pedido: String(r.pedido_id), numero: Number(r.numero), nombre: String(r.nombre), telefono: String(r.telefono), direccion: r.direccion as string | null });
  } catch (e) {
    const st = e instanceof ErrorCulqi ? e.status : 500;
    // Sin respuesta no se sabe si cobró: no se suelta el candado, para que nadie pague dos veces. Si cobró, llega el aviso de Culqi.
    if (st === 504 || st >= 500) throw new ErrorPago(504, "No sabemos si tu pago pasó. Espera un minuto y mira esta página antes de intentar de nuevo");
    await soltar();
    throw new ErrorPago(402, st === 401 || st === 403 ? "La tienda tiene un problema con su cuenta de pagos. Escríbele o elige otra forma de pago" : (e as Error).message);
  }
  if (cargo.verificar) { await soltar(); throw new ErrorPago(402, "Tu banco pide una verificación que esta página no admite. Paga con Yape o con otra tarjeta"); }
  if (!cargo.bien) { await soltar(); throw new ErrorPago(402, cargo.mensaje ?? "Tu banco no aprobó el pago"); }
  const { error: e2 } = await dep.rpc("culqi_confirmar", { p_pedido: r.pedido_id, p_cargo: cargo.id, p_centimos: cargo.centimos, p_medio: tipo, p_detalle: cargo.detalle });
  if (e2) console.error("culqi_confirmar", e2.message);          // ya se cobró: el aviso de Culqi lo vuelve a intentar
  return { pagado: true };
}

/** Culqi avisa. Se vuelve a consultar el cargo con la llave de la tienda antes de creerle. */
export async function aviso(dep: Dep, c: unknown) {
  const a = leerAviso(c); if (!a) return { ignorado: true };
  const { data: secreta, error } = await dep.rpc("culqi_secreta", { p_pedido: a.pedido });
  if (error) throw new Error(error.message);
  if (!secreta) return { ignorado: true };
  const x = await consultar(dep.red, String(secreta), a.cargo);
  if (!x.bien || x.pedido !== a.pedido || x.moneda !== "PEN") return { ignorado: true };
  const { data, error: e2 } = await dep.rpc("culqi_confirmar", { p_pedido: a.pedido, p_cargo: x.id, p_centimos: x.centimos, p_medio: "tarjeta", p_detalle: x.detalle });
  if (e2) throw new Error(e2.message);                              // 500: Culqi reintenta
  return data;
}

export async function conectar(dep: Dep, tienda: string, publica: string, secreta: string) {
  if (!/^pk_(test|live)_[A-Za-z0-9]+$/.test(publica)) throw new ErrorPago(422, "La llave pública empieza con pk_test_ o pk_live_");
  if (!/^sk_(test|live)_[A-Za-z0-9]+$/.test(secreta)) throw new ErrorPago(422, "La llave secreta empieza con sk_test_ o sk_live_");
  try { await probarLlave(dep.red, secreta); } catch (e) { throw new ErrorPago(e instanceof ErrorCulqi && e.status < 500 ? 422 : 504, (e as Error).message); }
  const { error } = await dep.rpc("culqi_guardar", { p_tienda: tienda, p_publica: publica, p_secreta: secreta });
  if (error) throw new ErrorPago(422, error.message);
  return { conectado: true, pruebas: publica.startsWith("pk_test_") };
}
