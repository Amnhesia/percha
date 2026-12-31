/// Prendas dibujadas. Mientras una prenda no tenga foto, se muestra su silueta en el color elegido.
library;

import 'package:material_ui/material_ui.dart';

import 'modelos.dart';
import 'tema.dart';

const siluetas = {
  'polo': 'Polo', 'camisa': 'Camisa o blusa', 'polera': 'Polera o chompa', 'casaca': 'Casaca', 'vestido': 'Vestido', 'falda': 'Falda',
  'pantalon': 'Pantalón', 'jean': 'Jean', 'short': 'Short', 'novia': 'Vestido largo', 'terno': 'Saco o terno', 'mameluco': 'Mameluco de bebé', 'bano': 'Ropa de baño',
  'zapatilla': 'Zapatilla', 'taco': 'Zapato de taco', 'bolso': 'Cartera o bolso', 'mochila': 'Mochila', 'gorra': 'Gorra', 'lentes': 'Lentes', 'reloj': 'Reloj', 'anillo': 'Anillo', 'collar': 'Collar',
};

/// Lo que no se cuelga de los hombros: pende de un hilo, desde esta altura.
const _conHilo = {'zapatilla': 41.0, 'taco': 50.0, 'mochila': 14.0, 'gorra': 25.0, 'lentes': 54.0, 'reloj': 8.0, 'anillo': 18.0, 'collar': 12.0};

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
  'zapatilla': _Forma('M 6 80 C 6 69 20 64 33 57 C 43 51 49 43 54 34 C 62 38 72 38 80 34 C 81 47 85 55 95 59 C 98 68 98 76 97 84 L 97 90 C 97 94 94 96 90 96 L 14 96 C 8 96 5 92 5 87 Z',
      'M 5 85 C 30 89 70 89 97 84 M 33 57 C 40 62 47 67 53 72 C 64 72 76 68 86 60 M 39 53 L 48 61 M 45 47 L 55 56 M 50 40 L 61 50 M 80 34 C 77 48 78 58 84 66 M 14 91 L 88 91',
      sombras: 'M 5 85 C 30 89 70 89 97 84 L 97 96 L 5 96 Z'),
  'taco': _Forma('M 5 92 C 7 84 21 80 33 70 C 47 58 57 42 73 30 C 82 29 91 34 95 41 C 92 57 88 78 88 99 L 82 99 C 82 83 80 74 74 68 C 62 76 52 92 38 97 L 10 98 C 6 98 4 95 5 92 Z',
      'M 33 70 C 48 72 64 60 95 41 M 6 93 C 18 95 30 95 38 92 C 52 85 62 72 76 63',
      sombras: 'M 33 70 C 48 72 64 60 95 41 C 92 34 82 29 73 30 C 57 42 47 58 33 70 Z'),
  'mochila': _Forma('M 26 40 C 26 21 74 21 74 40 L 81 62 L 81 104 C 81 109 78 112 73 112 L 27 112 C 22 112 19 109 19 104 L 19 62 Z',
      'M 41 26 C 41 11 59 11 59 26 M 30 72 L 70 72 L 70 102 L 30 102 Z M 30 82 L 70 82 M 25 48 L 75 48 M 46 82 L 46 90 L 54 90 L 54 82 M 14 66 C 12 80 12 94 19 100 M 86 66 C 88 80 88 94 81 100',
      sombras: 'M 19 62 L 27 62 L 27 112 C 22 112 19 109 19 104 Z'),
  'gorra': _Forma('M 15 72 C 12 44 32 27 55 27 C 79 27 91 48 89 73 C 70 66 50 66 37 70 C 31 82 17 89 4 88 C 0 82 6 74 15 72 Z',
      'M 15 72 C 22 68 30 68 37 70 M 55 27 C 46 40 42 54 42 69 M 55 27 C 67 38 74 52 76 69 M 51 26 C 53 23 57 23 59 26 M 6 84 C 17 84 27 79 33 71',
      sombras: 'M 15 72 C 22 68 30 68 37 70 C 31 82 17 89 4 88 C 0 82 6 74 15 72 Z'),
  'lentes': _Forma('M 3 52 L 45 54 C 48 53 52 53 55 54 L 97 52 L 97 62 C 97 80 89 90 76 90 C 64 90 57 82 56 68 C 53 63 47 63 44 68 C 43 82 36 90 24 90 C 11 90 3 80 3 62 Z',
      'M 9 59 L 39 60 C 40 76 34 84 24 84 C 14 84 8 76 9 59 Z M 61 60 L 91 59 C 92 76 86 84 76 84 C 66 84 60 76 61 60 Z M 15 65 L 22 65 M 67 65 L 74 65',
      sombras: 'M 9 59 L 39 60 C 40 76 34 84 24 84 C 14 84 8 76 9 59 Z M 61 60 L 91 59 C 92 76 86 84 76 84 C 66 84 60 76 61 60 Z'),
  'reloj': _Forma('M 37 8 L 63 8 L 66 38 C 76 43 81 51 81 60 C 81 69 76 77 66 82 L 63 112 L 37 112 L 34 82 C 24 77 19 69 19 60 C 19 51 24 43 34 38 Z',
      'M 50 38 C 62 38 72 48 72 60 C 72 72 62 82 50 82 C 38 82 28 72 28 60 C 28 48 38 38 50 38 M 50 45 L 50 60 L 60 66 M 39 17 L 61 17 M 38 26 L 62 26 M 38 94 L 62 94 M 39 103 L 61 103',
      sombras: 'M 37 8 L 63 8 L 66 38 C 56 33 44 33 34 38 Z M 34 82 C 44 87 56 87 66 82 L 63 112 L 37 112 Z'),
  'anillo': _Forma('M 50 44 C 67.7 44 82 58.3 82 76 C 82 93.7 67.7 108 50 108 C 32.3 108 18 93.7 18 76 C 18 58.3 32.3 44 50 44 Z M 50 52 C 36.7 52 26 62.7 26 76 C 26 89.3 36.7 100 50 100 C 63.3 100 74 89.3 74 76 C 74 62.7 63.3 52 50 52 Z M 38 18 L 62 18 L 72 30 L 50 50 L 28 30 Z',
      'M 28 30 L 72 30 M 38 18 L 42 30 L 50 50 L 58 30 L 62 18 M 42 30 L 50 18 L 58 30',
      sombras: 'M 28 30 L 42 30 L 50 50 Z M 58 30 L 72 30 L 50 50 Z'),
  'collar': _Forma('M 13 14 C 13 60 30 86 50 86 C 70 86 87 60 87 14 L 83 14 C 82 56 67 80 50 80 C 33 80 18 56 17 14 Z M 50 83 L 61 95 L 50 112 L 39 95 Z',
      'M 39 95 L 61 95 M 50 83 L 45 95 L 50 112 L 55 95 Z',
      sombras: 'M 39 95 L 45 95 L 50 112 Z M 55 95 L 61 95 L 50 112 Z'),
  'bano': _Forma('M 31 9 L 37 9 C 37 28 43 37 50 37 C 57 37 63 28 63 9 L 69 9 C 69 28 71 40 73 48 C 69 60 71 71 79 86 C 67 88 58 99 55 112 L 45 112 C 42 99 33 88 21 86 C 29 71 31 60 27 48 C 29 40 31 28 31 9 Z',
      'M 27 48 C 40 57 60 57 73 48 M 50 37 L 50 53 M 24 85 C 36 88 44 98 47 111 M 76 85 C 64 88 56 98 53 111',
      sombras: 'M 27 48 C 31 60 29 71 21 86 L 30 88 C 36 72 36 58 34 51 Z'),
  'mameluco': _Forma('M 36 14 C 40 22 60 22 64 14 L 78 20 C 85 29 89 39 91 49 L 78 54 L 73 45 C 73 60 77 72 79 84 C 80 95 78 105 76 113 L 57 113 C 57 105 54 99 50 98 C 46 99 43 105 43 113 L 24 113 C 22 105 20 95 21 84 C 23 72 27 60 27 45 L 22 54 L 9 49 C 11 39 15 29 22 20 Z',
      'M 50 20 L 50 98 M 34 15 C 40 26 60 26 66 15 M 13 44 L 25 49 M 87 44 L 75 49 M 23 107 L 43 108 M 57 108 L 77 107 M 60 52 C 60 47 67 47 67 52 C 67 47 74 47 74 52 C 74 57 67 61 67 63 C 67 61 60 57 60 52 Z',
      sombras: 'M 27 45 C 27 60 23 72 21 84 L 28 86 C 31 72 32 58 27 45 Z', botones: [Offset(50, 32), Offset(50, 48), Offset(50, 64), Offset(50, 80)]),
  'terno': _Forma('M 38 10 L 50 44 L 62 10 L 80 18 C 88 40 93 64 96 92 L 83 95 C 81 78 78 64 75 52 L 78 108 C 66 111 56 110 50 104 C 44 110 34 111 22 108 L 25 52 C 22 64 19 78 17 95 L 4 92 C 7 64 12 40 20 18 Z',
      'M 38 10 L 28 28 L 37 33 L 33 38 L 50 66 L 50 104 M 62 10 L 72 28 L 63 33 L 67 38 L 50 66 M 61 52 L 71 50 M 28 82 L 41 82 L 41 87 L 28 87 Z M 59 82 L 72 82 L 72 87 L 59 87 Z',
      sombras: 'M 25 52 C 29 70 28 92 22 108 L 32 110 C 34 90 32 68 25 52 Z', botones: [Offset(47, 74), Offset(47, 88)]),
  'novia': _Forma('M 35 8 C 38 17 45 21 50 17 C 55 21 62 17 65 8 L 69 11 C 69 25 65 34 62 44 C 69 66 84 92 97 111 C 74 120 26 120 3 111 C 16 92 31 66 38 44 C 35 34 31 25 31 11 Z',
      'M 38 44 C 44 48 56 48 62 44 M 44 47 C 40 72 30 97 18 115 M 56 47 C 60 72 70 97 82 115 M 50 48 C 50 72 50 96 50 118 M 42 20 L 45 46 M 58 20 L 55 46',
      sombras: 'M 44 47 C 38 70 24 96 10 113 L 18 115 C 30 97 40 72 44 47 Z M 56 47 C 58 72 62 98 68 117 L 82 115 C 70 97 60 72 56 47 Z'),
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
      final y = tope[silueta], hilo = _conHilo[silueta];
      if (hilo != null) {
        canvas.drawPath(_svg('M 50 $hilo L 50 1 C 50 -4 57 -5 57 -11 C 57 -18 46 -19 44 -12${silueta == 'collar' ? ' M 15 13 L 85 13' : ''}'), g);
      } else if (y == null) {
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
