/// Representación impresa de una guía de remisión, en hoja A4. Acompaña a las prendas en el camino.
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'comprobante_pdf.dart' show LetrasPdf;
import 'src/formato.dart';
import 'src/modelos.dart';

const nombresTransporte = {'auto': 'Auto o moto', 'camion': 'Camioneta de carga o camión', 'empresa': 'Empresa de transporte'};

Future<Uint8List> guiaPdf(Mapa g, {required Mapa tienda, String? comprobante, Map<String, String> distritos = const {}, required LetrasPdf letras}) {
  final numero = numeroComprobante(g['serie'], g['numero']), practica = g['estado'] == 'prueba', de = g['partida'] as Map, a = g['llegada'] as Map, quien = g['destinatario'] as Map, cond = g['conductor'] as Map?, emp = g['transportista'] as Map?;
  final doc = pw.Document(title: numero, theme: letras.tema), n = pw.TextStyle(fontWeight: pw.FontWeight.bold), dia = fecha(DateTime.parse('${g['fecha_traslado']}T00:00:00Z'));
  String lugar(Map l) => ['${l['direccion']}', distritos['${l['ubigeo']}'] ?? ''].where((x) => x.isNotEmpty).join(', ');
  pw.Widget caja(String t, List<(String, String)> l) => pw.Container(width: double.infinity, margin: const pw.EdgeInsets.only(bottom: 9), padding: const pw.EdgeInsets.all(9), decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey500, width: .7), borderRadius: pw.BorderRadius.circular(4)), child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
    pw.Text(t, style: n.copyWith(fontSize: 10)), pw.SizedBox(height: 4),
    for (final (x, y) in l) if (y.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 1.3), child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.SizedBox(width: 120, child: pw.Text(x, style: const pw.TextStyle(color: PdfColors.grey700))), pw.Expanded(child: pw.Text(y))])),
  ]));
  final enlace = '${g['enlace_sunat'] ?? ''}';
  doc.addPage(pw.MultiPage(pageTheme: pw.PageTheme(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(34), theme: letras.tema, buildBackground: !practica ? null : (_) => pw.FullPage(ignoreMargins: true, child: pw.Center(child: pw.Transform.rotate(angle: .6, child: pw.Text('PRÁCTICA SIN VALOR', style: n.copyWith(fontSize: 56, color: PdfColors.grey300)))))), build: (_) => [
    pw.DefaultTextStyle.merge(style: const pw.TextStyle(fontSize: 9), child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.Text('${tienda['nombre']}', style: n.copyWith(fontSize: 17)), pw.SizedBox(height: 3), pw.Text('${tienda['razon_social'] ?? tienda['nombre']}'), pw.Text('${tienda['direccion'] ?? ''}')])),
        pw.Container(width: 210, padding: const pw.EdgeInsets.all(10), decoration: pw.BoxDecoration(border: pw.Border.all(width: 1), borderRadius: pw.BorderRadius.circular(4)), child: pw.Column(children: [pw.Text('RUC ${tienda['ruc']}', style: n.copyWith(fontSize: 11)), pw.SizedBox(height: 4), pw.Text('GUÍA DE REMISIÓN ELECTRÓNICA REMITENTE', textAlign: pw.TextAlign.center, style: n.copyWith(fontSize: 10)), pw.SizedBox(height: 4), pw.Text(numero, style: n.copyWith(fontSize: 13))])),
      ]), pw.SizedBox(height: 14),
      caja('Traslado', [('Motivo', g['motivo'] == '01' ? 'Venta' : 'Entre establecimientos de la misma empresa'), ('Emitida', '${fecha(DateTime.parse('${g['fecha_emision']}T00:00:00Z'))}, ${'${g['hora_emision']}'.substring(0, 5)}'), (emp == null ? 'Inicio del traslado' : 'Entrega al transportista', dia), ('Comprobante', comprobante ?? ''), ('Peso total', '${decimal(g['peso']).toStringAsFixed(3)} kg'), ('Bultos', '${g['bultos']}')]),
      caja('Destinatario', [('Nombre', '${quien['nombre']}'), (nombresDocumento['${quien['tipo_doc']}'] ?? 'Documento', '${quien['num_doc']}')]),
      caja('Ruta', [('Sale de', lugar(de)), ('Llega a', lugar(a))]),
      caja('Transporte', [('Modalidad', emp == null ? 'Transporte privado' : 'Transporte público'), ('Se lleva en', nombresTransporte['${g['transporte']}']!), ('Placa', '${g['placa'] ?? ''}'), if (cond != null) ...[('Conductor', '${cond['nombres']} ${cond['apellidos']}'), ('Documento', '${nombresDocumento['${cond['tipo_doc']}']} ${cond['num_doc']}'), ('Licencia', '${cond['licencia']}')], if (emp != null) ...[('Empresa', '${emp['nombre']}'), ('RUC', '${emp['ruc']}'), ('Registro MTC', '${emp['mtc'] ?? ''}')]]),
    ])),
    pw.TableHelper.fromTextArray(headers: ['Código', 'Prenda', 'Cantidad'], data: [for (final i in listaDe(g['items'])) ['${i['codigo'] ?? ''}', '${i['descripcion']}', '${i['cantidad']}']], headerStyle: n.copyWith(fontSize: 9), cellStyle: const pw.TextStyle(fontSize: 9), headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200), border: pw.TableBorder.all(color: PdfColors.grey400, width: .5), columnWidths: const {0: pw.FixedColumnWidth(90), 1: pw.FlexColumnWidth(), 2: pw.FixedColumnWidth(60)}, cellAlignments: const {2: pw.Alignment.centerRight}),
    pw.SizedBox(height: 10),
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        if ('${g['nota'] ?? ''}'.isNotEmpty) pw.Text('Nota: ${g['nota']}', style: const pw.TextStyle(fontSize: 9)), pw.SizedBox(height: 6),
        pw.Text(practica ? 'Guía de práctica. No sustenta el traslado.' : enlace.isEmpty ? 'SUNAT todavía no entrega su código QR. Vuelve a imprimirla cuando figure aceptada.' : 'Representación impresa de la guía de remisión electrónica remitente. El código QR abre la guía en SUNAT.', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
      ])),
      if (enlace.isNotEmpty) pw.BarcodeWidget(barcode: pw.Barcode.qrCode(errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium), data: enlace, drawText: false, width: 92, height: 92),
    ]),
  ]));
  return doc.save();
}
