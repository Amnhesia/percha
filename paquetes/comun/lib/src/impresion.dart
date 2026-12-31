/// Cómo se ven los comprobantes impresos de una tienda: hoja (A4 o A5) y ticket (80 o 58 mm).
///
/// Solo guarda el aspecto. Lo que SUNAT exige (RUC, razón social, dirección, tipo y número, fecha, cliente, detalle,
/// importes, monto en letras, forma de pago, código QR y leyenda) lo pone siempre comprobante_pdf.dart: no hay forma de quitarlo.
library;

import 'modelos.dart';

class Impresion {
  const Impresion([this.m = const {}]);
  factory Impresion.de(Object? x) => x is Map ? Impresion(Mapa.from(x)) : const Impresion();
  final Mapa m;

  String _t(String k, String def, [Map<String, String>? entre]) { final v = '${m[k] ?? ''}'; return v.isEmpty || entre != null && !entre.containsKey(v) ? def : v; }
  bool _b(String k, [bool def = true]) => m[k] is bool ? m[k] as bool : def;
  double _n(String k, double def, double min, double max) => m[k] is num ? (m[k] as num).toDouble().clamp(min, max) : def;

  Impresion con(Mapa c) => Impresion({...m, ...c});
  Mapa aMapa() => m;

  String get plantilla => _t('plantilla', 'clasica');

  // ---------- Lo común ----------
  String get color { final c = _t('color', '#1B2421'); return RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(c) ? c : '#1B2421'; }
  String get letra => _t('letra', 'Archivo', letrasTexto);
  String get titular => _t('titular', letra, letrasTitular);

  /// Logo solo para imprimir (por ejemplo, en negro). Vacío = el mismo de la web.
  String? get logo { final v = _t('logo', ''); return v.isEmpty ? null : v; }
  bool get conLogo => _b('con_logo');
  bool get nombre => _b('nombre');
  bool get telefono => _b('telefono');
  bool get correo => _b('correo');
  bool get web => _b('web', false);
  bool get redes => _b('redes', false);
  bool get cobro => _b('cobro');
  bool get codigo => _b('codigo');
  String get saludo => _t('saludo', '');
  String get condiciones => _t('condiciones', '');

  // ---------- Hoja ----------
  String get hoja => _t('hoja', 'A4', hojas);
  String get cabeza => _t('cabeza', 'lado', cabezas);
  String get recuadro => _t('recuadro', 'borde', recuadros);
  String get tabla => _t('tabla', 'rayas', tablas);
  String get total => _t('total', 'simple', totales);
  double get esquinas => _n('esquinas', 0, 0, 18);
  double get altoLogo => _n('alto_logo', 60, 30, 110);
  bool get marcaAgua => _b('marca_agua', false);

  // ---------- Ticket ----------
  int get rollo => '${m['rollo']}' == '58' ? 58 : 80;
  String get raya => _t('raya', 'linea', rayas);
  String get cabezaTicket => _t('cabeza_ticket', 'centro', cabezasTicket);
  String get tamano => _t('tamano', 'M', tamanos);
  double get logoTicket => _n('logo_ticket', 42, 24, 110);
  bool get colorTicket => _b('color_ticket', false);

  static const letrasTexto = {'Archivo': 'Archivo, sobria', 'Figtree': 'Figtree, limpia', 'Nunito': 'Nunito, redonda', 'ZillaSlab': 'Zilla, con remates', 'BarlowCondensed': 'Barlow, angosta', 'CourierPrime': 'Courier, de máquina'};
  static const letrasTitular = {...letrasTexto, 'Cormorant': 'Cormorant, elegante', 'BodoniModa': 'Bodoni, de moda', 'JosefinSans': 'Josefin, fina', 'Syne': 'Syne, ancha', 'YoungSerif': 'Young, clásica', 'Anton': 'Anton, de afiche'};
  static const hojas = {'A4': 'A4', 'A5': 'A5, media hoja'};
  static const cabezas = {'lado': 'Logo a la izquierda', 'centro': 'Todo al centro', 'banda': 'Franja de color', 'columna': 'Columna de color', 'marco': 'Hoja con marco', 'linea': 'Número en grande', 'esquina': 'Esquina de color'};
  static const recuadros = {'borde': 'Con borde', 'lleno': 'Lleno de color', 'suave': 'Color suave', 'linea': 'Solo una línea'};
  static const tablas = {'rayas': 'Rayas finas', 'cebra': 'Filas alternadas', 'cuadricula': 'Cuadrícula', 'limpia': 'Sin líneas', 'color': 'Títulos de color'};
  static const totales = {'simple': 'Sencillo', 'lleno': 'Lleno de color', 'suave': 'Color suave', 'borde': 'Con borde'};
  static const rayas = {'linea': 'Línea', 'puntos': 'Puntos', 'guiones': 'Guiones', 'doble': 'Doble línea', 'costura': 'Costura', 'gruesa': 'Línea gruesa'};
  static const cabezasTicket = {'centro': 'Al centro', 'izquierda': 'A la izquierda', 'lleno': 'Nombre en negro', 'marco': 'Número en recuadro'};
  static const tamanos = {'S': 'Chica', 'M': 'Mediana', 'L': 'Grande'};
}

/// Quince diseños listos, para hoja y ticket. Todos se pueden cambiar pieza por pieza.
const plantillasCpe = <(String, String, String, Mapa)>[
  ('clasica', 'Clásica', 'Sobria y fácil de leer', {}),
  ('etiqueta', 'Etiqueta', 'Como la etiqueta de una prenda', {'color': '#8F2D22', 'letra': 'BarlowCondensed', 'titular': 'BarlowCondensed', 'cabeza': 'linea', 'recuadro': 'linea', 'tabla': 'limpia', 'total': 'borde', 'raya': 'gruesa', 'cabeza_ticket': 'izquierda'}),
  ('atelier', 'Atelier', 'Todo al centro, para boutiques', {'color': '#3E3A36', 'letra': 'Figtree', 'titular': 'Cormorant', 'cabeza': 'centro', 'recuadro': 'linea', 'tabla': 'rayas', 'total': 'simple', 'alto_logo': 76, 'raya': 'linea', 'cabeza_ticket': 'centro'}),
  ('indigo', 'Índigo', 'Franja azul de jean', {'color': '#27407A', 'letra': 'Figtree', 'cabeza': 'banda', 'recuadro': 'lleno', 'tabla': 'cebra', 'total': 'lleno', 'esquinas': 6, 'raya': 'costura', 'cabeza_ticket': 'marco'}),
  ('talonario', 'Talonario', 'Como los talonarios de imprenta', {'color': '#1F3A5F', 'letra': 'ZillaSlab', 'titular': 'ZillaSlab', 'cabeza': 'marco', 'recuadro': 'borde', 'tabla': 'cuadricula', 'total': 'borde', 'raya': 'doble', 'cabeza_ticket': 'marco'}),
  ('vitrina', 'Vitrina', 'Columna de color con tus datos', {'color': '#0D6B6B', 'letra': 'Figtree', 'titular': 'Syne', 'cabeza': 'columna', 'recuadro': 'linea', 'tabla': 'rayas', 'total': 'suave', 'esquinas': 8, 'raya': 'puntos', 'cabeza_ticket': 'lleno'}),
  ('asfalto', 'Asfalto', 'Negra y con letra de afiche', {'color': '#111418', 'letra': 'BarlowCondensed', 'titular': 'Anton', 'cabeza': 'banda', 'recuadro': 'lleno', 'tabla': 'color', 'total': 'lleno', 'raya': 'gruesa', 'cabeza_ticket': 'lleno', 'tamano': 'L'}),
  ('algodon', 'Algodón', 'Recuadros suaves y redondeados', {'color': '#A5476B', 'letra': 'Nunito', 'titular': 'Nunito', 'cabeza': 'lado', 'recuadro': 'suave', 'tabla': 'cebra', 'total': 'suave', 'esquinas': 14, 'raya': 'puntos', 'cabeza_ticket': 'centro'}),
  ('velo', 'Velo', 'Letra de novela, para ceremonia', {'color': '#7A6A45', 'letra': 'Figtree', 'titular': 'BodoniModa', 'cabeza': 'centro', 'recuadro': 'suave', 'tabla': 'limpia', 'total': 'borde', 'alto_logo': 84, 'marca_agua': true, 'raya': 'linea', 'cabeza_ticket': 'centro'}),
  ('pique', 'Piqué', 'Esquina roja, deportiva', {'color': '#C3301C', 'letra': 'Archivo', 'titular': 'Anton', 'cabeza': 'esquina', 'recuadro': 'lleno', 'tabla': 'color', 'total': 'lleno', 'esquinas': 3, 'raya': 'gruesa', 'cabeza_ticket': 'izquierda', 'tamano': 'L'}),
  ('panal', 'Pañal', 'Verde suave, para bebés y niños', {'color': '#24776C', 'letra': 'Nunito', 'titular': 'Nunito', 'cabeza': 'esquina', 'recuadro': 'suave', 'tabla': 'limpia', 'total': 'suave', 'esquinas': 16, 'raya': 'puntos', 'cabeza_ticket': 'centro', 'tamano': 'L'}),
  ('docena', 'Docena', 'Apretada, para ventas largas', {'color': '#1B1D2A', 'letra': 'BarlowCondensed', 'titular': 'Archivo', 'cabeza': 'lado', 'recuadro': 'lleno', 'tabla': 'cuadricula', 'total': 'borde', 'alto_logo': 46, 'raya': 'guiones', 'cabeza_ticket': 'izquierda', 'tamano': 'S'}),
  ('planilla', 'Planilla', 'Formal, para uniformes y empresas', {'color': '#1E5B3A', 'letra': 'Archivo', 'cabeza': 'columna', 'recuadro': 'borde', 'tabla': 'color', 'total': 'lleno', 'raya': 'linea', 'cabeza_ticket': 'marco'}),
  ('maquina', 'Máquina', 'Letra de máquina de escribir', {'color': '#2B2B2B', 'letra': 'CourierPrime', 'titular': 'CourierPrime', 'cabeza': 'linea', 'recuadro': 'linea', 'tabla': 'limpia', 'total': 'borde', 'raya': 'guiones', 'cabeza_ticket': 'centro'}),
  ('costura', 'Costura', 'Marco cosido y letra fina', {'color': '#6A2C70', 'letra': 'Figtree', 'titular': 'JosefinSans', 'cabeza': 'marco', 'recuadro': 'suave', 'tabla': 'cebra', 'total': 'borde', 'esquinas': 10, 'raya': 'costura', 'cabeza_ticket': 'marco'}),
];

/// Lo que cambia una plantilla. El logo, los textos, la hoja y el rollo son de la tienda y no se tocan.
const _propios = ['logo', 'con_logo', 'nombre', 'telefono', 'correo', 'web', 'redes', 'cobro', 'codigo', 'saludo', 'condiciones', 'hoja', 'rollo', 'color_ticket', 'logo_ticket'];
Impresion conPlantillaCpe(Impresion a, String clave) {
  final p = plantillasCpe.firstWhere((x) => x.$1 == clave, orElse: () => plantillasCpe.first);
  return Impresion({for (final k in _propios) if (a.m[k] != null) k: a.m[k], ...p.$4, 'plantilla': p.$1});
}
