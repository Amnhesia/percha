/// El diseño de una web: tema, páginas y cuadros. Se guarda como JSON en la tienda.
library;

import 'dart:convert';
import 'dart:math';

import 'modelos.dart';

String nuevoId() {
  final r = Random();
  return List.generate(8, (_) => 'abcdefghijkmnpqrstuvwxyz23456789'[r.nextInt(32)]).join();
}

/// Colores, letras y formas de toda la web.
class Tema {
  const Tema({this.fondo = '#FFFFFF', this.suave = '#EEF2EF', this.texto = '#16211E', this.primario = '#A3154C', this.acento = '#F2B632',
    this.letraTitulos = 'Archivo', this.letraTexto = 'Archivo', this.esquinas = 4, this.tarjeta = 'limpia', this.ancho = 1240});
  factory Tema.de(Mapa m) {
    const d = Tema();
    String c(String k, String def) => RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch('${m[k]}') ? '${m[k]}' : def;
    return Tema(fondo: c('fondo', d.fondo), suave: c('suave', d.suave), texto: c('texto', d.texto), primario: c('primario', d.primario), acento: c('acento', d.acento),
      letraTitulos: m['letra_titulos'] as String? ?? d.letraTitulos, letraTexto: m['letra_texto'] as String? ?? d.letraTexto,
      esquinas: decimal(m['esquinas'] ?? d.esquinas).clamp(0, 40).toDouble(), tarjeta: m['tarjeta'] as String? ?? d.tarjeta, ancho: decimal(m['ancho'] ?? d.ancho).clamp(900, 1600).toDouble());
  }
  final String fondo, suave, texto, primario, acento, letraTitulos, letraTexto, tarjeta;
  final double esquinas, ancho;
  Mapa aMapa() => {'fondo': fondo, 'suave': suave, 'texto': texto, 'primario': primario, 'acento': acento, 'letra_titulos': letraTitulos, 'letra_texto': letraTexto,
    'esquinas': esquinas, 'tarjeta': tarjeta, 'ancho': ancho};
  Tema con(Mapa cambios) => Tema.de({...aMapa(), ...cambios});
}

/// Un cuadro de la página: qué es, cuántas columnas ocupa (de 12) y sus opciones.
class Bloque {
  const Bloque({required this.id, required this.tipo, this.ancho = 12, this.p = const {}});
  factory Bloque.nuevo(String tipo, {int ancho = 12, Mapa p = const {}}) => Bloque(id: nuevoId(), tipo: tipo, ancho: ancho, p: p);
  factory Bloque.de(Mapa m) => Bloque(id: m['id'] as String? ?? nuevoId(), tipo: m['tipo'] as String? ?? 'texto', ancho: entero(m['ancho'] ?? 12).clamp(2, 12), p: Map<String, dynamic>.from(m['p'] as Map? ?? {}));
  final String id, tipo;
  final int ancho;
  final Mapa p;

  String t(String k, [String def = '']) => p[k] is String ? p[k] as String : def;
  int n(String k, int def) => p[k] == null ? def : entero(p[k]);
  bool si(String k, [bool def = false]) => p[k] is bool ? p[k] as bool : def;
  List<String> textos(String k) => [for (final x in (p[k] as List? ?? const [])) '$x'];
  List<Mapa> lista(String k) => listaDe(p[k]);

  Bloque con({int? ancho, Mapa? p}) => Bloque(id: id, tipo: tipo, ancho: (ancho ?? this.ancho).clamp(2, 12), p: p == null ? this.p : {...this.p, ...p});
  Bloque copia() => Bloque.de({...aMapa(), 'id': nuevoId()});
  Mapa aMapa() => {'id': id, 'tipo': tipo, 'ancho': ancho, 'p': p};
}

class Pagina {
  const Pagina({required this.id, required this.titulo, this.enMenu = true, this.bloques = const []});
  factory Pagina.de(Mapa m) => Pagina(id: m['id'] as String? ?? nuevoId(), titulo: m['titulo'] as String? ?? 'Página', enMenu: m['en_menu'] as bool? ?? true, bloques: [for (final b in listaDe(m['bloques'])) Bloque.de(b)]);
  final String id, titulo;
  final bool enMenu;
  final List<Bloque> bloques;
  bool get esInicio => id == 'inicio';
  Pagina con({String? titulo, bool? enMenu, List<Bloque>? bloques}) => Pagina(id: id, titulo: titulo ?? this.titulo, enMenu: enMenu ?? this.enMenu, bloques: bloques ?? this.bloques);
  Mapa aMapa() => {'id': id, 'titulo': titulo, 'en_menu': enMenu, 'bloques': [for (final b in bloques) b.aMapa()]};
}

class Diseno {
  const Diseno({this.plantilla = '', this.tema = const Tema(), this.anuncio = '', this.encabezado = 'izquierda', required this.paginas});
  factory Diseno.de(Mapa m) {
    final pags = [for (final p in listaDe(m['paginas'])) Pagina.de(p)];
    if (!pags.any((p) => p.esInicio)) pags.insert(0, const Pagina(id: 'inicio', titulo: 'Inicio'));
    return Diseno(plantilla: m['plantilla'] as String? ?? '', tema: Tema.de(Map<String, dynamic>.from(m['tema'] as Map? ?? {})), anuncio: m['anuncio'] as String? ?? '',
      encabezado: m['encabezado'] as String? ?? 'izquierda', paginas: pags);
  }
  final String plantilla, anuncio, encabezado;
  final Tema tema;
  final List<Pagina> paginas;

  Pagina get inicio => paginas.firstWhere((p) => p.esInicio);
  Pagina? pagina(String id) => paginas.where((p) => p.id == id).firstOrNull;

  Diseno con({Tema? tema, String? anuncio, String? encabezado, List<Pagina>? paginas}) =>
      Diseno(plantilla: plantilla, tema: tema ?? this.tema, anuncio: anuncio ?? this.anuncio, encabezado: encabezado ?? this.encabezado, paginas: paginas ?? this.paginas);
  Diseno conPagina(Pagina n) => con(paginas: [for (final p in paginas) p.id == n.id ? n : p]);
  Mapa aMapa() => {'version': 1, 'plantilla': plantilla, 'tema': tema.aMapa(), 'anuncio': anuncio, 'encabezado': encabezado, 'paginas': [for (final p in paginas) p.aMapa()]};
  String get huella => jsonEncode(aMapa());
}

/// Coloca [id] antes o después de [destino]. Si no cambia nada, devuelve la misma lista.
List<Bloque> moverBloque(List<Bloque> l, String id, String destino, {required bool despues}) {
  if (id == destino) return l;
  final b = l.where((x) => x.id == id).firstOrNull;
  if (b == null || !l.any((x) => x.id == destino)) return l;
  final r = [...l]..removeWhere((x) => x.id == id);
  r.insert(r.indexWhere((x) => x.id == destino) + (despues ? 1 : 0), b);
  return r;
}

/// Columnas que ocupa un cuadro según el espacio: en el celular van a lo ancho (o de a dos si son chicos).
int columnasEn(Bloque b, double anchoDisponible) {
  if (anchoDisponible < 640) return b.t('movil') == 'medio' || (b.ancho <= 3 && b.t('movil') != 'completo') ? 6 : 12;
  if (anchoDisponible < 980) return b.ancho <= 6 ? 6 : 12;
  return b.ancho;
}

/// Reparte los cuadros en filas de 12 columnas, en orden.
List<List<(Bloque, int)>> filasDe(List<Bloque> bloques, double anchoDisponible) {
  final filas = <List<(Bloque, int)>>[];
  var usado = 13;
  for (final b in bloques) {
    final c = columnasEn(b, anchoDisponible);
    if (usado + c > 12) {
      filas.add([]);
      usado = 0;
    }
    filas.last.add((b, c));
    usado += c;
  }
  return filas;
}
