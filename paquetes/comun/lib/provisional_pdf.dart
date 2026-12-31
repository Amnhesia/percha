/// Constancia de una venta hecha sin internet. El comprobante se emite después.
library;

import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;

import 'src/formato.dart';
import 'src/impresion.dart';
import 'src/modelos.dart';
import 'src/pdf_base.dart';

Future<Uint8List> provisionalPdf(Mapa v, {required String tienda, String direccion = '', required LetrasPdf letras, Impresion diseno = const Impresion(), Uint8List? logo}) {
  final k = TicketPdf(diseno, letras, logo: logo), d = v['datos'] as Map;
  return k.armar([
    ...k.cabeza(tienda, [direccion]), k.raya(),
    k.documento('CONSTANCIA DE VENTA', 'Comprobante por emitir'), pw.SizedBox(height: 4),
    pw.Text('Fecha: ${momento(d['fecha'])}', style: k.s8), pw.Text('Código: ${'${d['clave']}'.substring(0, 8).toUpperCase()}', style: k.s8), k.raya(),
    for (final x in v['detalle'] as List) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 3), child: pw.Text('$x', style: k.s8)), k.raya(),
    k.fila('TOTAL', soles(decimal(v['total'])), e: pw.TextStyle(fontSize: 11 * k.k, fontWeight: pw.FontWeight.bold)),
    pw.Text('Pago: ${listaDe(v['pagos']).map((p) => '${nombresMedio['${p['medio']}']} ${soles(decimal(p['monto']))}').join(', ')}', style: k.s8), k.raya(),
    pw.Text('No es comprobante de pago. Pide tu boleta o factura a la tienda con este código.', textAlign: k.al, style: k.s7),
  ]);
}
