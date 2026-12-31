/// Piezas compartidas por todo lo que se imprime: letras, colores, rayas y la cabecera del ticket.
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'impresion.dart';
import 'modelos.dart';

class LetrasPdf {
  const LetrasPdf(this.normal, this.negrita, {this.titular});
  final ByteData normal, negrita;

  /// Letra del nombre y los títulos. null = la misma negrita.
  final ByteData? titular;

  /// Archivos que hacen falta para imprimir con [i]: normal, negrita y titular.
  static List<String> rutas(Impresion i) {
    String de(String f, String peso) => f == 'Archivo' ? 'packages/comun/letras/Archivo-$peso.ttf' : 'packages/comun/letras/impresos/$f-$peso.ttf';
    return [de(i.letra, 'Regular'), de(i.letra, 'Bold'), if (i.titular != i.letra) i.titular == 'Anton' || i.titular == 'YoungSerif' ? 'packages/comun/letras/${i.titular}.ttf' : de(i.titular, 'Bold')];
  }

  static Future<LetrasPdf> cargar(Impresion i, Future<ByteData> Function(String) leer) async {
    try {
      final l = await Future.wait([for (final r in rutas(i)) leer(r)]);
      return LetrasPdf(l[0], l[1], titular: l.elementAtOrNull(2));
    } catch (_) {
      if (i.letra == 'Archivo' && i.titular == 'Archivo') rethrow;
      return cargar(const Impresion(), leer);          // sin esa letra igual se imprime
    }
  }

  pw.ThemeData get tema => pw.ThemeData.withFont(base: pw.Font.ttf(normal), bold: pw.Font.ttf(negrita));
}

/// Colores y estilos ya resueltos para un diseño.
class TintaPdf {
  TintaPdf(this.i, LetrasPdf letras, {bool ticket = false})
    : color = ticket && !i.colorTicket ? PdfColors.black : PdfColor.fromHex(i.color),
      _titular = letras.titular == null ? null : pw.Font.ttf(letras.titular!);
  final Impresion i;
  final PdfColor color;
  final pw.Font? _titular;

  PdfColor get suave => _mezcla(color, .9);
  PdfColor get medio => _mezcla(color, .62);

  /// Se lee siempre sobre blanco: si el color es muy claro, se escribe en negro.
  PdfColor get letra => _luz(color) > .4 ? PdfColors.black : color;
  PdfColor get sobre => _luz(color) > .32 ? PdfColors.black : PdfColors.white;
  static const gris = PdfColor.fromInt(0xFF565E5A);

  static PdfColor _mezcla(PdfColor c, double b) => PdfColor(c.red + (1 - c.red) * b, c.green + (1 - c.green) * b, c.blue + (1 - c.blue) * b);
  static double _luz(PdfColor c) => c.luminance;

  pw.TextStyle titulo(double t, {PdfColor? c}) => pw.TextStyle(font: _titular, fontBold: _titular, fontSize: t * _medida, fontWeight: pw.FontWeight.bold, color: c ?? letra);

  /// Unas letras se ven más chicas que otras con el mismo tamaño.
  double get _medida => switch (i.titular) { 'Cormorant' => 1.2, 'BarlowCondensed' => 1.14, 'Anton' || 'CourierPrime' => .98, 'Syne' => .92, _ => 1 };
  double get cuerpo => switch (i.letra) { 'BarlowCondensed' => 1.12, _ => 1 };
}

/// La raya que separa las partes del ticket.
class RayaPdf extends pw.StatelessWidget {
  RayaPdf(this.tipo, {this.color = PdfColors.grey700, this.aire = 5});
  final String tipo;
  final PdfColor color;
  final double aire;
  @override
  pw.Widget build(pw.Context context) => pw.Padding(padding: pw.EdgeInsets.symmetric(vertical: aire), child: pw.SizedBox(height: tipo == 'gruesa' || tipo == 'doble' ? 2.4 : 1.4, child: pw.CustomPaint(size: const PdfPoint(double.infinity, 2), painter: (c, z) {
    c.setStrokeColor(color);
    void linea(double y, double g, [List<num> p = const []]) => c..setLineWidth(g)..setLineDashPattern(p)..drawLine(0, y, z.x, y)..strokePath();
    switch (tipo) {
      case 'puntos': c.setLineCap(PdfLineCap.round); linea(z.y / 2, 1.3, [.01, 3.6]); c.setLineCap(PdfLineCap.butt);
      case 'guiones': linea(z.y / 2, .8, [4, 3]);
      case 'costura': linea(z.y / 2, 1.2, [7, 3.5]);
      case 'doble': linea(z.y, .6); linea(0, .6);
      case 'gruesa': linea(z.y / 2, 2.2);
      default: linea(z.y / 2, .7);
    }
    c.setLineDashPattern();
  })));
}

/// Un ticket de 80 o 58 mm con el aspecto de la tienda: lo usan boletas, separaciones, constancias y pagos.
class TicketPdf {
  TicketPdf(this.i, LetrasPdf letras, {Uint8List? logo}) : t = TintaPdf(i, letras, ticket: true), img = logo == null || !i.conLogo ? null : pw.MemoryImage(logo), _tema = letras.tema;
  final Impresion i;
  final TintaPdf t;
  final pw.MemoryImage? img;
  final pw.ThemeData _tema;

  double get k => (i.rollo == 58 ? .92 : 1) * switch (i.tamano) { 'S' => .92, 'L' => 1.14, _ => 1.0 } * t.cuerpo;
  pw.TextStyle get s8 => pw.TextStyle(fontSize: 8 * k);
  pw.TextStyle get b8 => pw.TextStyle(fontSize: 8 * k, fontWeight: pw.FontWeight.bold);
  pw.TextStyle get s7 => pw.TextStyle(fontSize: 7 * k);
  bool get izquierda => i.cabezaTicket == 'izquierda';
  pw.TextAlign get al => izquierda ? pw.TextAlign.left : pw.TextAlign.center;
  pw.Widget raya() => RayaPdf(i.raya, color: i.colorTicket ? t.color : PdfColors.grey800);

  pw.Widget fila(String a, String b, {pw.TextStyle? e}) => pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 1.2), child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.Expanded(child: pw.Text(a, style: e ?? s8)), pw.SizedBox(width: 6), pw.Text(b, style: e ?? s8)]));

  /// Logo, nombre y datos de la tienda.
  List<pw.Widget> cabeza(String nombre, List<String> datos) {
    final conNombre = nombre.isNotEmpty && (i.nombre || img == null), lleno = i.cabezaTicket == 'lleno' && conNombre;
    return [
      if (img != null) pw.Align(alignment: izquierda ? pw.Alignment.centerLeft : pw.Alignment.center, child: pw.Container(height: i.logoTicket, margin: const pw.EdgeInsets.only(bottom: 6), child: pw.Image(img!, fit: pw.BoxFit.contain))),
      if (lleno) pw.Container(color: t.color, padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 7), margin: const pw.EdgeInsets.only(bottom: 5), child: pw.Text(nombre, textAlign: pw.TextAlign.center, style: t.titulo(14 * k, c: t.sobre)))
      else if (conNombre) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 2), child: pw.Text(nombre, textAlign: al, style: t.titulo(14 * k))),
      for (final d in datos) if (d.trim().isNotEmpty) pw.Text(d, textAlign: al, style: s8),
    ];
  }

  /// Tipo de documento y número.
  pw.Widget documento(String nombre, String numero) {
    final w = pw.Text('$nombre\n$numero', textAlign: i.cabezaTicket == 'marco' ? pw.TextAlign.center : al, style: pw.TextStyle(fontSize: 10 * k, fontWeight: pw.FontWeight.bold, lineSpacing: 1.5));
    return i.cabezaTicket == 'marco' ? pw.Container(width: double.infinity, padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 6), decoration: pw.BoxDecoration(border: pw.Border.all(width: 1.1, color: t.color), borderRadius: pw.BorderRadius.circular(i.esquinas.clamp(0, 6))), child: w) : w;
  }

  Future<Uint8List> armar(List<pw.Widget> hijos, {String? titulo}) {
    final mm = PdfPageFormat.mm, margen = i.rollo == 58 ? 3.0 : 4.5;
    return (pw.Document(title: titulo, theme: _tema)..addPage(pw.Page(pageFormat: PdfPageFormat(i.rollo * mm, double.infinity, marginAll: margen * mm),
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, mainAxisSize: pw.MainAxisSize.min, children: hijos)))).save();
  }
}

/// Dirección completa del emisor, sin repetir.
String direccionEmisor(Mapa e) => [e['direccion'], e['distrito'], e['provincia'], e['departamento']].whereType<String>().where((x) => x.isNotEmpty).toSet().join(', ');
