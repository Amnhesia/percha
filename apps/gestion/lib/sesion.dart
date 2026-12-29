/// Quién entró, en qué tienda está y los datos que comparten todas las pantallas.
library;

import 'dart:async';
import 'dart:convert';

import 'package:comun/comun.dart';
import 'package:comun/descarga.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'config.dart';
import 'servidor.dart';
import 'venta.dart';

class Sesion extends ChangeNotifier {
  Sesion(this.s) {
    _escucha = s.cambios.listen((dentro) {
      if (!dentro && _usuario != null) _vaciar();
    });
  }
  final Servidor s;
  StreamSubscription<bool>? _escucha;
  void Function()? _dejarPedidos;
  String? _usuario;

  bool lista = false, plataforma = false;

  /// Tiendas a las que pertenece la cuenta: {rol, nombre, tienda_id, tiendas: {...}}
  List<Mapa> tiendas = [];
  Mapa? tienda;
  String rol = '', nombre = '';
  Mapa web = {}, marcha = {};
  Mapa? caja;
  List<Categoria> categorias = [];
  List<Prenda> prendas = [];
  int pedidosNuevos = 0;

  /// Sube cada vez que cambia un pedido: las listas abiertas se vuelven a leer.
  int vueltaPedidos = 0;
  Venta _venta = Venta();
  Venta get venta => _venta..promos = promosTienda;
  set venta(Venta v) => _venta = v;
  List<Mapa> promociones = [], guias = [];
  List<Promo> get promosTienda => [for (final m in promociones) if (Promo.vigente(m, 'tienda')) Promo.de(m)];
  List<Mapa> locales = [];
  String? _local;

  bool get dentro => _usuario != null;
  String get id => tienda!['id'] as String;
  bool get esAdmin => rol == 'dueno' || rol == 'administrador';
  bool get esDueno => rol == 'dueno' || plataforma;
  bool get activa => tienda?['activa'] != false;
  bool get beta => tienda?['sunat_entorno'] != 'produccion';

  /// Tienda de una persona sin RUC: solo da notas de venta.
  bool get personal => tienda?['ruc'] == null && tienda?['dni'] != null;
  /// Al crédito vende la administración y, si se permite en las reglas, también los vendedores.
  bool get vendeAlCredito => esAdmin || tienda?['credito_vendedor'] == true;

  /// Con un solo local nada de esto se muestra.
  bool get variosLocales => locales.where((l) => l['activo'] != false).length > 1;

  /// El local donde se trabaja: el de la caja abierta manda, porque de ahí sale lo que se vende.
  Mapa? get local => locales.where((l) => l['id'] == (caja?['local_id'] ?? _local)).firstOrNull ?? locales.where((l) => l['principal'] == true).firstOrNull ?? locales.firstOrNull;
  String? get localId => local?['id'] as String?;
  String nombreLocal(Object? id) => '${locales.where((l) => l['id'] == id).firstOrNull?['nombre'] ?? ''}';

  /// Un vendedor con local asignado trabaja solo en ese.
  bool get puedeCambiarLocal => variosLocales && caja == null && (esAdmin || localFijo == null);
  String? localFijo;
  Future<void> cambiarLocal(String l) async {
    _local = l;
    venta = Venta();
    (await SharedPreferences.getInstance()).setString('local_$id', l);
    await refrescarPrendas();
  }
  Future<void> refrescarLocales({bool avisar = true}) async {
    locales = await s.leer('locales', iguales: {'tienda_id': id}, orden: 'created_at');
    if (avisar) notifyListeners();
  }

  bool get gestionLista => marcha['gestion_lista'] == true;
  bool get webLista => marcha['web_lista'] == true;
  bool get enLinea => marcha['en_linea'] == true;
  bool get cambiosSinPublicar => marcha['cambios_sin_publicar'] == true;

  /// Al abrir sin internet se usa la copia guardada en este equipo. La sesión solo se cierra si el servidor dice que ya no vale.
  Future<void> iniciar() async {
    errorInicio = null;
    final copia = await _leerCopia();
    try {
      if (s.usuario != null) await _cargarCuenta();
    } on ErrorServidor catch (e) {
      if (!e.sinRed) { await s.salir().catchError((_) {}); _usuario = null; }
      else if (copia != null && copia['usuario'] == s.usuario) { await _usarCopia(copia); }
      else { errorInicio = e.mensaje; notifyListeners(); return; }
    }
    lista = true;
    _dejarRed ??= alCambiarRed((hay) { if (hay) { volver().ignore(); } else if (tienda != null) { seCorto(); } });
    notifyListeners();
  }
  String? errorInicio;

  // ---------- Sin internet ----------
  bool sinConexion = false;

  /// Ventas hechas sin internet que esperan en este equipo. Cada una lleva su clave: si se manda dos veces, es la misma.
  List<Mapa> porEnviar = [];
  int get conProblema => porEnviar.where((v) => v['error'] != null).length;
  void Function()? _dejarRed;
  Timer? _reintento;
  bool _enviando = false;
  Mapa _crudo = {};
  String get _claveCola => 'ventas_$id';

  Future<Mapa?> _leerCopia() async {
    try { final t = await leerLocal('copia'); return t == null ? null : Mapa.from(jsonDecode(t) as Map); } catch (_) { return null; }
  }

  /// Lo necesario para vender. Se borra al cerrar sesión.
  Future<void> _guardarCopia() async {
    if (tienda == null || sinConexion || plataforma) return;
    try {
      await guardarLocal('copia', jsonEncode({'usuario': _usuario, 'rol': rol, 'nombre': nombre, 'tiendas': tiendas, 'tienda': tienda, 'local_fijo': localFijo, 'local': _local, 'locales': locales, 'web': web, 'marcha': marcha, 'caja': caja, 'crudo': _crudo, 'fecha': DateTime.now().toIso8601String()}));
    } catch (_) {/* sin espacio en el equipo: se sigue con internet */}
  }

  Future<void> _usarCopia(Mapa k) async {
    _usuario = k['usuario'] as String;
    rol = '${k['rol']}'; nombre = '${k['nombre']}'; tiendas = listaDe(k['tiendas']); tienda = Mapa.from(k['tienda'] as Map); localFijo = k['local_fijo'] as String?; _local = k['local'] as String?;
    locales = listaDe(k['locales']); web = Mapa.from(k['web'] as Map); marcha = Mapa.from(k['marcha'] as Map); caja = k['caja'] == null ? null : Mapa.from(k['caja'] as Map); _crudo = Mapa.from(k['crudo'] as Map);
    await _leerCola();
    _armarPrendas();
    seCorto();
  }

  Future<void> _leerCola() async { try { porEnviar = listaDe(jsonDecode(await leerLocal(_claveCola) ?? '[]')); } catch (_) { porEnviar = []; } if (porEnviar.isNotEmpty) _programar(); }
  Future<void> _guardarCola() => guardarLocal(_claveCola, jsonEncode(porEnviar));
  void _programar() => _reintento ??= Timer.periodic(const Duration(seconds: 20), (_) => volver().ignore());

  /// El servidor dejó de contestar: desde aquí se vende con lo guardado.
  void seCorto() { sinConexion = true; _programar(); notifyListeners(); }

  /// Vende. Si el servidor no contesta, la venta se guarda en este equipo y se manda sola después.
  Future<Mapa> vender(Mapa datos, List<Mapa> items, List<Mapa> pagos, {required double total}) async {
    if (!sinConexion) {
      try { return Mapa.from(await s.rpc('vender', {'p_tienda': id, 'p_datos': datos, 'p_items': items, 'p_pagos': pagos}) as Map); }
      on ErrorServidor catch (e) { if (!e.sinRed) rethrow; seCorto(); }
    }
    if (plataforma) throw ErrorServidor.sinRed();
    if (pagos.any((p) => const ['vale', 'credito'].contains(p['medio']))) throw ErrorServidor('Sin internet no se puede cobrar con vale ni al crédito.');
    final v = <String, dynamic>{'datos': {...datos, 'sin_conexion': true, 'fecha': DateTime.now().toUtc().toIso8601String()}, 'items': items, 'pagos': pagos, 'total': total, 'detalle': [for (final l in venta.lineas) '${l.cantidad} × ${l.prenda.nombre}, talla ${l.variante.talla} ${l.variante.color.toLowerCase()}'], 'provisional': true};
    porEnviar = [...porEnviar, v];
    await _guardarCola();
    _armarPrendas();
    notifyListeners();
    return v;
  }

  /// Prueba si ya hay internet, manda lo pendiente en orden y se pone al día. Lo que el servidor no acepta queda con su motivo.
  Future<void> volver() async {
    if (_enviando || tienda == null || (!sinConexion && porEnviar.isEmpty)) return;
    _enviando = true;
    try {
      if (s.usuario == null) { _vaciar(); return; }          // se cerró la sesión: lo guardado se manda al entrar otra vez en este equipo
      var mandadas = 0;
      if (porEnviar.isEmpty) await s.leer('tiendas', campos: 'id', iguales: {'id': id});
      for (final v in [...porEnviar]) {
        try {
          await s.rpc('vender', {'p_tienda': id, 'p_datos': v['datos'], 'p_items': v['items'], 'p_pagos': v['pagos']});
          porEnviar = [for (final x in porEnviar) if (!identical(x, v)) x];
          mandadas++;
        } on ErrorServidor catch (e) {
          if (e.sinRed) rethrow;
          v..['error'] = e.mensaje..['pista'] = e.pista;
        }
        await _guardarCola();
      }
      final volvio = sinConexion;
      sinConexion = false;
      if (porEnviar.isEmpty) { _reintento?.cancel(); _reintento = null; }
      if (volvio || mandadas > 0) await Future.wait([refrescarPrendas(avisar: false), refrescarCaja(avisar: false), contarPedidos(avisar: false)]);
    } on ErrorServidor catch (e) {
      if (e.sinRed) sinConexion = true;
    } finally { _enviando = false; notifyListeners(); }
  }

  Future<void> quitarPendiente(Mapa v) async {
    porEnviar = [for (final x in porEnviar) if (!identical(x, v)) x];
    await _guardarCola();
    _armarPrendas();
    notifyListeners();
  }

  /// Arma las prendas con lo último que dijo el servidor, menos lo vendido aquí que él todavía no sabe.
  void _armarPrendas() {
    final sale = <String, int>{};
    for (final v in porEnviar) { for (final i in listaDe(v['items'])) { if (i['variante_id'] != null && (v['datos'] as Map)['local_id'] == localId) sale['${i['variante_id']}'] = (sale['${i['variante_id']}'] ?? 0) + entero(i['cantidad']); } }
    Mapa ajustada(Mapa v) => !sale.containsKey(v['id']) ? v : {...v, 'stock': entero(v['stock']) - sale[v['id']]!, 'existencias': [for (final e in listaDe(v['existencias'])) e['local_id'] == localId ? {...e, 'stock': entero(e['stock']) - sale[v['id']]!} : e]};
    promociones = listaDe(_crudo['promociones']);
    guias = listaDe(_crudo['guias']);
    categorias = [for (final c in listaDe(_crudo['categorias'])) Categoria.de(c)];
    prendas = [for (final p in listaDe(_crudo['prendas'])) Prenda.de(sale.isEmpty ? p : {...p, 'variantes': [for (final v in listaDe(p['variantes'])) ajustada(v)]}, local: localId)];
  }

  Future<void> entrar(String correo, String clave) async {
    await s.entrar(correo, clave);
    await _cargarCuenta();
    if (!plataforma && tiendas.isEmpty) {
      await salir();
      throw ErrorServidor('Este acceso no tiene una tienda activa. Pide ayuda a quien te lo creó.');
    }
    notifyListeners();
  }

  Future<void> _cargarCuenta() async {
    final yo = s.usuario!;
    plataforma = (await s.leer('plataforma_admins', iguales: {'user_id': yo})).isNotEmpty;
    tiendas = await s.leer('miembros', campos: 'rol,nombre,tienda_id,local_id,tiendas(id,nombre,slug,activa)', iguales: {'user_id': yo, 'activo': true}, orden: 'created_at');
    _usuario = yo;
    final ultima = (await SharedPreferences.getInstance()).getString('tienda_$yo');
    final propia = tiendas.where((t) => t['tienda_id'] == ultima).firstOrNull ?? (tiendas.length == 1 ? tiendas.first : null);
    if (propia != null) await abrirTienda(propia['tienda_id'] as String);
  }

  Future<void> salir() async {
    if (porEnviar.isNotEmpty) throw ErrorServidor('Tienes ${porEnviar.length} ${porEnviar.length == 1 ? 'venta' : 'ventas'} por enviar en este equipo. Conéctate a internet antes de salir.');
    await s.salir();
    await borrarLocal('copia').catchError((_) {});
    _vaciar();
  }

  void _vaciar() {
    _usuario = null;
    plataforma = false;
    tiendas = [];
    cerrarTienda();
  }

  void cerrarTienda() {
    _dejarPedidos?.call();
    _dejarPedidos = null;
    tienda = null;
    rol = '';
    web = {};
    marcha = {};
    caja = null;
    categorias = [];
    prendas = [];
    pedidosNuevos = 0;
    venta = Venta();
    locales = [];
    porEnviar = [];
    sinConexion = false;
    _crudo = {};
    _reintento?.cancel();
    _reintento = null;
    promociones = [];
    guias = [];
    _local = localFijo = null;
    notifyListeners();
  }

  /// La plataforma también puede entrar a una tienda para ayudar a dejarla lista.
  Future<void> abrirTienda(String t) async {
    _dejarPedidos?.call();
    final m = tiendas.where((x) => x['tienda_id'] == t).firstOrNull;
    rol = m?['rol'] as String? ?? (plataforma ? 'administrador' : '');
    nombre = m?['nombre'] as String? ?? 'Plataforma';
    venta = Venta();
    final filas = await s.leer('tiendas', campos: '*,ubigeos(distrito,provincia,departamento)', iguales: {'id': t});
    if (filas.isEmpty) throw ErrorServidor('No tienes acceso a esta tienda.');
    tienda = filas.first;
    localFijo = m?['local_id'] as String?;
    _local = localFijo ?? (await SharedPreferences.getInstance()).getString('local_$t');
    sinConexion = false;
    _crudo = {};
    await _leerCola();
    await Future.wait([refrescarLocales(avisar: false), refrescarCaja(avisar: false)]);
    await Future.wait([refrescarWeb(avisar: false), refrescarPrendas(avisar: false), contarPedidos(avisar: false)]);
    _dejarPedidos = s.escucharPedidos(t, (nuevo) {
      vueltaPedidos++;
      if (nuevo) sonar();
      contarPedidos();
    });
    (await SharedPreferences.getInstance()).setString('tienda_$_usuario', t);
    notifyListeners();
  }

  Future<void> refrescarTienda() async {
    final filas = await s.leer('tiendas', campos: '*,ubigeos(distrito,provincia,departamento)', iguales: {'id': id});
    tienda = filas.first;
    await refrescarMarcha();
  }

  Future<void> refrescarWeb({bool avisar = true}) async {
    final r = await Future.wait([s.leer('tienda_web', iguales: {'tienda_id': id}), s.rpc('puesta_en_marcha', {'p_tienda': id}).then((x) => [Mapa.from(x as Map)])]);
    web = r[0].first;
    marcha = r[1].first;
    if (avisar) notifyListeners();
  }

  Future<void> refrescarMarcha() async {
    marcha = Mapa.from(await s.rpc('puesta_en_marcha', {'p_tienda': id}) as Map);
    notifyListeners();
  }

  Future<void> refrescarPrendas({bool avisar = true}) async {
    final r = await Future.wait([
      s.leer('categorias', iguales: {'tienda_id': id}, orden: 'orden'),
      s.leer('prendas', campos: '*,variantes(*,existencias(local_id,stock,reservado)),prenda_fotos(*)', iguales: {'tienda_id': id, 'activa': true}, orden: 'created_at', desc: true),
      s.leer('promociones', iguales: {'tienda_id': id}, orden: 'created_at'), s.leer('guias_medidas', iguales: {'tienda_id': id}, orden: 'created_at'),
    ]);
    _crudo = {'categorias': r[0], 'prendas': r[1], 'promociones': r[2], 'guias': r[3]};
    _armarPrendas();
    _guardarCopia().ignore();
    if (avisar) await refrescarMarcha();
  }

  Future<void> refrescarCaja({bool avisar = true}) async {
    final r = await s.leer('cajas', iguales: {'tienda_id': id, 'user_id': s.usuario, 'cerrada_at': null});
    caja = r.firstOrNull;
    if (_crudo.isNotEmpty) _guardarCopia().ignore();
    if (avisar) notifyListeners();
  }

  Future<void> contarPedidos({bool avisar = true}) async {
    try {
      pedidosNuevos = (await s.leer('pedidos', campos: 'id', iguales: {'tienda_id': id, 'estado': 'nuevo'})).length;
      if (avisar) notifyListeners();
    } on ErrorServidor {/* se vuelve a contar con el siguiente aviso */}
  }

  Future<void> guardarTienda(Mapa cambios) async {
    await s.actualizar('tiendas', cambios, {'id': id});
    await refrescarTienda();
  }

  Future<void> guardarWeb(Mapa cambios) async {
    await s.actualizar('tienda_web', cambios, {'tienda_id': id});
    await refrescarWeb();
  }

  Future<void> publicar({bool enLinea = true}) async {
    marcha = Mapa.from(await s.rpc('publicar_web', {'p_tienda': id, 'p_en_linea': enLinea}) as Map);
    await refrescarWeb();
  }

  // ---------- Lo que ve la web ----------
  Mapa get tiendaConDistrito => {...tienda!, ...Mapa.from(tienda!['ubigeos'] as Map? ?? {})};

  /// Los mismos datos que recibe la web. Con [todas], incluye lo que aún no está autorizado.
  DatosTienda datosWeb({bool todas = false}) => DatosTienda(tienda: tiendaConDistrito, web: {...web, 'promociones': [for (final m in promociones) if (Promo.vigente(m, 'web')) m], 'guias': guias}, categorias: categorias, prendas: [for (final p in prendas) if (todas || p.webEstado == 'publicada') p]);

  String enlaceWeb([String ruta = '']) {
    final d = web['dominio'] as String?;
    final base = d != null ? 'https://$d/' : Config.tiendaWeb;
    final r = ruta.startsWith('cpe/') || d != null ? ruta : [tienda!['slug'], if (ruta.isNotEmpty) ruta].join('/');
    return Config.rutasLimpias ? '$base$r' : '$base#/$r';
  }

  /// Enlace de una prenda para WhatsApp o redes: sale con su foto y su precio.
  String enlaceCompartir(String prenda) => web['dominio'] != null || Config.rutasLimpias || Config.demo || !Config.tiendaWeb.endsWith('/tienda/') ? enlaceWeb('prenda/$prenda') : '${Config.tiendaWeb.replaceFirst(RegExp(r'tienda/$'), 't/')}${tienda!['slug']}/$prenda/';

  String enlaceWebDe(String slug, String? dominio) => dominio != null ? 'https://$dominio/' : (Config.rutasLimpias ? '${Config.tiendaWeb}$slug' : '${Config.tiendaWeb}#/$slug');

  Map<String, String> get mensajesPropios => {for (final e in (web['mensajes'] as Map? ?? {}).entries) '${e.key}': '${e.value}'};
  String redactarWa(String clave, Map<String, String?> datos) => redactar(clave, {'tienda': '${tienda!['nombre']}', ...datos}, propios: mensajesPropios);

  Future<void> abrir(Uri u) async => launchUrl(u, webOnlyWindowName: '_blank', mode: LaunchMode.externalApplication);

  @override
  void dispose() {
    _escucha?.cancel();
    _dejarPedidos?.call();
    _reintento?.cancel();
    _dejarRed?.call();
    super.dispose();
  }
}

class Alcance extends InheritedNotifier<Sesion> {
  const Alcance({super.key, required Sesion sesion, required super.child}) : super(notifier: sesion);
  static Sesion de(BuildContext c) => c.dependOnInheritedWidgetOfExactType<Alcance>()!.notifier!;

  /// Sin suscribirse a los cambios (para botones y diálogos).
  static Sesion leer(BuildContext c) => c.getInheritedWidgetOfExactType<Alcance>()!.notifier!;
}
