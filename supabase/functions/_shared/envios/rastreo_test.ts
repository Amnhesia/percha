import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import { API, type Dep, interpretar, restantes, revisar, SHALOM } from "./rastreo.ts";

const desde = "2026-12-29T15:00:00Z", ahora = Date.parse("2026-12-30T10:00:00Z");
const info = (status: string, ...ev: [string, string, string?][]) => ({ latest_status: { status, sub_status: `${status}_Other` }, tracking: { providers: [{ events: ev.map(([time_utc, description, location]) => ({ time_utc, description, location })) }] } });
const paso = (s: string, ...ev: [string, string, string?][]) => interpretar(info(s, ...ev), desde, ahora);

Deno.test("los estados de 17TRACK se vuelven los pasos del pedido", () => {
  const h = "2026-12-30T08:00:00Z", r = (s: string, t: string) => paso(s, [h, t]).rastreo;
  assertEquals(r("InTransit", "En tránsito"), "en_camino"); assertEquals(r("AvailableForPickup", "Por recoger"), "llego"); assertEquals(r("Delivered", "Entregado"), "entregado");
  for (const t of ["En destino", "EN DESTINO", "Llegó a destino", "Tu envío llegó a la agencia de destino", "Disponible para recojo", "Destino", "Recibido en agencia destino"]) assertEquals(r("InTransit", t), "llego", t);
  for (const t of ["En origen", "En tránsito a destino", "Salió con destino a Trujillo", "En camino a la agencia de destino", "Registrado", "Próximo a llegar a destino", "Llegó al almacén de Lima"]) assertEquals(r("InTransit", t), "en_camino", t);
  assertEquals(paso("Exception", [h, "Paquete observado"]).aviso, "Shalom informa un problema: Paquete observado"); assertEquals(paso("Exception", [h, "x"]).rastreo, "problema"); assertEquals(paso("Expired").rastreo, "problema");
});
Deno.test("los movimientos salen del más nuevo al más viejo, limpios", () => {
  const r = paso("InTransit", ["2026-12-29T16:00:00Z", "Recibido en origen", "Lima"], ["2026-12-30T03:00:00Z", "<b>En  tránsito</b>", "Chimbote"], ["", ""]);
  assertEquals(r.eventos, [{ cuando: "2026-12-30T03:00:00.000Z", texto: "En tránsito", lugar: "Chimbote" }, { cuando: "2026-12-29T16:00:00.000Z", texto: "Recibido en origen", lugar: "Lima" }]); assertEquals(r.cuando, "2026-12-30T03:00:00.000Z");
});
Deno.test("sin noticias no se inventa nada, y un paquete viejo no cuenta", () => {
  for (const fecha of ["", "2026-12-29T13:00:00Z", "2026-12-31T11:00:00Z"]) {
    assertEquals(paso("Delivered", [fecha, "Entregado"]).rastreo, "problema");
  }
  assertEquals(paso("NotFound"), { rastreo: "registrado", eventos: [], cuando: null, aviso: null }); assertEquals(interpretar(null, desde, ahora).rastreo, "registrado");
  assertEquals(/todavía no encuentra/.test(interpretar(info("NotFound"), desde, ahora + 2 * 864e5).aviso!), true);
  const v = paso("Delivered", ["2026-08-02T03:00:00Z", "Entregado"]); assertEquals([v.rastreo, v.eventos, /envío anterior/.test(v.aviso!)], ["problema", [], true]);
});

function falso(respuestas: Record<string, (b: { number: string; carrier: number }[]) => unknown>) {
  const pedidas: [string, unknown][] = [], notas: Record<string, unknown>[] = [];
  const dep: Dep = { red: (u, i) => { const ruta = u.slice(API.length), b = JSON.parse(String(i!.body)); pedidas.push([ruta, b]); assertEquals((i!.headers as Record<string, string>)["17token"], "llave"); const r = respuestas[ruta](b); return Promise.resolve(r instanceof Response ? r : Response.json({ code: 0, data: r })); }, rpc: (_f, a) => { notas.push(a); return Promise.resolve({ data: [], error: null }); } };
  return { dep, pedidas, notas };
}
const p = (id: string, orden: string, registrado = false) => ({ id, orden, desde, registrado });

Deno.test("lo nuevo se registra, lo demás se lee, y dos pedidos en un paquete cuentan una vez", async () => {
  const f = falso({
    register: (b) => ({ accepted: b.filter((x) => x.number !== "22222222"), rejected: [{ number: "22222222", error: { code: -18019901, message: "has been registered" } }] }), getquota: () => ({ quota_remain: 197 }),
    gettrackinfo: () => ({ accepted: [{ number: "33333333", carrier: SHALOM, track_info: info("InTransit", [new Date().toISOString(), "En destino", "Trujillo"]) }], rejected: [{ number: "44444444", error: { code: -18019902 } }, { number: "55555555", error: { code: -18019909 } }] }),
  });
  await revisar(f.dep, { tienda: "t", llave: "llave", pedidos: [p("a", "11111111"), p("b", "11111111"), p("c", "22222222"), p("d", "33333333", true), p("e", "44444444", true), p("f", "55555555", true)] });
  assertEquals(f.pedidas.map((x) => x[0]), ["gettrackinfo", "register", "getquota"]);
  assertEquals(f.pedidas[1][1], ["11111111", "22222222", "44444444"].map((number) => ({ number, carrier: SHALOM })), "a 17TRACK solo va el número");
  const l = f.notas[0].p_lista as { id: string; rastreo: string }[]; assertEquals(Object.fromEntries(l.map((x) => [x.id, x.rastreo])), { a: "registrado", b: "registrado", c: "registrado", d: "llego", e: "registrado" }); assertEquals(f.notas[0].p_restantes, 197);
  assertEquals(/no confirmó/.test(String(f.notas[0].p_error)), true);
});
Deno.test("otro courier o una orden fuera del lote no actualizan el pedido", async () => {
  const track_info = info("Delivered", [new Date().toISOString(), "Entregado"]);
  const f = falso({ gettrackinfo: () => ({ accepted: [{ number: "11111111", carrier: 999, track_info }, { number: "22222222", carrier: SHALOM, track_info }] }) });
  assertEquals(await revisar(f.dep, { tienda: "t", llave: "llave", pedidos: [p("a", "11111111", true)] }), false);
  assertEquals(f.notas[0].p_lista, []);
});
Deno.test("los fallos se explican y lo ya leído no se pierde", async () => {
  let f = falso({ register: () => ({ accepted: [], rejected: [{ number: "11111111", error: { code: -18019908, message: "quota" } }] }), getquota: () => ({ quota_remain: 0 }), gettrackinfo: () => ({ accepted: [{ number: "33333333", carrier: SHALOM, track_info: info("Delivered", [new Date().toISOString(), "Entregado"]) }] }) });
  await revisar(f.dep, { tienda: "t", llave: "llave", pedidos: [p("a", "11111111"), p("d", "33333333", true)] }); assertEquals(/Se acabaron/.test(String(f.notas[0].p_error)), true); assertEquals((f.notas[0].p_lista as { rastreo: string }[]).map((x) => x.rastreo), ["entregado"]);
  const mala = () => new Response(JSON.stringify({ code: 401, data: { errors: [{ code: -18010002, message: "Access token is invalid." }] } }), { status: 401 });
  f = falso({ register: mala, getquota: mala }); await revisar(f.dep, { tienda: "t", llave: "llave", pedidos: [p("a", "11111111")] }); assertEquals(/no reconoce la llave/.test(String(f.notas[0].p_error)), true);
  await assertRejects(() => restantes(f.dep.red, "llave"), Error, "no reconoce la llave"); await assertRejects(() => restantes(() => Promise.reject(new Error("red")), "llave"), Error, "no responde");
  f = falso({ gettrackinfo: () => ({}) }); await revisar(f.dep, { tienda: "t", llave: "llave", pedidos: null }); assertEquals(f.pedidas, []);
});
