import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import { horario, leerAgencias, normalizar, titulo } from "./shalom.ts";

const una = (x: Record<string, unknown> = {}) => ({ ter_id: 211, nombre: "LA LIBERTAD / TRUJILLO / LA ESPERANZA / AV TAHUANTINSUYO", lugar_over: "AV TAHUANTINSUYO", zona: "LA ESPERANZA", provincia: "TRUJILLO", departamento: "LA LIBERTAD", latitud: "-8.08", longitud: "-79.04",
  direccion: "AV. TAHUANTINSUYO N° 739 , LA ESPERANZA", destino: 1, web: 1, ter_habilitado_OS: 1, ubi_id: 130105, horario_atencion_web_lines: ["LUNES A SÁBADOS - 08:00 AM A 08:00 PM", "DOMINGOS - 10:00 AM A 12:30 PM"], ...x });

Deno.test("los textos en mayúsculas se leen bien", () => {
  assertEquals(titulo("JR. DOS DE MAYO CDRA. 15 S/N,  II ETAPA"), "Jr. Dos de Mayo Cdra. 15 S/N, II Etapa");
  assertEquals(titulo("LA ESPERANZA"), "La Esperanza"); assertEquals(titulo("SAN MARTÍN-ÑAÑA (ALTOS)"), "San Martín-Ñaña (Altos)"); assertEquals(titulo(null), "");
  assertEquals(horario(["LUNES A SÁBADOS - 08:00 AM A 08:00 PM", "DOMINGOS - 12:00 PM A 12:30 AM"]), "Lunes a sábados de 8:00 a 20:00. Domingos de 12:00 a 0:30"); assertEquals(horario(null), null);
});
Deno.test("quedan solo las agencias que entregan, con su lugar", () => {
  const l = normalizar([una(), una({ ter_id: 1, destino: 0 }), una({ ter_id: 2, web: 0 }), una({ ter_id: 3, direccion: " " }), una({ ter_id: 4, latitud: "0", longitud: "0", ubi_id: 10101 })]);
  assertEquals(l.map((x) => x.id), [211, 4]);
  assertEquals(l[0], { id: 211, nombre: "Av Tahuantinsuyo", direccion: "Av. Tahuantinsuyo N° 739, La Esperanza", departamento: "La Libertad", provincia: "Trujillo", distrito: "La Esperanza", ubigeo: "130105", lat: -8.08, lng: -79.04, horario: "Lunes a sábados de 8:00 a 20:00. Domingos de 10:00 a 12:30" });
  assertEquals([l[1].lat, l[1].lng, l[1].ubigeo], [null, null, "010101"]);
});
Deno.test("se lee la versión vigente, se comprueba y no se repite", async () => {
  const cuerpo = JSON.stringify([una()]), sello = [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(cuerpo)))].map((x) => x.toString(16).padStart(2, "0")).join(""), vistas: string[] = [];
  const red = (sha: string, archivo = `base-${sha}.json`, c = cuerpo) => (u: string) => { vistas.push(u.split("/").pop()!); return Promise.resolve(new Response(u.endsWith("manifest.json") ? JSON.stringify({ base: { archivo, sha256: sha } }) : c)); };
  const r = await leerAgencias(red(sello), null); assertEquals([r!.version, r!.lista.length], [sello, 1]);
  vistas.length = 0; assertEquals(await leerAgencias(red(sello), sello), null); assertEquals(vistas, ["manifest.json"]);
  await assertRejects(() => leerAgencias(red(sello, undefined, "[]"), null), Error, "incompleta");
  await assertRejects(() => leerAgencias(red(sello, "../../otra.json"), null), Error, "cambió dónde publica");
  await assertRejects(() => leerAgencias(() => Promise.resolve(new Response("<html>")), null), Error, "no devolvió");
  await assertRejects(() => leerAgencias(() => Promise.resolve(new Response("", { status: 503 })), null), Error, "503");
});
