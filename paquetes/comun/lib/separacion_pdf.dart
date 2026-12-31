/// Constancia de una separación, en ticket. No es un comprobante de pago.
library;

import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;

import 'src/formato.dart';
import 'src/impresion.dart';
import 'src/modelos.dart';
import 'src/pdf_base.dart';

Future<Uint8List> separacionPdf(Mapa x, {required String tienda, String direccion = '', required LetrasPdf letras, Impresion diseno = const Impresion(), Uint8List? logo}) {
  final k = TicketPdf(diseno, letras, logo: logo), total = decimal(x['total']), pagado = decimal(x['pagado']);
  final abonos = listaDe(x['separacion_abonos'])..sort((a, b) => '${a['created_at']}'.compareTo('${b['created_at']}'));
  return k.armar([
    ...k.cabeza(tienda, [direccion]), k.raya(),
    k.documento('SEPARACIÓN', 'N.° ${x['numero']}'), pw.SizedBox(height: 4),
    pw.Text('Fecha: ${momento(x['created_at'])}', style: k.s8), pw.Text('Cliente: ${x['nombre']}', style: k.s8), pw.Text('Celular: ${x['telefono'] ?? ''}', style: k.s8), k.raya(),
    for (final i in listaDe(x['separacion_items'])) k.fila('${i['cantidad']} x ${i['descripcion']}, talla ${i['talla']} ${'${i['color']}'.toLowerCase()}', numero2(decimal(i['total']))), k.raya(),
    k.fila('Total', soles(total), e: k.b8), for (final a in abonos) k.fila('${decimal(a['monto']) < 0 ? 'Devuelto' : 'Dejó'} ${momento(a['created_at'])}, ${nombresMedio['${a['medio']}'] ?? a['medio']}', numero2(decimal(a['monto']).abs())),
    k.fila('LE FALTA', soles(redondear(total - pagado)), e: pw.TextStyle(fontSize: 11 * k.k, fontWeight: pw.FontWeight.bold)), k.raya(),
    pw.Text('Se guarda hasta el ${fecha(DateTime.parse('${x['vence']}T00:00:00Z'))}', textAlign: k.al, style: k.b8), pw.SizedBox(height: 4),
    pw.Text('Constancia interna. No es comprobante de pago: se emite al entregar las prendas.', textAlign: k.al, style: k.s7),
  ]);
}
