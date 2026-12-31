/// Datos de una tienda tal como los usa la web y el constructor de páginas.
library;

import 'formato.dart';
import 'promos.dart';

typedef Mapa = Map<String, dynamic>;

List<Mapa> listaDe(Object? v) => [for (final x in (v as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
double decimal(Object? v) => v == null ? 0 : (v is num ? v.toDouble() : double.tryParse('$v') ?? 0);
int entero(Object? v) => v == null ? 0 : (v is num ? v.toInt() : int.tryParse('$v') ?? 0);

/// Dirección pública de las imágenes (se fija al iniciar cada app).
class Archivos {
  static String base = '';
  static String url(String ruta) => ruta.startsWith('http') ? ruta : '$base/storage/v1/object/public/percha-tiendas/$ruta';

  /// Los videos cortos van en su propio almacén, con su propio límite.
  static String video(String ruta) => ruta.startsWith('http') ? ruta : '$base/storage/v1/object/public/percha-videos/$ruta';
}

class Variante {
  Variante({required this.id, required this.talla, required this.color, required this.hex, required this.stock, this.reservado = 0, this.porLocal = const {}, this.orden = 0, this.ordenColor = 0, this.sku = '', this.barras, this.activa = true});
  /// Con [local], el stock y lo reservado son los de ese local.
  factory Variante.de(Mapa m, {String? local}) {
    final l = m['existencias'] is List ? {for (final e in listaDe(m['existencias'])) '${e['local_id']}': (entero(e['stock']), entero(e['reservado']))} : null, mio = local == null ? null : l?[local];
    return Variante._de(m, l == null || local == null ? entero(m['stock']) : mio?.$1 ?? 0, l == null || local == null ? entero(m['reservado'] ?? 0) : mio?.$2 ?? 0, l ?? const {});
  }
  factory Variante._de(Mapa m, int stock, int reservado, Map<String, (int, int)> porLocal) => Variante(
    id: m['id'] as String, talla: m['talla'] as String, color: m['color'] as String, hex: m['color_hex'] as String? ?? '#808080',
    stock: stock, reservado: reservado, porLocal: porLocal, orden: entero(m['talla_orden']), ordenColor: entero(m['color_orden']), sku: m['sku'] as String? ?? '', barras: m['codigo_barras'] as String?, activa: m['activa'] as bool? ?? true,
  );
  final String id, talla, color, hex, sku;
  final String? barras;
  final int stock, orden, ordenColor;

  /// Apartado para un pedido de la web o una separación: nadie más lo puede vender.
  final int reservado;
  final Map<String, (int, int)> porLocal;
  int get disponible => stock - reservado;
  final bool activa;
}

class Foto {
  const Foto(this.path, this.color, [this.id]);
  final String path;
  final String? color, id;
}

class Prenda {
  Prenda({required this.id, required this.nombre, required this.silueta, required this.variantes, this.codigo = '', this.descripcion, this.categoriaId, this.publico = 'unisex',
    this.marca, this.material, this.cuidados, this.precio, this.oferta, this.costo = 0, this.destacada = false, this.webEstado = 'publicada', this.ejemplo = false, this.fotos = const [], this.creada, this.guiaId});
  factory Prenda.de(Mapa m, {String? local}) => Prenda(
    id: m['id'] as String, nombre: m['nombre'] as String, silueta: m['silueta'] as String? ?? 'polo', codigo: m['codigo'] as String? ?? '',
    descripcion: m['descripcion'] as String?, categoriaId: m['categoria_id'] as String?, publico: m['publico'] as String? ?? 'unisex', marca: m['marca'] as String?,
    material: m['material'] as String?, cuidados: m['cuidados'] as String?, precio: m['precio'] == null ? null : decimal(m['precio']),
    oferta: m['precio_oferta'] == null ? null : decimal(m['precio_oferta']), costo: decimal(m['costo']), destacada: m['destacada'] as bool? ?? false,
    webEstado: m['web_estado'] as String? ?? 'publicada', ejemplo: m['ejemplo'] as bool? ?? false, creada: m['created_at'] as String?, guiaId: m['guia_id'] as String?,
    fotos: [for (final f in listaDe(m['fotos'] ?? m['prenda_fotos'])..sort((a, b) => entero(a['orden']).compareTo(entero(b['orden'])))) Foto(f['path'] as String, f['color'] as String?, f['id'] as String?)],
    variantes: ([for (final v in listaDe(m['variantes'])) Variante.de(v, local: local)]..removeWhere((v) => !v.activa))
      ..sort((a, b) => a.ordenColor != b.ordenColor ? a.ordenColor.compareTo(b.ordenColor) : a.color != b.color ? a.color.compareTo(b.color) : (a.orden != b.orden ? a.orden.compareTo(b.orden) : a.talla.compareTo(b.talla))),
  );
  final String id, nombre, silueta, codigo, publico, webEstado;
  final String? descripcion, categoriaId, marca, material, cuidados, creada, guiaId;
  final double? precio, oferta;
  final double costo;
  final bool destacada, ejemplo;
  final List<Foto> fotos;
  final List<Variante> variantes;

  double get precioFinal => oferta ?? precio ?? 0;
  bool get enOferta => oferta != null;
  int get descuento => enOferta && (precio ?? 0) > 0 ? (100 - oferta! * 100 / precio!).round() : 0;
  int get disponible => variantes.fold(0, (a, v) => a + (v.disponible > 0 ? v.disponible : 0));
  int get stock => variantes.fold(0, (a, v) => a + (v.stock > 0 ? v.stock : 0));

  /// Colores en orden, sin repetir: (nombre, hex).
  List<(String, String)> get colores {
    final vistos = <String>{};
    return [for (final v in variantes) if (vistos.add(v.color)) (v.color, v.hex)];
  }

  List<String> get tallas {
    final l = <String, int>{for (final v in variantes) v.talla: v.orden};
    return l.keys.toList()..sort((a, b) => l[a]! != l[b]! ? l[a]!.compareTo(l[b]!) : a.compareTo(b));
  }

  Variante? variante(String talla, String color) => variantes.where((v) => v.talla == talla && v.color == color).firstOrNull;

  /// La foto del color; si no hay, la general; si tampoco, la primera.
  Foto? foto([String? color]) =>
      fotos.where((f) => color != null && f.color == color).firstOrNull ?? fotos.where((f) => f.color == null).firstOrNull ?? (color == null ? fotos.firstOrNull : null);
}

class Categoria {
  const Categoria(this.id, this.nombre, this.silueta, [this.guiaId]);
  factory Categoria.de(Mapa m) => Categoria(m['id'] as String, m['nombre'] as String, m['silueta'] as String? ?? 'polo', m['guia_id'] as String?);
  final String id, nombre, silueta;
  final String? guiaId;
}

class ZonaEnvio {
  const ZonaEnvio(this.nombre, this.costo, this.plazo);
  factory ZonaEnvio.de(Mapa m) => ZonaEnvio('${m['nombre']}', decimal(m['costo']), m['plazo'] as String? ?? '');
  final String nombre, plazo;
  final double costo;
  Mapa aMapa() => {'nombre': nombre, 'costo': costo, 'plazo': plazo};
}

/// Todo lo que necesita la web de una tienda.
class DatosTienda {
  DatosTienda({required this.tienda, required this.web, required this.categorias, required this.prendas});
  final Mapa tienda, web;
  final List<Categoria> categorias;
  final List<Prenda> prendas;

  String get nombre => tienda['nombre'] as String? ?? '';
  String get slug => tienda['slug'] as String? ?? '';
  String? get logo => web['logo_path'] as String?;
  String? get whatsapp => web['whatsapp'] as String?;
  bool get conPrecios => web['mostrar_precios'] as bool? ?? true;

  /// Promociones de hoy en la web y guías de medidas.
  late final List<Promo> promos = [for (final x in listaDe(web['promociones'])) Promo.de(x)];
  Promo? promoDe(Prenda p) => promos.where((k) => k.vale(p)).firstOrNull;
  GuiaMedidas? guiaDe(Prenda p) => p.guiaId == null ? null : listaDe(web['guias']).where((g) => g['id'] == p.guiaId).map(GuiaMedidas.de).firstOrNull;

  /// La tienda permitió mostrar en su web el punto que marcó en el mapa.
  bool get permiteMapa => web['mostrar_mapa'] == true;

  /// Vende una persona sin RUC: no hay boletas ni facturas que ofrecer.
  bool get personal => tienda['personal'] == true;
  Map<String, String> get mensajes => {for (final e in (web['mensajes'] as Map? ?? {}).entries) '${e.key}': '${e.value}'};
  /// Envío por Shalom a la agencia que elija el comprador. Sin [costo], el envío se le paga a Shalom al recoger.
  ({double? costo, String plazo})? get shalom => web['shalom'] is Map ? (costo: web['shalom']['costo'] == null ? null : decimal(web['shalom']['costo']), plazo: '${web['shalom']['plazo'] ?? ''}') : null;
  List<ZonaEnvio> get zonas => [for (final z in listaDe(web['zonas_envio'])) ZonaEnvio.de(z)];
  String get direccionCompleta =>
      [tienda['direccion'], tienda['distrito'], tienda['provincia']].whereType<String>().where((s) => s.isNotEmpty).toSet().map(enTitulo).join(', ');

  Prenda? prenda(String? id) => prendas.where((p) => p.id == id).firstOrNull;
  Categoria? categoria(String? id) => categorias.where((c) => c.id == id).firstOrNull;

  /// Prendas según la selección de un cuadro: nuevas, ofertas, destacadas, todas, categoria:ID, publico:X o una lista escogida.
  List<Prenda> seleccion(String que, {List<String> ids = const [], int max = 200}) {
    final Iterable<Prenda> r = switch (que) {
      'ofertas' => prendas.where((p) => p.enOferta),
      'destacadas' => prendas.where((p) => p.destacada),
      'escogidas' => ids.map(prenda).whereType<Prenda>(),
      _ when que.startsWith('categoria:') => prendas.where((p) => p.categoriaId == que.substring(10)),
      _ when que.startsWith('publico:') => prendas.where((p) => p.publico == que.substring(8) || p.publico == 'unisex'),
      _ => prendas,
    };
    return r.take(max).toList();
  }
}
