/// Dibuja una página: reparte los cuadros en filas de 12 columnas. Lo usan la web y el editor, así lo que se arma es lo que se ve.
library;

import 'package:material_ui/material_ui.dart';

import 'bloques.dart';
import 'diseno.dart';
import 'modelos.dart';
import 'tema.dart';

/// Lo que cada cuadro necesita: datos, estilo y qué hacer cuando se toca algo.
class EntornoWeb extends InheritedWidget {
  const EntornoWeb({super.key, required this.datos, required this.diseno, required this.estilo, required this.ir, required this.whatsapp, this.editando = false, this.mapas = false, required super.child});
  final DatosTienda datos;
  final Diseno diseno;
  final Estilo estilo;

  /// Abre un destino: 'catalogo', 'categoria:ID', 'prenda:ID', 'pagina:ID', 'url:https://…'
  final void Function(String accion) ir;
  final void Function(String mensaje) whatsapp;
  final bool editando;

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
  'banner' => altoDe(b, ancho), 'imagen' when b.t('pie').isEmpty => altoDe(b, ancho), 'video' => altoDe(b, ancho), _ => null,
};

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
      final visibles = e.editando ? bloques : bloques.where((b) => !(w < 640 && b.t('movil') == 'oculto')).toList();
      final filas = filasDe(visibles, w);
      final util = (w - borde * 2).clamp(0.0, e.estilo.tema.ancho);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final f in filas) _fila(context, e, f, w, util, separa),
      ]);
    });
  }

  Widget _fila(BuildContext context, EntornoWeb e, List<(Bloque, int)> fila, double w, double util, double separa) {
    final unico = fila.length == 1 && fila.first.$2 == 12;
    if (unico && fila.first.$1.si('completo')) {
      final b = fila.first.$1;
      return _envuelto(b, 12, w / 12, BloqueVista(key: ValueKey('v${b.id}'), b, ancho: w, util: util));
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
            BloqueVista(key: ValueKey('v${fila[i].$1.id}'), fila[i].$1, ancho: anchoDe(fila[i].$2), util: anchoDe(fila[i].$2), altoMinimo: altoFijo(fila[i].$1, w) == null ? altoFila : null))),
        ],
      ]),
    )));
  }

  Widget _envuelto(Bloque b, int c, double anchoColumna, Widget hijo) => envolver == null ? hijo : KeyedSubtree(key: ValueKey(b.id), child: envolver!(b, c, anchoColumna, hijo));
}
