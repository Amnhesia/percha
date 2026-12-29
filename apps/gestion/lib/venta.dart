/// La venta que se está armando en el mostrador. Vive en la sesión: se puede ir a otra pantalla y volver.
library;

import 'package:comun/comun.dart';

String nuevaClave() {
  final h = List.generate(4, (_) => nuevoId().codeUnits.map((c) => c.toRadixString(16)).join()).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-4${h.substring(13, 16)}-a${h.substring(17, 20)}-${h.substring(20, 32)}';
}

class Linea {
  Linea(this.prenda, this.variante, {this.cantidad = 1}) : precio = prenda.precioFinal;
  final Prenda prenda;
  final Variante variante;
  int cantidad;
  double precio;
  double descuento = 0;
  double get total => redondear(precio * cantidad - descuento);
  bool get cambiada => precio != prenda.precioFinal || descuento > 0;
}

class Venta {
  String clave = nuevaClave();
  String tipo = '03';
  final List<Linea> lineas = [];
  int bolsas = 0;
  Mapa cliente = {'tipo_doc': '0'};

  /// Promociones vigentes en el mostrador. Una línea con el precio cambiado a mano no participa.
  List<Promo> promos = const [];
  List<(double, String?)> get promociones => promos.isEmpty ? [for (final _ in lineas) (0.0, null)] : aplicarPromos(promos, [for (final l in lineas) (l.prenda, l.cambiada ? 0 : l.cantidad, l.prenda.precioFinal)]);
  double get descuentoPromo => redondear(promociones.fold(0.0, (a, x) => a + x.$1));

  int get unidades => lineas.fold(0, (a, l) => a + l.cantidad);
  bool get vacia => lineas.isEmpty && bolsas == 0;
  double total(double precioBolsa) => redondear(lineas.fold(0.0, (a, l) => a + l.total) - descuentoPromo + bolsas * (precioBolsa + .5));
  int llevadas(String variante) => lineas.where((l) => l.variante.id == variante).fold(0, (a, l) => a + l.cantidad);

  void agregar(Prenda p, Variante v) {
    final l = lineas.where((l) => l.variante.id == v.id && !l.cambiada).firstOrNull;
    if (l != null) {
      l.cantidad++;
    } else {
      lineas.add(Linea(p, v));
    }
  }

  void quitarUna(String variante) {
    final l = lineas.where((l) => l.variante.id == variante).lastOrNull;
    if (l == null) return;
    if (l.cantidad > 1) {
      l.cantidad--;
      if (l.total <= 0) l.descuento = 0;
    } else {
      lineas.remove(l);
    }
  }

  /// Reparte un porcentaje de descuento en todas las prendas.
  void descontar(double porcentaje) {
    for (final l in lineas) {
      l.descuento = redondear(l.precio * l.cantidad * porcentaje / 100);
    }
  }

  List<Mapa> get items => [
    for (final l in lineas) {'variante_id': l.variante.id, 'cantidad': l.cantidad, if (l.precio != l.prenda.precioFinal) 'precio': l.precio, if (l.descuento > 0) 'descuento': l.descuento},
    if (bolsas > 0) {'bolsas': bolsas},
  ];
}
