/// Constancia de una separación, en ticket de 80 mm. No es un comprobante de pago.
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'comprobante_pdf.dart' show LetrasPdf;
import 'src/formato.dart';
import 'src/modelos.dart';

Future<Uint8List> separacionPdf(Mapa x, {required String tienda, String direccion = '', required LetrasPdf letras}) {
  final doc = pw.Document(theme: letras.tema), s8 = const pw.TextStyle(fontSize: 8), b8 = pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold), total = decimal(x['total']), pagado = decimal(x['pagado']);
  final raya = pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 5), child: pw.Container(height: .7, color: PdfColors.grey600));
  pw.Widget fila(String a, String b, {pw.TextStyle? e}) => pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 1.2), child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [pw.Expanded(child: pw.Text(a, style: e ?? s8)), pw.SizedBox(width: 6), pw.Text(b, style: e ?? s8)]));
  final abonos = listaDe(x['separacion_abonos'])..sort((a, b) => '${a['created_at']}'.compareTo('${b['created_at']}'));
  doc.addPage(pw.Page(pageFormat: const PdfPageFormat(80 * PdfPageFormat.mm, double.infinity, marginAll: 4.5 * PdfPageFormat.mm), build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, mainAxisSize: pw.MainAxisSize.min, children: [
    pw.Text(tienda, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)), if (direccion.isNotEmpty) pw.Text(direccion, textAlign: pw.TextAlign.center, style: s8), raya,
    pw.Text('SEPARACIÓN N.° ${x['numero']}', textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)), pw.SizedBox(height: 4),
    pw.Text('Fecha: ${momento(x['created_at'])}', style: s8), pw.Text('Cliente: ${x['nombre']}', style: s8), pw.Text('Celular: ${x['telefono'] ?? ''}', style: s8), raya,
    for (final i in listaDe(x['separacion_items'])) fila('${i['cantidad']} x ${i['descripcion']}, talla ${i['talla']} ${'${i['color']}'.toLowerCase()}', numero2(decimal(i['total']))), raya,
    fila('Total', soles(total), e: b8), for (final a in abonos) fila('${decimal(a['monto']) < 0 ? 'Devuelto' : 'Dejó'} ${momento(a['created_at'])}, ${nombresMedio['${a['medio']}'] ?? a['medio']}', numero2(decimal(a['monto']).abs())),
    fila('LE FALTA', soles(redondear(total - pagado)), e: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)), raya,
    pw.Text('Se guarda hasta el ${fecha(DateTime.parse('${x['vence']}T00:00:00Z'))}', textAlign: pw.TextAlign.center, style: b8), pw.SizedBox(height: 4),
    pw.Text('Constancia interna. No es comprobante de pago: se emite al entregar las prendas.', textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 7)),
  ])));
  return doc.save();
}
