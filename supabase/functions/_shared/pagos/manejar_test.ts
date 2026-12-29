import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import { aviso, conectar, type Dep, pagar } from "./manejar.ts";

const T = "a".repeat(64), P = "00000000-0000-4000-8000-000000000001";
const cargo = (x: Record<string, unknown> = {}) => ({ object: "charge", id: "chr_test_1", amount: 9990, currency_code: "PEN", outcome: { type: "venta_exitosa" }, source: { card_number: "411111******1111", iin: { card_brand: "Visa" } }, metadata: { pedido_id: P }, ...x });
function armar(responde: (url: string, cuerpo: Record<string, unknown>) => [number, unknown] | "sin respuesta", reserva: unknown = { pedido_id: P, centimos: 9990, correo: "a@b.pe", numero: 7, nombre: "Rosa Quispe", telefono: "987000111", publica: "pk_test_x", secreta: "sk_test_secreta" }) {
  const base: [string, Record<string, unknown>][] = [], red: { url: string; llave: string; cuerpo: Record<string, unknown> }[] = [];
  const dep: Dep = {
    rpc: (f, a) => { base.push([f, a]); return Promise.resolve({ data: f === "culqi_reservar" ? reserva : f === "culqi_secreta" ? "sk_test_secreta" : { comprobante: true }, error: null }); },
    red: ((u: string, i: RequestInit) => { const c = i.body ? JSON.parse(String(i.body)) : {}; red.push({ url: u, llave: new Headers(i.headers).get("Authorization")!, cuerpo: c }); const r = responde(u, c); return r === "sin respuesta" ? Promise.reject(new Error("red")) : Promise.resolve(new Response(JSON.stringify(r[1]), { status: r[0] })); }) as unknown as typeof fetch,
  };
  return { dep, base, red };
}

Deno.test("tarjeta: cobra el total del pedido con la llave secreta y lo confirma", async () => {
  const x = armar(() => [201, cargo()]);
  assertEquals(await pagar(x.dep, { token: T, tipo: "tarjeta", fuente: "tkn_test_abc", centimos: 9990 }), { pagado: true });
  assertEquals([x.red[0].cuerpo.amount, x.red[0].cuerpo.source_id, x.red[0].llave], ["9990", "tkn_test_abc", "Bearer sk_test_secreta"]);
  assertEquals(x.base.at(-1), ["culqi_confirmar", { p_pedido: P, p_cargo: "chr_test_1", p_centimos: 9990, p_medio: "tarjeta", p_detalle: "Visa 1111" }]);
});
Deno.test("si el monto que vio el comprador ya no es el que falta, no cobra", async () => {
  const x = armar(() => [201, cargo()]);
  await assertRejects(() => pagar(x.dep, { token: T, fuente: "tkn_test_abc", centimos: 1 }), Error, "El monto por pagar cambió");
  assertEquals([x.red.length, x.base.at(-1)![0]], [0, "culqi_soltar"]);
});
Deno.test("Yape: primero el código con la llave pública y luego el cobro", async () => {
  const x = armar((u) => u.includes("tokens/yape") ? [201, { id: "ype_test_9" }] : [201, cargo()]);
  await pagar(x.dep, { token: T, tipo: "yape", celular: "+51 987 000 111", codigo: "123456" });
  assertEquals([x.red[0].llave, x.red[0].cuerpo.number_phone, x.red[1].cuerpo.source_id], ["Bearer pk_test_x", "987000111", "ype_test_9"]);
});
Deno.test("si el banco rechaza, lo dice y deja intentar de nuevo", async () => {
  const x = armar(() => [402, { object: "error", user_message: "Tu tarjeta no tiene fondos" }]);
  await assertRejects(() => pagar(x.dep, { token: T, fuente: "tkn_test_abc" }), Error, "Tu tarjeta no tiene fondos");
  assertEquals(x.base.at(-1)![0], "culqi_soltar");
});
Deno.test("si Culqi no responde no se suelta el candado: no se paga dos veces", async () => {
  const x = armar(() => "sin respuesta");
  await assertRejects(() => pagar(x.dep, { token: T, fuente: "tkn_test_abc" }), Error, "Espera un minuto");
  assertEquals(x.base.map((b) => b[0]), ["culqi_reservar"]);
});
Deno.test("un pedido ya pagado no se vuelve a cobrar", async () => {
  const x = armar(() => [201, cargo()], { ya_pagado: true });
  assertEquals(await pagar(x.dep, { token: T, fuente: "tkn_test_abc" }), { pagado: true });
  assertEquals(x.red.length, 0);
});
Deno.test("datos mal escritos no llegan a Culqi", async () => {
  const x = armar(() => [201, cargo()]);
  for (const c of [{ token: "x", fuente: "tkn_test_a" }, { token: T, fuente: "4111111111111111" }, { token: T, tipo: "yape", celular: "123", codigo: "123456" }, { token: T, tipo: "yape", celular: "987000111", codigo: "12" }]) await assertRejects(() => pagar(x.dep, c));
  assertEquals([x.red.length, x.base.length], [0, 0]);
});
Deno.test("el aviso se consulta antes de creerle", async () => {
  const falso = { data: JSON.stringify({ id: "chr_test_1", metadata: { pedido_id: P } }) };
  const no = armar(() => [200, cargo({ outcome: { type: "rechazado" } })]); await aviso(no.dep, falso); assertEquals(no.base.map((b) => b[0]), ["culqi_secreta"]);
  const otro = armar(() => [200, cargo({ metadata: { pedido_id: "otro" } })]); await aviso(otro.dep, falso); assertEquals(otro.base.length, 1);
  const si = armar(() => [200, cargo()]); await aviso(si.dep, falso); assertEquals(si.base.at(-1)![0], "culqi_confirmar");
  assertEquals(await aviso(si.dep, { data: "basura" }), { ignorado: true });
});
Deno.test("conectar comprueba la llave y no guarda una mala", async () => {
  const mala = armar(() => [401, { object: "error", merchant_message: "no" }]);
  await assertRejects(() => conectar(mala.dep, P, "pk_test_a", "sk_test_b"), Error, "Culqi no aceptó");
  assertEquals(mala.base.length, 0);
  await assertRejects(() => conectar(mala.dep, P, "sk_test_a", "sk_test_b"), Error, "llave pública");
  const buena = armar(() => [200, { items: [] }]); assertEquals(await conectar(buena.dep, P, "pk_test_a", "sk_test_b"), { conectado: true, pruebas: true });
});
