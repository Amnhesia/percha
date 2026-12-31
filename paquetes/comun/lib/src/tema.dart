/// Traduce el tema guardado a colores y letras de Flutter.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'diseno.dart';

Color colorHex(String h) => Color(int.parse('FF${h.replaceFirst('#', '')}', radix: 16));
String hexDe(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

double _contraste(Color a, Color b) {
  final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
  return x > y ? x / y : y / x;
}

/// Blanco o casi negro: el que mejor se lee sobre [fondo].
Color sobre(Color fondo) => _contraste(fondo, Colors.white) >= 4.3 || _contraste(fondo, Colors.white) > _contraste(fondo, const Color(0xFF14201D)) ? Colors.white : const Color(0xFF14201D);

/// Letras disponibles. Archivo cambia de ancho con la talla del título; las demás se cargan solo si se usan.
class Letra {
  const Letra(this.familia, this.nombre, {this.archivo, this.variable = true, this.altura = 1.05, this.escala = 1, this.peso = 700});
  final String familia, nombre;
  final String? archivo;
  final bool variable;
  final double altura, escala;
  final int peso;
}

const letras = [
  Letra('Archivo', 'Archivo, se ensancha con la talla', peso: 750, altura: 1),
  Letra('BodoniModa', 'Bodoni, de revista', archivo: 'BodoniModa.ttf', peso: 600, altura: 1.06),
  Letra('JosefinSans', 'Josefin, de boutique', archivo: 'JosefinSans.ttf', peso: 500, altura: 1.08),
  Letra('BarlowCondensed', 'Barlow angosta, urbana', archivo: 'BarlowCondensed.ttf', variable: false, peso: 600, altura: .98, escala: 1.16),
  Letra('ZillaSlab', 'Zilla, de taller', archivo: 'ZillaSlab.ttf', variable: false, peso: 600, altura: 1.05),
  Letra('Baloo2', 'Baloo, para niños', archivo: 'Baloo2.ttf', peso: 700, altura: 1),
  Letra('Nunito', 'Nunito, redonda', archivo: 'Nunito.ttf', peso: 800, altura: 1.08),
  Letra('Cormorant', 'Cormorant, de gala', archivo: 'Cormorant.ttf', peso: 600, altura: 1, escala: 1.12),
  Letra('YoungSerif', 'Young Serif, artesanal', archivo: 'YoungSerif.ttf', variable: false, peso: 400, altura: 1.1),
  Letra('Syne', 'Syne, de autor', archivo: 'Syne.ttf', peso: 700, altura: 1.08),
  Letra('Unbounded', 'Unbounded, de calle', archivo: 'Unbounded.ttf', peso: 700, altura: 1.12, escala: .8),
  Letra('Anton', 'Anton, deportiva', archivo: 'Anton.ttf', variable: false, peso: 400, altura: 1.08),
  Letra('Figtree', 'Figtree, limpia', archivo: 'Figtree.ttf', peso: 700, altura: 1.08),
  Letra('Caveat', 'Caveat, a mano', archivo: 'Caveat.ttf', peso: 700, altura: 1, escala: 1.25),
];
const letrasTexto = ['Archivo', 'Nunito', 'JosefinSans', 'Figtree'];
Letra letraDe(String f) => letras.firstWhere((l) => l.familia == f, orElse: () => letras.first);

final _cargadas = <String>{};
Future<void> cargarLetras(Iterable<String> familias) async {
  for (final f in familias.toSet()) {
    final l = letraDe(f);
    if (l.archivo == null || !_cargadas.add(f)) continue;
    try {
      await (FontLoader(f)..addFont(rootBundle.load('packages/comun/letras/${l.archivo}'))).load();
    } catch (_) {
      _cargadas.remove(f);
    }
  }
}

/// Tallas de título. Con Archivo la letra se ensancha igual que la ropa: S angosta, XL ancha.
const tallasTitulo = ['S', 'M', 'L', 'XL'];
const _tamano = {'S': 22.0, 'M': 32.0, 'L': 48.0, 'XL': 76.0};
const _anchoLetra = {'S': 88.0, 'M': 100.0, 'L': 112.0, 'XL': 125.0};

/// Ancho de Archivo para una talla de ropa: XS angosta … XXL ancha.
double anchoDeTalla(String talla) => switch (talla.toUpperCase()) {
  'XXS' || 'XS' => 68, 'S' => 80, 'M' => 94, 'L' => 106, 'XL' => 116, 'XXL' || 'XXXL' || '2XL' || '3XL' => 125, _ => 96,
};

class Estilo {
  Estilo(this.tema)
    : fondo = colorHex(tema.fondo), suave = colorHex(tema.suave), texto = colorHex(tema.texto), primario = colorHex(tema.primario), acento = colorHex(tema.acento);
  final Tema tema;
  final Color fondo, suave, texto, primario, acento;

  Color get tenue => Color.lerp(texto, fondo, .36)!;
  Color get linea => Color.lerp(texto, fondo, .84)!;
  BorderRadius get radio => BorderRadius.circular(tema.esquinas);

  /// Redondeo de los botones, según la forma elegida.
  double get radioBoton => switch (tema.formaBoton) { 'recto' => 0, 'redondo' => 12, 'pildora' => 40, _ => tema.esquinas.clamp(0, 28).toDouble() };

  /// Alto de la foto de una prenda, según su ancho.
  double get proporcion => switch (tema.foto) { 'cuadrada' => 1, 'larga' => .68, _ => .82 };

  /// [disponible] = ancho del cuadro; el título se achica para no partirse en pantallas pequeñas.
  TextStyle titulo(String talla, {Color? color, double? disponible, String familia = ''}) {
    final l = letraDe(familia.isEmpty ? tema.letraTitulos : familia);
    var t = (_tamano[talla] ?? 32) * l.escala;
    if (disponible != null) t = t.clamp(18.0, (disponible / 8.2).clamp(20.0, 200.0)).toDouble();
    return TextStyle(
      fontFamily: l.familia == 'Archivo' ? 'ArchivoVar' : l.familia, fontSize: t, height: l.altura, color: color ?? texto, letterSpacing: t > 40 ? -t * .012 : 0,
      fontWeight: FontWeight.values[(l.peso ~/ 100 - 1).clamp(0, 8)],
      fontVariations: l.variable ? [FontVariation('wght', l.peso.toDouble()), if (l.familia == 'Archivo') FontVariation('wdth', _anchoLetra[talla] ?? 100)] : null,
    );
  }

  TextStyle cuerpo({double t = 16, Color? color, int peso = 400, double altura = 1.5}) {
    final f = tema.letraTexto;
    return TextStyle(fontFamily: f, fontSize: t, height: altura, letterSpacing: 0, color: color ?? texto, fontWeight: FontWeight.values[peso ~/ 100 - 1],
      fontVariations: f == 'Archivo' ? null : [FontVariation('wght', peso.toDouble())]);
  }

  /// Color de fondo elegido en un cuadro: '', 'primario', 'acento', 'suave', 'texto' o un hexadecimal.
  Color? fondoDe(String v) => switch (v) {
    '' => null, 'primario' => primario, 'acento' => acento, 'suave' => suave, 'texto' => texto, _ when v.startsWith('#') && v.length == 7 => colorHex(v), _ => null,
  };

  ThemeData get material {
    final base = ThemeData(useMaterial3: true, brightness: fondo.computeLuminance() < .3 ? Brightness.dark : Brightness.light,
      colorScheme: ColorScheme.fromSeed(seedColor: primario, primary: primario, onPrimary: sobre(primario), surface: fondo, onSurface: texto,
        brightness: fondo.computeLuminance() < .3 ? Brightness.dark : Brightness.light));
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radioBoton));
    return base.copyWith(
      scaffoldBackgroundColor: fondo, splashFactory: InkSparkle.splashFactory,
      textTheme: base.textTheme.apply(fontFamily: tema.letraTexto, bodyColor: texto, displayColor: texto).copyWith(
        bodyLarge: cuerpo(t: 16, altura: 1.4), bodyMedium: cuerpo(t: 15, altura: 1.45), bodySmall: cuerpo(t: 13, altura: 1.35), labelLarge: cuerpo(t: 15, peso: 600, altura: 1.2), titleMedium: cuerpo(t: 16, altura: 1.3)),
      segmentedButtonTheme: SegmentedButtonThemeData(style: SegmentedButton.styleFrom(shape: forma, side: BorderSide(color: tenue), foregroundColor: texto, selectedBackgroundColor: texto, selectedForegroundColor: fondo, minimumSize: const Size(48, 46), padding: const EdgeInsets.symmetric(horizontal: 16), textStyle: cuerpo(t: 15, peso: 600, altura: 1.2))),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: forma, minimumSize: const Size(48, 50), padding: const EdgeInsets.symmetric(horizontal: 24), textStyle: cuerpo(t: 16, peso: 600, altura: 1.2))),
      outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(shape: forma, foregroundColor: texto, side: BorderSide(color: tenue), minimumSize: const Size(48, 50), padding: const EdgeInsets.symmetric(horizontal: 22), textStyle: cuerpo(t: 16, peso: 600, altura: 1.2))),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: texto, minimumSize: const Size(44, 44), textStyle: cuerpo(t: 15, peso: 600, altura: 1.2))),
      inputDecorationTheme: InputDecorationTheme(border: OutlineInputBorder(borderRadius: BorderRadius.circular(tema.esquinas.clamp(0, 16).toDouble())), filled: true, fillColor: Color.lerp(fondo, suave, .5)),
      dividerTheme: DividerThemeData(color: linea, space: 1, thickness: 1),
    );
  }
}

/// Paletas listas, con los tintes naturales de los tejidos andinos.
const paletas = <(String, MapaTexto)>[
  ('Cochinilla', {'fondo': '#FFFFFF', 'suave': '#F1EEF2', 'texto': '#231722', 'primario': '#A3154C', 'acento': '#F2B632'}),
  ('Chilca', {'fondo': '#FBFCFA', 'suave': '#E6EDE4', 'texto': '#15251F', 'primario': '#1E5A47', 'acento': '#E8C547'}),
  ('Añil', {'fondo': '#F7F9FC', 'suave': '#DFE7F1', 'texto': '#101C33', 'primario': '#23407E', 'acento': '#E07A3F'}),
  ('Qolle', {'fondo': '#FFFFFF', 'suave': '#FFF3CC', 'texto': '#201B0E', 'primario': '#F0B21B', 'acento': '#C22A3A'}),
  ('Nogal', {'fondo': '#FAF9F8', 'suave': '#E9E4E0', 'texto': '#2B211C', 'primario': '#6A4632', 'acento': '#8FA38A'}),
  ('Noche', {'fondo': '#1B1622', 'suave': '#2A2333', 'texto': '#F3EEF5', 'primario': '#D7A6C8', 'acento': '#C9B27C'}),
  ('Grafito', {'fondo': '#FFFFFF', 'suave': '#EDEDED', 'texto': '#1A1A1A', 'primario': '#1A1A1A', 'acento': '#B9B9B9'}),
];
typedef MapaTexto = Map<String, String>;
