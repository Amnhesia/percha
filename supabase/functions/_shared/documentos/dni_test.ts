// deno test --allow-env supabase/functions/_shared/documentos   (sin red: todo es simulado y los documentos son inventados)
import { buscarDni, leerDni, nombrePersona, type Turnos } from "./dni.ts";
import { Circuito } from "./lectura.ts";
import { rucDeDni, rucValido } from "./padron.ts";

const igual = (a: unknown, b: unknown) => { if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${JSON.stringify(a)} ≠ ${JSON.stringify(b)}`); };
const DNI = "00000000", persona = { dni: DNI, nombres: "ROSA", apellido_paterno: "QUISPE", apellido_materno: "HA&Ntilde;ARI" };
const libre = (): Turnos & { pausas: number[] } => { const pausas: number[] = []; return { pausas, pedir: () => Promise.resolve(0), pausar: (s) => { pausas.push(s); return Promise.resolve(); } }; };
const responde = (cuerpo: unknown, op: ResponseInit = {}) => { const pedidos: string[] = []; const http = ((u: string) => { pedidos.push(String(u)); return Promise.resolve(new Response(typeof cuerpo === "string" ? cuerpo : JSON.stringify(cuerpo), { headers: { "Content-Type": "application/json" }, ...op })); }) as unknown as typeof fetch; return { http, pedidos }; };
const pide = (r: { http: typeof fetch }, t = libre(), circuito = new Circuito(), plazo = 200) => buscarDni(DNI, t, { http: r.http, circuito, plazo, encendido: true });

Deno.test("arma apellidos y nombres, con Ñ y tildes", async () => {
  igual(await pide(responde(persona)), "QUISPE HAÑARI ROSA");
  igual(nombrePersona("&amp;Ntilde;AHUI &#193;NGEL"), "ÑAHUI ÁNGEL");
  igual(leerDni(DNI, { ...persona, apellido_materno: null }), "QUISPE ROSA");
  igual(leerDni(DNI, { ...persona, apellido_materno: null }, true), "ROSA QUISPE");
});
Deno.test("no acepta el nombre de otro documento ni datos raros", () => {
  igual(leerDni(DNI, { ...persona, dni: "11111111" }), null);
  igual(leerDni(DNI, { ...persona, nombres: null }), null);
  igual(leerDni(DNI, { ...persona, nombres: "<b>X</b>" }), null);
  igual(leerDni(DNI, [persona]), null);
});
Deno.test("consulta una sola dirección, una sola vez", async () => {
  const r = responde(persona); await pide(r);
  igual(r.pedidos, ["https://api.datos.org.pe/reniec/dni/" + DNI]);
});
Deno.test("sin turno, sin coordinación o apagado no sale ninguna consulta", async () => {
  const r = responde(persona);
  igual(await pide(r, { ...libre(), pedir: () => Promise.resolve(4000) }), null);
  igual(await pide(r, { ...libre(), pedir: () => Promise.resolve(null) }), null);
  igual(await buscarDni(DNI, libre(), { http: r.http, encendido: false }), null);
  igual(await buscarDni("123", libre(), { http: r.http, encendido: true }), null);
  igual(r.pedidos.length, 0);
});
Deno.test("si pide esperar, la pausa es para todos", async () => {
  const t = libre();
  igual(await pide(responde("", { status: 429, headers: { "Retry-After": "30" } }), t), null);
  igual(t.pausas, [30]);
});
Deno.test("errores, HTML, respuestas enormes y demoras no rompen nada", async () => {
  igual(await pide(responde("falla", { status: 500 })), null);
  igual(await pide(responde("<html>", { headers: { "Content-Type": "text/html" } })), null);
  igual(await pide(responde("x".repeat(20_000))), null);
  const lento = ((_: string, o: RequestInit) => new Promise((_, no) => o.signal!.addEventListener("abort", () => no(new Error("cortado"))))) as unknown as typeof fetch;
  igual(await pide({ http: lento }, libre(), new Circuito(), 30), null);
});
Deno.test("tras tres fallas deja de insistir y luego prueba una vez", async () => {
  let ahora = 0; const c = new Circuito(() => ahora), mal = responde("", { status: 500 });
  for (let i = 0; i < 5; i++) await pide(mal, libre(), c);
  igual(mal.pedidos.length, 3);
  ahora = 31_000; const bien = responde(persona);
  igual(await pide(bien, libre(), c), "QUISPE HAÑARI ROSA");
  igual(await pide(bien, libre(), c), "QUISPE HAÑARI ROSA");
});
Deno.test("RUC 10 de una persona y dígito verificador", () => {
  igual(rucValido("20131312955"), true); igual(rucValido("20131312954"), false); igual(rucValido(rucDeDni(DNI)), true);
});
