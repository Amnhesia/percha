/// Encuentra los colores de un logo y arma con ellos colores de web que se leen bien.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'diseno.dart';
import 'modelos.dart';
import 'tema.dart';

/// Un color como lo percibe el ojo: claridad (0 a 1), viveza y tono.
class _Ok {
  const _Ok(this.l, this.c, this.h);
  factory _Ok.lab(double l, double a, double b) => _Ok(l, math.sqrt(a * a + b * b), math.atan2(b, a));
  factory _Ok.de(double r, double g, double b) {
    double lin(double v) => v <= .04045 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
    double cub(double v) => v <= 0 ? 0 : math.pow(v, 1 / 3).toDouble();
    final x = lin(r), y = lin(g), z = lin(b);
    final l = cub(.4122214708 * x + .5363325363 * y + .0514459929 * z), m = cub(.2119034982 * x + .6806995451 * y + .1073969566 * z), s = cub(.0883024619 * x + .2817188376 * y + .6299787005 * z);
    return _Ok.lab(.2104542553 * l + .7936177850 * m - .0040720468 * s, 1.9779984951 * l - 2.4285922050 * m + .4505937099 * s, .0259040371 * l + .7827717662 * m - .8086757660 * s);
  }
  final double l, c, h;
  double get a => c * math.cos(h);
  double get b => c * math.sin(h);
  double lejos(_Ok o) => math.sqrt(math.pow(l - o.l, 2) + math.pow(a - o.a, 2) + math.pow(b - o.b, 2));
  _Ok con({double? l, double? c, double? h}) => _Ok(l ?? this.l, c ?? this.c, h ?? this.h);

  /// El color de pantalla más parecido: si no existe, baja la viveza sin cambiar el tono.
  Color get color {
    for (var viveza = c; ; viveza *= .94) {
      final x = viveza * math.cos(h), y = viveza * math.sin(h);
      final p = math.pow(l + .3963377774 * x + .2158037573 * y, 3), q = math.pow(l - .1055613458 * x - .0638541728 * y, 3), r = math.pow(l - .0894841775 * x - 1.2914855480 * y, 3);
      final v = [4.0767416621 * p - 3.3077115913 * q + .2309699292 * r, -1.2684380046 * p + 2.6097574011 * q - .3413193965 * r, -.0041960863 * p - .7034186147 * q + 1.7076147010 * r];
      if (viveza < .002 || v.every((e) => e > -.002 && e < 1.002)) {
        int s(double e) { final k = e.clamp(0.0, 1.0); return ((k <= .0031308 ? 12.92 * k : 1.055 * math.pow(k, 1 / 2.4) - .055) * 255).round().clamp(0, 255); }
        return Color.fromARGB(255, s(v[0]), s(v[1]), s(v[2]));
      }
    }
  }
}

double contraste(Color a, Color b) {
  final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
  return x > y ? x / y : y / x;
}

/// Colores para toda la web que salen de un logo.
class PropuestaColor {
  const PropuestaColor(this.nombre, this.tema, {this.menu = ''});
  final String nombre;

  /// Los cinco colores, con las claves de [Tema].
  final Mapa tema;

  /// Fondo que necesita el menú para que el logo se distinga ('' si no hace falta).
  final String menu;
  bool get oscura => colorHex(tema['fondo'] as String).computeLuminance() < .3;
}

class ColoresLogo {
  const ColoresLogo(this.colores, {this.claro = false});

  /// Del más importante al menos importante, como #RRGGBB.
  final List<String> colores;

  /// El logo es casi todo blanco o muy claro: sobre un fondo blanco no se vería.
  final bool claro;

  /// Lee los puntos de la imagen ([rgba]: cuatro bytes por punto).
  factory ColoresLogo.de(Uint8List rgba, int ancho, int alto) {
    final total = ancho * alto, paso = math.max(1, math.sqrt(total / 24000).floor());
    (int, int, int, int) en(int x, int y) { final i = (y * ancho + x) * 4; return (rgba[i], rgba[i + 1], rgba[i + 2], rgba[i + 3]); }
    if (total == 0 || rgba.length < total * 4) return const ColoresLogo([]);
    // Un logo sin transparencia trae su propio fondo: si las esquinas son iguales, ese color no es del logo.
    final esquinas = [en(0, 0), en(ancho - 1, 0), en(0, alto - 1), en(ancho - 1, alto - 1)];
    _Ok? papel;
    if (esquinas.every((e) => e.$4 > 200)) {
      final k = [for (final e in esquinas) _Ok.de(e.$1 / 255, e.$2 / 255, e.$3 / 255)];
      if (k.skip(1).every((x) => x.lejos(k.first) < .04)) papel = k.first;
    }
    final cajas = <int, (double, double, double, int)>{};
    var vistos = 0, dePapel = 0, luz = 0.0;
    for (var y = 0; y < alto; y += paso) {
      for (var x = 0; x < ancho; x += paso) {
        final (r, g, b, a) = en(x, y);
        if (a < 140) continue;
        final o = _Ok.de(r / 255, g / 255, b / 255);
        if (papel != null && o.lejos(papel) < .05) { dePapel++; continue; }
        vistos++;
        luz += o.l;
        final k = (r >> 4) << 8 | (g >> 4) << 4 | b >> 4, v = cajas[k] ?? (0.0, 0.0, 0.0, 0);
        cajas[k] = (v.$1 + o.l, v.$2 + o.a, v.$3 + o.b, v.$4 + 1);
      }
    }
    if (vistos == 0) return papel == null || papel.l > .93 ? const ColoresLogo([]) : ColoresLogo([hexDe(papel.color)]);
    final puntos = [for (final v in cajas.values) (_Ok.lab(v.$1 / v.$4, v.$2 / v.$4, v.$3 / v.$4), v.$4)]..sort((a, b) => b.$2.compareTo(a.$2));
    final grupos = <(double, double, double, int)>[];
    _Ok centro((double, double, double, int) g) => _Ok.lab(g.$1 / g.$4, g.$2 / g.$4, g.$3 / g.$4);
    for (final (o, n) in puntos) {
      final i = grupos.indexWhere((g) => centro(g).lejos(o) < .13);
      if (i < 0) { grupos.add((o.l * n, o.a * n, o.b * n, n)); } else { final g = grupos[i]; grupos[i] = (g.$1 + o.l * n, g.$2 + o.a * n, g.$3 + o.b * n, g.$4 + n); }
    }
    // Un color vivo pesa más que un gris aunque ocupe menos.
    double peso((double, double, double, int) g) { final o = centro(g); return g.$4 / vistos * (.25 + math.min(o.c, .2) * 9); }
    final claro = papel == null && luz / vistos > .86;
    // El color de la placa cuenta si el logo va dentro de ella (blanco o negro no dicen nada).
    final placa = papel != null && papel.c > .04 && dePapel > vistos * .3;
    final buenos = [for (final g in grupos) if (g.$4 / vistos > .015 && centro(g).l < .97) g]..sort((a, b) => peso(b).compareTo(peso(a)));
    final lista = <_Ok>[if (placa) papel, for (final g in buenos) centro(g)];
    final distintos = <_Ok>[];
    for (final o in lista) { if (distintos.every((x) => x.lejos(o) > .1)) distintos.add(o); }
    final vivos = [for (final o in distintos) if (o.c > .035) o], grises = [for (final o in distintos) if (o.c <= .035) o];
    return ColoresLogo([for (final o in [...vivos, ...grises].take(5)) hexDe(o.color)], claro: claro);
  }

  bool get hay => colores.isNotEmpty;

  List<PropuestaColor> get propuestas {
    if (!hay) return const [];
    final l = [for (final c in colores) () { final k = colorHex(c); return _Ok.de(k.r, k.g, k.b); }()], vivos = [for (final o in l) if (o.c > .035) o];
    final uno = vivos.firstOrNull ?? l.first, gris = vivos.isEmpty, dos = vivos.skip(1).where((o) => o.lejos(uno) > .16).firstOrNull;
    // Sin segundo color, el acento es un tono vecino y luminoso del primero.
    final pareja = dos ?? _Ok(.83, gris ? .12 : math.max(.1, uno.c * .8), gris ? 1.45 : uno.h + (uno.h > -.6 && uno.h < 2 ? .75 : -.75));
    double suave(double c) => gris ? math.min(c, .006) : c;

    Color leible(_Ok o, List<Color> fondos, {required bool oscurecer, double minimo = 4.6}) {
      var k = o;
      for (var i = 0; i < 60 && fondos.any((f) => contraste(k.color, f) < minimo); i++) { k = k.con(l: (k.l + (oscurecer ? -.015 : .015)).clamp(0.0, 1.0)); }
      return k.color;
    }

    PropuestaColor clara(String nombre, _Ok a, _Ok b, {required double papel, required double viveza}) {
      final fondo = _Ok(papel, papel >= 1 ? 0 : suave(viveza * .35), a.h).color, bajo = _Ok(papel >= 1 ? .955 : .915, suave(viveza), a.h).color;
      final texto = leible(_Ok(.24, suave(.035), a.h), [bajo], oscurecer: true, minimo: 10);
      return PropuestaColor(nombre, {'fondo': hexDe(fondo), 'suave': hexDe(bajo), 'texto': hexDe(texto), 'primario': hexDe(leible(a.con(l: math.min(a.l, .62)), [fondo, bajo], oscurecer: true)), 'acento': hexDe(b.con(l: b.l.clamp(.42, .88)).color)}, menu: claro ? 'texto' : '');
    }

    PropuestaColor oscura() {
      final fondo = _Ok(.19, suave(.028), uno.h).color, bajo = _Ok(.26, suave(.04), uno.h).color, texto = _Ok(.95, suave(.012), uno.h).color;
      final hondo = !claro && l.first.l < .4;
      return PropuestaColor('De noche', {'fondo': hexDe(fondo), 'suave': hexDe(bajo), 'texto': hexDe(texto), 'primario': hexDe(leible(uno.con(l: math.max(uno.l, .68)), [fondo, bajo], oscurecer: false)), 'acento': hexDe(leible(pareja.con(l: math.max(pareja.l, .74)), [fondo], oscurecer: false))}, menu: hondo ? 'texto' : '');
    }

    return [
      clara('Fondo blanco', uno, pareja, papel: 1, viveza: .018), clara('Fondo del mismo tono', uno, pareja, papel: .978, viveza: .045),
      if (dos != null) clara('Con el segundo color', dos, uno, papel: 1, viveza: .018), oscura(),
    ];
  }

  /// Los colores del logo sobre una plantilla, respetando si es clara u oscura.
  PropuestaColor? para(Tema t) {
    final l = propuestas, noche = colorHex(t.fondo).computeLuminance() < .3;
    if (l.isEmpty) return null;
    if (noche) return l.lastWhere((p) => p.oscura);
    return t.fondo.toUpperCase() == '#FFFFFF' ? l.first : l[1];
  }

  Diseno aplicar(Diseno d) { final p = para(d.tema); return p == null ? d : conPropuesta(d, p); }
}

Diseno conPropuesta(Diseno d, PropuestaColor p) => d.con(tema: d.tema.con(p.tema), menu: p.menu.isEmpty ? d.menu : d.menu.con({'fondo': p.menu}));
