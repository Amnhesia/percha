import assert from "node:assert/strict";
import { certificadoDePrueba } from "./credenciales.ts";
import { firmar } from "./firma.ts";
import { consultarGuia, enviarGuia, ErrorGre, tokenGre } from "./guia.ts";
import { b64, zip } from "./soap.ts";
import { guiaUbl } from "./ubl.ts";

const e = { ruc: "20000000001", razon_social: "RETAMA & HIJOS S.A.C." };
const base = { serie: "T001", numero: 7, fecha: "2026-12-29T10:20:30-05:00", motivo: "04", destinatario: { tipo_doc: "6", num_doc: e.ruc, nombre: e.razon_social }, partida: { ubigeo: "150115", direccion: "Jr. Gamarra 740", codigo: "0000" }, llegada: { ubigeo: "150101", direccion: "Av. Abancay 210", codigo: "0001" },
  transporte: "auto", placa: null, conductor: null, transportista: null, fecha_traslado: "2026-12-30", peso: 4.5, bultos: 2, nota: null, items: [{ codigo: "P001", descripcion: "Jean <recto> talla 30 índigo", cantidad: 3 }] };
const venta = { ...base, motivo: "01", destinatario: { tipo_doc: "1", num_doc: "12345678", nombre: "LUCIA QUISPE" }, llegada: { ubigeo: "040101", direccion: "Calle Mercaderes 100" } };
const casos: Record<string, [Record<string, unknown>, Record<string, unknown> | null]> = {
  auto: [base, null],
  camion: [{ ...base, transporte: "camion", placa: "ABC123", conductor: { tipo_doc: "1", num_doc: "12345678", nombres: "JUAN", apellidos: "PEREZ SOTO", licencia: "Q12345678" }, nota: "Dejar en puerta" }, null],
  empresa: [{ ...venta, transporte: "empresa", transportista: { ruc: "20100070970", nombre: "OLVA COURIER S.A.C.", mtc: "1500123CNG" } }, { tipo: "03", serie: "B001", numero: 12 }],
};

Deno.test("el XML lleva lo que SUNAT pide en cada caso, y nada que lo haga rechazar", async () => {
  const x: Record<string, string> = {};
  for (const [n, [g, c]] of Object.entries(casos)) {
    const d = guiaUbl(g, e, c); x[n] = (await firmar(d.xml, d.ns, { pem: await certificadoDePrueba() })).xml;
    assert.equal(d.nombre, "20000000001-09-T001-00000007");
    const dir = Deno.env.get("GUIAS_SALIDA"); if (dir) Deno.writeTextFileSync(`${dir}/${n}.xml`, x[n]);
  }
  const lleva = (n: string, ...t: string[]) => t.forEach((y) => assert.ok(x[n].includes(y), `${n}: ${y}`)), sin = (n: string, ...t: string[]) => t.forEach((y) => assert.ok(!x[n].includes(y), `${n} no lleva ${y}`));
  lleva("auto", "IndicadorTrasladoVehiculoM1L", '<cbc:AddressTypeCode listID="20000000001">0001</cbc:AddressTypeCode>', "<cbc:StartDate>2026-12-30<", ">4.500<", "Jean &lt;recto&gt;", "&amp; HIJOS", "SignatureValue");
  sin("auto", "DriverPerson", "CarrierParty", "TransportEquipment", "LoadingTransportEvent", "AdditionalDocumentReference");      // 3455, 3347, 3617
  lleva("camion", "<cbc:ID>ABC123<", "<cbc:JobTitle>Principal<", "<cbc:ID>Q12345678<", ">02</cbc:TransportModeCode>"); sin("camion", "M1L", "CarrierParty");
  lleva("empresa", ">01</cbc:TransportModeCode>", "<cbc:OccurrenceDate>2026-12-30<", '<cbc:ID schemeID="6">20100070970<', "<cbc:ID>B001-12</cbc:ID>", "Boleta de Venta"); sin("empresa", "StartDate", "DriverPerson", "AddressTypeCode", "M1L");
});

const sol = { ruc: e.ruc, usuario: "FACTURA1", clave: "x" }, cdr = (cod: string) => b64(zip("R.xml", new TextEncoder().encode(`<a><cac:Response><cbc:ResponseCode>${cod}</cbc:ResponseCode><cbc:Description>La Guia T001-7 ha sido aceptada</cbc:Description></cac:Response><cbc:DocumentDescription>https://e-factura.sunat.gob.pe/x?hashqr=ab&amp;c=1</cbc:DocumentDescription></a>`)));
let n = 0;
/** Cada prueba usa otra credencial, para no compartir el token guardado. */
function sunat(...r: [number, unknown][]) {
  const vistas: { url: string; init: RequestInit }[] = [];
  return { gre: { id: `id-${++n}`, clave: "secreta" }, vistas, o: { pedir: ((url: string, init: RequestInit) => { vistas.push({ url, init }); const [s, j] = r.shift()!; if (s === 0) return Promise.reject(new Error("red")); return Promise.resolve(new Response(typeof j === "string" ? j : JSON.stringify(j), { status: s })); }) as unknown as typeof fetch } };
}
const TOKEN: [number, unknown] = [200, { access_token: "t1", expires_in: 3600 }];

Deno.test("envío: pide el token una vez, manda el ZIP con su huella y guarda el ticket", async () => {
  const s = sunat(TOKEN, [200, { numTicket: "abc" }], [200, { codRespuesta: "98" }], [200, { codRespuesta: "0", indCdrGenerado: "1", arcCdr: cdr("0") }]);
  assert.equal(await enviarGuia(sol, s.gre, "20000000001-09-T001-00000007", "<x/>", s.o), "abc");
  assert.equal((await consultarGuia(sol, s.gre, "abc", s.o)).estado, "en_proceso");
  const r = await consultarGuia(sol, s.gre, "abc", s.o);
  assert.deepEqual([r.estado, r.codigo, r.enlace], ["aceptado", "0", "https://e-factura.sunat.gob.pe/x?hashqr=ab&c=1"]);
  assert.deepEqual(s.vistas.map((v) => v.url.replace(/https:\/\/[^/]+\/v1/, "")), [`/clientessol/${s.gre.id}/oauth2/token/`, "/contribuyente/gem/comprobantes/20000000001-09-T001-00000007", "/contribuyente/gem/comprobantes/envios/abc", "/contribuyente/gem/comprobantes/envios/abc"]);
  assert.match(String(s.vistas[0].init.body), /username=20000000001FACTURA1/);
  assert.match(JSON.parse(String(s.vistas[1].init.body)).archivo.hashZip, /^[0-9a-f]{64}$/);
});

Deno.test("rechazo con su motivo; repetida ya aceptada no se pierde", async () => {
  const s = sunat(TOKEN, [200, { codRespuesta: "99", indCdrGenerado: "0", error: { numError: "3348", desError: "El RUC del transportista no existe" } }], [200, { codRespuesta: "99", error: { numError: "1033", desError: "registrado previamente" } }]);
  assert.deepEqual(await consultarGuia(sol, s.gre, "a", s.o), { estado: "rechazado", codigo: "3348", descripcion: "El RUC del transportista no existe", cdr: null, enlace: null });
  assert.equal((await consultarGuia(sol, s.gre, "a", s.o)).estado, "aceptado");
});

Deno.test("token vencido se renueva una vez; una caída se reintenta y una credencial mala no", async () => {
  const s = sunat(TOKEN, [401, ""], [200, { access_token: "t2", expires_in: 3600 }], [200, { numTicket: "z" }]);
  assert.equal(await enviarGuia(sol, s.gre, "x", "<x/>", s.o), "z");
  assert.equal((s.vistas[3].init.headers as Record<string, string>).Authorization, "Bearer t2");
  const falla = async (r: [number, unknown][], definitivo: boolean) => { const q = sunat(...r); await assert.rejects(enviarGuia(sol, q.gre, "x", "<x/>", q.o), (er) => er instanceof ErrorGre && er.definitivo === definitivo && !/secreta/.test(er.message)); };
  await falla([[0, null]], false); await falla([[503, "<html>"]], false); await falla([[400, { error: "access_denied" }]], true); await falla([[200, { cod: "500", msg: "'client_secret' incorrecto" }]], true); await falla([TOKEN, [500, "x"]], false); await falla([TOKEN, [422, { cod: "422", errors: [{ cod: "10", msg: "El archivo no es válido" }] }]], true);
  const m = sunat(TOKEN, [500, { cod: "500", msg: "Servicio en mantenimiento" }]); await assert.rejects(enviarGuia(sol, m.gre, "x", "<x/>", m.o), /mantenimiento.*de nuevo/);
  const q = sunat([200, { sin: "token" }]); await assert.rejects(tokenGre(sol, q.gre, q.o));
});
