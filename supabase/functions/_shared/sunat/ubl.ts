// UBL 2.1 (factura/boleta/notas) y SUNAT (resumen diario RC, comunicación de baja RA).
// Recibe el comprobante ya calculado en Postgres (armar_envio_sunat): aquí no se recalcula nada.
// La estructura replica la que SUNAT ya aceptó en beta (01/03/07/08, RC y RA).

import { correlativo, declaraciones, el, fechaLima, n2, nu, redondear, t, texto } from "./xml.ts";
import { importeEnLetras } from "./letras.ts";

// deno-lint-ignore no-explicit-any
type J = Record<string, any>;

export interface DocumentoUbl {
  /** XML canónico sin firma (con <ext:ExtensionContent></ext:ExtensionContent> vacío). */
  xml: string;
  /** Declaraciones de espacios de nombres del elemento raíz (para canonicalizar SignedInfo). */
  ns: string;
  /** Nombre del archivo sin extensión: RUC-TT-SERIE-NUMERO o RUC-RC-AAAAMMDD-N. */
  nombre: string;
}

export interface OpcionesUbl {
  /** URI de la firma referida en cac:Signature. */
  firmaUri?: string;
  /** Tasa del IGV (%). Por defecto 18. */
  tasaIgv?: number;
}

const NS_BASE = {
  cac: "urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2",
  cbc: "urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2",
  ds: "http://www.w3.org/2000/09/xmldsig#",
  ext: "urn:oasis:names:specification:ubl:schema:xsd:CommonExtensionComponents-2",
};
const NS_SAC = "urn:sunat:names:specification:ubl:peru:schema:xsd:SunatAggregateComponents-1";

const GRATUITAS = new Set(["11", "12", "13", "14", "15", "16", "17", "21", "31", "32", "33", "34", "35", "36", "37"]);
const EXTENSION = "<ext:UBLExtensions><ext:UBLExtension><ext:ExtensionContent></ext:ExtensionContent></ext:UBLExtension></ext:UBLExtensions>";

function tributo(afectacion: string): [string, string, string] {
  switch (Math.trunc(Number(afectacion))) {
    case 10: return ["1000", "IGV", "VAT"];
    case 17: return ["1016", "IVAP", "VAT"];
    case 20: return ["9997", "EXO", "VAT"];
    case 30: return ["9998", "INA", "FRE"];
    case 40: return ["9995", "EXP", "FRE"];
    default: return ["9996", "GRA", "FRE"];
  }
}

function esquema(id: string, nombre: string, codigo: string): string {
  return el("cac:TaxScheme", null, t("cbc:ID", id), t("cbc:Name", nombre), t("cbc:TaxTypeCode", codigo));
}

function firmaCab(e: J, uri: string): string {
  return el("cac:Signature", null,
    t("cbc:ID", `SIGN${e.ruc}`),
    el("cac:SignatoryParty", null,
      el("cac:PartyIdentification", null, t("cbc:ID", e.ruc)),
      el("cac:PartyName", null, t("cbc:Name", e.razon_social))),
    el("cac:DigitalSignatureAttachment", null, el("cac:ExternalReference", null, t("cbc:URI", uri))));
}

function emisor(e: J): string {
  return el("cac:AccountingSupplierParty", null, el("cac:Party", null,
    el("cac:PartyIdentification", null, t("cbc:ID", e.ruc, { schemeID: "6" })),
    el("cac:PartyName", null, t("cbc:Name", e.nombre_comercial || e.razon_social)),
    el("cac:PartyLegalEntity", null,
      t("cbc:RegistrationName", e.razon_social),
      el("cac:RegistrationAddress", null,
        t("cbc:ID", e.ubigeo || "150101"),
        t("cbc:AddressTypeCode", e.cod_local || "0000"),
        t("cbc:CitySubdivisionName", e.urbanizacion || "-"),
        t("cbc:CityName", e.provincia ?? ""),
        t("cbc:CountrySubentity", e.departamento ?? ""),
        t("cbc:District", e.distrito ?? ""),
        el("cac:AddressLine", null, t("cbc:Line", e.direccion ?? e.direccion_fiscal ?? "")),
        el("cac:Country", null, t("cbc:IdentificationCode", "PE"))))));
}

function cliente(c: J): string {
  const dir = c?.direccion ? el("cac:RegistrationAddress", null,
    el("cac:AddressLine", null, t("cbc:Line", c.direccion)),
    el("cac:Country", null, t("cbc:IdentificationCode", "PE"))) : "";
  return el("cac:AccountingCustomerParty", null, el("cac:Party", null,
    el("cac:PartyIdentification", null, t("cbc:ID", c?.num_doc ?? "", { schemeID: c?.tipo_doc ?? "0" })),
    el("cac:PartyLegalEntity", null, t("cbc:RegistrationName", c?.razon_social || "CLIENTE VARIOS"), dir)));
}

function subtotal(base: unknown, impuesto: unknown, mon: string, id: string, nombre: string, codigo: string): string {
  return el("cac:TaxSubtotal", null,
    t("cbc:TaxableAmount", n2(base), { currencyID: mon }),
    t("cbc:TaxAmount", n2(impuesto), { currencyID: mon }),
    el("cac:TaxCategory", null, esquema(id, nombre, codigo)));
}

/** En facturas y boletas van todos los subtotales; en las notas, solo los que tienen importe. */
function totalImpuestos(tot: J, mon: string, soloConImporte: boolean): string {
  const icb = Number(tot.total_icbper ?? 0);
  const isc = Number(tot.total_isc ?? 0);
  const sub = (base: unknown, imp: unknown, id: string, nom: string, cod: string) =>
    (!soloConImporte || Number(base ?? 0) !== 0) && subtotal(base, imp, mon, id, nom, cod);
  return el("cac:TaxTotal", null,
    t("cbc:TaxAmount", n2(Number(tot.total_igv ?? 0) + isc + icb), { currencyID: mon }),
    sub(tot.total_gravado, tot.total_igv, "1000", "IGV", "VAT"),
    sub(tot.total_inafecto, 0, "9998", "INA", "FRE"),
    sub(tot.total_exonerado, 0, "9997", "EXO", "VAT"),
    sub(tot.total_gratuito, tot.total_igv_gratuito, "9996", "GRA", "FRE"),
    sub(tot.total_exportacion, 0, "9995", "EXP", "FRE"),
    icb > 0 && el("cac:TaxSubtotal", null,
      t("cbc:TaxAmount", n2(icb), { currencyID: mon }),
      el("cac:TaxCategory", null, esquema("7152", "ICBPER", "OTH"))));
}

function linea(it: J, i: number, mon: string, tipo: string, tasa: number): string {
  const afe = String(it.afectacion_igv ?? it.afectacion_igv_codigo ?? "10");
  const gratuita = GRATUITAS.has(afe);
  const gravada = Number(afe) >= 10 && Number(afe) <= 17;
  const [tid, tnom, tcod] = tributo(afe);
  const etiqueta = tipo === "07" ? "CreditNote" : tipo === "08" ? "DebitNote" : "Invoice";
  const cantidad = tipo === "07" ? "cbc:CreditedQuantity" : tipo === "08" ? "cbc:DebitedQuantity" : "cbc:InvoicedQuantity";
  const unidad = it.unidad ?? it.unidad_medida ?? "NIU";
  const icbCant = Number(it.icbper_cantidad ?? 0);
  const icb = Number(it.icbper ?? 0);
  return el(`cac:${etiqueta}Line`, null,
    t("cbc:ID", i + 1),
    t(cantidad, nu(it.cantidad), { unitCode: unidad }),
    t("cbc:LineExtensionAmount", n2(it.valor_venta), { currencyID: mon }),
    el("cac:PricingReference", null, el("cac:AlternativeConditionPrice", null,
      t("cbc:PriceAmount", nu(gratuita ? it.valor_unitario : it.precio_unitario), { currencyID: mon }),
      t("cbc:PriceTypeCode", gratuita ? "02" : "01"))),
    el("cac:TaxTotal", null,
      t("cbc:TaxAmount", n2(it.total_impuestos), { currencyID: mon }),
      el("cac:TaxSubtotal", null,
        t("cbc:TaxableAmount", n2(it.valor_venta), { currencyID: mon }),
        t("cbc:TaxAmount", n2(it.igv), { currencyID: mon }),
        el("cac:TaxCategory", null,
          t("cbc:Percent", nu(it.porcentaje_igv ?? (gravada ? tasa : 0))),
          t("cbc:TaxExemptionReasonCode", afe),
          esquema(tid, tnom, tcod))),
      icbCant > 0 && el("cac:TaxSubtotal", null,
        t("cbc:TaxAmount", n2(icb), { currencyID: mon }),
        t("cbc:BaseUnitMeasure", nu(it.cantidad), { unitCode: "NIU" }),
        el("cac:TaxCategory", null,
          t("cbc:PerUnitAmount", n2(icb / icbCant), { currencyID: mon }),
          esquema("7152", "ICBPER", "OTH")))),
    el("cac:Item", null,
      t("cbc:Description", it.descripcion ?? ""),
      it.codigo ? el("cac:SellersItemIdentification", null, t("cbc:ID", it.codigo)) : ""),
    el("cac:Price", null, t("cbc:PriceAmount", nu(gratuita ? 0 : it.valor_unitario), { currencyID: mon })));
}

/** Factura (01), boleta (03), nota de crédito (07) o de débito (08). */
export function comprobanteUbl(c: J, e: J, op: OpcionesUbl = {}): DocumentoUbl {
  const tipo = String(c.tipo ?? "");
  const mon = String(c.moneda ?? "PEN");
  const tot: J = c.totales ?? {};
  const tasa = op.tasaIgv ?? 18;
  const f = fechaLima(c.fecha_emision);
  const id = `${c.serie}-${correlativo(c.numero)}`;
  const nota = tipo === "07" || tipo === "08";
  const raiz = tipo === "07" ? "CreditNote" : tipo === "08" ? "DebitNote" : "Invoice";
  const ns = declaraciones({ "": `urn:oasis:names:specification:ubl:schema:xsd:${raiz}-2`, ...NS_BASE });
  const leyenda = t("cbc:Note", importeEnLetras(Number(tot.total ?? 0), mon), { languageLocaleID: "1000" });
  const afectado = nota ? `${c.ref?.serie ?? ""}-${correlativo(c.ref?.numero ?? 0)}` : "";
  const credito = c.forma_pago === "credito";

  const pagos = nota ? "" : [
    el("cac:PaymentTerms", null, t("cbc:ID", "FormaPago"), t("cbc:PaymentMeansID", credito ? "Credito" : "Contado"),
      credito && t("cbc:Amount", n2(tot.total_pagar ?? tot.total), { currencyID: mon })),
    ...(credito ? (c.cuotas ?? []) as J[] : []).map((q, i) =>
      el("cac:PaymentTerms", null, t("cbc:ID", "FormaPago"), t("cbc:PaymentMeansID", `Cuota${String(i + 1).padStart(3, "0")}`),
        t("cbc:Amount", n2(q.monto), { currencyID: mon }), t("cbc:PaymentDueDate", fechaLima(q.fecha_vencimiento).fecha))),
  ].join("");

  const valorVenta = Number(tot.total_gravado ?? 0) + Number(tot.total_exonerado ?? 0) + Number(tot.total_inafecto ?? 0) + Number(tot.total_exportacion ?? 0);
  const montos = tipo === "07"
    ? el("cac:LegalMonetaryTotal", null, t("cbc:PayableAmount", n2(tot.total), { currencyID: mon }))
    : el(tipo === "08" ? "cac:RequestedMonetaryTotal" : "cac:LegalMonetaryTotal", null,
      t("cbc:LineExtensionAmount", n2(valorVenta), { currencyID: mon }),
      t("cbc:TaxInclusiveAmount", n2(tot.total), { currencyID: mon }),
      t("cbc:PayableAmount", n2(tot.total), { currencyID: mon }));

  const cuerpo = [
    EXTENSION,
    t("cbc:UBLVersionID", "2.1"),
    t("cbc:CustomizationID", "2.0"),
    t("cbc:ID", id),
    t("cbc:IssueDate", f.fecha),
    t("cbc:IssueTime", f.hora),
    !nota && t("cbc:InvoiceTypeCode", tipo, { listID: c.tipo_operacion ?? "0101" }),
    leyenda,
    t("cbc:DocumentCurrencyCode", mon),
    nota && el("cac:DiscrepancyResponse", null,
      t("cbc:ReferenceID", afectado), t("cbc:ResponseCode", c.motivo_codigo ?? ""),
      t("cbc:Description", c.motivo_descripcion ?? c.motivo_texto ?? "Sin sustento")),
    nota && el("cac:BillingReference", null, el("cac:InvoiceDocumentReference", null,
      t("cbc:ID", afectado), t("cbc:DocumentTypeCode", c.ref?.tipo ?? "01"))),
    firmaCab(e, op.firmaUri ?? "#PerchaSign"),
    emisor(e),
    cliente(c.cliente ?? {}),
    pagos,
    totalImpuestos(tot, mon, nota),
    montos,
    ...((c.items ?? []) as J[]).map((it, i) => linea(it, i, mon, tipo, tasa)),
  ].filter((x) => typeof x === "string").join("");

  return { xml: `<${raiz}${ns}>${cuerpo}</${raiz}>`, ns, nombre: `${e.ruc}-${tipo}-${id}` };
}

function cabeceraLote(e: J, version: string, custom: string, id: string, ref: string, emision: string, uri: string): string {
  return [
    EXTENSION,
    t("cbc:UBLVersionID", version),
    t("cbc:CustomizationID", custom),
    t("cbc:ID", id),
    t("cbc:ReferenceDate", ref),
    t("cbc:IssueDate", emision),
    firmaCab(e, uri),
    el("cac:AccountingSupplierParty", null,
      t("cbc:CustomerAssignedAccountID", e.ruc),
      t("cbc:AdditionalAccountID", "6"),
      el("cac:Party", null, el("cac:PartyLegalEntity", null, t("cbc:RegistrationName", e.razon_social)))),
  ].join("");
}

/** Resumen diario de boletas (RC). */
/** Guía de remisión remitente (09), versión 2022. Sin las columnas de la DAM ni contenedores: es ropa. */
export function guiaUbl(g: J, e: J, comp: J | null, op: OpcionesUbl = {}): DocumentoUbl {
  const f = fechaLima(g.fecha), id = `${g.serie}-${correlativo(g.numero)}`, ns = declaraciones({ "": "urn:oasis:names:specification:ubl:schema:xsd:DespatchAdvice-2", ...NS_BASE });
  const cat = (n: string, nombre: string, lista = "list") => ({ [`${lista}AgencyName`]: "PE:SUNAT", [`${lista}Name`]: nombre, [`${lista}URI`]: `urn:pe:gob:sunat:cpe:see:gem:catalogos:catalogo${n}` });
  const doc = (tipo: unknown, num: unknown) => t("cbc:ID", num, { schemeID: tipo, ...cat("06", "Documento de Identidad", "scheme") });
  const parte = (raiz: string, tipo: unknown, num: unknown, nombre: unknown) => el(raiz, null, el("cac:Party", null, el("cac:PartyIdentification", null, doc(tipo, num)), el("cac:PartyLegalEntity", null, t("cbc:RegistrationName", nombre))));
  // El establecimiento solo se exige entre locales propios; en una venta sobra y un código mal puesto la haría rechazar.
  const lugar = (raiz: string, l: J) => el(raiz, null, t("cbc:ID", l.ubigeo, { schemeAgencyName: "PE:INEI", schemeName: "Ubigeos" }), g.motivo === "04" && t("cbc:AddressTypeCode", l.codigo, { listID: e.ruc }), el("cac:AddressLine", null, t("cbc:Line", l.direccion)));
  const empresa = g.transporte === "empresa", c = g.conductor as J | null, tr = g.transportista as J | null;
  const cuerpo = [
    EXTENSION, t("cbc:UBLVersionID", "2.1"), t("cbc:CustomizationID", "2.0"), t("cbc:ID", id), t("cbc:IssueDate", f.fecha), t("cbc:IssueTime", f.hora),
    t("cbc:DespatchAdviceTypeCode", "09", cat("01", "Tipo de Documento")), g.nota && t("cbc:Note", g.nota),
    comp && el("cac:AdditionalDocumentReference", null, t("cbc:ID", `${comp.serie}-${comp.numero}`), t("cbc:DocumentTypeCode", comp.tipo, cat("61", "Documento relacionado al transporte")), t("cbc:DocumentType", comp.tipo === "01" ? "Factura" : "Boleta de Venta"),
      el("cac:IssuerParty", null, el("cac:PartyIdentification", null, doc("6", e.ruc)))),
    firmaCab(e, op.firmaUri ?? "#PerchaSign"),
    parte("cac:DespatchSupplierParty", "6", e.ruc, e.razon_social), parte("cac:DeliveryCustomerParty", g.destinatario.tipo_doc, g.destinatario.num_doc, g.destinatario.nombre),
    el("cac:Shipment", null, t("cbc:ID", "SUNAT_Envio"), t("cbc:HandlingCode", g.motivo, cat("20", "Motivo de traslado")), t("cbc:HandlingInstructions", g.motivo === "01" ? "Venta" : "Traslado entre establecimientos de la misma empresa"),
      t("cbc:GrossWeightMeasure", redondear(Number(g.peso), 3).toFixed(3), { unitCode: "KGM" }), t("cbc:TotalTransportHandlingUnitQuantity", g.bultos), g.transporte === "auto" && t("cbc:SpecialInstructions", "SUNAT_Envio_IndicadorTrasladoVehiculoM1L"),
      el("cac:ShipmentStage", null, t("cbc:TransportModeCode", empresa ? "01" : "02", cat("18", "Modalidad de traslado")),
        !empresa && el("cac:TransitPeriod", null, t("cbc:StartDate", g.fecha_traslado)),
        empresa && el("cac:CarrierParty", null, el("cac:PartyIdentification", null, t("cbc:ID", tr!.ruc, { schemeID: "6" })), el("cac:PartyLegalEntity", null, t("cbc:RegistrationName", tr!.nombre), tr!.mtc && t("cbc:CompanyID", tr!.mtc))),
        empresa && el("cac:LoadingTransportEvent", null, t("cbc:OccurrenceDate", g.fecha_traslado)),
        c && el("cac:DriverPerson", null, doc(c.tipo_doc, c.num_doc), t("cbc:FirstName", c.nombres), t("cbc:FamilyName", c.apellidos), t("cbc:JobTitle", "Principal"), el("cac:IdentityDocumentReference", null, t("cbc:ID", c.licencia)))),
      el("cac:Delivery", null, lugar("cac:DeliveryAddress", g.llegada), el("cac:Despatch", null, lugar("cac:DespatchAddress", g.partida))),
      g.placa && el("cac:TransportHandlingUnit", null, el("cac:TransportEquipment", null, t("cbc:ID", g.placa)))),
    ...((g.items ?? []) as J[]).map((i, n) => el("cac:DespatchLine", null, t("cbc:ID", n + 1), t("cbc:DeliveredQuantity", nu(i.cantidad), { unitCode: "NIU" }), el("cac:OrderLineReference", null, t("cbc:LineID", n + 1)),
      el("cac:Item", null, t("cbc:Description", i.descripcion), i.codigo && el("cac:SellersItemIdentification", null, t("cbc:ID", i.codigo))))),
  ].filter((x) => typeof x === "string").join("");
  return { xml: `<DespatchAdvice${ns}>${cuerpo}</DespatchAdvice>`, ns, nombre: `${e.ruc}-09-${id}` };
}

export function resumenUbl(r: J, e: J, op: OpcionesUbl = {}): DocumentoUbl {
  const ref = fechaLima(r.fecha_generacion).fecha;
  const em = fechaLima(r.fecha_comunicacion);
  const id = `RC-${em.compacta}-${r.correlativo ?? 1}`;
  const mon = "PEN";
  const ns = declaraciones({ "": "urn:sunat:names:specification:ubl:peru:schema:xsd:SummaryDocuments-1", ...NS_BASE, sac: NS_SAC });
  const lineas = ((r.boletas ?? []) as J[]).map((b, i) => {
    const pago = (monto: unknown, cod: string) => el("sac:BillingPayment", null,
      t("cbc:PaidAmount", n2(monto), { currencyID: mon }), t("cbc:InstructionID", cod));
    const impuesto = (monto: unknown, id: string, nombre: string, codigo: string, pct?: unknown) => el("cac:TaxTotal", null,
      t("cbc:TaxAmount", n2(monto), { currencyID: mon }),
      el("cac:TaxSubtotal", null, t("cbc:TaxAmount", n2(monto), { currencyID: mon }),
        el("cac:TaxCategory", null, pct !== undefined && t("cbc:Percent", n2(pct)), esquema(id, nombre, codigo))));
    return el("sac:SummaryDocumentsLine", null,
      t("cbc:LineID", i + 1),
      t("cbc:DocumentTypeCode", b.tipo ?? "03"),
      t("cbc:ID", `${b.serie}-${correlativo(b.numero)}`),
      el("cac:AccountingCustomerParty", null,
        t("cbc:CustomerAssignedAccountID", b.cliente_num_doc || "-"),
        t("cbc:AdditionalAccountID", b.cliente_tipo_doc ?? "0")),
      el("cac:Status", null, t("cbc:ConditionCode", b.estado ?? "1")),
      t("sac:TotalAmount", n2(b.total), { currencyID: mon }),
      pago(b.gravado, "01"),
      Number(b.exonerado ?? 0) !== 0 && pago(b.exonerado, "02"),
      Number(b.inafecto ?? 0) !== 0 && pago(b.inafecto, "03"),
      impuesto(b.igv, "1000", "IGV", "VAT", b.porcentaje_igv ?? op.tasaIgv ?? 18),
      Number(b.icbper ?? 0) !== 0 && impuesto(b.icbper, "7152", "ICBPER", "OTH"));
  }).join("");
  return {
    xml: `<SummaryDocuments${ns}>${cabeceraLote(e, "2.0", "1.1", id, ref, em.fecha, op.firmaUri ?? "#PerchaSign")}${lineas}</SummaryDocuments>`,
    ns, nombre: `${e.ruc}-${id}`,
  };
}

/** Comunicación de baja (RA) de facturas y notas. */
export function bajaUbl(b: J, e: J, op: OpcionesUbl = {}): DocumentoUbl {
  const ref = fechaLima(b.fecha_generacion).fecha;
  const em = fechaLima(b.fecha_comunicacion);
  const id = `RA-${em.compacta}-${b.correlativo ?? 1}`;
  const ns = declaraciones({ "": "urn:sunat:names:specification:ubl:peru:schema:xsd:VoidedDocuments-1", ...NS_BASE, sac: NS_SAC });
  const lineas = ((b.documentos ?? []) as J[]).map((d, i) => el("sac:VoidedDocumentsLine", null,
    t("cbc:LineID", i + 1),
    t("cbc:DocumentTypeCode", d.tipo ?? "01"),
    t("sac:DocumentSerialID", d.serie ?? ""),
    t("sac:DocumentNumberID", Math.trunc(Number(d.numero ?? 0))),
    t("sac:VoidReasonDescription", d.motivo || "Error en el comprobante"))).join("");
  return {
    xml: `<VoidedDocuments${ns}>${cabeceraLote(e, "2.0", "1.0", id, ref, em.fecha, op.firmaUri ?? "#PerchaSign")}${lineas}</VoidedDocuments>`,
    ns, nombre: `${e.ruc}-${id}`,
  };
}

export { texto };
