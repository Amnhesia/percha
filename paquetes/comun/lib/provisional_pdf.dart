/// Constancia de una venta hecha sin internet, en ticket de 80 mm. El comprobante se emite después.
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'comprobante_pdf.dart' show LetrasPdf;
import 'src/formato.dart';
import 'src/modelos.dart';

Future<Uint8List> provisionalPdf(Mapa v, {required String tienda, String direccion = '', required LetrasPdf letras}) {
  const s8 = pw.TextStyle(fontSize: 8);
  final doc = pw.Document(theme: letras.tema), d = v['datos'] as Map, raya = pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 5), child: pw.Container(height: .7, color: PdfColors.grey600));
  doc.addPage(pw.Page(pageFormat: const PdfPageFormat(80 * PdfPageFormat.mm, double.infinity, marginAll: 4.5 * PdfPageFormat.mm), build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, mainAxisSize: pw.MainAxisSize.min, children: [
    pw.Text(tienda, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)), if (direccion.isNotEmpty) pw.Text(direccion, textAlign: pw.TextAlign.center, style: s8), raya,
    pw.Text('CONSTANCIA DE VENTA', textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)), pw.Text('Comprobante por emitir', textAlign: pw.TextAlign.center, style: s8), pw.SizedBox(height: 4),
    pw.Text('Fecha: ${momento(d['fecha'])}', style: s8), pw.Text('Código: ${'${d['clave']}'.substring(0, 8).toUpperCase()}', style: s8), raya,
    for (final x in v['detalle'] as List) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 3), child: pw.Text('$x', style: s8)), raya,
    pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [pw.Text('TOTAL', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)), pw.Text(soles(decimal(v['total'])), style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold))]),
    pw.Text('Pago: ${listaDe(v['pagos']).map((p) => '${nombresMedio['${p['medio']}']} ${soles(decimal(p['monto']))}').join(', ')}', style: s8), raya,
    pw.Text('No es comprobante de pago. Pide tu boleta o factura a la tienda con este código.', textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 7)),
  ])));
  return doc.save();
}
