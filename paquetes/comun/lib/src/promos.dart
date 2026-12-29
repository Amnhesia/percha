/// Promociones por cantidad. Las cuentas van en céntimos enteros y son las mismas del servidor (percha_privado.con_promos):
/// lo que ve el cliente en su bolsa es lo que se le cobra.
library;

import 'formato.dart';
import 'modelos.dart';

class Promo {
  const Promo({required this.id, required this.nombre, required this.tipo, required this.lleva, this.paga = 0, this.porcentaje = 0, this.alcance = 'todo', this.categoriaId, this.prendaIds = const {}, this.conOfertas = false, this.hasta});
  factory Promo.de(Mapa m) => Promo(id: '${m['id']}', nombre: '${m['nombre']}', tipo: '${m['tipo']}', lleva: entero(m['lleva']), paga: entero(m['paga'] ?? 0), porcentaje: entero(m['porcentaje'] ?? 0), alcance: '${m['alcance'] ?? 'todo'}',
    categoriaId: m['categoria_id'] as String?, prendaIds: {for (final x in (m['prenda_ids'] as List? ?? const [])) '$x'}, conOfertas: m['con_ofertas'] == true, hasta: m['hasta'] == null ? null : DateTime.parse('${m['hasta']}T00:00:00Z'));
  final String id, nombre, tipo, alcance;
  final int lleva, paga, porcentaje;
  final String? categoriaId;
  final Set<String> prendaIds;
  final bool conOfertas;
  final DateTime? hasta;

  bool vale(Prenda p) => (conOfertas || !p.enOferta) && switch (alcance) { 'categoria' => p.categoriaId == categoriaId, 'prendas' => prendaIds.contains(p.id), _ => true };
  String get corta => tipo == 'nxm' ? '${lleva}x$paga' : lleva <= 1 ? '$porcentaje % menos' : '$porcentaje % desde $lleva';
  String get larga => tipo == 'nxm' ? 'Lleva $lleva y paga $paga' : lleva <= 1 ? '$porcentaje % de descuento' : '$porcentaje % de descuento llevando $lleva o más';

  /// Vigente hoy en ese canal, según la fila guardada en la tienda.
  static bool vigente(Mapa m, String canal) {
    final h = fechaIso(hoyLima());
    return m['activa'] != false && const ['todo'].followedBy([canal]).contains(m['canal'] ?? 'todo') && '${m['desde'] ?? h}'.compareTo(h) <= 0 && (m['hasta'] == null || '${m['hasta']}'.compareTo(h) >= 0);
  }
}

/// Lo que descuenta cada línea (prenda, cantidad, precio) y por qué promoción. Una línea con cantidad 0 no participa.
List<(double, String?)> aplicarPromos(List<Promo> promos, List<(Prenda, int, double)> lineas) {
  final n = lineas.length, pre = [for (final l in lineas) (l.$3 * 100).round()], libres = [for (final l in lineas) l.$2.clamp(0, 500)], tot = List.filled(n, 0), nom = List<String?>.filled(n, null);
  for (var vuelta = 0; vuelta < 20; vuelta++) {
    var mejor = 0;
    late List<int> mejorD, mejorU;
    late String mejorN;
    for (final k in promos) {
      final d = List.filled(n, 0), u = List.filled(n, 0), uni = <int>[];
      var q = 0;
      for (var i = 0; i < n; i++) {
        if (libres[i] <= 0 || !k.vale(lineas[i].$1)) continue;
        q += libres[i];
        if (k.tipo == 'nxm') { uni.addAll(List.filled(libres[i], i)); } else { u[i] = libres[i]; d[i] = (pre[i] * libres[i] * k.porcentaje * 2 + 100) ~/ 200; }
      }
      if (k.tipo == 'nxm') {
        uni.sort((a, b) => pre[a] != pre[b] ? pre[b] - pre[a] : a - b);
        for (var g = 0; g + k.lleva <= uni.length; g += k.lleva) {
          final grupo = uni.sublist(g, g + k.lleva), base = grupo.fold(0, (a, i) => a + pre[i]), regalo = grupo.skip(k.paga).fold(0, (a, i) => a + pre[i]);
          var dado = 0;
          for (final (j, i) in grupo.indexed) { final parte = j == k.lleva - 1 ? regalo - dado : (regalo * pre[i] * 2 + base) ~/ (2 * base); dado += parte; d[i] += parte; u[i]++; }
        }
      } else if (q < k.lleva) { continue; }
      final suma = d.fold(0, (a, x) => a + x);
      if (suma > mejor) { mejor = suma; mejorD = d; mejorU = u; mejorN = k.nombre; }
    }
    if (mejor == 0) break;
    for (var i = 0; i < n; i++) { if (mejorU[i] > 0) { tot[i] += mejorD[i]; libres[i] -= mejorU[i]; nom[i] ??= mejorN; } }
  }
  return [for (var i = 0; i < n; i++) (tot[i] / 100, tot[i] > 0 ? nom[i] : null)];
}

/// Tabla de medidas de un tipo de prenda.
class GuiaMedidas {
  const GuiaMedidas(this.id, this.nombre, this.columnas, this.filas, this.nota);
  factory GuiaMedidas.de(Mapa m) => GuiaMedidas('${m['id']}', '${m['nombre']}', [for (final c in m['columnas'] as List) '$c'], [for (final f in listaDe(m['filas'])) ('${f['talla']}', [for (final v in (f['valores'] as List? ?? const [])) '$v'])], '${m['nota'] ?? ''}');
  final String id, nombre, nota;
  final List<String> columnas;
  final List<(String, List<String>)> filas;
}
