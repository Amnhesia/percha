/// Dibuja una página: reparte los cuadros en filas de 12 columnas. Lo usan la web y el editor, así lo que se arma es lo que se ve.
library;

import 'package:material_ui/material_ui.dart';

import 'bloques.dart';
import 'diseno.dart';
import 'modelos.dart';
import 'movimiento.dart';
import 'tema.dart';
import 'video.dart';

/// Lo que cada cuadro necesita: datos, estilo y qué hacer cuando se toca algo.
class EntornoWeb extends InheritedWidget {
  const EntornoWeb({super.key, required this.datos, required this.diseno, required this.estilo, required this.ir, required this.whatsapp, this.editando = false, this.mapas = false, this.toca, required super.child});
  final DatosTienda datos;
  final Diseno diseno;
  final Estilo estilo;

  /// Abre un destino: 'catalogo', 'categoria:ID', 'prenda:ID', 'pagina:ID', 'url:https://…'
  final void Function(String accion) ir;
  final void Function(String mensaje) whatsapp;
  final bool editando;

  /// Pregunta si toca mostrar una ventana que sale sola, y recuerda que ya salió. null: siempre toca.
  final Future<bool> Function(String id, String cada)? toca;

  /// Carga el mapa de Google. En las miniaturas se dibuja uno, para no abrir una página de Google por cada una.
  final bool mapas;

  static EntornoWeb de(BuildContext c) => c.dependOnInheritedWidgetOfExactType<EntornoWeb>()!;
  @override
  bool updateShouldNotify(EntornoWeb o) => o.datos != datos || o.diseno != diseno || o.editando != editando || o.mapas != mapas || o.estilo.tema != estilo.tema;
}

const altoPx = {'S': 220.0, 'M': 340.0, 'L': 480.0, 'XL': 640.0};
double altoDe(Bloque b, double ancho, [String def = 'M']) => (altoPx[b.t('alto', def)] ?? 340) * (ancho < 640 ? .86 : 1);

/// Cuadros con alto propio: los vecinos de fila se centran a su lado.
double? altoFijo(Bloque b, double ancho) => switch (b.tipo) {
  'banner' => altoDe(b, ancho), 'imagen' when b.t('pie').isEmpty => altoDe(b, ancho), 'video' when b.t('forma') != 'vertical' => altoDe(b, ancho), 'comparar' => altoDe(b, ancho), 'carrusel' => altoDe(b, ancho, 'L'), _ => null,
};

/// Un cuadro que todavía no tiene qué mostrar. En la web no ocupa lugar; en el editor sí se ve, para completarlo.
bool sinNada(Bloque b, DatosTienda d) {
  bool falta(String k) => b.t(k).isEmpty;
  bool lista(String k) => b.lista('items').every((x) => '${x[k] ?? ''}'.trim().isEmpty);
  return switch (b.tipo) {
    'imagen' => falta('imagen') && falta('dibujo'), 'galeria' || 'marcas' => b.textos('imagenes').isEmpty, 'video' => falta('archivo') && videoDe(b.t('enlace')) == null,
    'testimonios' || 'botones' => lista('texto'), 'cifras' => lista('numero'), 'pasos' || 'ventajas' => lista('titulo'), 'preguntas' => lista('pregunta'), 'carrusel' || 'tarjetas' => b.lista('items').isEmpty,
    'puntos' => falta('imagen'), 'comparar' => falta('antes') || falta('despues'), 'marquesina' || 'cinta' || 'texto' => b.t('texto').trim().isEmpty,
    'cuenta' => switch (finDeCuenta(b.t('hasta'))) { null => true, final f => f.isBefore(DateTime.now().toUtc()) && falta('final') },
    'pestanas' => b.lista('items').every((x) => d.seleccion('${x['seleccion'] ?? 'nuevas'}', max: 1).isEmpty),
    'colgador' || 'prendas' => d.seleccion(b.t('seleccion', 'nuevas'), ids: b.textos('ids'), max: 1).isEmpty, 'categorias' => d.categorias.isEmpty,
    'redes' => const ['instagram', 'facebook', 'tiktok'].every((k) => '${d.web[k] ?? ''}'.isEmpty),
    _ => false,
  };
}

typedef Envoltura = Widget Function(Bloque b, int columnas, double anchoColumna, Widget hijo);

class LienzoPagina extends StatelessWidget {
  const LienzoPagina({super.key, required this.bloques, this.envolver});
  final List<Bloque> bloques;
  final Envoltura? envolver;

  static double margen(double w) => w < 640 ? 18 : (w < 980 ? 28 : 40);

  @override
  Widget build(BuildContext context) {
    final e = EntornoWeb.de(context);
    return LayoutBuilder(builder: (context, m) {
      final w = m.maxWidth, borde = margen(w), separa = w < 640 ? 14.0 : 24.0;
      final visibles = e.editando ? bloques : bloques.where((b) => !(w < 640 && b.t('movil') == 'oculto') && !sinNada(b, e.datos)).toList();
      final sueltas = [for (final b in visibles) if (b.tipo == 'ventana' && !e.editando) b], filas = filasDe([for (final b in visibles) if (!sueltas.contains(b)) b], w);
      final util = (w - borde * 2).clamp(0.0, e.estilo.tema.ancho);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final f in filas) _fila(context, e, f, w, util, separa),
        for (final b in sueltas) BloqueVista(key: ValueKey('v${b.id}'), b, ancho: w, util: util),
      ]);
    });
  }

  Widget _fila(BuildContext context, EntornoWeb e, List<(Bloque, int)> fila, double w, double util, double separa) {
    final unico = fila.length == 1 && fila.first.$2 == 12;
    if (unico && fila.first.$1.si('completo')) {
      final b = fila.first.$1;
      return _envuelto(b, 12, w / 12, BloqueVista(key: ValueKey('v${b.id}'), b, ancho: w, util: util, alto: altoFijo(b, w)));
    }
    final col = (util - separa * 11) / 12;
    double anchoDe(int c) => col * c + separa * (c - 1);
    final altoFila = fila.length < 2 ? null : fila.map((x) => altoFijo(x.$1, w)).whereType<double>().fold<double?>(null, (a, x) => a == null || x > a ? x : a);
    return Center(child: SizedBox(width: util, child: Padding(
      padding: EdgeInsets.symmetric(vertical: unico && fila.first.$1.tipo != 'espacio' ? separa * 1.25 : separa / 2),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < fila.length; i++) ...[
          if (i > 0) SizedBox(width: separa),
          SizedBox(width: anchoDe(fila[i].$2), child: _envuelto(fila[i].$1, fila[i].$2, col + separa,
            BloqueVista(key: ValueKey('v${fila[i].$1.id}'), fila[i].$1, ancho: anchoDe(fila[i].$2), util: anchoDe(fila[i].$2), alto: altoFijo(fila[i].$1, w), altoMinimo: altoFijo(fila[i].$1, w) == null ? altoFila : null))),
        ],
      ]),
    )));
  }

  Widget _envuelto(Bloque b, int c, double anchoColumna, Widget vista) => envolver == null ? _conEntrada(b, vista) : KeyedSubtree(key: ValueKey(b.id), child: envolver!(b, c, anchoColumna, vista));

  Widget _conEntrada(Bloque b, Widget vista) => Builder(builder: (context) {
    final e = EntornoWeb.de(context), modo = b.t('entrada').isEmpty ? e.estilo.tema.entrada : b.t('entrada');
    return e.editando || modo == 'nada' || b.tipo == 'ventana' ? vista : Aparece(key: ValueKey('a${b.id}'), modo: modo, child: vista);
  });
}
