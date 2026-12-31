/// Estado de la web: datos de la tienda, bolsa y llamadas al servidor.
library;

import 'dart:convert';

import 'package:comun/comun.dart';
import 'package:comun/descarga.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'config.dart';
import 'paginas/shalom.dart' show Agencia;

class ErrorServidor implements Exception {
  ErrorServidor(this.mensaje, [this.campo]);
  final String mensaje;

  /// Qué dato hay que corregir, si el servidor lo indicó.
  final String? campo;
  @override
  String toString() => mensaje;
}

typedef Rpc = Future<Object?> Function(String funcion, Mapa datos);

Future<Object?> llamar(String funcion, Mapa datos) async {
  final http.Response r;
  try {
    r = await http.post(Uri.parse('${Config.url}/rest/v1/rpc/$funcion'), headers: {'apikey': Config.clave, if (Config.clave.startsWith('ey')) 'Authorization': 'Bearer ${Config.clave}', 'Content-Profile': 'percha', 'Content-Type': 'application/json'}, body: jsonEncode(datos))
        .timeout(const Duration(seconds: 25));
  } catch (_) {
    throw ErrorServidor('No hay conexión. Revisa tu internet e intenta de nuevo.');
  }
  final t = utf8.decode(r.bodyBytes);
  final j = t.isEmpty ? null : jsonDecode(t);
  if (r.statusCode >= 400) {
    final m = j is Map ? j : const {};
    throw ErrorServidor(r.statusCode < 500 && m['message'] is String ? m['message'] as String : 'Algo falló de nuestro lado. Intenta de nuevo.', m['hint'] as String?);
  }
  return j;
}

/// Las funciones del servidor (Edge Functions). El error llega ya redactado para el cliente.
Future<Object?> llamarFuncion(String nombre, Mapa datos) async {
  final http.Response r;
  try {
    r = await http.post(Uri.parse('${Config.url}/functions/v1/$nombre'), headers: {'apikey': Config.clave, 'Content-Type': 'application/json'}, body: jsonEncode(datos)).timeout(const Duration(seconds: 60));
  } catch (_) {
    throw ErrorServidor('No hay conexión. Revisa tu internet y mira esta página antes de intentar de nuevo.');
  }
  final t = utf8.decode(r.bodyBytes);
  Object? j;
  try { j = t.isEmpty ? null : jsonDecode(t); } catch (_) {/* no era JSON */}
  if (r.statusCode >= 400) throw ErrorServidor(j is Map && j['error'] is String && (r.statusCode < 500 || r.statusCode == 504) ? j['error'] as String : 'Algo falló de nuestro lado. Intenta de nuevo.');
  return j;
}

class LineaBolsa {
  LineaBolsa(this.prenda, this.variante, this.cantidad);
  final Prenda prenda;
  final Variante variante;
  final int cantidad;
  double get total => prenda.precioFinal * cantidad;
}

class Control extends ChangeNotifier {
  Control({this.rpc = llamar, this.funcion = llamarFuncion, this.unica = false});
  final Rpc rpc, funcion;

  /// true cuando esta web es de una sola tienda (su propio dominio).
  final bool unica;
  String clave = '';
  DatosTienda? datos;
  Diseno? diseno;
  Estilo estilo = Estilo(const Tema());
  bool cargando = true;
  String? error;
  Map<String, int> _bolsa = {};
  Mapa? cupon;

  // Mientras el servidor se actualiza, un comprobante abierto desde un pedido
  // puede consultar ese mismo pedido. Nunca se guarda la llave en el navegador
  // ni se añade al enlace del comprobante.
  ({String comprobante, String pedido, Mapa resumen})? envioActual;

  Future<void> cargar(String k) async {
    if (k == clave && (datos != null || cargando && clave.isNotEmpty)) return;
    clave = k;
    cargando = true;
    error = null;
    datos = null;
    try {
      final r = await rpc('tienda_publica', {'p_clave': k});
      if (k != clave) return;
      if (r != null) await usar(Mapa.from(r as Map));
    } on ErrorServidor catch (e) {
      error = e.mensaje;
    }
    cargando = false;
    notifyListeners();
  }

  Future<void> usar(Mapa r) async {
    final dis = Diseno.de(Mapa.from(r['diseno'] as Map));
    datos = DatosTienda(tienda: Mapa.from(r['tienda'] as Map), web: Mapa.from(r['web'] as Map), categorias: [for (final c in listaDe(r['categorias'])) Categoria.de(c)], prendas: [for (final p in listaDe(r['prendas'])) Prenda.de(p)]);
    diseno = dis;
    estilo = Estilo(dis.tema);
    await cargarLetras(dis.letras);
    final g = (await SharedPreferences.getInstance()).getString('bolsa_${datos!.slug}');
    try {
      _bolsa = g == null ? {} : {for (final e in (jsonDecode(g) as Map).entries) '${e.key}': entero(e.value)};
    } catch (_) {
      _bolsa = {};
    }
    cargando = false;
    notifyListeners();
    contar('visita').ignore();
    contar('origen', origenDe(paginaAnterior(), Uri.base)).ignore();
  }

  // ---------- Bolsa ----------
  /// Solo lo que sigue a la venta y hasta donde alcanza el stock.
  List<LineaBolsa> get lineas => [
    for (final p in datos?.prendas ?? const <Prenda>[]) for (final v in p.variantes) if ((_bolsa[v.id] ?? 0) > 0 && v.stock > 0) LineaBolsa(p, v, _bolsa[v.id]!.clamp(1, v.stock)),
  ];
  int get enBolsa => lineas.fold(0, (a, l) => a + l.cantidad);
  double get subtotal => redondear(lineas.fold(0.0, (a, l) => a + l.total));
  int cantidadDe(String variante) => _bolsa[variante] ?? 0;

  Future<void> poner(String variante, int cantidad) async {
    if (cantidad <= 0) { _bolsa.remove(variante); } else { _bolsa[variante] = cantidad; contar('bolsa').ignore(); }
    notifyListeners();
    await _guardar();
  }

  Future<void> vaciar() async {
    _bolsa = {};
    cupon = null;
    notifyListeners();
    await _guardar();
  }

  Future<void> _guardar() async => (await SharedPreferences.getInstance()).setString('bolsa_${datos!.slug}', jsonEncode(_bolsa));

  /// Lo que descuentan las promociones de hoy, línea por línea.
  List<(double, String?)> get promociones => aplicarPromos(datos?.promos ?? const [], [for (final l in lineas) (l.prenda, l.cantidad, l.prenda.precioFinal)]);
  double get descuentoPromo => redondear(promociones.fold(0.0, (a, x) => a + x.$1));

  /// Descuento del cupón, redondeado prenda por prenda igual que en el servidor. No se suma a una promoción.
  double get descuento {
    if (cupon == null) return 0;
    final p = promociones;
    return redondear(lineas.indexed.fold(0.0, (a, l) => a + (p[l.$1].$1 > 0 ? 0 : redondear(l.$2.total * decimal(cupon!['porcentaje']) / 100))));
  }

  // ---------- Visitas ----------
  /// Suma una visita por persona y día, sin mandar ningún dato suyo. Lo ya contado se recuerda solo en este equipo.
  Future<void> contar(String tipo, [String detalle = '']) async {
    final d = datos;
    if (d == null || Config.demo) return;
    try {
      final g = await SharedPreferences.getInstance(), k = 'contado_${d.slug}', dia = fechaIso(hoyLima()), que = '$tipo:$detalle';
      final antes = g.getStringList(k) ?? const [], hoy = antes.firstOrNull == dia ? antes : [dia];
      if (hoy.contains(que)) return;
      await g.setStringList(k, [...hoy, que]);
      await rpc('contar_web', {'p_clave': clave, 'p_tipo': tipo, 'p_detalle': detalle});
    } catch (_) {/* contar nunca estorba */}
  }

  /// De dónde llegó, según la página anterior o el enlace (?utm_source=instagram).
  static String origenDe(String anterior, Uri aqui) {
    final u = aqui.queryParameters['utm_source'] ?? Uri.tryParse(aqui.fragment)?.queryParameters['utm_source'] ?? '', d = (u.isNotEmpty ? u : Uri.tryParse(anterior)?.host ?? '').toLowerCase();
    if (d.isEmpty || d == aqui.host) return 'directo';
    for (final (k, v) in const [('instagram', 'instagram'), ('facebook', 'facebook'), ('fb.', 'facebook'), ('tiktok', 'tiktok'), ('google', 'google'), ('whatsapp', 'whatsapp'), ('wa.me', 'whatsapp')]) { if (d.contains(k)) return v; }
    return 'otro';
  }

  /// Una ventana que sale sola: una vez por visita, por día o por semana. Lo recuerda solo este equipo.
  final _ventanas = <String>{};
  Future<bool> tocaVentana(String id, String cada) async {
    if (!_ventanas.add('${datos?.slug}/$id')) return false;
    if (cada == 'visita') return true;
    try {
      final g = await SharedPreferences.getInstance(), k = 'ventana_${datos!.slug}_$id', antes = DateTime.tryParse(g.getString(k) ?? ''), ahora = DateTime.now();
      if (antes != null && ahora.difference(antes) < Duration(days: cada == 'semana' ? 7 : 1)) return false;
      await g.setString(k, ahora.toIso8601String());
    } catch (_) {/* sin memoria, se muestra */}
    return true;
  }

  // ---------- Rutas y enlaces ----------
  /// Lo contrario de [ruta]: qué destino se está viendo, para marcarlo en el menú.
  String accionDe(Uri u) {
    final p = u.path.replaceFirst(base, '').replaceAll(RegExp(r'^/+|/+\$'), ''), q = u.queryParameters;
    if (p.isEmpty) return 'pagina:inicio';
    if (p.startsWith('p/')) return 'pagina:${p.substring(2)}';
    if (p.startsWith('prenda/')) return 'prenda:${p.substring(7)}';
    if (p != 'catalogo') return p;
    if (q['ofertas'] != null) return 'ofertas';
    if (q['categoria'] != null) return 'categoria:${q['categoria']}';
    return q['para'] != null ? 'publico:${q['para']}' : 'catalogo';
  }

  String get base => unica ? '' : '/${datos?.slug ?? clave}';
  String ruta(String accion) {
    if (accion.startsWith('prenda:')) return '$base/prenda/${accion.substring(7)}';
    if (accion.startsWith('categoria:')) return '$base/catalogo?categoria=${accion.substring(10)}';
    if (accion.startsWith('publico:')) return '$base/catalogo?para=${accion.substring(8)}';
    if (accion.startsWith('pagina:')) return accion == 'pagina:inicio' ? (base.isEmpty ? '/' : base) : '$base/p/${accion.substring(7)}';
    if (accion == 'ofertas') return '$base/catalogo?ofertas=si';
    return '$base/$accion';
  }

  /// Agencias de Shalom. Se piden una vez, cuando el comprador elige ese envío.
  Future<List<Agencia>>? _agencias;
  Future<List<Agencia>> agencias() => _agencias ??= rpc('agencias_envio', const {}).then((r) => [for (final x in r as List? ?? const []) Agencia.de(x as List)]).onError((Object e, _) { _agencias = null; throw e; });

  /// Dirección completa para compartir.
  String enlace(String accion) {
    final u = Uri.base, r = ruta(accion), origen = u.isScheme('http') || u.isScheme('https') ? u.origin : '';
    if (Config.rutasLimpias) return '$origen$r';
    return '$origen${u.path}#$r';
  }

  /// El enlace que se comparte: con él, WhatsApp muestra la foto, el nombre y el precio.
  String enlaceCompartir(String prenda) {
    final u = Uri.base;
    if (!Config.compartir || unica || !u.path.endsWith('/tienda/')) return enlace('prenda:$prenda');
    return '${u.origin}${u.path.replaceFirst(RegExp(r'tienda/$'), 't/')}${datos?.slug ?? clave}/$prenda/';
  }

  Future<void> abrir(Uri u) async => launchUrl(u, webOnlyWindowName: '_blank', mode: LaunchMode.externalApplication);
  void escribir(String mensaje) {
    final n = datos?.whatsapp;
    if (n == null) return;
    contar('whatsapp').ignore();
    abrir(enlaceWhatsapp(mensaje, celular: n));
  }
}

class Alcance extends InheritedNotifier<Control> {
  const Alcance({super.key, required Control control, required super.child}) : super(notifier: control);
  static Control de(BuildContext c) => c.dependOnInheritedWidgetOfExactType<Alcance>()!.notifier!;
}
