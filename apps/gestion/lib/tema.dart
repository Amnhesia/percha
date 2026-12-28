/// Colores y formas de la gestión: verde chilca para la barra, cochinilla para actuar, qolle para lo pendiente.
library;

import 'package:comun/comun.dart';
import 'package:material_ui/material_ui.dart';

class Tinte {
  static const chilca = Color(0xFF1F3A34), chilcaClaro = Color(0xFF3E6B5E), cochinilla = Color(0xFFA3154C), qolle = Color(0xFFF2B632), anil = Color(0xFF2F4A73);
  static const tinta = Color(0xFF17231F), tenue = Color(0xFF55635D), linea = Color(0xFFD5DED8), fondo = Color(0xFFF3F6F4), campo = Color(0xFFFFFFFF);
  static const bien = Color(0xFF1C6B45), bienSuave = Color(0xFFDDF0E4), alerta = Color(0xFF7A5200), alertaSuave = Color(0xFFFFF0C7), mal = Color(0xFFA51D2B), malSuave = Color(0xFFFBE1E2), anilSuave = Color(0xFFE1E8F3);
}

/// Título con Archivo ancha: más grande, más ancha.
TextStyle titular(double t, {Color color = Tinte.tinta, double peso = 700}) =>
    TextStyle(fontFamily: 'ArchivoVar', fontSize: t, height: 1.12, color: color, fontVariations: [FontVariation('wght', peso), FontVariation('wdth', (92 + t * .75).clamp(96, 125))]);

/// Números de dinero, con cifras del mismo ancho para que se alineen.
const cifras = [FontFeature.tabularFigures()];

TextStyle _letra(double t, double alto, [FontWeight peso = FontWeight.w400]) => TextStyle(fontFamily: 'Archivo', fontSize: t, height: alto, fontWeight: peso, letterSpacing: 0, color: Tinte.tinta);

ThemeData temaGestion() {
  final esquema = ColorScheme.fromSeed(seedColor: Tinte.cochinilla, primary: Tinte.cochinilla, onPrimary: Colors.white, secondary: Tinte.chilca, onSecondary: Colors.white,
    secondaryContainer: const Color(0xFFDCE8E2), onSecondaryContainer: Tinte.chilca, surface: Colors.white, onSurface: Tinte.tinta, onSurfaceVariant: Tinte.tenue,
    outline: const Color(0xFF8A9891), outlineVariant: Tinte.linea, error: Tinte.mal, surfaceTint: Colors.transparent);
  const letra = TextStyle(fontFamily: 'Archivo', fontWeight: FontWeight.w600, fontSize: 15, height: 1.2);
  final r8 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
  OutlineInputBorder borde(Color c, [double g = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c, width: g));
  final base = ThemeData(useMaterial3: true, colorScheme: esquema, fontFamily: 'Archivo');
  return base.copyWith(
    scaffoldBackgroundColor: Tinte.fondo, visualDensity: VisualDensity.standard, splashFactory: InkSparkle.splashFactory,
    textTheme: base.textTheme.apply(bodyColor: Tinte.tinta, displayColor: Tinte.tinta).copyWith(
      labelMedium: _letra(13, 1.2, FontWeight.w500), labelSmall: _letra(12, 1.2, FontWeight.w500),
      bodyMedium: _letra(15, 1.45), bodyLarge: _letra(16, 1.45), bodySmall: _letra(13, 1.35), labelLarge: _letra(15, 1.2, FontWeight.w600), titleLarge: titular(22), titleMedium: _letra(16, 1.3), titleSmall: _letra(15, 1.3, FontWeight.w600)),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: r8, minimumSize: const Size(48, 46), padding: const EdgeInsets.symmetric(horizontal: 20), textStyle: letra)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(shape: r8, foregroundColor: Tinte.tinta, backgroundColor: Colors.white, side: const BorderSide(color: Color(0xFFA9B6AF)), minimumSize: const Size(48, 46), padding: const EdgeInsets.symmetric(horizontal: 16), textStyle: letra)),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: r8, foregroundColor: Tinte.cochinilla, minimumSize: const Size(44, 44), padding: const EdgeInsets.symmetric(horizontal: 12), textStyle: letra)),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(44, 44))),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: Tinte.campo, hoverColor: const Color(0xFFF7FAF8), border: borde(const Color(0xFFA9B6AF)), enabledBorder: borde(const Color(0xFFA9B6AF)), focusedBorder: borde(Tinte.chilca, 2),
      errorBorder: borde(Tinte.mal), focusedErrorBorder: borde(Tinte.mal, 2), contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15), helperMaxLines: 3, errorMaxLines: 3,
      labelStyle: const TextStyle(color: Tinte.tenue), floatingLabelStyle: const TextStyle(color: Tinte.chilca, fontWeight: FontWeight.w600)),
    dialogTheme: DialogThemeData(backgroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), titleTextStyle: titular(22)),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Colors.white, showDragHandle: true, shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16)))),
    dividerTheme: const DividerThemeData(color: Tinte.linea, space: 1, thickness: 1),
    chipTheme: base.chipTheme.copyWith(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)), side: const BorderSide(color: Tinte.linea), backgroundColor: Colors.white, selectedColor: Tinte.chilca,
      checkmarkColor: Colors.white, labelStyle: const TextStyle(fontFamily: 'Archivo', fontSize: 14, fontWeight: FontWeight.w500, color: Tinte.tinta), secondaryLabelStyle: const TextStyle(fontFamily: 'Archivo', fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white)),
    checkboxTheme: CheckboxThemeData(fillColor: WidgetStateProperty.resolveWith((e) => e.contains(WidgetState.selected) ? Tinte.bien : null), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5))),
    switchTheme: SwitchThemeData(trackColor: WidgetStateProperty.resolveWith((e) => e.contains(WidgetState.selected) ? Tinte.bien : const Color(0xFFE6EBE8)), trackOutlineColor: WidgetStateProperty.resolveWith((e) => e.contains(WidgetState.selected) ? Tinte.bien : const Color(0xFF8D9C94))),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: Tinte.tinta, contentTextStyle: const TextStyle(fontFamily: 'Archivo', fontSize: 15, color: Colors.white), shape: r8, width: 460),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: Colors.white, indicatorColor: Tinte.chilca, height: 68, elevation: 3,
      iconTheme: WidgetStateProperty.resolveWith((e) => IconThemeData(color: e.contains(WidgetState.selected) ? Colors.white : Tinte.tenue)),
      labelTextStyle: WidgetStateProperty.resolveWith((e) => TextStyle(fontFamily: 'Archivo', fontSize: 13, fontWeight: e.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500, color: Tinte.tinta))),
    tooltipTheme: const TooltipThemeData(waitDuration: Duration(milliseconds: 400), textStyle: TextStyle(fontFamily: 'Archivo', fontSize: 13, color: Colors.white)),
    popupMenuTheme: PopupMenuThemeData(color: Colors.white, shape: r8, textStyle: const TextStyle(fontFamily: 'Archivo', fontSize: 15, color: Tinte.tinta)),
  );
}

const nombresRol = {'dueno': 'Dueño', 'administrador': 'Administrador', 'vendedor': 'Vendedor'};
const nombresEstado = {'emitido': 'Por enviar', 'aceptado': 'Aceptado', 'rechazado': 'Rechazado', 'anulando': 'Anulando', 'anulado': 'Anulado', 'registrado': 'Interna'};
const nombresPedido = {'nuevo': 'Nuevo', 'preparando': 'Preparando', 'listo': 'Listo para recoger', 'enviado': 'En camino', 'entregado': 'Entregado', 'cancelado': 'Cancelado'};

/// (texto, fondo) según el tono de un estado.
(Color, Color) tono(String t) => switch (t) {
  'aceptado' || 'entregado' || 'publicada' || 'bien' => (Tinte.bien, Tinte.bienSuave),
  'emitido' || 'anulando' || 'nuevo' || 'pendiente' || 'alerta' => (Tinte.alerta, Tinte.alertaSuave),
  'rechazado' || 'anulado' || 'cancelado' || 'mal' => (Tinte.mal, Tinte.malSuave),
  'preparando' || 'listo' || 'enviado' || 'info' => (Tinte.anil, Tinte.anilSuave),
  _ => (Tinte.tenue, const Color(0xFFE9EEEB)),
};

Color colorDe(String hex) => RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(hex) ? colorHex(hex) : const Color(0xFF808080);
