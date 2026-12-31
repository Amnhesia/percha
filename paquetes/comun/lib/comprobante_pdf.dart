/// Representación impresa del comprobante: hoja A4 o A5 y ticket de 80 o 58 mm, con el diseño de la tienda.
/// Va aparte de comun.dart para que la web solo la cargue si se usa.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'src/formato.dart';
import 'src/importe_letras.dart';
import 'src/impresion.dart';
import 'src/modelos.dart';
import 'src/pdf_base.dart';
import 'src/seguimiento_shalom.dart';

export 'src/importe_letras.dart' show importeEnLetras;
export 'src/pdf_base.dart' show LetrasPdf;

/// Constancia del pago confirmado, disponible aunque todavía falte emitir la boleta.
Future<Uint8List> ticketPagoPdf(Mapa pedido, String tienda, {required LetrasPdf letras, Impresion diseno = const Impresion(), Uint8List? logo}) async {
  if (pedido['pagado'] != true || pedido['estado'] == 'cancelado') throw StateError('Pago sin confirmar');
  final k = TicketPdf(diseno, letras, logo: logo), titulo = 'Pedido N.° ${pedido['numero']}', comp = pedido['comprobante'] as Map?;
  pw.Widget centro(String x, pw.TextStyle e) => pw.Text(x, textAlign: k.al, style: e);
  return k.armar(titulo: titulo, [
    ...k.cabeza(tienda, const []), pw.SizedBox(height: 5), k.documento('TICKET DE PAGO', titulo),
    if (pedido['pago_at'] != null) centro(momento(pedido['pago_at']), k.s8),
    k.raya(),
    for (final i in listaDe(pedido['items'])) k.fila(['${i['cantidad']} × ${i['descripcion']}', i['talla'], i['color']].nonNulls.join(' · '), soles(decimal(i['total']))),
    if (decimal(pedido['costo_envio']) > 0) k.fila('Envío', soles(decimal(pedido['costo_envio']))),
    if (pedido['flete_destino'] == true) pw.Text('Flete por pagar en agencia', style: k.s8),
    if (decimal(pedido['descuento']) > 0) k.fila('Descuento incluido', soles(decimal(pedido['descuento']))),
    k.raya(),
    for (final a in listaDe(pedido['abonos'])) k.fila(nombresMedio[a['medio']] ?? 'Abono', soles(decimal(a['monto']))),
    k.fila('Total pagado', soles(decimal(pedido['total'])), e: pw.TextStyle(fontSize: 11.5 * k.k, fontWeight: pw.FontWeight.bold)),
    pw.SizedBox(height: 6),
    centro(comp == null ? 'Comprobante pendiente de emisión' : '${nombresTipo[comp['tipo']] ?? 'Comprobante'} ${numeroComprobante(comp['serie'], comp['numero'])}', k.b8),
    if (pedido['courier'] == 'shalom') ...[k.raya(), pw.Text(SeguimientoShalom.pedido(pedido).paraImprimir, style: k.s8)],
    k.raya(), centro('Constancia de pago. No sustituye la boleta o factura.', k.s7),
  ]);
}

/// Todo lo que lleva el comprobante, ya redactado. Lo usan la hoja y el ticket.
class _Cpe {
  _Cpe(Mapa datos, this.i) : c = Mapa.from(datos['comprobante'] as Map), e = Mapa.from(datos['emisor'] as Map), items = listaDe(datos['items']), pagos = listaDe(datos['pagos']), credito = datos['credito'] as Map?, shalom = datos['shalom'];
  final Impresion i;
  final Mapa c, e;
  final List<Mapa> items, pagos;
  final Map? credito;
  final Object? shalom;

  late final tipo = '${c['tipo']}', nv = tipo == 'NV', beta = c['entorno'] == 'beta', sinRuc = nv && e['ruc'] == null;       // una persona sin RUC no cobra IGV
  late final nombre = switch (tipo) { '01' => 'FACTURA ELECTRÓNICA', '03' => 'BOLETA DE VENTA ELECTRÓNICA', '07' => 'NOTA DE CRÉDITO ELECTRÓNICA', _ => 'NOTA DE VENTA' };
  late final numero = numeroComprobante(c['serie'], c['numero']);
  late final f = DateTime.parse('${c['fecha_emision']}T00:00:00Z');
  late final hora = '${c['hora_emision']}'.substring(0, 5), total = decimal(c['total']);
  late final docCliente = '${c['cliente_tipo_doc']}' == '0' ? '' : '${nombresDocumento['${c['cliente_tipo_doc']}']} ${c['cliente_num_doc']}';
  late final direccion = direccionEmisor(e), razon = '${e['razon_social'] ?? ''}', marca = '${e['nombre'] ?? ''}', pie = '${e['pie'] ?? ''}';

  /// Contenido del QR según SUNAT: RUC|tipo|serie|número|IGV|total|fecha|tipo doc|número doc|hash
  late final qr = [e['ruc'], tipo, c['serie'], c['numero'], numero2(decimal(c['total_igv'])).replaceAll(',', ''), numero2(total).replaceAll(',', ''), fechaIso(f), c['cliente_tipo_doc'], c['cliente_num_doc'], c['hash'] ?? ''].join('|');
  late final totales = <(String, double)>[
    if (decimal(c['total_descuentos']) > 0) ('Descuento incluido', decimal(c['total_descuentos'])),
    if (!sinRuc && decimal(c['total_gravado']) > 0) ('Op. gravada', decimal(c['total_gravado'])),
    if (!sinRuc && decimal(c['total_exonerado']) > 0) ('Op. exonerada', decimal(c['total_exonerado'])),
    if (!sinRuc) ('IGV 18 %', decimal(c['total_igv'])),
    if (decimal(c['total_icbper']) > 0) ('ICBPER', decimal(c['total_icbper'])),
  ];
  late final notas = <String>[
    if (tipo != '07' && credito != null) 'Cuotas: ${[for (final q in listaDe(credito!['cuotas'])) '${soles(decimal(q['monto']))} el ${fecha(DateTime.parse('${q['vence']}T00:00:00Z'))}'].join(', ')}',
    if (tipo == '07') 'Modifica: ${nombresTipo['${c['ref_tipo']}']} ${numeroComprobante(c['ref_serie'], c['ref_numero'])}. Motivo: ${c['motivo']}',
    if ('${c['nota'] ?? ''}'.isNotEmpty) '${c['nota']}',
    if (shalom case final Mapa envio) SeguimientoShalom(envio).paraImprimir,
  ];
  late final leyenda = sinRuc ? 'Documento interno. No es comprobante de pago.' : nv ? 'Documento interno. No es comprobante de pago: pide tu boleta o factura.' : 'Representación impresa de la ${nombre.toLowerCase()}. Consúltala en la web de la tienda.';
  late final aviso = c['estado'] == 'anulado' ? 'ANULADO' : (beta && !nv ? 'PRUEBA SIN VALOR TRIBUTARIO' : null);
  late final formaPago = credito == null ? 'Contado' : 'Crédito por ${soles(decimal(credito!['monto']))}';
  late final cobro = !i.cobro ? '' : pagos.map((p) => '${nombresMedio['${p['medio']}']} ${soles(decimal(p['monto']))}').join(', ');
  String get rotuloCobro => tipo == '07' ? 'Devolución' : 'Pago';

  /// Teléfono, correo, web y redes: solo lo que la tienda eligió mostrar.
  late final contacto = <String>[
    if (i.telefono && '${e['telefono'] ?? ''}'.isNotEmpty) 'Tel. ${e['telefono']}', if (i.correo && '${e['correo'] ?? ''}'.isNotEmpty) '${e['correo']}', if (i.web && '${e['web'] ?? ''}'.isNotEmpty) '${e['web']}',
    if (i.redes) for (final (k, n) in const [('instagram', 'Instagram'), ('facebook', 'Facebook'), ('tiktok', 'TikTok')]) if ('${e[k] ?? ''}'.isNotEmpty) '$n: ${e[k]}',
  ];
  double importe(Mapa x) => decimal(x['total']) - decimal(x['icbper']);
}

/// [datos] = respuesta de comprobante_publico: {comprobante, items, pagos, emisor}. El diseño viene en emisor.impresion o en [diseno].
Future<Uint8List> comprobantePdf(Mapa datos, {required bool ticket, required LetrasPdf letras, Uint8List? logo, Impresion? diseno}) {
  final i = diseno ?? Impresion.de((datos['emisor'] as Map)['impresion']), x = _Cpe(datos, i);
  return ticket ? _ticket(x, letras, logo) : _Hoja(x, letras, logo).armar();
}

Future<Uint8List> _ticket(_Cpe x, LetrasPdf letras, Uint8List? logo) {
  final k = TicketPdf(x.i, letras, logo: logo), i = x.i;
  return k.armar(titulo: x.numero, [
    // La razón social, el RUC y la dirección van siempre.
    ...k.cabeza(x.marca, [if (!x.nv) '${x.razon}\nRUC ${x.e['ruc']}', x.direccion, ...x.contacto]),
    if (i.saludo.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: pw.Text(i.saludo, textAlign: k.al, style: k.b8)),
    k.raya(),
    k.documento(x.nombre, x.numero),
    if (x.aviso != null) pw.Text(x.aviso!, textAlign: k.al, style: k.b8),
    pw.SizedBox(height: 4),
    pw.Text('Fecha: ${fecha(x.f)} ${x.hora}', style: k.s8), pw.Text('Cliente: ${x.c['cliente_nombre']}', style: k.s8), if (x.docCliente.isNotEmpty) pw.Text(x.docCliente, style: k.s8),
    if ('${x.c['cliente_direccion'] ?? ''}'.isNotEmpty) pw.Text('${x.c['cliente_direccion']}', style: k.s8),
    if (!x.nv) pw.Text('Forma de pago: ${x.formaPago}', style: k.s8),
    k.raya(),
    for (final l in x.items) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 3), child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.Text('${l['descripcion']}', style: k.s8),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('${l['cantidad']} x ${numero2(decimal(l['precio']))}${decimal(l['descuento']) > 0 ? ' - ${numero2(decimal(l['descuento']))}' : ''}', style: k.s8), pw.Text(numero2(x.importe(l)), style: k.s8)]),
    ])),
    k.raya(),
    for (final t in x.totales) k.fila(t.$1, numero2(t.$2)),
    if (i.total == 'lleno') pw.Container(color: k.t.color, margin: const pw.EdgeInsets.only(top: 3), padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4), child: k.fila('TOTAL', soles(x.total), e: pw.TextStyle(fontSize: 11 * k.k, fontWeight: pw.FontWeight.bold, color: k.t.sobre)))
    else k.fila('TOTAL', soles(x.total), e: pw.TextStyle(fontSize: 11.5 * k.k, fontWeight: pw.FontWeight.bold)),
    pw.SizedBox(height: 3), pw.Text('Son: ${importeEnLetras(x.total, 'PEN')}', style: k.s8),
    if (x.cobro.isNotEmpty) pw.Text('${x.rotuloCobro}: ${x.cobro}', style: k.s8),
    for (final n in x.notas) pw.Text(n, style: k.s8),
    k.raya(),
    if (!x.nv) pw.Center(child: pw.BarcodeWidget(barcode: pw.Barcode.qrCode(errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium), data: x.qr, drawText: false, width: 82, height: 82)),
    if (x.c['hash'] != null) pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: pw.Text('Resumen: ${x.c['hash']}', textAlign: pw.TextAlign.center, style: k.s7)),
    pw.SizedBox(height: 4), pw.Text(x.leyenda, textAlign: pw.TextAlign.center, style: k.s7),
    if (i.condiciones.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 6), child: pw.Text(i.condiciones, textAlign: k.al, style: k.s7)),
    if (x.pie.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 6), child: pw.Text(x.pie, textAlign: pw.TextAlign.center, style: k.b8)),
  ]);
}

class _Hoja {
  _Hoja(this.x, LetrasPdf letras, Uint8List? logo) : i = x.i, t = TintaPdf(x.i, letras), img = logo == null || !x.i.conLogo ? null : pw.MemoryImage(logo), _tema = letras.tema;
  final _Cpe x;
  final Impresion i;
  final TintaPdf t;
  final pw.MemoryImage? img;
  final pw.ThemeData _tema;

  /// Media hoja: todo un poco más chico.
  late final k = i.hoja == 'A5' ? .74 : 1.0;
  late final formato = i.hoja == 'A5' ? PdfPageFormat.a5 : PdfPageFormat.a4;
  late final margen = 36 * k, columna = 158 * k;
  late final esq = pw.BorderRadius.circular(i.esquinas * k);

  pw.TextStyle st(double n, {bool b = false, PdfColor? c}) => pw.TextStyle(fontSize: n * k * t.cuerpo, fontWeight: b ? pw.FontWeight.bold : null, color: c);
  pw.EdgeInsets aire(double h, double v) => pw.EdgeInsets.symmetric(horizontal: h * k, vertical: v * k);
  pw.Widget sep(double n) => pw.SizedBox(height: n * k);

  Future<Uint8List> armar() {
    final cabeza = i.cabeza, lateral = cabeza == 'columna', banda = cabeza == 'banda', marco = cabeza == 'marco';
    final m = marco ? margen + 6 * k : margen;
    pw.Widget dentro(pw.Widget w) => banda ? pw.Padding(padding: pw.EdgeInsets.symmetric(horizontal: m), child: w) : w;
    final doc = pw.Document(title: x.numero, theme: _tema);
    doc.addPage(pw.MultiPage(
      pageTheme: pw.PageTheme(pageFormat: formato, theme: _tema, margin: banda ? pw.EdgeInsets.fromLTRB(0, 0, 0, m * .8) : pw.EdgeInsets.fromLTRB(lateral ? columna + 22 * k : m, m, m, m * .8), buildBackground: _fondo),
      header: (c) => c.pageNumber > 1 ? pw.Padding(padding: pw.EdgeInsets.fromLTRB(banda ? m : 0, banda ? m : 0, 0, 10 * k), child: pw.Text('${x.nombre} ${x.numero}', style: st(9, c: TintaPdf.gris))) : pw.SizedBox(),
      footer: (c) => pw.Padding(padding: pw.EdgeInsets.only(top: 6 * k, right: banda ? m : 0), child: pw.Align(alignment: pw.Alignment.centerRight, child: pw.Text('Página ${c.pageNumber} de ${c.pagesCount}', style: st(8, c: TintaPdf.gris)))),
      build: (_) => [
        _cabeza(m),
        if (x.aviso != null) dentro(pw.Container(width: double.infinity, margin: pw.EdgeInsets.only(top: 10 * k), padding: aire(6, 6), decoration: pw.BoxDecoration(color: PdfColors.grey200, borderRadius: esq), child: pw.Center(child: pw.Text(x.aviso!, style: st(10, b: true))))),
        if (i.saludo.isNotEmpty) dentro(pw.Padding(padding: pw.EdgeInsets.only(top: 12 * k), child: pw.Text(i.saludo, style: st(11, b: true, c: t.letra)))),
        dentro(pw.Padding(padding: pw.EdgeInsets.only(top: 14 * k, bottom: 12 * k), child: _cliente())),
        dentro(_tabla()),
        dentro(pw.Padding(padding: pw.EdgeInsets.only(top: 12 * k), child: _cierre())),
        if (i.condiciones.isNotEmpty) dentro(pw.Padding(padding: pw.EdgeInsets.only(top: 14 * k), child: pw.Text(i.condiciones, style: st(8.5, c: TintaPdf.gris)))),
        if (x.pie.isNotEmpty) dentro(pw.Padding(padding: pw.EdgeInsets.only(top: 18 * k), child: pw.Center(child: pw.Text(x.pie, textAlign: pw.TextAlign.center, style: st(10, b: i.cabeza != 'lado'))))),
      ]));
    return doc.save();
  }

  // ---------- Detrás de todo ----------
  pw.Widget _fondo(pw.Context c) {
    final primera = c.pageNumber == 1;
    return pw.FullPage(ignoreMargins: true, child: pw.Stack(children: [
      if (i.cabeza == 'columna') pw.Positioned(left: 0, top: 0, bottom: 0, child: pw.Container(width: columna, color: t.color)),
      if (i.cabeza == 'esquina' && primera) pw.Positioned(right: 0, top: 0, child: pw.SizedBox(width: 250 * k, height: 190 * k, child: pw.CustomPaint(size: PdfPoint(250 * k, 190 * k), painter: (g, z) => g
        ..setFillColor(t.suave)..moveTo(0, z.y)..curveTo(z.x * .16, z.y * .28, z.x * .62, z.y * .5, z.x, 0)..lineTo(z.x, z.y)..closePath()..fillPath()
        ..setFillColor(t.color)..moveTo(z.x * .62, z.y)..curveTo(z.x * .7, z.y * .66, z.x * .86, z.y * .7, z.x, z.y * .46)..lineTo(z.x, z.y)..closePath()..fillPath()))),
      if (i.cabeza == 'marco') pw.Positioned.fill(child: pw.Padding(padding: pw.EdgeInsets.all(margen * .62), child: pw.Container(decoration: pw.BoxDecoration(borderRadius: esq, border: pw.Border.all(color: t.color, width: 1.4, style: i.raya == 'costura' ? const pw.BorderStyle(pattern: [7, 4]) : pw.BorderStyle.solid)),
        child: pw.Padding(padding: pw.EdgeInsets.all(3 * k), child: i.raya == 'costura' ? pw.SizedBox() : pw.Container(decoration: pw.BoxDecoration(borderRadius: esq, border: pw.Border.all(color: t.medio, width: .5))))))),
      if (i.marcaAgua && img != null) pw.Center(child: pw.Opacity(opacity: .06, child: pw.SizedBox(width: formato.width * .5, height: formato.width * .5, child: pw.Image(img!, fit: pw.BoxFit.contain)))),
    ]));
  }

  // ---------- Cabecera ----------
  pw.Widget? _logo({bool chapa = false, pw.Alignment al = pw.Alignment.centerLeft, double? ancho}) {
    if (img == null) return null;
    final w = pw.ConstrainedBox(constraints: pw.BoxConstraints(maxHeight: i.altoLogo * k, maxWidth: ancho ?? 150 * k), child: pw.Image(img!, fit: pw.BoxFit.contain, alignment: al));
    // Sobre color, el logo va en una chapa blanca para que siempre se lea.
    return chapa ? pw.Container(padding: pw.EdgeInsets.all(7 * k), decoration: pw.BoxDecoration(color: PdfColors.white, borderRadius: pw.BorderRadius.circular(math.max(4, i.esquinas) * k)), child: w) : w;
  }

  bool get _conNombre => i.nombre || img == null || x.nv && x.razon.isEmpty;

  /// Nombre, razón social, dirección y contacto. La razón social y la dirección van siempre.
  List<pw.Widget> _datos({PdfColor? c, pw.TextAlign al = pw.TextAlign.left, double titulo = 19}) => [
    if (_conNombre) pw.Text(x.marca, textAlign: al, style: t.titulo(titulo * k, c: c)),
    if (x.razon.isNotEmpty && (x.razon != x.marca || !_conNombre) && !x.sinRuc) pw.Text(x.razon, textAlign: al, style: st(_conNombre ? 10 : 13, b: !_conNombre, c: c)),
    if (x.direccion.isNotEmpty) pw.Padding(padding: pw.EdgeInsets.only(top: 2 * k), child: pw.Text(x.direccion, textAlign: al, style: st(9, c: c ?? TintaPdf.gris))),
    if (x.contacto.isNotEmpty) pw.Text(x.contacto.join('   '), textAlign: al, style: st(9, c: c ?? TintaPdf.gris)),
  ];

  /// Recuadro con RUC, tipo y número: obligatorio en todo comprobante.
  pw.Widget _recuadro({double ancho = 194, bool chato = false}) {
    final lleno = i.recuadro == 'lleno', suave = i.recuadro == 'suave', linea = i.recuadro == 'linea', c = lleno ? t.sobre : (suave || linea ? t.letra : PdfColors.black);
    final partes = [if (!x.nv) pw.Text('RUC ${x.e['ruc']}', textAlign: pw.TextAlign.center, style: st(11, b: true, c: c)), pw.Text(x.nombre, textAlign: pw.TextAlign.center, style: st(11, b: true, c: c)), pw.Text(x.numero, textAlign: pw.TextAlign.center, style: st(13, b: true, c: c))];
    return pw.Container(width: chato ? double.infinity : ancho * k, padding: aire(12, chato ? 8 : 12), decoration: pw.BoxDecoration(color: lleno ? t.color : (suave ? t.suave : (linea ? null : PdfColors.white)), borderRadius: linea ? null : esq,
      border: linea ? pw.Border(top: pw.BorderSide(color: t.color, width: 1.6), bottom: pw.BorderSide(color: t.color, width: 1.6)) : (lleno || suave ? null : pw.Border.all(color: t.color, width: 1.2))),
      child: chato ? pw.Wrap(alignment: pw.WrapAlignment.center, crossAxisAlignment: pw.WrapCrossAlignment.center, spacing: 18 * k, runSpacing: 3 * k, children: partes) : pw.Column(children: [for (final (n, p) in partes.indexed) pw.Padding(padding: pw.EdgeInsets.only(top: n == 0 ? 0 : 3 * k), child: p)]));
  }

  pw.Widget _cabeza(double m) {
    final caja = _recuadro();
    switch (i.cabeza) {
      case 'centro':
        return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          if (img != null) pw.Center(child: pw.Padding(padding: pw.EdgeInsets.only(bottom: 8 * k), child: _logo(al: pw.Alignment.center, ancho: 260 * k))),
          ..._datos(al: pw.TextAlign.center, titulo: 24), sep(12), _recuadro(chato: true),
        ]);
      case 'banda':
        return pw.Container(color: t.color, padding: pw.EdgeInsets.fromLTRB(m, m * .8, m, m * .7), child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
          if (img != null) pw.Padding(padding: pw.EdgeInsets.only(right: 14 * k), child: _logo(chapa: true, ancho: 120 * k)),
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: _datos(c: t.sobre, titulo: 22))), pw.SizedBox(width: 16 * k),
          // Sobre la franja, el recuadro va en blanco.
          pw.Container(width: 190 * k, padding: aire(10, 12), decoration: pw.BoxDecoration(color: PdfColors.white, borderRadius: esq), child: pw.Column(children: [if (!x.nv) pw.Text('RUC ${x.e['ruc']}', style: st(11, b: true)), pw.Padding(padding: aire(0, 3), child: pw.Text(x.nombre, textAlign: pw.TextAlign.center, style: st(11, b: true, c: t.letra))), pw.Text(x.numero, style: st(13, b: true))])),
        ]));
      case 'columna':
        final w = columna - 28 * k;
        return pw.Stack(overflow: pw.Overflow.visible, children: [
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.Expanded(child: pw.Text(x.nombre, style: t.titulo(19 * k))), pw.SizedBox(width: 14 * k), pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [if (!x.nv) pw.Text('RUC ${x.e['ruc']}', style: st(11, b: true)), pw.Text(x.numero, style: st(15, b: true))])]),
          pw.Positioned(left: -(columna + 22 * k) + 14 * k, top: 0, child: pw.SizedBox(width: w, child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            if (img != null) pw.Padding(padding: pw.EdgeInsets.only(bottom: 14 * k), child: _logo(chapa: true, ancho: w - 14 * k)),
            if (_conNombre) pw.Text(x.marca, style: t.titulo(18 * k, c: t.sobre)),
            if (x.razon.isNotEmpty && (x.razon != x.marca || !_conNombre) && !x.sinRuc) pw.Text(x.razon, style: st(9.5, b: true, c: t.sobre)),
            for (final d in [x.direccion, ...x.contacto]) if (d.isNotEmpty) pw.Padding(padding: pw.EdgeInsets.only(top: 7 * k), child: pw.Text(d, style: st(9, c: t.sobre))),
          ]))),
        ]);
      case 'linea':
        return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.Text(x.nombre, style: t.titulo(21 * k)), pw.Text(x.numero, style: st(16, b: true)), if (!x.nv) pw.Text('RUC ${x.e['ruc']}', style: st(11, b: true))])),
            if (img != null) _logo(al: pw.Alignment.topRight)! else pw.Text(x.marca, style: t.titulo(21 * k)),
          ]),
          pw.Padding(padding: aire(0, 10), child: pw.Container(height: 2 * k, color: t.color)),
          pw.Text([if (_conNombre && img != null) x.marca, if (x.razon.isNotEmpty && x.razon != x.marca && !x.sinRuc) x.razon].join('   '), style: st(10, b: true)),
          pw.Text([x.direccion, ...x.contacto].where((d) => d.isNotEmpty).join('   '), style: st(9, c: TintaPdf.gris)),
        ]);
      default:
        return pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          if (img != null) pw.Padding(padding: pw.EdgeInsets.only(right: 14 * k), child: _logo(ancho: 120 * k)),
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: _datos())), pw.SizedBox(width: 14 * k),
          i.cabeza == 'esquina' ? pw.Padding(padding: pw.EdgeInsets.only(top: 54 * k), child: caja) : caja,
        ]);
    }
  }

  // ---------- Cuerpo ----------
  pw.Widget _cliente() => pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
    pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('Cliente', style: st(8.5, c: TintaPdf.gris)), pw.Text('${x.c['cliente_nombre']}', style: st(10.5, b: true)), if (x.docCliente.isNotEmpty) pw.Text(x.docCliente, style: st(9)),
      if ('${x.c['cliente_direccion'] ?? ''}'.isNotEmpty) pw.Text('${x.c['cliente_direccion']}', style: st(9))])),
    pw.SizedBox(width: 16 * k),
    pw.Text('Fecha: ${fecha(x.f)} ${x.hora}\nMoneda: Soles\nForma de pago: ${x.formaPago}', textAlign: pw.TextAlign.right, style: st(9)),
  ]);

  pw.Widget _tabla() {
    final color = i.tabla == 'color', cebra = i.tabla == 'cebra', cuadros = i.tabla == 'cuadricula', limpia = i.tabla == 'limpia', c = color ? t.sobre : (limpia || cebra ? t.letra : null);
    final hayDscto = x.items.any((l) => decimal(l['descuento']) > 0);
    pw.Widget celda(String s, {pw.TextAlign a = pw.TextAlign.left, bool b = false, PdfColor? c}) => pw.Padding(padding: aire(6, 5), child: pw.Text(s, textAlign: a, style: st(9, b: b, c: c)));
    const der = pw.TextAlign.right;
    final linea = pw.BorderSide(width: .5, color: t.medio);
    return pw.Table(columnWidths: {0: pw.FixedColumnWidth(42 * k), 1: const pw.FlexColumnWidth(), 2: pw.FixedColumnWidth(66 * k), if (hayDscto) 3: pw.FixedColumnWidth(58 * k), hayDscto ? 4 : 3: pw.FixedColumnWidth(74 * k)},
      border: cuadros ? pw.TableBorder.all(width: .7, color: t.color) : (limpia || cebra || color ? pw.TableBorder(bottom: pw.BorderSide(width: 1, color: t.color)) : pw.TableBorder(horizontalInside: linea, bottom: pw.BorderSide(width: .8, color: t.color))),
      children: [
        pw.TableRow(repeat: true, decoration: pw.BoxDecoration(color: color ? t.color : (limpia || cebra ? null : t.suave), border: limpia || cebra ? pw.Border(bottom: pw.BorderSide(width: 1, color: t.color)) : null),
          children: [celda('Cant.', b: true, c: c), celda('Descripción', b: true, c: c), celda('Precio', a: der, b: true, c: c), if (hayDscto) celda('Dscto.', a: der, b: true, c: c), celda('Importe', a: der, b: true, c: c)]),
        for (final (n, l) in x.items.indexed) pw.TableRow(decoration: cebra && n.isEven ? pw.BoxDecoration(color: t.suave) : null, children: [celda('${l['cantidad']}'), celda('${l['descripcion']}${!i.codigo || l['codigo'] == null ? '' : '\n${l['codigo']}'}'), celda(numero2(decimal(l['precio'])), a: der),
          if (hayDscto) celda(decimal(l['descuento']) > 0 ? numero2(decimal(l['descuento'])) : '', a: der), celda(numero2(x.importe(l)), a: der)]),
      ]);
  }

  pw.Widget _fila(String a, String b, {bool fuerte = false, double n = 9, PdfColor? c}) => pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 1.2), child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [pw.Text(a, style: st(n, b: fuerte, c: c)), pw.Text(b, style: st(n, b: fuerte, c: c))]));

  pw.Widget _cierre() {
    final lleno = i.total == 'lleno', suave = i.total == 'suave', borde = i.total == 'borde';
    final total = _fila('Total', soles(x.total), fuerte: true, n: 13.5, c: lleno ? t.sobre : (suave ? t.letra : null));
    final qr = pw.Container(color: PdfColors.white, child: pw.BarcodeWidget(barcode: pw.Barcode.qrCode(errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium), data: x.qr, drawText: false, width: math.max(84 * k, 71), height: math.max(84 * k, 71)));
    final notas = pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('Son: ${importeEnLetras(x.total, 'PEN')}', style: st(9)),
        if (x.cobro.isNotEmpty) pw.Text('${x.rotuloCobro}: ${x.cobro}', style: st(9)),
        for (final n in x.notas) pw.Text(n, style: st(9)),
        if (x.c['hash'] != null) pw.Text('Resumen: ${x.c['hash']}', style: st(8, c: TintaPdf.gris)),
        pw.Text(x.leyenda, style: st(8, c: TintaPdf.gris)),
      ]);
    final importes = pw.Container(width: 178 * k, padding: borde ? aire(10, 8) : null, decoration: borde ? pw.BoxDecoration(border: pw.Border.all(width: 1, color: t.color), borderRadius: esq) : null, child: pw.Column(children: [
        for (final n in x.totales) pw.Padding(padding: lleno || suave ? aire(10, 0) : pw.EdgeInsets.zero, child: _fila(n.$1, numero2(n.$2))),
        if (lleno || suave) pw.Container(margin: pw.EdgeInsets.only(top: 5 * k), padding: aire(10, 7), decoration: pw.BoxDecoration(color: lleno ? t.color : t.suave, borderRadius: esq), child: total)
        else ...[pw.Divider(height: 6 * k, thickness: .8, color: t.color), total],
      ]));
    // Con la columna de color queda menos ancho: las notas pasan abajo.
    if (i.cabeza == 'columna') {
      return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, crossAxisAlignment: pw.CrossAxisAlignment.start, children: [x.nv ? pw.SizedBox() : qr, importes]), pw.SizedBox(height: 10 * k), notas]);
    }
    return pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [if (!x.nv) qr, pw.SizedBox(width: 14 * k), pw.Expanded(child: notas), pw.SizedBox(width: 14 * k), importes]);
  }
}
