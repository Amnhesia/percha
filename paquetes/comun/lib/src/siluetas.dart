/// Prendas dibujadas. Mientras una prenda no tenga foto, se muestra su silueta en el color elegido.
library;

import 'package:material_ui/material_ui.dart';

import 'modelos.dart';
import 'tema.dart';

const siluetas = {
  'polo': 'Polo', 'camisa': 'Camisa o blusa', 'polera': 'Polera o chompa', 'casaca': 'Casaca', 'vestido': 'Vestido', 'falda': 'Falda',
  'pantalon': 'Pantalón', 'jean': 'Jean', 'short': 'Short', 'bolso': 'Bolso o accesorio',
};

Path _svg(String d) {
  final p = Path();
  final t = d.split(RegExp(r'\s+'));
  var i = 0;
  double n() => double.parse(t[i++]);
  while (i < t.length) {
    switch (t[i++]) {
      case 'M': p.moveTo(n(), n());
      case 'L': p.lineTo(n(), n());
      case 'C': p.cubicTo(n(), n(), n(), n(), n(), n());
      case 'Q': p.quadraticBezierTo(n(), n(), n(), n());
      case 'Z': p.close();
    }
  }
  return p;
}

class _Forma {
  _Forma(String c, this.costuras, {this.sombras = '', this.contraste = false, this.botones = const []}) : cuerpo = _svg(c);
  final Path cuerpo;
  final String costuras, sombras;
  final bool contraste;
  final List<Offset> botones;
}

final _formas = <String, _Forma>{
  'polo': _Forma('M 36 14 C 42 23 58 23 64 14 L 78 19 C 86 26 92 34 97 44 L 82 54 L 75 46 C 76 66 76 86 77 106 C 60 109 40 109 23 106 C 24 86 24 66 25 46 L 18 54 L 3 44 C 8 34 14 26 22 19 Z',
      'M 33.5 15 C 41 28 59 28 66.5 15 M 7 40 L 21 50 M 93 40 L 79 50 M 24 101 C 40 104 60 104 76 101', sombras: 'M 25 46 C 29 66 27 86 23 106 L 36 108 C 33 88 33 66 25 46 Z'),
  'camisa': _Forma('M 38 12 L 50 22 L 62 12 L 77 18 C 85 40 90 62 95 86 L 82 89 C 80 74 77 60 74 48 L 76 107 C 60 110 40 110 24 107 L 26 48 C 23 60 20 74 18 89 L 5 86 C 10 62 15 40 23 18 Z',
      'M 50 22 L 50 108 M 38 12 L 33 22 L 45 29 L 50 22 L 55 29 L 67 22 L 62 12 M 7 80 L 19 83 M 93 80 L 81 83 M 58 44 L 69 44 L 69 56 L 58 56 Z',
      sombras: 'M 26 48 C 30 68 29 88 24 107 L 37 109 C 35 88 34 66 26 48 Z', botones: [Offset(50, 40), Offset(50, 54), Offset(50, 68), Offset(50, 82), Offset(50, 96)]),
  'polera': _Forma('M 34 18 C 32 2 68 2 66 18 L 79 22 C 87 42 92 64 96 90 L 82 93 C 80 78 78 64 75 52 L 76 108 L 24 108 L 25 52 C 22 64 20 78 18 93 L 4 90 C 8 64 13 42 21 22 Z',
      'M 34 18 C 40 30 60 30 66 18 M 39 17 C 40 8 60 8 61 17 M 45 25 L 44 42 M 55 25 L 56 42 M 34 74 L 66 74 L 72 96 L 28 96 Z M 24 102 L 76 102 M 5 84 L 18 87 M 95 84 L 82 87',
      sombras: 'M 39 17 C 40 8 60 8 61 17 C 56 24 44 24 39 17 Z M 25 52 C 29 70 28 90 24 108 L 34 108 C 33 88 32 70 25 52 Z'),
  'casaca': _Forma('M 36 12 L 50 18 L 64 12 L 80 19 C 88 40 93 62 97 86 L 83 90 C 81 75 78 62 75 50 L 76 100 L 24 100 L 25 50 C 22 62 19 75 17 90 L 3 86 C 7 62 12 40 20 19 Z',
      'M 50 18 L 50 100 M 36 12 L 31 24 L 44 30 L 50 18 L 56 30 L 69 24 L 64 12 M 30 38 L 44 38 L 44 50 L 37 53 L 30 50 Z M 56 38 L 70 38 L 70 50 L 63 53 L 56 50 Z M 24 92 L 76 92 M 36 53 L 34 92 M 64 53 L 66 92 M 5 79 L 18 82 M 95 79 L 82 82',
      contraste: true, sombras: 'M 25 50 C 29 66 28 84 24 100 L 34 100 C 34 84 32 66 25 50 Z', botones: [Offset(53, 42), Offset(53, 56), Offset(53, 70), Offset(53, 84)]),
  'vestido': _Forma('M 34 8 L 39 20 C 45 27 55 27 61 20 L 66 8 L 71 9 C 71 24 70 36 66 50 C 74 70 83 90 90 110 C 70 118 30 118 10 110 C 17 90 26 70 34 50 C 30 36 29 24 29 9 Z',
      'M 34 50 C 44 54 56 54 66 50 M 42 54 C 38 74 34 94 31 114 M 58 54 C 62 74 66 94 69 114 M 50 55 L 50 116', sombras: 'M 42 54 C 36 74 28 94 20 113 L 31 114 C 34 94 38 74 42 54 Z M 58 54 C 60 74 62 94 63 116 L 69 114 C 66 94 62 74 58 54 Z'),
  'falda': _Forma('M 32 20 L 68 20 L 70 29 C 78 54 85 80 92 104 C 72 112 28 112 8 104 C 15 80 22 54 30 29 Z',
      'M 30 29 L 70 29 M 36 29 L 24 108 M 43 29 L 38 109 M 50 29 L 50 110 M 57 29 L 62 109 M 64 29 L 76 108', sombras: 'M 36 29 L 24 108 L 31 109 Z M 43 29 L 38 109 L 44 110 Z M 57 29 L 56 110 L 62 109 Z M 64 29 L 69 109 L 76 108 Z'),
  'pantalon': _Forma('M 29 8 L 71 8 L 73 20 C 77 52 79 84 80 116 L 58 117 C 56 92 53 66 50 44 C 47 66 44 92 42 117 L 20 116 C 21 84 23 52 27 20 Z',
      'M 28 16 L 72 16 M 50 16 L 50 44 M 31 16 C 31 25 28 30 26 32 M 69 16 C 69 25 72 30 74 32 M 35 34 L 31 116 M 65 34 L 69 116', sombras: 'M 50 44 C 47 66 44 92 42 117 L 36 117 C 40 90 44 64 50 44 Z M 50 44 C 53 66 56 92 58 117 L 63 117 C 60 90 56 64 50 44 Z'),
  'jean': _Forma('M 29 8 L 71 8 L 73 20 C 77 52 79 84 80 116 L 58 117 C 56 92 53 66 50 44 C 47 66 44 92 42 117 L 20 116 C 21 84 23 52 27 20 Z',
      'M 28 16 L 72 16 M 50 16 L 50 44 M 54 16 L 54 32 C 54 37 52 40 50 41 M 30 16 C 31 26 35 30 43 31 L 44 16 M 70 16 C 69 26 65 30 57 31 L 56 16 M 21 110 L 42 111 M 58 111 L 79 110',
      contraste: true, sombras: 'M 50 44 C 47 66 44 92 42 117 L 36 117 C 40 90 44 64 50 44 Z M 50 44 C 53 66 56 92 58 117 L 63 117 C 60 90 56 64 50 44 Z', botones: [Offset(50, 12)]),
  'short': _Forma('M 26 26 L 74 26 L 76 38 C 80 54 84 70 87 86 L 56 90 C 55 78 53 68 50 60 C 47 68 45 78 44 90 L 13 86 C 16 70 20 54 24 38 Z',
      'M 25 34 L 75 34 M 50 34 L 50 60 M 28 34 C 29 43 26 48 23 50 M 72 34 C 71 43 74 48 77 50 M 14 81 L 45 85 M 55 85 L 86 81 M 46 34 L 44 46 M 54 34 L 56 46', sombras: 'M 50 60 C 47 68 45 78 44 90 L 38 89 C 41 78 45 68 50 60 Z'),
  'bolso': _Forma('M 16 48 L 84 48 L 90 104 C 90 109 87 112 82 112 L 18 112 C 13 112 10 109 10 104 Z',
      'M 32 58 L 32 40 C 32 14 68 14 68 40 L 68 58 M 15 58 L 85 58 M 40 82 L 60 82', sombras: 'M 16 48 L 84 48 L 85 58 L 15 58 Z', contraste: true),
};

class PintorPrenda extends CustomPainter {
  const PintorPrenda(this.silueta, this.color, {this.percha});
  final String silueta;
  final Color color;

  /// Color del gancho; null = sin gancho.
  final Color? percha;

  @override
  void paint(Canvas canvas, Size size) {
    final f = _formas[silueta] ?? _formas['polo']!;
    // Lienzo de 100 × 120; con gancho, 22 más arriba.
    final alto = percha == null ? 122.0 : 144.0;
    final e = (size.width / 104).clamp(0.0, size.height / alto);
    canvas.save();
    canvas.translate(size.width / 2 - 50 * e, percha == null ? (size.height - 120 * e) / 2 : 22 * e);
    canvas.scale(e);
    if (percha != null) {
      final g = Paint()..color = percha!..style = PaintingStyle.stroke..strokeWidth = 1.8..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
      const tope = {'pantalon': 8.0, 'jean': 8.0, 'short': 26.0, 'falda': 20.0, 'bolso': 22.0};
      final y = tope[silueta];
      if (y == null) {
        canvas.drawPath(_svg('M 50 12 L 50 1 C 50 -4 57 -5 57 -11 C 57 -18 46 -19 44 -12'), g);
        canvas.drawPath(_svg('M 26 21 L 50 11 L 74 21'), g);
      } else {
        // Pantalones y faldas cuelgan de una barra con dos pinzas.
        canvas.drawPath(_svg('M 50 ${y - 4} L 50 1 C 50 -4 57 -5 57 -11 C 57 -18 46 -19 44 -12 M 30 ${y - 4} L 70 ${y - 4}'), g);
      }
    }
    final fino = e > 2.4 ? 2.4 / e : 1.0; // en grande, el trazo no engorda
    final claro = color.computeLuminance() > .55;
    canvas.drawPath(f.cuerpo, Paint()..color = color);
    canvas.save();
    canvas.clipPath(f.cuerpo);
    if (f.sombras.isNotEmpty) canvas.drawPath(_svg(f.sombras), Paint()..color = Colors.black.withValues(alpha: claro ? .06 : .16));
    canvas.restore();
    final borde = Color.lerp(color, claro ? const Color(0xFF3A4340) : Colors.black, claro ? .42 : .4)!;
    final l = Paint()..style = PaintingStyle.stroke..strokeWidth = .9 * fino..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round
      ..color = f.contraste && !claro ? const Color(0xFFE3B565).withValues(alpha: .85) : borde.withValues(alpha: .75);
    canvas.drawPath(_svg(f.costuras), l);
    canvas.drawPath(f.cuerpo, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.1 * fino..strokeJoin = StrokeJoin.round..color = borde);
    for (final b in f.botones) {
      canvas.drawCircle(b, 1.3, Paint()..color = f.contraste ? const Color(0xFFE3B565) : borde);
    }
    if (percha != null && const {'pantalon', 'jean', 'short', 'falda'}.contains(silueta)) {
      final y = const {'pantalon': 8.0, 'jean': 8.0, 'short': 26.0, 'falda': 20.0}[silueta]!;
      for (final x in const [36.0, 64.0]) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, y + .5), width: 5, height: 11), const Radius.circular(1)), Paint()..color = percha!);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PintorPrenda o) => o.silueta != silueta || o.color != color || o.percha != percha;
}

/// La foto de la prenda en ese color o, si no hay, su silueta.
/// Una foto colgada de la barra con dos pinzas, como en el escaparate.
class FotoColgada extends StatelessWidget {
  const FotoColgada(this.prenda, {super.key, required this.percha, this.esquinas = 4});
  final Prenda prenda;
  final Color percha;
  final double esquinas;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, m) {
    // Misma escala que los dibujos, para que todos los ganchos queden a la par.
    final e = (m.maxWidth / 104).clamp(0.0, m.maxHeight / 144);
    return Stack(children: [
      Positioned(left: 6 * e, right: 6 * e, top: 34 * e, bottom: 0, child: ClipRRect(borderRadius: BorderRadius.circular(esquinas), child: ImagenPrenda(prenda))),
      Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Pinzas(percha, e)))),
    ]);
  });
}

class _Pinzas extends CustomPainter {
  const _Pinzas(this.color, this.e);
  final Color color;
  final double e;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2 - 50 * e, 22 * e);
    canvas.scale(e);
    canvas.drawPath(_svg('M 50 8 L 50 1 C 50 -4 57 -5 57 -11 C 57 -18 46 -19 44 -12 M 28 8 L 72 8'), Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.8..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
    for (final x in const [34.0, 66.0]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, 12.5), width: 5, height: 11), const Radius.circular(1)), Paint()..color = color.withValues(alpha: 1));
    }
  }
  @override
  bool shouldRepaint(_Pinzas o) => o.color != color || o.e != e;
}

class ImagenPrenda extends StatelessWidget {
  const ImagenPrenda(this.prenda, {super.key, this.color, this.fondo, this.margen = .1, this.percha});
  final Prenda prenda;
  final String? color;
  final Color? fondo, percha;
  final double margen;

  @override
  Widget build(BuildContext context) {
    final f = percha == null ? prenda.foto(color) : null;
    final c = prenda.colores.where((x) => x.$1 == color).firstOrNull ?? prenda.colores.firstOrNull;
    final silueta = LayoutBuilder(builder: (_, m) => Padding(
      padding: percha != null ? EdgeInsets.zero : EdgeInsets.all((m.biggest.shortestSide.isFinite ? m.biggest.shortestSide : 100) * margen),
      child: CustomPaint(painter: PintorPrenda(prenda.silueta, colorHex(c?.$2 ?? '#808080'), percha: percha), size: Size.infinite),
    ));
    return Semantics(image: true, label: '${prenda.nombre}${c == null ? '' : ', color ${c.$1}'}', child: ColoredBox(
      color: fondo ?? Colors.transparent,
      child: f == null ? silueta : Image.network(Archivos.url(f.path), fit: BoxFit.cover, width: double.infinity, height: double.infinity, excludeFromSemantics: true,
        errorBuilder: (_, _, _) => silueta, frameBuilder: (_, w, n, ya) => ya ? w : AnimatedOpacity(opacity: n == null ? 0 : 1, duration: const Duration(milliseconds: 220), child: w)),
    ));
  }
}
