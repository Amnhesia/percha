/// Etiquetas con código de barras para colgar en las prendas.
library;

import 'dart:typed_data';

import 'package:comun/comun.dart';
import 'package:comun/comprobante_pdf.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// [rollo] = etiquetas de 50 × 30 mm, una por página. Si no, hoja A4 de 3 × 9.
Future<Uint8List> etiquetasPdf(List<(Prenda, Variante, int)> lista, {required String tienda, required LetrasPdf letras, required bool rollo}) {
  const mm = PdfPageFormat.mm;
  final doc = pw.Document(title: 'Etiquetas', theme: pw.ThemeData.withFont(base: pw.Font.ttf(letras.normal), bold: pw.Font.ttf(letras.negrita)));
  pw.Widget una(Prenda p, Variante v) => pw.Container(width: rollo ? 50 * mm : 63 * mm, height: rollo ? 30 * mm : 31 * mm, padding: pw.EdgeInsets.all(2.5 * mm), child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text(p.nombre, maxLines: 2, overflow: pw.TextOverflow.clip, style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
        pw.Text(v.color, maxLines: 1, style: const pw.TextStyle(fontSize: 6.5)),
      ])),
      pw.SizedBox(width: 4),
      pw.Text(v.talla, style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold)),
    ]),
    pw.Spacer(),
    pw.SizedBox(height: 8.5 * mm, child: pw.BarcodeWidget(barcode: pw.Barcode.code128(), data: v.barras ?? v.sku, drawText: false)),
    pw.SizedBox(height: 2),
    pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
      pw.Text(v.barras ?? v.sku, style: const pw.TextStyle(fontSize: 6)),
      pw.Text(soles(p.precioFinal), style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
    ]),
  ]));
  final todas = [for (final (p, v, n) in lista) for (var i = 0; i < n; i++) una(p, v)];
  if (rollo) {
    for (final e in todas) {
      doc.addPage(pw.Page(pageFormat: const PdfPageFormat(50 * mm, 30 * mm), margin: pw.EdgeInsets.zero, build: (_) => e));
    }
  } else {
    for (var i = 0; i < todas.length; i += 27) {
      doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(9 * mm), build: (_) => pw.Wrap(spacing: 1 * mm, runSpacing: 0, children: [
        for (final e in todas.skip(i).take(27)) pw.Container(decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400, width: .4)), child: e),
      ])));
    }
  }
  return doc.save();
}
