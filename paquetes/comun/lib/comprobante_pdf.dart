/// Representación impresa del comprobante: A4 y ticket de 80 mm. Va aparte de comun.dart para que la web solo la cargue si se usa.
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'src/formato.dart';
import 'src/importe_letras.dart';
import 'src/modelos.dart';
import 'src/seguimiento_shalom.dart';

export 'src/importe_letras.dart' show importeEnLetras;

class LetrasPdf {
  const LetrasPdf(this.normal, this.negrita);
  final ByteData normal, negrita;
  pw.ThemeData get tema => pw.ThemeData.withFont(base: pw.Font.ttf(normal), bold: pw.Font.ttf(negrita));
}

/// Constancia del pago confirmado, disponible aunque todavía falte emitir la boleta.
Future<Uint8List> ticketPagoPdf(Mapa pedido, String tienda, {required LetrasPdf letras}) async {
  if (pedido['pagado'] != true || pedido['estado'] == 'cancelado') throw StateError('Pago sin confirmar');
  final titulo = 'Pedido N.° ${pedido['numero']}';
  final doc = pw.Document(title: titulo, theme: letras.tema);
  final comp = pedido['comprobante'] as Map?;
  pw.Widget centro(String texto, double t) => pw.Text(texto, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: t, fontWeight: pw.FontWeight.bold));
  pw.Widget fila(String concepto, Object? monto) => pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 2), child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
    pw.Expanded(child: pw.Text(concepto)), pw.SizedBox(width: 5), pw.Text(soles(decimal(monto))),
  ]));
  doc.addPage(pw.Page(pageFormat: const PdfPageFormat(80 * PdfPageFormat.mm, double.infinity, marginAll: 4.5 * PdfPageFormat.mm),
    build: (_) => pw.DefaultTextStyle(style: const pw.TextStyle(fontSize: 9), child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, mainAxisSize: pw.MainAxisSize.min, children: [
      centro(tienda, 14), pw.SizedBox(height: 6), centro('TICKET DE PAGO', 11), centro(titulo, 10),
      if (pedido['pago_at'] != null) pw.Text(momento(pedido['pago_at']), textAlign: pw.TextAlign.center),
      pw.Divider(),
      for (final i in listaDe(pedido['items'])) fila([ '${i['cantidad']} × ${i['descripcion']}', i['talla'], i['color'] ].nonNulls.join(' · '), i['total']),
      if (decimal(pedido['costo_envio']) > 0) fila('Envío', pedido['costo_envio']),
      if (pedido['flete_destino'] == true) pw.Text('Flete por pagar en agencia'),
      if (decimal(pedido['descuento']) > 0) fila('Descuento incluido', pedido['descuento']),
      pw.Divider(),
      for (final a in listaDe(pedido['abonos'])) fila(nombresMedio[a['medio']] ?? 'Abono', a['monto']),
      centro('Total pagado   ${soles(decimal(pedido['total']))}', 12),
      pw.SizedBox(height: 8),
      centro(comp == null ? 'Comprobante pendiente de emisión' : '${nombresTipo[comp['tipo']] ?? 'Comprobante'} ${numeroComprobante(comp['serie'], comp['numero'])}', 9),
      if (pedido['courier'] == 'shalom') ...[pw.Divider(), pw.Text(SeguimientoShalom.pedido(pedido).paraImprimir)],
      pw.Divider(), pw.Text('Constancia de pago. No sustituye la boleta o factura.', textAlign: pw.TextAlign.center),
    ]))));
  return doc.save();
}

/// [datos] = respuesta de comprobante_publico: {comprobante, items, pagos, emisor}
Future<Uint8List> comprobantePdf(Mapa datos, {required bool ticket, required LetrasPdf letras, Uint8List? logo}) async {
  final c = Mapa.from(datos['comprobante'] as Map), e = Mapa.from(datos['emisor'] as Map), items = listaDe(datos['items']), pagos = listaDe(datos['pagos']);
  final doc = pw.Document(title: numeroComprobante(c['serie'], c['numero']), theme: letras.tema);
  final tipo = '${c['tipo']}', nv = tipo == 'NV', beta = c['entorno'] == 'beta', sinRuc = nv && e['ruc'] == null;       // una persona sin RUC no cobra IGV
  final nombre = switch (tipo) { '01' => 'FACTURA ELECTRÓNICA', '03' => 'BOLETA DE VENTA ELECTRÓNICA', '07' => 'NOTA DE CRÉDITO ELECTRÓNICA', _ => 'NOTA DE VENTA' };
  final numero = numeroComprobante(c['serie'], c['numero']);
  final f = DateTime.parse('${c['fecha_emision']}T00:00:00Z');
  final hora = '${c['hora_emision']}'.substring(0, 5);
  final total = decimal(c['total']);
  final docCliente = '${c['cliente_tipo_doc']}' == '0' ? '' : '${nombresDocumento['${c['cliente_tipo_doc']}']} ${c['cliente_num_doc']}';
  final direccion = [e['direccion'], e['distrito'], e['provincia'], e['departamento']].whereType<String>().where((x) => x.isNotEmpty).toSet().join(', ');
  // Contenido del QR según SUNAT: RUC|tipo|serie|número|IGV|total|fecha|tipo doc|número doc|hash
  final qr = [e['ruc'], tipo, c['serie'], c['numero'], numero2(decimal(c['total_igv'])).replaceAll(',', ''), numero2(total).replaceAll(',', ''), fechaIso(f), c['cliente_tipo_doc'], c['cliente_num_doc'], c['hash'] ?? ''].join('|');
  final anulado = c['estado'] == 'anulado';
  final img = logo == null ? null : pw.MemoryImage(logo);
  final gris = PdfColors.grey700;

  final totales = <(String, double)>[
    if (decimal(c['total_descuentos']) > 0) ('Descuento incluido', decimal(c['total_descuentos'])),
    if (!sinRuc && decimal(c['total_gravado']) > 0) ('Op. gravada', decimal(c['total_gravado'])),
    if (!sinRuc && decimal(c['total_exonerado']) > 0) ('Op. exonerada', decimal(c['total_exonerado'])),
    if (!sinRuc) ('IGV 18 %', decimal(c['total_igv'])),
    if (decimal(c['total_icbper']) > 0) ('ICBPER', decimal(c['total_icbper'])),
  ];
  final notas = <String>[
    if (tipo != '07' && datos['credito'] != null) 'Cuotas: ${[for (final q in listaDe((datos['credito'] as Map)['cuotas'])) '${soles(decimal(q['monto']))} el ${fecha(DateTime.parse('${q['vence']}T00:00:00Z'))}'].join(', ')}',
    if (tipo == '07') 'Modifica: ${nombresTipo['${c['ref_tipo']}']} ${numeroComprobante(c['ref_serie'], c['ref_numero'])}. Motivo: ${c['motivo']}',
    if ('${c['nota'] ?? ''}'.isNotEmpty) '${c['nota']}',
    if (datos['shalom'] case final Mapa envio) SeguimientoShalom(envio).paraImprimir,
  ];
  final leyenda = sinRuc ? 'Documento interno. No es comprobante de pago.' : nv ? 'Documento interno. No es comprobante de pago: pide tu boleta o factura.' : 'Representación impresa de la ${nombre.toLowerCase()}. Consúltala en la web de la tienda.';
  final aviso = anulado ? 'ANULADO' : (beta && !nv ? 'PRUEBA SIN VALOR TRIBUTARIO' : null);
  final credito = datos['credito'] as Map?;
  final formaPago = credito == null ? 'Contado' : 'Crédito por ${soles(decimal(credito['monto']))}';
  final cobro = pagos.map((p) => '${nombresMedio['${p['medio']}']} ${soles(decimal(p['monto']))}').join(', ');

  pw.Widget fila(String a, String b, {bool fuerte = false, double t = 9}) => pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 1.2), child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
    pw.Text(a, style: pw.TextStyle(fontSize: t, fontWeight: fuerte ? pw.FontWeight.bold : null)), pw.Text(b, style: pw.TextStyle(fontSize: t, fontWeight: fuerte ? pw.FontWeight.bold : null))]));

  if (ticket) {
    final s8 = pw.TextStyle(fontSize: 8), s8b = pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold);
    final raya = pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 5), child: pw.Container(height: .7, color: PdfColors.grey600));
    doc.addPage(pw.Page(pageFormat: const PdfPageFormat(80 * PdfPageFormat.mm, double.infinity, marginAll: 4.5 * PdfPageFormat.mm), build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, mainAxisSize: pw.MainAxisSize.min, children: [
      if (img != null) pw.Center(child: pw.Container(height: 42, margin: const pw.EdgeInsets.only(bottom: 6), child: pw.Image(img, fit: pw.BoxFit.contain))),
      pw.Text('${e['nombre']}', textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      if (!nv) pw.Text('${e['razon_social']}\nRUC ${e['ruc']}', textAlign: pw.TextAlign.center, style: s8),
      if (direccion.isNotEmpty) pw.Text(direccion, textAlign: pw.TextAlign.center, style: s8),
      if ('${e['telefono'] ?? ''}'.isNotEmpty) pw.Text('Tel. ${e['telefono']}', textAlign: pw.TextAlign.center, style: s8),
      raya,
      pw.Text('$nombre\n$numero', textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
      if (aviso != null) pw.Text(aviso, textAlign: pw.TextAlign.center, style: s8b),
      pw.SizedBox(height: 4),
      pw.Text('Fecha: ${fecha(f)} $hora', style: s8), pw.Text('Cliente: ${c['cliente_nombre']}', style: s8), if (docCliente.isNotEmpty) pw.Text(docCliente, style: s8),
      raya,
      for (final i in items) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 3), child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Text('${i['descripcion']}', style: s8),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text('${i['cantidad']} x ${numero2(decimal(i['precio']))}${decimal(i['descuento']) > 0 ? ' - ${numero2(decimal(i['descuento']))}' : ''}', style: s8), pw.Text(numero2(decimal(i['total']) - decimal(i['icbper'])), style: s8)]),
      ])),
      raya,
      for (final t in totales) fila(t.$1, numero2(t.$2), t: 8),
      fila('TOTAL', soles(total), fuerte: true, t: 11),
      pw.SizedBox(height: 3), pw.Text('Son: ${importeEnLetras(total, 'PEN')}', style: s8),
      if (cobro.isNotEmpty) pw.Text('${tipo == '07' ? 'Devolución' : 'Pago'}: $cobro', style: s8),
      for (final n in notas) pw.Text(n, style: s8),
      raya,
      if (!nv) pw.Center(child: pw.BarcodeWidget(barcode: pw.Barcode.qrCode(errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium), data: qr, drawText: false, width: 82, height: 82)),
      if (c['hash'] != null) pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: pw.Text('Resumen: ${c['hash']}', textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 7))),
      pw.SizedBox(height: 4), pw.Text(leyenda, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 7)),
      if ('${e['pie'] ?? ''}'.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 6), child: pw.Text('${e['pie']}', textAlign: pw.TextAlign.center, style: s8b)),
    ])));
    return doc.save();
  }

  pw.Widget celda(String t, {pw.TextAlign a = pw.TextAlign.left, bool b = false}) => pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 6), child: pw.Text(t, textAlign: a, style: pw.TextStyle(fontSize: 9, fontWeight: b ? pw.FontWeight.bold : null)));
  doc.addPage(pw.MultiPage(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(36),
    header: (x) => x.pageNumber > 1 ? pw.Padding(padding: const pw.EdgeInsets.only(bottom: 10), child: pw.Text('$nombre $numero', style: pw.TextStyle(fontSize: 9, color: gris))) : pw.SizedBox(),
    footer: (x) => pw.Align(alignment: pw.Alignment.centerRight, child: pw.Text('Página ${x.pageNumber} de ${x.pagesCount}', style: pw.TextStyle(fontSize: 8, color: gris))),
    build: (_) => [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        if (img != null) pw.Container(width: 78, height: 60, margin: const pw.EdgeInsets.only(right: 14), child: pw.Image(img, fit: pw.BoxFit.contain)),
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('${e['nombre']}', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
          if (e['razon_social'] != e['nombre']) pw.Text('${e['razon_social']}', style: const pw.TextStyle(fontSize: 10)),
          if (direccion.isNotEmpty) pw.Text(direccion, style: pw.TextStyle(fontSize: 9, color: gris)),
          pw.Text([e['telefono'], e['correo']].whereType<String>().where((x) => x.isNotEmpty).join('   '), style: pw.TextStyle(fontSize: 9, color: gris)),
        ])),
        pw.Container(width: 190, padding: const pw.EdgeInsets.all(12), decoration: pw.BoxDecoration(border: pw.Border.all(width: 1.2)), child: pw.Column(children: [
          if (!nv) pw.Text('RUC ${e['ruc']}', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          pw.Text(nombre, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          pw.Text(numero, style: const pw.TextStyle(fontSize: 12)),
        ])),
      ]),
      if (aviso != null) pw.Container(margin: const pw.EdgeInsets.only(top: 10), padding: const pw.EdgeInsets.all(6), color: PdfColors.grey200, child: pw.Center(child: pw.Text(aviso, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)))),
      pw.SizedBox(height: 14),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('${c['cliente_nombre']}', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)), if (docCliente.isNotEmpty) pw.Text(docCliente, style: const pw.TextStyle(fontSize: 9)),
          if ('${c['cliente_direccion'] ?? ''}'.isNotEmpty) pw.Text('${c['cliente_direccion']}', style: const pw.TextStyle(fontSize: 9))])),
        pw.Text('Fecha: ${fecha(f)} $hora\nMoneda: Soles\nForma de pago: $formaPago', textAlign: pw.TextAlign.right, style: const pw.TextStyle(fontSize: 9)),
      ]),
      pw.SizedBox(height: 12),
      pw.Table(columnWidths: const {0: pw.FixedColumnWidth(40), 1: pw.FlexColumnWidth(), 2: pw.FixedColumnWidth(64), 3: pw.FixedColumnWidth(60), 4: pw.FixedColumnWidth(70)},
        border: const pw.TableBorder(horizontalInside: pw.BorderSide(width: .4, color: PdfColors.grey400), bottom: pw.BorderSide(width: .8)), children: [
          pw.TableRow(repeat: true, decoration: const pw.BoxDecoration(color: PdfColors.grey200), children: [celda('Cant.', b: true), celda('Descripción', b: true), celda('Precio', a: pw.TextAlign.right, b: true), celda('Dscto.', a: pw.TextAlign.right, b: true), celda('Importe', a: pw.TextAlign.right, b: true)]),
          for (final i in items) pw.TableRow(children: [celda('${i['cantidad']}'), celda('${i['descripcion']}${i['codigo'] == null ? '' : '\n${i['codigo']}'}'), celda(numero2(decimal(i['precio'])), a: pw.TextAlign.right),
            celda(decimal(i['descuento']) > 0 ? numero2(decimal(i['descuento'])) : '', a: pw.TextAlign.right), celda(numero2(decimal(i['total']) - decimal(i['icbper'])), a: pw.TextAlign.right)]),
        ]),
      pw.SizedBox(height: 12),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        if (!nv) pw.BarcodeWidget(barcode: pw.Barcode.qrCode(errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium), data: qr, drawText: false, width: 84, height: 84),
        pw.SizedBox(width: 14),
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('Son: ${importeEnLetras(total, 'PEN')}', style: const pw.TextStyle(fontSize: 9)),
          if (cobro.isNotEmpty) pw.Text('${tipo == '07' ? 'Devolución' : 'Pago'}: $cobro', style: const pw.TextStyle(fontSize: 9)),
          for (final n in notas) pw.Text(n, style: const pw.TextStyle(fontSize: 9)),
          if (c['hash'] != null) pw.Text('Resumen: ${c['hash']}', style: pw.TextStyle(fontSize: 8, color: gris)),
          pw.Text(leyenda, style: pw.TextStyle(fontSize: 8, color: gris)),
        ])),
        pw.SizedBox(width: 14),
        pw.SizedBox(width: 170, child: pw.Column(children: [for (final t in totales) fila(t.$1, numero2(t.$2)), pw.Divider(height: 6, thickness: .8), fila('Total', soles(total), fuerte: true, t: 13)])),
      ]),
      if ('${e['pie'] ?? ''}'.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 18), child: pw.Center(child: pw.Text('${e['pie']}', style: const pw.TextStyle(fontSize: 10)))),
    ]));
  return doc.save();
}
