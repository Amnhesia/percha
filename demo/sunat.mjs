// SUNAT simulada. Un navegador no puede llamar a SUNAT, así que la demostración arma y firma el XML de verdad,
// pero la respuesta es inventada y lo dice.
import { unzipSync, zipSync } from 'fflate';

const AVISO = 'Demostración: aceptación simulada, no se envió a SUNAT.';
const b64 = (u) => { let s = ''; for (const x of u) s += String.fromCharCode(x); return btoa(s); };
const desde = (t) => Uint8Array.from(atob(t), (c) => c.charCodeAt(0));
const sobre = (x) => new Response(`<?xml version="1.0"?><soap-env:Envelope xmlns:soap-env="http://schemas.xmlsoap.org/soap/envelope/"><soap-env:Body>${x}</soap-env:Body></soap-env:Envelope>`, { headers: { 'Content-Type': 'text/xml' } });
const cdr = (nombre) => b64(zipSync({ [`R-${nombre}.xml`]: new TextEncoder().encode(`<?xml version="1.0" encoding="UTF-8"?><ApplicationResponse xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2" xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2"><cac:DocumentResponse><cac:Response><cbc:ReferenceID>${nombre}</cbc:ReferenceID><cbc:ResponseCode>0</cbc:ResponseCode><cbc:Description>${AVISO}</cbc:Description></cac:Response></cac:DocumentResponse></ApplicationResponse>`) }));

export function sunatSimulada(url, cuerpo) {
  if (!url.includes('beta')) return sobre('<soap-env:Fault><faultcode>DEMO</faultcode><faultstring>La demostración no emite comprobantes de verdad</faultstring></soap-env:Fault>');
  const nombre = /<fileName>([^<]+)\.zip<\/fileName>/.exec(cuerpo)?.[1];
  if (nombre) {
    // Si el XML no llega firmado, la simulación también falla: así no esconde un error.
    const z = unzipSync(desde(/<contentFile>([^<]+)</.exec(cuerpo)[1])), xml = new TextDecoder().decode(z[`${nombre}.xml`]);
    if (!/<ds:SignatureValue/.test(xml)) return sobre('<soap-env:Fault><faultcode>soap-env:Client.2335</faultcode><faultstring>El documento no está firmado</faultstring></soap-env:Fault>');
  }
  if (cuerpo.includes('sendBill')) return sobre(`<br:sendBillResponse xmlns:br="http://service.sunat.gob.pe"><applicationResponse>${cdr(nombre)}</applicationResponse></br:sendBillResponse>`);
  if (cuerpo.includes('sendSummary')) return sobre(`<br:sendSummaryResponse xmlns:br="http://service.sunat.gob.pe"><ticket>${Date.now()}</ticket></br:sendSummaryResponse>`);
  return sobre(`<br:getStatusResponse xmlns:br="http://service.sunat.gob.pe"><status><content>${cdr('BAJA')}</content><statusCode>0</statusCode></status></br:getStatusResponse>`);
}
